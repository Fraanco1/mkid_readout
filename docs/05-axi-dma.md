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
                             │  (all done: TLAST      │
                             │   on last packet)      │
                             │  DMASR.Idle = 1        │
                                                      │
                                              Python reads DDR
```

The DMA engine:
1. Accepts AXI Stream packets from the demodulator (at full 125 MHz rate)
2. Buffers them internally
3. Writes them to DDR in 16-beat AXI4 bursts (efficient use of the memory bus)
4. Sets `DMASR.Idle` when the requested number of bytes has been transferred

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
| `0x34` | `S2MM_DMASR` | bit 0: Halted, bit 1: Idle, bit 4: DMAIntErr, bit 12: IOC_Irq | DMA status |
| `0x48` | `S2MM_DA` | — | Destination address, low 32 bits (physical) |
| `0x4C` | `S2MM_DA_MSB` | — | Destination address, high 32 bits (= 0 on Zynq) |
| `0x58` | `S2MM_LENGTH` | — | Transfer length in bytes — **writing this arms the DMA** |

**Important**: `S2MM_LENGTH` is configured with `c_sg_length_width = 23` bits,
giving a maximum single transfer of 2²³ − 1 = 8,388,607 bytes (~65,535 packets).
The Xilinx default of 14 bits (16,383 bytes = 127 packets) is too small.

#### DMAIntErr (DMASR bit 4)

`DMAIntErr` is set and the DMA halts (Halted=1, Idle=0) in three cases:
1. **Early TLAST**: TLAST received before LENGTH bytes transferred
2. **No TLAST**: LENGTH bytes received without TLAST
3. **Zero length**: LENGTH = 0 written

When `DMAIntErr` is set, `Idle` never becomes 1, causing `wait()` to time out.

### How to use the DMA (arm / wait pattern)

```python
# 1. Close stream gate — keep TVALID=0 while DMA is being programmed
rx.stream_enable(False)

# 2. Tell the RTL how many packets before TLAST fires
rx.set_n_pkt(n_packets)          # writes to demod_axi 0x04C

# 3. Soft-reset, then arm: RS=1, DA, LENGTH
#    IOC_IrqEn=0: interrupt line is not connected; poll Idle instead
write(0x30, 0x4)                 # RESET=1
wait until (read(0x30) & 0x4) == 0
write(0x30, 0x1)                 # RS=1, IOC_IrqEn=0
write(0x48, phys_addr & 0xFFFFFFFF)
write(0x4C, 0)                   # upper 32 bits = 0 on 32-bit Zynq
write(0x58, n_packets * 128)     # arms the DMA

# 4. Open stream gate — data now flows into the armed DMA
rx.stream_enable(True)

# 5. Poll DMASR.Idle (bit 1) — NOT IOC_Irq (bit 12)
while not (read(0x34) & 0x2):
    time.sleep(0.0001)

