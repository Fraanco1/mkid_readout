"""
OCM DMA test: use OCM (0xFFFC0000) instead of DDR as DMA destination.
OCM is PS7 on-chip SRAM — no DDR controller involved.

If OCM gets data   → HP write path to SRAM works; DDR controller is the issue.
If OCM stays zero  → HP port itself is broken.

After stream_en=1 we do NOT touch any registers (avoids GP0 hang).
Buffer is read via CPU→OCM (direct SRAM read, never hangs).
"""
import ctypes, mmap, os, struct, time

DMA_BASE   = 0x43C20000
DEMOD_BASE = 0x43C10000
OCM_PHYS   = 0xFFFC0000   # HP ports can write to OCM at this address
PAGE_SIZE  = 4096
PKT_BYTES  = 128          # one packet = 32 × int32

fd = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)

# Map OCM — CPU reads SRAM directly, no AXI gateway, never hangs
try:
    ocm = mmap.mmap(fd, PAGE_SIZE, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE,
                    offset=OCM_PHYS)
except Exception as e:
    print(f"Cannot map OCM at {OCM_PHYS:#010x}: {e}")
    print("Try: modprobe ocm  or check CONFIG_STRICT_DEVMEM")
    os.close(fd); raise

# zero the first 128 bytes so we can detect a write
for i in range(PKT_BYTES):
    ocm[i] = 0
print(f"OCM zeroed at {OCM_PHYS:#010x}")

# Map peripherals
demod = mmap.mmap(fd, PAGE_SIZE, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE,
                  offset=DEMOD_BASE)
reg   = mmap.mmap(fd, PAGE_SIZE, mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE,
                  offset=DMA_BASE)

def wr_d(off, val): demod[off:off+4] = struct.pack("<I", int(val) & 0xFFFFFFFF)
def rd_d(off):      return struct.unpack("<I", demod[off:off+4])[0]
def wr(off, val):   reg[off:off+4]   = struct.pack("<I", int(val) & 0xFFFFFFFF)
def rd(off):        return struct.unpack("<I", reg[off:off+4])[0]

# ---- ensure stream is off before any DMA activity ----
wr_d(0x048, 0)
print(f"stream_en readback: {rd_d(0x048)}  (expect 0)")

# ---- arm DMA pointing at OCM ----
print("Resetting DMA ...")
wr(0x30, 0x4); time.sleep(0.05)

print("RS=1 + DA=OCM + LENGTH=128 ...")
wr(0x30, 0x1001)         # RS=1, IOC_IrqEn=1
wr(0x48, OCM_PHYS)       # DA low  = 0xFFFC0000
wr(0x4C, 0)              # DA high = 0
wr(0x58, PKT_BYTES)      # LENGTH  = 128 bytes

cr = rd(0x30)
sr = rd(0x34)            # safe: no HP activity yet (stream_en=0)
print(f"DMACR={cr:#010x}  DMASR={sr:#010x}")
print(f"DMA armed → OCM {OCM_PHYS:#010x}")

# ---- configure demodulator (GP0 writes, safe while stream_en=0) ----
PHASE_INC_5M = round(5e6 / 125e6 * 2**32) & 0xFFFFFFFF
wr_d(0x000, PHASE_INC_5M)   # NCO ch0 = 5 MHz
wr_d(0x044, 1000)            # acc_len = 1000 (8 µs)
wr_d(0x040, 0x0001)          # tone_en: ch0 only
print("Demod configured (ch0 5 MHz, acc_len=1000)")

# ---- open stream for 200 ms, then close — NO register reads after this ----
print("stream_en → 1 for 200 ms ...")
wr_d(0x048, 1)
time.sleep(0.2)       # 200 ms >> 1 packet × 8 µs
# NOTE: do NOT write stream_en=0 here — GP0 may be stuck if HP deadlocked
# NOTE: do NOT read DMASR here — same reason
print("200 ms elapsed")

# ---- read OCM directly (CPU→SRAM, independent of GP0/HP state) ----
vals = [struct.unpack("<i", ocm[i*4:(i+1)*4])[0] for i in range(PKT_BYTES // 4)]
nz   = sum(1 for v in vals if v != 0)
print(f"\nOCM buffer: {nz}/{len(vals)} words non-zero")
print(f"I[0..7] : {vals[:8]}")
print(f"Q[0..7] : {vals[16:24]}")

if nz > 0:
    print("\nSUCCESS — HP wrote to OCM. DDR controller is the bottleneck.")
    print("OCM-based DMA readout is viable for the thesis.")
else:
    print("\nFAIL — OCM all zeros. HP port itself does not complete writes.")

# close mmaps (no AXI, always safe)
ocm.close(); demod.close(); reg.close(); os.close(fd)
