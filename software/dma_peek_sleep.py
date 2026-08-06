"""
dma_peek_sleep.py — DMA diagnostic that never reads DMASR after stream enable.

After arming the DMA and opening the stream gate, we sleep 1 s (>> any
reasonable transfer time) then read the physical buffer address via /dev/mem
with O_SYNC (non-cacheable, direct DDR read).  This bypasses the stuck
S_AXI_LITE bus entirely and tells us whether the DMA wrote anything to DDR.

Result interpretation
---------------------
  non-zero words  → DMA IS writing to DDR; the hang is only in DMASR polling
                    (S_AXI_LITE stalls after write completes — fix: use sleep
                     instead of DMASR poll in wait()).

  all zeros       → DMA is NOT writing to DDR; the issue is in M_AXI_S2MM
                    before or during the DDR write (AWVALID not accepted, or
                    WVALID not sent, or BVALID truly never returns).
"""
import ctypes, mmap, os, struct, time

DMA_BASE   = 0x43C20000
DEMOD_BASE = 0x43C10000
PAGE_SIZE  = 4096
PKT_BYTES  = 128          # one packet = 32 × int32

# ---- allocate a page-locked buffer and translate to physical address --------
libc = ctypes.CDLL("libc.so.6", use_errno=True)
libc.mmap.restype = ctypes.c_void_p
buf = libc.mmap(None, PKT_BYTES,
                0x3,                             # PROT_READ|PROT_WRITE
                0x01 | 0x20 | 0x2000 | 0x8000,  # MAP_SHARED|MAP_ANON|MAP_LOCKED|MAP_POPULATE
                -1, 0)
ctypes.memset(buf, 0, PKT_BYTES)

with open("/proc/self/pagemap", "rb") as f:
    f.seek((buf // PAGE_SIZE) * 8)
    entry = struct.unpack("Q", f.read(8))[0]
if not (entry >> 63):
    raise RuntimeError("page not present — run as root")
phys = (entry & ((1 << 55) - 1)) * PAGE_SIZE + (buf % PAGE_SIZE)
print(f"DMA buffer  virt={buf:#010x}  phys={phys:#010x}")

fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
demod = mmap.mmap(fd, PAGE_SIZE, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE,
                  offset=DEMOD_BASE)
reg   = mmap.mmap(fd, PAGE_SIZE, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE,
                  offset=DMA_BASE)

def wr_d(off, val): demod[off:off+4] = struct.pack("<I", int(val) & 0xFFFFFFFF)
def rd_d(off):      return struct.unpack("<I", demod[off:off+4])[0]
def wr(off, val):   reg[off:off+4]   = struct.pack("<I", int(val) & 0xFFFFFFFF)
def rd(off):        return struct.unpack("<I", reg[off:off+4])[0]

# ---- kill stream first (safe — DMA not yet armed) --------------------------
wr_d(0x048, 0)
print(f"stream_en readback = {rd_d(0x048)}  (expect 0)")

# ---- arm DMA ----------------------------------------------------------------
print("Resetting DMA ...")
wr(0x30, 0x4); time.sleep(0.05)

wr(0x30, 0x1001)            # RS=1, IOC_IrqEn=1
wr(0x48, phys & 0xFFFFFFFF) # DA low
wr(0x4C, 0)                 # DA high = 0
wr(0x58, PKT_BYTES)         # LENGTH = 128 bytes (one packet)

cr = rd(0x30); sr = rd(0x34)   # safe: stream still closed
print(f"Armed: DMACR={cr:#010x}  DMASR={sr:#010x}  DA={phys:#010x}  LEN={PKT_BYTES}")

# ---- configure demodulator --------------------------------------------------
PHASE_INC_5M = round(5e6 / 125e6 * 2**32) & 0xFFFFFFFF
wr_d(0x000, PHASE_INC_5M)   # ch0 NCO = 5 MHz
wr_d(0x044, 1000)            # acc_len = 1000 (8 µs per packet)
wr_d(0x040, 0x0001)          # tone_en: ch0 only
print("Demod: ch0 @ 5 MHz, acc_len=1000")

# ---- open stream, wait, close stream (NO DMASR READ after this) ------------
print("stream_en → 1  (waiting 1 s) ...")
wr_d(0x048, 1)
time.sleep(1.0)              # >> 1 packet × 8 µs; well above any transfer time
# intentionally NOT writing stream_en=0 — GP0 may be stuck if DMA is stuck
print("1 s elapsed.")

# ---- read physical DDR directly — always works even if DMA is stuck --------
print("Reading buffer via /dev/mem (O_SYNC = non-cacheable, direct DDR) ...")
phys_page  = phys & ~(PAGE_SIZE - 1)
page_off   = phys % PAGE_SIZE

fd2 = os.open("/dev/mem", os.O_RDONLY | os.O_SYNC)
mm  = mmap.mmap(fd2, PAGE_SIZE, mmap.MAP_SHARED, mmap.PROT_READ,
                offset=phys_page)
raw  = mm[page_off : page_off + PKT_BYTES]
mm.close()
os.close(fd2)

vals = [struct.unpack("<i", raw[i*4:(i+1)*4])[0] for i in range(PKT_BYTES // 4)]
nz   = sum(1 for v in vals if v != 0)

print(f"\nBuffer: {nz}/{len(vals)} words non-zero")
print(f"I[0..7] : {vals[:8]}")
print(f"Q[0..7] : {vals[16:24]}")

if nz > 0:
    print("\n==> DMA IS writing to DDR  <==")
    print("The hang is only in DMASR polling (S_AXI_LITE stalls after M_AXI completes).")
    print("Fix: replace DMASR poll in wait() with a timed sleep + uncacheable read.")
else:
    print("\n==> Buffer all zeros — DMA is NOT writing to DDR  <==")
    print("The issue is in the M_AXI_S2MM write path (before or during the DDR write).")
    print("Do NOT read DMASR — would hang.")

# safe cleanup (no AXI)
demod.close(); reg.close(); os.close(fd)
libc.munmap(ctypes.c_void_p(buf), PKT_BYTES)