# 6. Close stream gate
rx.stream_enable(False)
```

**Why `IOC_IrqEn = 0`**: the `s2mm_introut` signal is not connected to `IRQ_F2P`
in the block design.  Setting `IOC_IrqEn = 1` with a level-triggered interrupt
and no Linux handler causes an interrupt storm that locks the CPU.

---

## Multiple packets in one transfer: the n_pkt register

A critical subtlety: the Xilinx AXI DMA **stops at the first TLAST** it receives,
regardless of how much of `LENGTH` remains.  If the demodulator sends TLAST at the
end of every 128-byte packet, the DMA always stops after one packet.

To capture N packets in a single DMA transfer, `TLAST` must be suppressed for packets
0 through N−2 and only asserted on the last flit of packet N−1.

This is handled by the `n_pkt` register in `demod_axi` (offset `0x04C`):

```
n_pkt = 1  (default):  TLAST on every 32nd flit → single-packet mode
n_pkt = N:             TLAST only on flit 31 of packet N-1
```

The `pkt_cnt` counter in the serializer counts completed packets.  TLAST is
pre-asserted one flit early (when `tx_cnt` advances to 30) via:

```sv
m_axis_tlast <= (tx_next == 5'd31) && (pkt_cnt == n_pkt - 1);
```

After the last packet completes, `pkt_cnt` resets to 0 via the `stream_en` abort
branch, so the next `arm()` starts clean.

```
                    DMA transfer (N=3, LENGTH=384)
                    ┌──────────────────────────────────────────┐
Demod stream:  [pkt 0]      [pkt 1]      [pkt 2]TLAST
               TLAST=0      TLAST=0      TLAST=1 ← only here
DDR memory:    [I₀,Q₀]     [I₁,Q₁]     [I₂,Q₂]  ← all written by DMA
                                                         ↑
                                               DMA Idle=1 here
```

---

## The stream gate: demod_axi.stream_en

The `stream_en` register (`demod_axi` offset `0x048`) controls whether the AXI
Stream serializer is active.  When `stream_en = 0`:
- `TVALID` is held low — no data flows to the DMA
- Any in-flight packet is aborted immediately
- `pkt_cnt` is reset to 0

This gate is the key safety mechanism.  The DMA must **never** see data arrive
before its destination address is programmed.  The correct sequence is:

```
stream_enable(False)   →  set_n_pkt(N)  →  arm(N)  →  stream_enable(True)
```

---

## The DMA buffer: physical memory allocation

The DMA engine works with **physical** memory addresses.  The CPU's virtual
address space may map to non-contiguous physical pages — the DMA does not know
about virtual memory and writes sequentially through the physical address space
starting at `S2MM_DA`.  If the physical pages are fragmented, data is silently
written to wrong locations.

### Pool-based contiguous allocation

We allocate a 1 MB `mmap` pool (`MAP_ANONYMOUS | MAP_LOCKED | MAP_POPULATE`)
and scan all 256 physical page frame numbers (PFNs) via `/proc/self/pagemap` to
find the first run of `n_pages` consecutive PFNs.  On a lightly-loaded Zynq this
always succeeds immediately.

```python
# Allocate 1 MB pool, read all PFNs
pool_virt = mmap(None, 1 MB, PROT_RW, MAP_ANONYMOUS|MAP_LOCKED|MAP_POPULATE, ...)
pfns = [read_pfn(pool_virt + i * 4096) for i in range(256)]

# Find first run of n_pages contiguous PFNs
for start in range(256 - n_pages + 1):
    if all(pfns[start+i] == pfns[start] + i for i in range(n_pages)):
        buf_virt = pool_virt + start * 4096
        buf_phys = pfns[start] * 4096
        break
```

The physical address `buf_phys` is written to `S2MM_DA`.

### Cache coherency: reading back via O_SYNC

The AXI DMA writes through the **ACP** port (`S_AXI_ACP`) with `AWUSER=0`
(non-shareable).  These writes go directly to DDR and **bypass the CPU's L2
cache**.  The CPU's cached virtual address for the pool still holds the stale
zeros from allocation time.

To read the DMA-written data correctly, we re-map the same physical pages via
`/dev/mem` with `O_SYNC`, which provides a device (uncacheable) mapping that
reads directly from DDR:

```python
fd = os.open("/dev/mem", os.O_RDONLY | os.O_SYNC)
mm = mmap.mmap(fd, total_bytes, MAP_SHARED, PROT_READ, offset=buf_phys)
data = np.frombuffer(mm[:total_bytes], dtype=np.int32).copy()
```

---

## ACP port: the DMA memory write path

The AXI DMA writes to DDR through the **ACP** (Accelerator Coherency Port,
`S_AXI_ACP`) of the Zynq PS.  The path in the block design:

```
axi_dma_0 / M_AXI_S2MM
        │  (AXI4, 64-bit, 16-beat bursts)
        ▼
   acp_smc  (SmartConnect: AXI4 → AXI3 protocol conversion)
        │
   ps7 / S_AXI_ACP
        │
       DDR memory
```

The M_AXI_S2MM data width is **64 bits** (matching the ACP's native interface).
The AXI Stream from `demod_axi` is 32 bits wide; the DMA packs two stream beats
into each 64-bit AXI write internally.  The data layout in DDR is identical
(little-endian int32 words).

`AWUSER = 0` (non-shareable) means writes go to DDR without updating the L2
cache — correct for our use case where the CPU reads via the uncacheable O_SYNC
path.

### Why ACP instead of HP0?

HP0 was used initially but caused an AXI bus stall: the DMA's 64-bit M_AXI_S2MM
port connected to a 32-bit HP0 via width conversion in the SmartConnect.  During
the first transfer, `AWREADY` from HP0 stalled indefinitely.  Switching to ACP
(which natively accepts 64-bit transactions) resolved the stall.

---

## Interrupt

The `s2mm_introut` signal is **not connected** to `IRQ_F2P`.  Connecting it with
a level-triggered interrupt and no Linux kernel handler causes an interrupt storm
(the CPU is flooded with unacknowledged interrupts) that makes the system
unresponsive.

Instead, software polls `DMASR.Idle` (bit 1) at 100 µs intervals:

```python
while not (read(S2MM_DMASR) & 0x2):   # bit 1 = Idle
    time.sleep(0.0001)
```

For a 1000-packet capture at `acc_len=1000` (8 ms total), the polling overhead
is negligible (≤ 80 polls × 100 µs = 8 ms worst case).
