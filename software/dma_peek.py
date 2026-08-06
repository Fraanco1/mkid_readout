"""
Diagnostic v3: checkpoint DMASR reads at three points to pinpoint when
the S_AXI_LITE hang begins.

Interpretation:
  CP2 hangs (after RS=1, before LENGTH):
      → TVALID=1 despite stream_en=0 → stream_en gate not in bitstream
        (OOC synthesis cached old demod_axi.sv without the gate).
        Fix: delete OOC DCP, force rebuild.

  CP3 hangs (after LENGTH, CP2 was fine):
      → DMA probes HP0 immediately after LENGTH write even with no data.
        Fix: switch to HP1 (or different memory path).

  All three succeed, then hang later:
      → issue is in demod config or stream-enable step.
"""
import ctypes, mmap, os, struct, time

DMA_BASE   = 0x43C20000
DEMOD_BASE = 0x43C10000
PAGE_SIZE  = 4096
N_PKT      = 1
PKT_BYTES  = 128
TOTAL      = N_PKT * PKT_BYTES

libc = ctypes.CDLL("libc.so.6", use_errno=True)
libc.mmap.restype   = ctypes.c_void_p
libc.munmap.restype = ctypes.c_int

# ---- allocate locked DMA buffer ----
buf = libc.mmap(None, TOTAL, 0x3, 0x01 | 0x20 | 0x2000 | 0x8000, -1, 0)
if buf is None or buf == ctypes.c_void_p(-1).value:
    raise OSError(ctypes.get_errno(), "mmap failed")
ctypes.memset(buf, 0, TOTAL)
print(f"Buffer virt: {buf:#010x}")

with open("/proc/self/pagemap", "rb") as f:
    f.seek((buf // PAGE_SIZE) * 8)
    entry = struct.unpack("Q", f.read(8))[0]
if not (entry >> 63):
    raise RuntimeError("page not present")
phys = (entry & ((1 << 55) - 1)) * PAGE_SIZE
print(f"Buffer phys: {phys:#010x}")

fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)

# ---- kill stream first ----
demod = mmap.mmap(fd, PAGE_SIZE, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE,
                  offset=DEMOD_BASE)
def wr_d(off, val): demod[off:off+4] = struct.pack("<I", int(val) & 0xFFFFFFFF)
def rd_d(off):      return struct.unpack("<I", demod[off:off+4])[0]

print("stream_en → 0 ...")
wr_d(0x048, 0)
print(f"stream_en readback: {rd_d(0x048)}  (expect 0)")

# ---- map DMA regs ----
reg = mmap.mmap(fd, PAGE_SIZE, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE,
                offset=DMA_BASE)
def wr(off, val): reg[off:off+4] = struct.pack("<I", int(val) & 0xFFFFFFFF)
def rd(off):      return struct.unpack("<I", reg[off:off+4])[0]

# ---- RESET ----
print("DMA RESET ...")
wr(0x30, 0x4)
time.sleep(0.05)

# === CHECKPOINT 1: after RESET, before RS=1 ===
cr = rd(0x30); print(f"[CP1 after RESET]          DMACR={cr:#010x}")
sr = rd(0x34); print(f"[CP1 after RESET]          DMASR={sr:#010x}  (expect Halted=1 → bit0)")

# ---- RS=1 + DA (NO LENGTH yet) ----
print("\nRS=1, DA set (no LENGTH yet) ...")
wr(0x30, 0x1001)
wr(0x48, phys & 0xFFFFFFFF)
wr(0x4C, 0)

# === CHECKPOINT 2: after RS=1 + DA, before LENGTH ===
# If this hangs: TVALID=1 despite stream_en=0  → stream_en gate not in bitstream
cr = rd(0x30); print(f"[CP2 after RS=1, no LEN]   DMACR={cr:#010x}")
sr = rd(0x34); print(f"[CP2 after RS=1, no LEN]   DMASR={sr:#010x}  <-- hangs? gate broken")

# ---- write LENGTH (arms the transfer) ----
print("\nWriting LENGTH ...")
wr(0x58, TOTAL)

# === CHECKPOINT 3: after LENGTH ===
# If CP2 was fine but this hangs: LENGTH write triggers HP0 → HP port issue
cr = rd(0x30); print(f"[CP3 after LENGTH]         DMACR={cr:#010x}")
sr = rd(0x34); print(f"[CP3 after LENGTH]         DMASR={sr:#010x}  <-- hangs? HP0 issue")

# ---- if we get here: DMA armed OK, open stream briefly ----
print(f"\nDMA armed: DA={phys:#010x} LENGTH={TOTAL}")
PHASE_INC_5M = round(5e6 / 125e6 * 2**32) & 0xFFFFFFFF
wr_d(0x000, PHASE_INC_5M)
wr_d(0x044, 1000)
wr_d(0x040, 0x0001)
print("Demod configured (ch0 @ 5 MHz, acc_len=1000)")

print("stream_en → 1 for 200 ms ...")
wr_d(0x048, 1)
time.sleep(0.2)
wr_d(0x048, 0)
print("stream_en → 0")

# read buffer without touching DMASR
words = (ctypes.c_int32 * (TOTAL // 4)).from_address(buf)
vals  = list(words)
nz = sum(1 for v in vals if v != 0)
print(f"\nBuffer: {nz}/{len(vals)} words non-zero")
print(f"I: {vals[:16]}")
print(f"Q: {vals[16:32]}")
if nz > 0:
    print("\nSUCCESS — DMA wrote to DDR")
    sr = rd(0x34); print(f"DMASR (post-capture): {sr:#010x}")
else:
    print("\nFAIL — buffer all zeros (DMA did not write to DDR)")
    print("Do NOT read DMASR — would hang.")

demod.close(); reg.close(); os.close(fd)
libc.munmap(ctypes.c_void_p(buf), TOTAL)
