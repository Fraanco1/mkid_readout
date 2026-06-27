# 05 — AXI DMA

This document explains why DMA is necessary for this application, how the AXI DMA
IP works, and how our software uses it.

---

## Why DMA? The polling problem

The naive way to read I/Q data from the FPGA is to poll the result registers
repeatedly from Python:

```python
while True:
    I, Q = demod.read_iq_raw()    # reads 16 I + 16 Q registers via /dev/mem
    process(I, Q)
```

This seems simple, but it fails at the required update rate:

- `acc_len = 1000` → one I/Q update every **8 µs**
- A Linux system call to `/dev/mem` takes **2–10 µs** minimum
- `time.sleep()` on Linux has **100–500 µs** resolution
- The Python GIL and process scheduler add unpredictable latency

In practice, a Python polling loop running on Linux can only reliably read data
at ~1–10 kHz, which means it misses the vast majority of updates when acc_len=1000.

**DMA solves this by removing the CPU from the data path entirely.**

---

## How DMA works

**Direct Memory Access (DMA)** is a mechanism that allows a hardware peripheral to
read or write main memory directly, without CPU involvement.

In our design:

```
demod_axi                AXI DMA               DDR memory
    │                       │                       │
    │──128-byte packet──────►│                       │
    │    (AXI Stream)        │                       │
    │                        │──write 128 bytes──────►│
    │                        │    (AXI4 burst)        │
    │                        │                        │
    │  (next packet)         │   (next write)         │
    │──128-byte packet──────►│──write 128 bytes──────►│
                             │                        │
                             │  (all done)            │
                             │──interrupt────────────►PS (ARM)
                                                      │
                                              Python reads DDR
```

The DMA engine:
1. Accepts AXI Stream packets from the demodulator (at full 125 MHz rate)
2. Buffers them internally
3. Writes them to DDR in 16-beat AXI4 bursts (efficient use of the memory bus)
4. Signals the CPU via interrupt when the requested number of bytes has been transferred

The CPU does nothing during the transfer — it can sleep or do other work.

---

## The Xilinx AXI DMA IP (simple mode)

We use the Xilinx **AXI DMA 7.1** IP core in **simple register mode** (no
scatter-gather).  The IP has two sides:

- **S2MM** (Stream to Memory Mapped): receives an AXI Stream and writes to DDR
- **MM2S** (Memory Mapped to Stream): reads from DDR and outputs an AXI Stream

