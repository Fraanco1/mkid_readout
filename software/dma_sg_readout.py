"""
MKID readout — AXI DMA scatter-gather S2MM driver.

Enables continuous, gapless streaming of I/Q packets for arbitrarily long
captures.  Instead of one large contiguous buffer (which fails on fragmented
DDR), this driver chains N independently-allocated buffers via a descriptor
ring.  The DMA fills them sequentially with no gap between buffers.

Requirements
------------
- Bitstream must be built with c_include_sg=1 (scatter-gather AXI DMA).
- The FPGA serializer must assert TLAST every pkts_per_buf packets.
  Set demod_axi n_pkt = pkts_per_buf before arming.
- Run as root (requires /dev/mem access).

Cache strategy
--------------
The AXI DMA's M_AXI_SG and M_AXI_S2MM ports are connected through the
SmartConnect to the Zynq's ACP.  The SmartConnect drives ARUSER/AWUSER=0
(non-coherent), so the DMA reads and writes go to DDR directly, bypassing
the CPU's L1/L2 caches.

To match this:
- Descriptor ring writes (CPU → DMA) and data reads (DMA → CPU) use
  /dev/mem with O_SYNC, which maps DDR as Normal Non-Cacheable.  Every
  CPU access goes straight to DDR — no cache involved.
- Anonymous MAP_LOCKED mmaps pin the physical pages in RAM (prevents
  swap) and let us read the physical address from /proc/self/pagemap.
  They are never written to from userspace (no ctypes.memset), so the
  kernel's zero-fill leaves those pages with clean (non-dirty) cache
  lines.  A clean line is never written back to DDR, so the O_SYNC
  descriptor writes in DDR are never overwritten.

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
  0x30  S2MM_DMACR   control  (RS[0], Reset[2])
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
import math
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
_DMACR        = 0x30
_DMASR        = 0x34
_CURDESC      = 0x38
_CURDESC_MSB  = 0x3C
_TAILDESC     = 0x40
_TAILDESC_MSB = 0x44

# DMACR bits
_RS    = 1 << 0
_RESET = 1 << 2

# DMASR bits
_Halted = 1 << 0
_Idle   = 1 << 1

# Buffer descriptor field offsets
_BD_NXTDESC = 0x00
_BD_BUFADDR = 0x08
_BD_CONTROL = 0x18
_BD_STATUS  = 0x1C
_BD_BYTES   = 64    # each BD is 64 bytes (0x40 aligned)

# Pool size for contiguous-buffer search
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
    # Do NOT call ctypes.memset here.  The kernel zero-fills MAP_LOCKED pages
    # in kernel context and calls flush_dcache_page() before returning, leaving
    # those cache lines clean.  A userspace memset would mark them dirty,
    # causing a later cache eviction to overwrite O_SYNC descriptor writes.
    return addr


def _alloc_contiguous(libc, n_bytes: int, max_tries: int = 8) -> tuple:
    """
    Find a physically-contiguous region of at least n_bytes.

    For single-page requests (n_bytes ≤ PAGE_SIZE) the allocation is
    trivially contiguous — any page qualifies.  A PAGE_SIZE mmap is returned
    directly, avoiding the 1 MB pool overhead.

    For multi-page requests, a 1 MB page-locked pool is allocated and
    /proc/self/pagemap is scanned for a contiguous run of the required
    length.  Retried up to max_tries times with fresh pools.

    Returns
    -------
    (phys_addr, pool_virt, pool_size)
        phys_addr — physical address of the contiguous region (for DMA)
        pool_virt / pool_size — keep alive (the mmap that pins the pages)
    """
    n_pages = (n_bytes + PAGE_SIZE - 1) // PAGE_SIZE

    # Single page: any page is trivially contiguous — skip the pool search.
    if n_pages == 1:
        virt = _mmap_locked(libc, PAGE_SIZE)
        with open("/proc/self/pagemap", "rb") as f:
            f.seek((virt // PAGE_SIZE) * 8)
            entry = struct.unpack("Q", f.read(8))[0]
        if not (entry >> 63):
            libc.munmap(ctypes.c_void_p(virt), PAGE_SIZE)
            raise RuntimeError("DMA page not present — run as root with MAP_LOCKED.")
        return (entry & ((1 << 55) - 1)) * PAGE_SIZE, virt, PAGE_SIZE

    pool_pages = _POOL_BYTES // PAGE_SIZE
    if n_pages > pool_pages:
        raise RuntimeError(
            f"Requested {n_pages} pages but pool only has {pool_pages}. "
            "Reduce pkts_per_buf."
        )

    # A single page is trivially contiguous — skip the 1 MB pool scan entirely.
    # Without this path, n_buffers × 1 MB pools are MAP_LOCKED simultaneously,
    # exhausting physical RAM for even moderate n_samples (e.g. >6000 at
    # pkts_per_buf=32 on a 512 MB Zynq).
    if n_pages == 1:
        virt = _mmap_locked(libc, PAGE_SIZE)
        with open("/proc/self/pagemap", "rb") as f:
            f.seek((virt // PAGE_SIZE) * 8)
            entry = struct.unpack("Q", f.read(8))[0]
        if not (entry >> 63):
            libc.munmap(ctypes.c_void_p(virt), PAGE_SIZE)
            raise RuntimeError("DMA page not present — run as root with MAP_LOCKED.")
        return (entry & ((1 << 55) - 1)) * PAGE_SIZE, virt, PAGE_SIZE

    for attempt in range(max_tries):
        pool_virt = _mmap_locked(libc, _POOL_BYTES)
        pfns = []
        try:
            with open("/proc/self/pagemap", "rb") as f:
                for i in range(pool_pages):
                    f.seek(((pool_virt + i * PAGE_SIZE) // PAGE_SIZE) * 8)
                    entry = struct.unpack("Q", f.read(8))[0]
                    if not (entry >> 63):
                        raise RuntimeError(
                            f"DMA pool page {i} not present — run as root with MAP_LOCKED."
                        )
                    pfns.append(entry & ((1 << 55) - 1))
        except RuntimeError:
            libc.munmap(ctypes.c_void_p(pool_virt), _POOL_BYTES)
            raise

        for start in range(pool_pages - n_pages + 1):
            if all(pfns[start + i] == pfns[start] + i for i in range(n_pages)):
                phys_addr = pfns[start] * PAGE_SIZE
                return phys_addr, pool_virt, _POOL_BYTES

        libc.munmap(ctypes.c_void_p(pool_virt), _POOL_BYTES)

    raise RuntimeError(
        f"No {n_pages}-page contiguous physical region found after {max_tries} attempts. "
        "Run: sync && echo 3 > /proc/sys/vm/drop_caches  then retry."
    )


def _map_sync(fd_mem: int, phys: int, n_bytes: int) -> mmap.mmap:
    """Create a Non-Cacheable mmap of a physical DDR region via /dev/mem O_SYNC."""
    map_size = math.ceil(n_bytes / PAGE_SIZE) * PAGE_SIZE
    return mmap.mmap(
        fd_mem, map_size, mmap.MAP_SHARED,
        mmap.PROT_READ | mmap.PROT_WRITE, offset=phys,
    )


# ---------------------------------------------------------------------------
# DMA Scatter-Gather driver
# ---------------------------------------------------------------------------
class DMAScatterGather:
    """
    Continuous S2MM streaming via AXI DMA scatter-gather.

    Parameters
    ----------
    n_buffers    : int
        Number of DMA buffers to chain.
        Total capture = n_buffers × pkts_per_buf packets.
    pkts_per_buf : int
        Packets per buffer.  Must match the n_pkt register on demod_axi
        (which controls TLAST period).
        Buffer size = pkts_per_buf × 128 bytes.
    base : int
        Physical base address of the AXI DMA peripheral.

    pkts_per_buf advice
    -------------------
    pkts_per_buf=32 (default): each data buffer is exactly 4 KiB = 1 page,
    trivially contiguous — allocation never fails.  The BD ring is 64 bytes
    per buffer; keep n_buffers ≤ ~15,000 so the ring fits within the 1 MB
    pool (n_buffers × 64 B ≤ 1 MB).  With acc_len=4000 (dt=32 µs) that is
    ≤ ~480 s of data.  For acc_len=1000 (dt=8 µs) the limit is ~120 s.

    Larger pkts_per_buf: fewer buffers, smaller BD ring, but each data buffer
    needs multiple contiguous pages.  At pkts_per_buf=256 (32 KiB = 8 pages)
    the allocator retries up to 8 times; usually succeeds on a fresh boot.

    Example
    -------
    # 1 second at acc_len=4000 (dt=32 µs), 2 frequencies
    # 1s / 32µs = 31,250 packets → 977 buffers × 32 pkts each
    with DMAScatterGather(n_buffers=977, pkts_per_buf=32) as sg, \
         Demodulator() as rx:
        rx.set_acc_len(4000)
        rx.set_freqs([2.23e6, 4.89e6]); rx.enable(0b11)
        rx.set_n_pkt(32)              # must equal pkts_per_buf
        sg.arm()                      # reset DMA, set CURDESC/TAILDESC
        rx.stream_enable(True)        # open gate — data flows gaplessly
        data = sg.wait(timeout_s=5)   # shape (n_buffers*pkts_per_buf, 2, 16)
        rx.stream_enable(False)
    """

    def __init__(self, n_buffers: int, pkts_per_buf: int = 1024,
                 base: int = DMA_BASE):
        self.n_buffers    = n_buffers
        self.pkts_per_buf = pkts_per_buf
        self.buf_bytes    = pkts_per_buf * PACKET_BYTES
        self._libc        = _get_libc()

        # Map DMA control registers (device address space — always uncached)
        self._fd_reg = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
        self._regs   = mmap.mmap(
            self._fd_reg, PAGE_SIZE, mmap.MAP_SHARED,
            mmap.PROT_READ | mmap.PROT_WRITE, offset=base,
        )

        # Single O_SYNC fd for all DDR regions (descriptor ring + data buffers).
        # O_SYNC on /dev/mem maps DDR as Normal Non-Cacheable: every CPU
        # read/write goes to DDR directly, bypassing L1/L2 cache.
        self._fd_mem = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)

        # Descriptor ring: anonymous mmap pins pages; O_SYNC mmap for I/O
        bd_ring_bytes = n_buffers * _BD_BYTES
        self._bd_phys, self._bd_pool_virt, self._bd_pool_size = \
            _alloc_contiguous(self._libc, bd_ring_bytes)
        self._bd_mmap = _map_sync(self._fd_mem, self._bd_phys, bd_ring_bytes)

        # Data buffers: same pattern (each independently contiguous)
        self._buf_phys  = []
        self._buf_pools = []  # [(pool_virt, pool_size), ...]
        self._buf_mmaps = []  # O_SYNC mmap objects for CPU readback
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
            self._buf_mmaps.append(_map_sync(self._fd_mem, phys, self.buf_bytes))
            # Zero the DDR page directly via O_SYNC so stale data from a previous
            # DMA run never shows up in unwritten buffers.  The kernel's anonymous-
            # mmap zero-fill goes through the CPU cache and never reaches DDR when
            # the previous DMA used the non-coherent ACP path to write to the same
            # physical pages.
            self._buf_mmaps[-1][0:self.buf_bytes] = bytes(self.buf_bytes)

        # Wire up the descriptor chain
        self._setup_bds()

    def _cleanup_partial(self, n_allocated: int):
        for mm in self._buf_mmaps[:n_allocated]:
            mm.close()
        for pool_virt, pool_size in self._buf_pools[:n_allocated]:
            self._libc.munmap(ctypes.c_void_p(pool_virt), pool_size)
        self._bd_mmap.close()
        self._libc.munmap(ctypes.c_void_p(self._bd_pool_virt), self._bd_pool_size)
        try:
            os.close(self._fd_mem)
        except Exception:
            pass

    def close(self):
        try:
            self._write(_DMACR, 0)    # halt DMA
        except Exception:
            pass
        for mm in self._buf_mmaps:
            try:
                mm.close()
            except Exception:
                pass
        try:
            self._bd_mmap.close()
        except Exception:
            pass
        try:
            os.close(self._fd_mem)
        except Exception:
            pass
        try:
            self._regs.close()
            os.close(self._fd_reg)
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
    # Register helpers (AXI-Lite via /dev/mem O_SYNC — device address)

    def _write(self, offset: int, value: int):
        self._regs[offset:offset + 4] = struct.pack("<I", int(value) & 0xFFFFFFFF)

    def _read(self, offset: int) -> int:
        return struct.unpack("<I", self._regs[offset:offset + 4])[0]

    # ------------------------------------------------------------------
    # Descriptor helpers (via /dev/mem O_SYNC — DDR, bypasses CPU cache)

    def _bd_write(self, idx: int, field_off: int, value: int):
        off = idx * _BD_BYTES + field_off
        self._bd_mmap[off:off + 4] = struct.pack("<I", value & 0xFFFFFFFF)

    def _bd_read(self, idx: int, field_off: int) -> int:
        off = idx * _BD_BYTES + field_off
        return struct.unpack("<I", self._bd_mmap[off:off + 4])[0]

    def _setup_bds(self):
        """Populate all buffer descriptors and chain them into a linear list."""
        for i in range(self.n_buffers):
            next_phys = self._bd_phys + ((i + 1) % self.n_buffers) * _BD_BYTES
            self._bd_write(i, _BD_NXTDESC + 0, next_phys)
            self._bd_write(i, _BD_NXTDESC + 4, 0)
            self._bd_write(i, _BD_BUFADDR + 0, self._buf_phys[i])
            self._bd_write(i, _BD_BUFADDR + 4, 0)
            self._bd_write(i, 0x10, 0)
            self._bd_write(i, 0x14, 0)
            self._bd_write(i, _BD_CONTROL, self.buf_bytes)
            self._bd_write(i, _BD_STATUS,  0)

    # ------------------------------------------------------------------
    # DMA engine

    def arm(self):
        """
        Reset the DMA and configure it for scatter-gather capture.

        Call with stream_en=0.  After arm(), call rx.stream_enable(True)
        to start streaming data into the descriptor chain.
        """
        # Re-initialise BD CONTROL and STATUS before each arm().
        # CONTROL may hold a corrupted value from the previous run: the Zynq HP0
        # narrow-write byte-lane bug causes the DMA's STATUS write (at offset 0x1C)
        # to land at CONTROL (offset 0x18) instead.  Reset both fields here so the
        # DMA sees the correct buffer length on its next BD fetch.
        for i in range(self.n_buffers):
            self._bd_write(i, _BD_CONTROL, self.buf_bytes)
            self._bd_write(i, _BD_STATUS, 0)

        # Soft reset (bit 2); poll until it self-clears
        self._write(_DMACR, _RESET)
        deadline = time.monotonic() + 2.0
        while self._read(_DMACR) & _RESET:
            if time.monotonic() > deadline:
                raise TimeoutError("DMA soft reset timed out")
            time.sleep(0.001)

        # Write CURDESC before RS=1 (Xilinx requirement)
        self._write(_CURDESC,     self._bd_phys & 0xFFFFFFFF)
        self._write(_CURDESC_MSB, 0)

        # Start channel (RS=1).
        # IRQThreshold [23:16]: how many completed BDs before IOC_Irq fires.
        # Writing _RS alone leaves IRQThreshold=0, which the hardware treats as
        # 1 — IOC_Irq fires after EVERY BD, making wait() return prematurely.
        # Set threshold = n_buffers so the counter never fires early; TAILDESC
        # always generates a final IOC_Irq regardless of threshold.
        irq_thresh = min(self.n_buffers, 255)
        self._write(_DMACR, _RS | (irq_thresh << 16))

        # Write TAILDESC → triggers the DMA to begin fetching descriptors
        tail_phys = self._bd_phys + (self.n_buffers - 1) * _BD_BYTES
        self._write(_TAILDESC,     tail_phys & 0xFFFFFFFF)
        self._write(_TAILDESC_MSB, 0)

        # Wait until CURDESC advances past BD[0], which means the DMA has
        # fetched BD[0] via M_AXI_SG and asserted TREADY.  Without this,
        # stream_enable() called immediately after arm() can deliver packets
        # before the DMA is ready, losing data if the FPGA ignores TREADY.
        deadline = time.monotonic() + 0.5
        while time.monotonic() < deadline:
            if self._read(_CURDESC) != self._bd_phys & 0xFFFFFFFF:
                break
            time.sleep(0.0001)
        else:
            raise TimeoutError("DMA did not fetch first descriptor after TAILDESC write")

        # Clear IOC_Irq (write-1-to-clear, Xilinx PG021 §2.3).
        # The soft reset is supposed to reset DMASR to 0x00000001, but in
        # practice the previous run's IOC_Irq persists.  Without this,
        # wait() returns immediately on a stale interrupt and the stream is
        # disabled before any data has been captured.
        self._write(_DMASR, 1 << 12)

    def wait(self, timeout_s: float = 60.0) -> np.ndarray:
        """
        Wait for all buffers to be filled, then return the data.

        Polls the STATUS.Cmplt bit (bit 31) of the last descriptor via
        /dev/mem O_SYNC (reads DDR directly — the same path the DMA uses
        to write the status back).

        Returns
        -------
        np.ndarray, shape (n_buffers × pkts_per_buf, 2, N_TONES), dtype int32
            [:, 0, :] = I_result per (window, channel)
            [:, 1, :] = Q_result per (window, channel)
        """
        # Wait for the LAST BD to complete.  Two signals are checked together:
        #
        # 1. DMASR.IOC_Irq (bit 12, AXI-Lite): set when the IRQThreshold counter
        #    fires or when TAILDESC is processed.  We set IRQThreshold=n_buffers
        #    so the counter never fires early, but even if it does (n_buffers>255),
        #    the second check below handles it.
        #
        # 2. BD[n_buffers-1].CONTROL bit 31 (O_SYNC DDR read): the Zynq HP0
        #    narrow-write byte-lane bug redirects the DMA's STATUS write
        #    (offset 0x1C) to CONTROL (offset 0x18), so CONTROL[31]=Cmplt is the
        #    only reliable per-BD completion flag.  Reading this from the last BD
        #    confirms all BDs were processed before we return.
        deadline = time.monotonic() + timeout_s
        while time.monotonic() < deadline:
            if self._read(_DMASR) & (1 << 12):   # IOC_Irq fired
                if self._bd_read(self.n_buffers - 1, _BD_CONTROL) & 0x80000000:
                    break   # Last BD complete — genuine end of capture
                # Spurious IOC_Irq (threshold < n_buffers): clear and keep waiting
                self._write(_DMASR, 1 << 12)
            time.sleep(0.001)
        else:
            n_done = sum(
                1 for i in range(self.n_buffers)
                if self._bd_read(i, _BD_CONTROL) & 0x80000000  # STATUS landed here
            )
            raise TimeoutError(
                f"SG DMA timed out after {timeout_s:.1f} s. "
                f"{n_done}/{self.n_buffers} descriptors complete."
            )

        # Read data via O_SYNC (DDR direct) — DMA wrote via ACP non-coherent
        # to DDR, so we must bypass the CPU cache to see it.
        chunks = []
        for mm in self._buf_mmaps:
            raw = mm[0:self.buf_bytes]
            arr = np.frombuffer(raw, dtype=np.int32).reshape(
                self.pkts_per_buf, 2, N_TONES
            ).copy()
            chunks.append(arr)
        return np.concatenate(chunks, axis=0)

    # ------------------------------------------------------------------
    # Diagnostics

    def status(self):
        cr = self._read(_DMACR)
        sr = self._read(_DMASR)
        print(f"S2MM_DMACR   = {cr:#010x}  RS={int(bool(cr & _RS))}")
        print(f"S2MM_DMASR   = {sr:#010x}  Halted={int(bool(sr & _Halted))}  "
              f"Idle={int(bool(sr & _Idle))}")
        print(f"S2MM_CURDESC = {self._read(_CURDESC):#010x}  "
              f"(expected ≥ {self._bd_phys:#010x})")
        print(f"BD ring      : phys={self._bd_phys:#010x}  "
              f"{self.n_buffers} × {_BD_BYTES} B = "
              f"{self.n_buffers * _BD_BYTES} B total")
        print(f"Data buffers : {self.n_buffers} × {self.buf_bytes >> 10} KiB "
              f"= {self.n_buffers * self.buf_bytes >> 20} MiB total")
        n_done = sum(
            1 for i in range(self.n_buffers)
            if self._bd_read(i, _BD_CONTROL) & 0x80000000  # STATUS byte-lane bug
        )
        print(f"Completed BDs: {n_done}/{self.n_buffers}")


# ---------------------------------------------------------------------------
# Convenience: total-packets factory
# ---------------------------------------------------------------------------
def from_total_pkts(n_packets: int, pkts_per_buf: int = 32,
                    base: int = DMA_BASE) -> "DMAScatterGather":
    """
    Create a DMAScatterGather for capturing exactly n_packets packets.

    n_buffers is calculated automatically.  n_packets is rounded up to
    the nearest multiple of pkts_per_buf.
    """
    n_buffers = math.ceil(n_packets / pkts_per_buf)
    return DMAScatterGather(n_buffers, pkts_per_buf, base)
