"""
MKID readout — AXI DMA streaming readout.

Captures I/Q packets from the AXI DMA S2MM channel into a page-locked DDR
buffer allocated in user space, using the PS7 ACP port for the write path.
Each packet is 128 bytes:
  words  0..15 : I_result[0..15]  (int32, signed)
  words 16..31 : Q_result[0..15]  (int32, signed)

Safe initialization sequence (must be followed to avoid AXI bus lockup):
  1. rx.stream_enable(False) — ensure TVALID=0 (stream gate closed)
  2. dma.arm(n)              — reset DMA, write RS=1 + DA + LENGTH
  3. rx.stream_enable(True)  — open stream gate; data flows into armed DMA
  4. data = dma.wait()       — poll DMASR.Idle until transfer complete

IOC_IrqEn is always 0.  The s2mm_introut line is not connected to IRQ_F2P in
the block design.  Using IOC_IrqEn=1 with a level-triggered IRQ_F2P and no
Linux handler causes an interrupt storm that locks the CPU.  Poll DMASR.Idle
(bit 1) instead.

The stream gate (demod_axi.stream_en register) is the key safety mechanism:
it holds TVALID=0 while the DMA is being reset and programmed.

DMA register map (base 0x43C20000, byte offsets):
  0x30  S2MM_DMACR   control   (bit 0 = RS, bit 2 = reset, bit 12 = IOC_IrqEn)
  0x34  S2MM_DMASR   status    (bit 0 = Halted, bit 1 = Idle, bit 12 = IOC_Irq)
  0x48  S2MM_DA      destination address low 32 bits
  0x4C  S2MM_DA_MSB  destination address high 32 bits (= 0 on Zynq)
  0x58  S2MM_LENGTH  transfer length in bytes — writing this arms the DMA
"""

import ctypes
import mmap
import os
import struct
import time

import numpy as np

# ---------------------------------------------------------------------------
# Constants
# ---------------------------------------------------------------------------
DMA_BASE     = 0x43C20000
PAGE_SIZE    = 4096
N_TONES      = 16
PACKET_BYTES = N_TONES * 2 * 4   # 128 bytes: I[0..15] + Q[0..15], each int32

# S2MM register offsets
_DMACR   = 0x30
_DMASR   = 0x34
_DA      = 0x48
_DA_MSB  = 0x4C
_LENGTH  = 0x58

# DMACR bit masks
_RS         = 1 << 0
_RESET      = 1 << 2
_IOC_IrqEn  = 1 << 12

# DMASR bit masks
_Halted  = 1 << 0
_Idle    = 1 << 1
_IOC_Irq = 1 << 12