We only need S2MM (the demodulator sends to memory; we don't send from memory).

### DMA register map

Base address: `0x43C20000`

All S2MM registers are at `base + offset`:

| Offset | Register | Key bits | Description |
|--------|----------|----------|-------------|
| `0x30` | `S2MM_DMACR` | bit 0: RS, bit 2: Reset, bit 12: IOC_IrqEn | DMA control |
| `0x34` | `S2MM_DMASR` | bit 0: Halted, bit 12: IOC_Irq | DMA status / interrupt flags |
| `0x48` | `S2MM_DA` | — | Destination address, low 32 bits (physical) |
| `0x4C` | `S2MM_DA_MSB` | — | Destination address, high 32 bits (= 0 on Zynq) |
| `0x58` | `S2MM_LENGTH` | — | Transfer length in bytes — **writing this starts the DMA** |

### How to use the DMA in simple mode

Starting a transfer requires only four register writes:

```python
# 1. Start the DMA engine (Run/Stop = 1, enable interrupt)
write(0x30, 0x1001)          # DMACR: RS=1, IOC_IrqEn=1

# 2. Set destination address (physical address of our DDR buffer)
write(0x48, phys_addr & 0xFFFFFFFF)
write(0x4C, 0)               # upper 32 bits = 0 on 32-bit Zynq

# 3. Set transfer length — this arms the DMA and starts the transfer
write(0x58, n_packets * 128)
```

The DMA then:
1. Asserts `TREADY` to accept AXI Stream data from the demodulator
2. Accumulates incoming flits
3. Bursts them to DDR via the HP0 port
4. After receiving `n_packets × 128` bytes (with the last flit having `TLAST`),
   sets `IOC_Irq` in `S2MM_DMASR` and asserts the interrupt

To detect completion (polling):
```python
while not (read(0x34) & 0x1000):  # check IOC_Irq bit
    time.sleep(0.0001)
write(0x34, read(0x34) | 0x1000)  # clear the flag
```

---

## Multiple packets in one transfer

A key advantage of setting `LENGTH = N × 128` is that the DMA handles all N packets
without any CPU intervention.  The TLAST signal from the demodulator marks the end
of each 128-byte packet, but the DMA continues accepting the next packet automatically
until the total byte count reaches `LENGTH`.

```
                        DMA transfer (N=3 example, LENGTH=384)
                        ┌──────────────────────────────────────┐
Demod stream:  [pkt 0]TLAST [pkt 1]TLAST [pkt 2]TLAST
                  ↑              ↑              ↑
             packet done    packet done    packet done
                  │              │              │
DDR memory:   [I₀,Q₀]       [I₁,Q₁]       [I₂,Q₂]     ← all written by DMA
                                                               ↑
                                                        interrupt here
```

---

## The DMA buffer: physical memory allocation

The DMA engine works with **physical** memory addresses.  When the CPU allocates memory
via `malloc()`, it gets a **virtual** address — the OS may map this to any physical
page, and different virtual pages may not be contiguous in physical memory.

The DMA engine, however, needs a contiguous block of physical memory to write into.

### Solution: mmap with MAP_LOCKED

We use `mmap()` with the `MAP_LOCKED | MAP_POPULATE` flags to:

1. **Allocate** an anonymous memory region (`MAP_ANONYMOUS` — not backed by a file)
2. **Lock** it in physical RAM (`MAP_LOCKED`) so the OS cannot swap or move it
3. **Pre-fault** all pages (`MAP_POPULATE`) so every virtual page is immediately
   backed by a physical page

```python
virt = libc.mmap(
    None, size,
    PROT_READ | PROT_WRITE,
    MAP_SHARED | MAP_ANONYMOUS | MAP_LOCKED | MAP_POPULATE,
    -1, 0
)
```

### Finding the physical address

After locking, we read `/proc/self/pagemap` to translate the virtual address to a
physical address.  `/proc/self/pagemap` is a kernel interface that maps each virtual
page number to its physical page frame number (PFN).

```python
vpn = virt_addr // 4096                    # virtual page number
with open("/proc/self/pagemap", "rb") as f:
    f.seek(vpn * 8)
    entry = struct.unpack("Q", f.read(8))[0]
pfn = entry & ((1 << 55) - 1)             # page frame number
phys = pfn * 4096 + (virt_addr % 4096)    # physical address
```

This physical address is what we write to `S2MM_DA`.

### Size limitation

Each `mmap()` call allocates a virtually contiguous region, but physical contiguity
is only guaranteed within a single 4096-byte page.  For larger allocations:

- Small allocations (< 64 KB) are typically physically contiguous on a lightly-loaded
  system due to the Linux buddy allocator
- For guaranteed large contiguous allocations, a CMA (Contiguous Memory Allocator)
  kernel driver is needed

For our use case: `1000 packets × 128 bytes = 128 KB` — this usually works in practice
on the RedPitaya with minimal other memory activity.

---

## HP0 port: the DMA memory path

The AXI DMA writes to DDR through the **HP0** (High-Performance 0) slave port of the
Zynq PS.  This port connects directly to the DDR controller, bypassing the CPU caches.

The advantages:
- **High bandwidth**: HP0 can sustain ~1 GB/s vs ~300 MB/s on the general-purpose ports
- **Non-cacheable**: the CPU reads the buffer directly from DDR, so no cache coherency
  issues (the CPU cache does not have a stale copy of the DMA-written data)

The DMA → DDR path in the block design:

```
axi_dma_0 / M_AXI_S2MM
        │  (AXI4, 32-bit, up to 16-beat bursts)
        ▼
   hp0_smc  (SmartConnect)
        │  (AXI4 → AXI3 protocol conversion required by HP0)
        ▼
   ps7 / S_AXI_HP0
        │
       DDR memory
```

The SmartConnect (`hp0_smc`) is necessary because HP0 on the Zynq uses the older
AXI3 protocol (which has 4-bit burst length encoding and maximum 16 beats per burst),
while the AXI DMA generates AXI4 transactions (8-bit burst length, up to 256 beats).
The SmartConnect handles this conversion transparently.

---

## Interrupt connection

When the DMA completes a transfer, it raises the `s2mm_introut` signal.  This is
connected to bit 0 of the `IRQ_F2P` port on the PS7, which routes it to the ARM's
interrupt controller as fabric interrupt 61.

In our current Python software (`dma_readout.py`), we use **polling** rather than
interrupt-driven notification.  The polling interval is 100 µs (`time.sleep(0.0001)`),
which is fine because:
- A 1000-packet capture at acc_len=1000 takes 8 ms — far longer than the poll interval
- The jitter introduced by polling is ≤ 100 µs, negligible compared to the total
  transfer time

For future work, the interrupt can be used with a UIO kernel driver to achieve
deterministic, low-latency notification.
