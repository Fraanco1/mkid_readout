"""
MKID readout — AXI DMA scatter-gather S2MM driver.

Enables continuous, gapless streaming of I/Q packets for arbitrarily long
captures.  Instead of one large contiguous buffer (which fails on fragmented
DDR), this driver chains N independently-allocated buffers via a descriptor
ring.  The DMA fills them sequentially with no gap between buffers.

Requirements
------------
- Bitstream must be built with c_include_sg=1 (scatter-gather AXI DMA).
- The FPGA serializer must generate periodic TLAST (every n_pkt packets) and
  continue streaming afterwards — set demod_axi n_pkt = pkts_per_buf.
- Run as root (requires /dev/mem access).

Usage
-----
with DMAScatterGather(n_buffers=200, pkts_per_buf=1024) as sg, \
     Demodulator() as rx:
    rx.set_acc_len(1000)
    rx.set_freqs([5e6]); rx.enable(0b1)
    rx.set_n_pkt(1024)           # must match pkts_per_buf
    sg.arm()
    rx.stream_enable(True)
    data = sg.wait(timeout_s=20) # shape (200*1024, 2, 16), dtype int32
    rx.stream_enable(False)

SG DMA register map (base 0x43C20000, S2MM channel, SG mode):
  0x30  S2MM_DMACR   control  (RS[0], Reset[2], IOC_IrqEn[12])
  0x34  S2MM_DMASR   status   (Halted[0], Idle[1])
  0x38  S2MM_CURDESC current descriptor pointer (low 32 bits)
  0x3C  S2MM_CURDESC_MSB                        (high 32 bits = 0)
  0x40  S2MM_TAILDESC tail descriptor pointer   (low 32 bits)
  0x44  S2MM_TAILDESC_MSB                       (high 32 bits = 0)

Buffer descriptor layout (64 bytes, 64-byte aligned in DDR):
  0x00  NXTDESC        — physical address of next descriptor
  0x04  NXTDESC_MSB    — 0
  0x08  BUFFER_ADDRESS — physical address of data buffer
  0x0C  BUFFER_ADDRESS_MSB — 0
  0x10  Reserved       — 0
  0x14  Reserved       — 0
  0x18  CONTROL        — [25:0] = buffer length in bytes
  0x1C  STATUS         — [31] Cmplt (set by DMA), [25:0] bytes received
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

# S2MM SG register offsets
_DMACR       = 0x30
_DMASR       = 0x34
_CURDESC     = 0x38
_CURDESC_MSB = 0x3C
_TAILDESC    = 0x40
_TAILDESC_MSB = 0x44

# DMACR bits
_RS    = 1 << 0
_RESET = 1 << 2

# DMASR bits
_Halted = 1 << 0
_Idle   = 1 << 1

# Buffer descriptor field offsets
_BD_NXTDESC  = 0x00
_BD_BUFADDR  = 0x08
_BD_CONTROL  = 0x18
_BD_STATUS   = 0x1C
_BD_BYTES    = 64    # each BD is 64 bytes (0x40 aligned)

# Pool size for contiguous-buffer search (allocate this, scan for contiguous PFNs)
_POOL_BYTES = 1024 * 1024   # 1 MB = 256 pages


# ---------------------------------------------------------------------------
# Low-level memory helpers
# ---------------------------------------------------------------------------
def _get_libc():
    libc = ctypes.CDLL("libc.so.6", use_errno=True)
    libc.mmap.restype   = ctypes.c_void_p
    libc.munmap.restype = ctypes.c_int
    return libc


def _mmap_locked(libc, size: int) -> int:
    """Allocate an anonymous page-locked buffer; return its virtual address."""
    PROT_READ  = 0x1
    PROT_WRITE = 0x2
    MAP_SHARED    = 0x01
    MAP_ANONYMOUS = 0x20
    MAP_LOCKED    = 0x2000
    MAP_POPULATE  = 0x8000

    addr = libc.mmap(
        None, size,
        PROT_READ | PROT_WRITE,
        MAP_SHARED | MAP_ANONYMOUS | MAP_LOCKED | MAP_POPULATE,
        -1, 0,
    )
    if addr is None or addr == ctypes.c_void_p(-1).value:
        err = ctypes.get_errno()
        raise OSError(err, f"mmap failed: {os.strerror(err)}")
    ctypes.memset(addr, 0, size)
    return addr


def _alloc_contiguous(libc, n_bytes: int) -> tuple:
    """
    Find a physically-contiguous region of at least n_bytes.

    Allocates a 1 MB page-locked pool and scans /proc/self/pagemap for a
    contiguous run.

    Returns
    -------
    (phys_addr, pool_virt, pool_size)
        pool_virt / pool_size must be kept alive (the mmap that pins the pages).
        Call libc.munmap(pool_virt, pool_size) in cleanup.
    """
    n_pages = (n_bytes + PAGE_SIZE - 1) // PAGE_SIZE
    pool_pages = _POOL_BYTES // PAGE_SIZE
    if n_pages > pool_pages:
        raise RuntimeError(
            f"Requested {n_pages} pages but pool only has {pool_pages}. "
            "Reduce n_bytes."
        )

    pool_virt = _mmap_locked(libc, _POOL_BYTES)

    pfns = []
    with open("/proc/self/pagemap", "rb") as f:
        for i in range(pool_pages):
            f.seek(((pool_virt + i * PAGE_SIZE) // PAGE_SIZE) * 8)
            entry = struct.unpack("Q", f.read(8))[0]
            if not (entry >> 63):
                libc.munmap(ctypes.c_void_p(pool_virt), _POOL_BYTES)
                raise RuntimeError(
                    f"DMA pool page {i} not present — run as root with MAP_LOCKED."
                )
            pfns.append(entry & ((1 << 55) - 1))

    for start in range(pool_pages - n_pages + 1):
        if all(pfns[start + i] == pfns[start] + i for i in range(n_pages)):
            buf_phys = pfns[start] * PAGE_SIZE
            return buf_phys, pool_virt, _POOL_BYTES

    libc.munmap(ctypes.c_void_p(pool_virt), _POOL_BYTES)
    raise RuntimeError(
        f"No {n_pages}-page contiguous physical region in {pool_pages}-page pool. "
        "Run: sync && echo 3 > /proc/sys/vm/drop_caches  then retry."
    )


# ---------------------------------------------------------------------------
# DMA Scatter-Gather driver
# ---------------------------------------------------------------------------
class DMAScatterGather:
    """
    Continuous S2MM streaming via AXI DMA scatter-gather.

    Parameters
    ----------
    n_buffers   : int
        Number of DMA buffers to chain.  Total capture = n_buffers × pkts_per_buf packets.
    pkts_per_buf : int
        Packets per buffer.  Must match the n_pkt register set on demod_axi.
        Buffer size = pkts_per_buf × 128 bytes.  Must fit in the 1 MB contiguous
        pool (~1000 packets max for typical fragmented DDR; use drop_caches first).
    base : int
        Physical base address of the AXI DMA peripheral.

    Example
    -------
    # 10 seconds at acc_len=1000 (dt=8 µs), 1 frequency
    # 10s / 8µs = 1,250,000 packets → 1220 buffers × 1024 pkts each
    with DMAScatterGather(n_buffers=1220, pkts_per_buf=1024) as sg, \
         Demodulator() as rx:
        rx.set_acc_len(1000)
        rx.set_freqs([5e6]); rx.enable(0b1)
        rx.set_n_pkt(1024)            # must equal pkts_per_buf
        sg.arm()                      # reset DMA, set CURDESC/TAILDESC
        rx.stream_enable(True)        # open gate — data flows gaplessly
        data = sg.wait(timeout_s=15)  # shape (n_buffers*pkts_per_buf, 2, 16)
        rx.stream_enable(False)
    """

    def __init__(self, n_buffers: int, pkts_per_buf: int = 1024,
                 base: int = DMA_BASE):
        self.n_buffers    = n_buffers
        self.pkts_per_buf = pkts_per_buf
        self.buf_bytes    = pkts_per_buf * PACKET_BYTES
        self._libc        = _get_libc()

        # Map DMA control registers
        self._fd_reg = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
        self._regs   = mmap.mmap(
            self._fd_reg, PAGE_SIZE, mmap.MAP_SHARED,
            mmap.PROT_READ | mmap.PROT_WRITE, offset=base,
        )

        # Allocate descriptor ring (physically contiguous; small — 64 B × n_buffers)
        bd_ring_bytes = n_buffers * _BD_BYTES
        self._bd_phys, self._bd_pool_virt, self._bd_pool_size = \
            _alloc_contiguous(self._libc, bd_ring_bytes)

        # Map descriptor ring uncached (O_SYNC) for CPU writes → DDR directly.
        # The SG engine reads descriptors via HP0 from DDR; no cache coherency needed.
        bd_ring_alloc = (bd_ring_bytes + PAGE_SIZE - 1) & ~(PAGE_SIZE - 1)
        self._bd_fd   = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
        self._bd_mmap = mmap.mmap(
            self._bd_fd, bd_ring_alloc, mmap.MAP_SHARED,
            mmap.PROT_READ | mmap.PROT_WRITE, offset=self._bd_phys,
        )

        # Allocate data buffers (each independently contiguous)
        self._buf_phys  = []
        self._buf_pools = []   # keep alive to pin pages
        for i in range(n_buffers):
            try:
                phys, pool_virt, pool_size = \
                    _alloc_contiguous(self._libc, self.buf_bytes)
            except RuntimeError as e:
                self._cleanup_partial(i)
                raise RuntimeError(
                    f"Buffer {i}/{n_buffers} allocation failed: {e}\n"
                    "Try: sync && echo 3 > /proc/sys/vm/drop_caches"
                ) from None
            self._buf_phys.append(phys)
            self._buf_pools.append((pool_virt, pool_size))

        # Wire up the descriptor chain
        self._setup_bds()

    def _cleanup_partial(self, n_allocated: int):
        """Free partially allocated resources (called on init failure)."""
        for pool_virt, pool_size in self._buf_pools[:n_allocated]:
            self._libc.munmap(ctypes.c_void_p(pool_virt), pool_size)
        try:
            self._bd_mmap.close()
            os.close(self._bd_fd)
        except Exception:
            pass
        try:
            self._libc.munmap(ctypes.c_void_p(self._bd_pool_virt), self._bd_pool_size)
        except Exception:
            pass

    def close(self):
        try:
            self._write(_DMACR, 0)    # halt DMA
        except Exception:
            pass
        try:
            self._regs.close()
            os.close(self._fd_reg)
        except Exception:
            pass
        try:
            self._bd_mmap.close()
            os.close(self._bd_fd)
        except Exception:
            pass
        self._libc.munmap(ctypes.c_void_p(self._bd_pool_virt), self._bd_pool_size)
        for pool_virt, pool_size in self._buf_pools:
            self._libc.munmap(ctypes.c_void_p(pool_virt), pool_size)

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
    # Descriptor helpers

    def _bd_write(self, idx: int, field_off: int, value: int):
        off = idx * _BD_BYTES + field_off
        self._bd_mmap[off:off + 4] = struct.pack("<I", int(value) & 0xFFFFFFFF)

    def _bd_read(self, idx: int, field_off: int) -> int:
        off = idx * _BD_BYTES + field_off
        return struct.unpack("<I", self._bd_mmap[off:off + 4])[0]

    def _setup_bds(self):
        """Populate all buffer descriptors and chain them into a linear list."""
        for i in range(self.n_buffers):
            # NXTDESC: point to the next descriptor (last wraps to first — harmless,
            # since the DMA stops at TAILDESC and never reads past it)
            next_phys = self._bd_phys + ((i + 1) % self.n_buffers) * _BD_BYTES
            self._bd_write(i, _BD_NXTDESC + 0, next_phys)
            self._bd_write(i, _BD_NXTDESC + 4, 0)           # MSB = 0

            # BUFFER_ADDRESS: physical address of the data buffer
            self._bd_write(i, _BD_BUFADDR + 0, self._buf_phys[i])
            self._bd_write(i, _BD_BUFADDR + 4, 0)            # MSB = 0

            # Reserved words
            self._bd_write(i, 0x10, 0)
            self._bd_write(i, 0x14, 0)

            # CONTROL: buffer length in bytes (how many bytes this descriptor can hold)
            self._bd_write(i, _BD_CONTROL, self.buf_bytes)

            # STATUS: pre-clear (DMA will set Cmplt bit when done)
            self._bd_write(i, _BD_STATUS, 0)

    # ------------------------------------------------------------------
    # DMA engine

    def arm(self):
        """
        Reset the DMA and configure it for scatter-gather capture.

        Must be called with stream_en=0.  After arm(), call
        rx.stream_enable(True) to start streaming data into the descriptor chain.
        """
        # Clear STATUS bits in all descriptors
        for i in range(self.n_buffers):
            self._bd_write(i, _BD_STATUS, 0)

        # Soft reset (bit 2)
        self._write(_DMACR, _RESET)
        deadline = time.monotonic() + 2.0
        while self._read(_DMACR) & _RESET:
            if time.monotonic() > deadline:
                raise TimeoutError("DMA soft reset timed out")
            time.sleep(0.001)

        # Write CURDESC before RS=1 (Xilinx requirement)
        self._write(_CURDESC,     self._bd_phys & 0xFFFFFFFF)
        self._write(_CURDESC_MSB, 0)

        # Start channel (RS=1); IOC_IrqEn=0 — poll completion
        self._write(_DMACR, _RS)

        # Write TAILDESC → triggers the DMA to begin fetching descriptors
        tail_phys = self._bd_phys + (self.n_buffers - 1) * _BD_BYTES
        self._write(_TAILDESC,     tail_phys & 0xFFFFFFFF)
        self._write(_TAILDESC_MSB, 0)

    def wait(self, timeout_s: float = 60.0) -> np.ndarray:
        """
        Wait for all buffers to be filled, then return the data.

        Polls the STATUS.Cmplt bit of the last descriptor.  Because descriptors
        are filled sequentially, Cmplt on the last one means all prior ones are
        also complete.

        Returns
        -------
        np.ndarray, shape (n_buffers × pkts_per_buf, 2, N_TONES), dtype int32
            [:, 0, :] = I_result per (window, channel)
            [:, 1, :] = Q_result per (window, channel)
        """
        deadline = time.monotonic() + timeout_s
        while time.monotonic() < deadline:
            status = self._bd_read(self.n_buffers - 1, _BD_STATUS)
            if status & 0x80000000:   # Cmplt bit
                break
            time.sleep(0.001)
        else:
            n_done = sum(
                1 for i in range(self.n_buffers)
                if self._bd_read(i, _BD_STATUS) & 0x80000000
            )
            raise TimeoutError(
                f"SG DMA timed out after {timeout_s:.1f} s. "
                f"{n_done}/{self.n_buffers} descriptors complete."
            )

        # Read data from each buffer via /dev/mem O_SYNC (bypasses stale CPU cache)
        chunks = []
        for phys in self._buf_phys:
            fd = os.open("/dev/mem", os.O_RDONLY | os.O_SYNC)
            try:
                mm = mmap.mmap(fd, self.buf_bytes, mmap.MAP_SHARED,
                               mmap.PROT_READ, offset=phys)
                data = np.frombuffer(mm[:self.buf_bytes], dtype=np.int32).copy()
                mm.close()
            finally:
                os.close(fd)
            chunks.append(data.reshape(self.pkts_per_buf, 2, N_TONES))

        return np.concatenate(chunks, axis=0)

    # ------------------------------------------------------------------
    # Diagnostics

    def status(self):
        cr = self._read(_DMACR)
        sr = self._read(_DMASR)
        print(f"S2MM_DMACR   = {cr:#010x}  RS={int(bool(cr & _RS))}")
        print(f"S2MM_DMASR   = {sr:#010x}  Halted={int(bool(sr & _Halted))}  "
              f"Idle={int(bool(sr & _Idle))}")
        print(f"S2MM_CURDESC = {self._read(_CURDESC):#010x}")
        print(f"BD ring      : phys={self._bd_phys:#010x}  "
              f"{self.n_buffers} × {_BD_BYTES} B = "
              f"{self.n_buffers * _BD_BYTES >> 10} KiB")
        print(f"Data buffers : {self.n_buffers} × {self.buf_bytes >> 10} KiB "
              f"= {self.n_buffers * self.buf_bytes >> 20} MiB total")
        n_done = sum(
            1 for i in range(self.n_buffers)
            if self._bd_read(i, _BD_STATUS) & 0x80000000
        )
        print(f"Completed BDs: {n_done}/{self.n_buffers}")


# ---------------------------------------------------------------------------
# Convenience: total-packets factory
# ---------------------------------------------------------------------------
def from_total_pkts(n_packets: int, pkts_per_buf: int = 1024,
                    base: int = DMA_BASE) -> "DMAScatterGather":
    """
    Create a DMAScatterGather for capturing exactly n_packets packets.

    n_buffers is calculated automatically.  n_packets is rounded up to
    the nearest multiple of pkts_per_buf.
    """
    import math
    n_buffers = math.ceil(n_packets / pkts_per_buf)
    return DMAScatterGather(n_buffers, pkts_per_buf, base)