class DMAReadout:
    """
    Stream I/Q packets from the FPGA demodulator via AXI DMA.

    Parameters
    ----------
    n_packets : int
        Maximum packets per capture call (sets the buffer size at construction).
    base : int
        Physical base address of the AXI DMA peripheral.

    Safe usage (required order to prevent AXI bus lockup):
    -------------------------------------------------------
    with DMAReadout(n_packets=1000) as dma, Demodulator() as rx:
        rx.stream_enable(False)      # keep TVALID=0 during all DMA config
        # ... configure rx (set_freqs, set_acc_len, enable) ...
        dma.arm(500)                 # reset + RS=1 (IOC_IrqEn=0) + DA + LENGTH
        rx.stream_enable(True)       # last write: open gate, data flows
        data = dma.wait(timeout_s=5) # poll DMASR.Idle until done
        rx.stream_enable(False)      # close gate between captures
    """

    def __init__(self, n_packets: int = 1000, base: int = DMA_BASE):
        self._base      = base
        self._n_packets = n_packets
        self._n_active  = 0
        self._buf_bytes = n_packets * PACKET_BYTES
        # Round buffer up to whole pages
        self._alloc_bytes = (self._buf_bytes + PAGE_SIZE - 1) & ~(PAGE_SIZE - 1)

        # Map DMA control registers
        self._fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
        self._regs = mmap.mmap(
            self._fd, PAGE_SIZE,
            mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE,
            offset=base,
        )

        # Allocate page-locked DMA buffer and get its physical address
        self._libc = ctypes.CDLL("libc.so.6", use_errno=True)
        self._libc.mmap.restype   = ctypes.c_void_p
        self._libc.munmap.restype = ctypes.c_int

        self._buf_virt = self._mmap_locked(self._alloc_bytes)
        self._buf_phys = self._virt_to_phys(self._buf_virt)

    def close(self):
        # Halt the DMA if it was running
        try:
            self._write(_DMACR, 0)
        except Exception:
            pass
        self._regs.close()
        os.close(self._fd)
        self._libc.munmap(ctypes.c_void_p(self._buf_virt), self._alloc_bytes)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()

    # ------------------------------------------------------------------
    # Register helpers

    def _write(self, offset: int, value: int):
        self._regs[offset:offset + 4] = struct.pack("<I", int(value) & 0xFFFFFFFF)

    def _read(self, offset: int) -> int:
        return struct.unpack("<I", self._regs[offset:offset + 4])[0]

    # ------------------------------------------------------------------
    # DMA buffer allocation

    def _mmap_locked(self, size: int) -> int:
        """Allocate a page-locked anonymous buffer; return its virtual address."""
        PROT_READ  = 0x1
        PROT_WRITE = 0x2
        MAP_SHARED    = 0x01
        MAP_ANONYMOUS = 0x20
        MAP_LOCKED    = 0x2000
        MAP_POPULATE  = 0x8000

        addr = self._libc.mmap(
            None, size,
            PROT_READ | PROT_WRITE,
            MAP_SHARED | MAP_ANONYMOUS | MAP_LOCKED | MAP_POPULATE,
            -1, 0,
        )
        if addr is None or addr == ctypes.c_void_p(-1).value:
            err = ctypes.get_errno()
            raise OSError(err, f"mmap failed: {os.strerror(err)}")
        ctypes.memset(addr, 0, size)   # touch all pages to force physical allocation
        return addr

    def _virt_to_phys(self, virt: int) -> int:
        """Translate a virtual address to its physical address via /proc/self/pagemap."""
        with open("/proc/self/pagemap", "rb") as f:
            f.seek((virt // PAGE_SIZE) * 8)
            entry = struct.unpack("Q", f.read(8))[0]
        if not (entry >> 63):
            raise RuntimeError(
                "DMA buffer page not present in physical memory. "
                "Ensure the process runs as root and MAP_LOCKED succeeded."
            )
        pfn = entry & ((1 << 55) - 1)
        return pfn * PAGE_SIZE + (virt % PAGE_SIZE)

    # ------------------------------------------------------------------
    # DMA engine control

    def arm(self, n_packets: int = None):
        """
        Reset the DMA and arm a transfer for n_packets packets.

        After this returns, the DMA has RS=1 and a valid destination address.
        The caller must then call rx.stream_enable(True) to open the AXI-Stream
        gate, then call wait() to collect the data.

        The stream gate (demod_axi.stream_en) MUST be 0 when arm() is called.
        """
        if n_packets is None:
            n_packets = self._n_packets
        total_bytes = n_packets * PACKET_BYTES
        if total_bytes > self._buf_bytes:
            raise ValueError(
                f"n_packets={n_packets} requires {total_bytes} B but buffer "
                f"holds only {self._buf_bytes} B ({self._n_packets} packets)."
            )

        # Soft reset
        self._write(_DMACR, _RESET)
        deadline = time.monotonic() + 1.0
        while self._read(_DMACR) & _RESET:
            if time.monotonic() > deadline:
                raise TimeoutError("DMA soft reset did not complete within 1 s")
            time.sleep(0.001)

        # Start engine and program destination + length.
        # stream_en=0 ensures TVALID=0 throughout, so the DMA never sees data
        # before DA is programmed.  IOC_IrqEn=0: no interrupt, poll Idle instead.
        self._write(_DMACR, _RS)
        self._write(_DA,     self._buf_phys & 0xFFFFFFFF)
        self._write(_DA_MSB, (self._buf_phys >> 32) & 0xFFFFFFFF)
        self._write(_LENGTH,  total_bytes)

        self._n_active = n_packets

    def wait(self, timeout_s: float = 30.0) -> np.ndarray:
        """
        Poll DMASR.Idle (bit 1) until transfer complete, then return the data.

        Must be called after arm() and after rx.stream_enable(True).
        IOC_IrqEn is always 0; we never use IOC_Irq.

        Returns
        -------
        np.ndarray, shape (n_packets, 2, N_TONES), dtype int32
            [:, 0, :] = I_result per window per channel
            [:, 1, :] = Q_result per window per channel
        """
        n_packets   = self._n_active
        total_bytes = n_packets * PACKET_BYTES

        deadline = time.monotonic() + timeout_s
        while True:
            sr = self._read(_DMASR)
            if sr & _Idle:
                break
            if time.monotonic() > deadline:
                raise TimeoutError(
                    f"DMA capture of {n_packets} packets timed out after "
                    f"{timeout_s:.1f} s.  DMASR={sr:#010x}"
                )
            time.sleep(0.0001)   # 100 µs poll

        # ACP writes bypass the CPU cache (AWUSER=0 → non-shareable path through
        # the SCU).  The cached virtual address still holds the stale zeros from
        # allocation.  Re-map the same physical pages via /dev/mem with O_SYNC,
        # which gives a device (uncacheable) mapping that reads directly from DDR.
        fd2 = os.open("/dev/mem", os.O_RDONLY | os.O_SYNC)
        try:
            mm = mmap.mmap(fd2, total_bytes, mmap.MAP_SHARED, mmap.PROT_READ,
                           offset=self._buf_phys)
            data = np.frombuffer(mm[:total_bytes], dtype=np.int32).copy()
            mm.close()
        finally:
            os.close(fd2)
        return data.reshape(n_packets, 2, N_TONES)

    # ------------------------------------------------------------------
    # Diagnostics

    def status(self):
        cr = self._read(_DMACR)
        sr = self._read(_DMASR)
        print(f"S2MM_DMACR = {cr:#010x}  RS={int(bool(cr & _RS))}")
        print(f"S2MM_DMASR = {sr:#010x}  Halted={int(bool(sr & _Halted))}  "
              f"Idle={int(bool(sr & _Idle))}  "
              f"IOC_Irq={int(bool(sr & _IOC_Irq))}")
        print(f"Buffer     = virt {self._buf_virt:#010x}  "
              f"phys {self._buf_phys:#010x}  "
              f"{self._alloc_bytes >> 10} KiB  ({self._n_packets} max packets)")


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
if __name__ == "__main__":
    import argparse
    import sys
    from pathlib import Path

    sys.path.insert(0, str(Path(__file__).parent))
    from demod_control import Demodulator

    parser = argparse.ArgumentParser(
        description="Capture I/Q packets via AXI DMA and save to .npz"
    )
    parser.add_argument("--n-packets", type=int, default=1000,
                        metavar="N", help="Packets to capture (default: 1000)")
    parser.add_argument("--acc-len",   type=int, default=1000,
                        metavar="N", help="acc_len setting on demod (for timing display)")
    parser.add_argument("--out",       type=str, default="iq_capture.npz",
                        help="Output .npz file")
    parser.add_argument("--status",    action="store_true",
                        help="Print DMA register status and exit")
    args = parser.parse_args()

    with DMAReadout(n_packets=args.n_packets) as dma, Demodulator() as rx:
        if args.status:
            dma.status()
            rx.status()
        else:
            t_est = args.n_packets * args.acc_len / 125e6
            print(f"Capturing {args.n_packets} packets  "
                  f"(~{t_est * 1e3:.1f} ms at acc_len={args.acc_len}) …")

            rx.stream_enable(False)        # ensure gate is closed before arming DMA
            rx.set_n_pkt(args.n_packets)   # tell RTL how many packets before TLAST
            dma.arm(args.n_packets)        # reset + RS=1 + DA + LENGTH
            rx.stream_enable(True)         # open gate — data now flows into armed DMA

            try:
                t0 = time.monotonic()
                data = dma.wait(timeout_s=t_est * 3 + 5)
                elapsed = time.monotonic() - t0
            finally:
                rx.stream_enable(False)  # always close the gate

            I = data[:, 0, :]
            Q = data[:, 1, :]
            out = Path(args.out)
            np.savez(out, I=I, Q=Q, acc_len=args.acc_len, n_packets=args.n_packets)
            print(f"Saved → {out}  ({elapsed:.2f} s wall clock)")
            amp = np.sqrt(I.astype(float) ** 2 + Q.astype(float) ** 2)
            for ch in range(N_TONES):
                if amp[:, ch].mean() > 1:
                    print(f"  ch[{ch:2d}]  |A| mean={amp[:, ch].mean():12.0f}  "
                          f"I={I[:, ch].mean():+10.0f}  Q={Q[:, ch].mean():+10.0f}")
