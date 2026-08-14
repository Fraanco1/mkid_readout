"""
Diagnostic: find why BD STATUS = 0 even though DMA goes Idle.

Four sub-tests:
  A. O_SYNC mmap roundtrip — write 0xDEADBEEF, read back.
     If this fails: the mmap itself is broken or maps wrong address.
  B. BD field audit after DMA — CONTROL, NXTDESC, STATUS.
     If CONTROL changed: WSTRB bug still present (DMA wrote to wrong word).
  C. Full buffer word count — count non-zero words in all 4096 bytes.
     If only 1 word non-zero: only 1 packet received (n_pkt=1 or TLAST too early).
     If 32 words non-zero (at offsets 0, 128, 256, ...): 32 full packets received.
  D. Cache flush then re-read STATUS via fresh /dev/mem fd.
     Distinguishes cache coherency miss from genuine wrong-address write.
"""

import ctypes, math, mmap, os, struct, sys, time
from pathlib import Path

_SW = Path(__file__).resolve().parent
sys.path.insert(0, str(_SW))

from dma_sg_readout import DMAScatterGather, PACKET_BYTES, _map_sync, PAGE_SIZE
from demod_control import Demodulator
from tone_control import ToneGenerator

PKTS_PER_BUF = 32
N_BUFFERS    = 2
FREQ_HZ      = 4e6
ACC_LEN      = 1000
WAIT_S       = 2.0
BUF_BYTES    = PKTS_PER_BUF * PACKET_BYTES   # 4096


def read32(mm, off):
    return struct.unpack("<I", mm[off:off+4])[0]

def write32(mm, off, val):
    mm[off:off+4] = struct.pack("<I", val & 0xFFFFFFFF)


tx = ToneGenerator()
rx = Demodulator()
rx.set_acc_len(ACC_LEN)
rx.set_freqs([FREQ_HZ])
tx.set_freqs([FREQ_HZ])
tx.enable(0x0001)
rx.enable(0x0001)
rx.set_n_pkt(PKTS_PER_BUF)
print(f"n_pkt set to {PKTS_PER_BUF}")

with DMAScatterGather(n_buffers=N_BUFFERS, pkts_per_buf=PKTS_PER_BUF) as sg:
    bd  = sg._bd_mmap
    bd_phys = sg._bd_phys

    # ------------------------------------------------------------------
    # A: O_SYNC mmap roundtrip — does writing STATUS via bd_mmap show up
    #    when read back from the same mmap?
    # ------------------------------------------------------------------
    print("\n=== A: O_SYNC mmap roundtrip ===")
    SENTINEL = 0xDEADBEEF
    write32(bd, 0x1C, SENTINEL)           # write to BD[0].STATUS
    readback = read32(bd, 0x1C)
    print(f"  Wrote {SENTINEL:#010x} to bd_mmap[0x1C] → read back {readback:#010x}")
    if readback == SENTINEL:
        print("  PASS: O_SYNC mmap write→read works")
    else:
        print("  FAIL: mmap not behaving as expected — address or page issue")
    write32(bd, 0x1C, 0)                  # clear so DMA can write

    # Read pre-DMA BD fields
    ctrl_pre   = read32(bd, 0x18)         # BD[0].CONTROL
    nxtdesc_0  = read32(bd, 0x00)         # BD[0].NXTDESC
    nxtdesc_1  = read32(bd, 64 + 0x00)    # BD[1].NXTDESC
    print(f"\nPre-DMA BD[0]: NXTDESC={nxtdesc_0:#010x}  CONTROL={ctrl_pre:#010x}  STATUS={read32(bd, 0x1C):#010x}")
    print(f"Pre-DMA BD[1]: NXTDESC={nxtdesc_1:#010x}  CONTROL={read32(bd,64+0x18):#010x}  STATUS={read32(bd, 64+0x1C):#010x}")
    expected_nxtdesc_0 = bd_phys + 64
    expected_nxtdesc_1 = bd_phys          # circular ring
    print(f"Expected NXTDESC[0]={expected_nxtdesc_0:#010x}  NXTDESC[1]={expected_nxtdesc_1:#010x}")

    # ------------------------------------------------------------------
    # Run DMA
    # ------------------------------------------------------------------
    print(f"\n=== Running DMA ({WAIT_S}s) ===")
    sg.arm()
    rx.stream_enable(True)
    time.sleep(WAIT_S)
    rx.stream_enable(False)
    time.sleep(0.1)    # extra settle

    # ------------------------------------------------------------------
    # B: BD field audit after DMA
    # ------------------------------------------------------------------
    print("\n=== B: BD field audit after DMA ===")
    for i in range(N_BUFFERS):
        base = i * 64
        nxt  = read32(bd, base + 0x00)
        ctrl = read32(bd, base + 0x18)
        sta  = read32(bd, base + 0x1C)
        # HP0 byte-lane bug: DMA writes STATUS at 0x1C to CONTROL at 0x18 instead.
        # Read Cmplt/bytes_rx from CONTROL; STATUS at 0x1C stays 0.
        cmplt    = int(bool(ctrl >> 31))
        bytes_rx = ctrl & 0x3FFFFFF
        print(f"  BD[{i}]: NXTDESC={nxt:#010x}  CONTROL={ctrl:#010x}  STATUS={sta:#010x}")
        print(f"         Cmplt={cmplt} (from CONTROL)  bytes_rx={bytes_rx}")
        if ctrl != BUF_BYTES and not (ctrl >> 31):
            print(f"  WARNING: CONTROL changed from {BUF_BYTES:#x} to {ctrl:#x} unexpectedly")

    # ------------------------------------------------------------------
    # C: Full buffer word count
    # ------------------------------------------------------------------
    print("\n=== C: Full buffer word count ===")
    for i in range(N_BUFFERS):
        mm = sg._buf_mmaps[i]
        raw = mm[0:BUF_BYTES]
        words = struct.unpack(f"<{BUF_BYTES//4}I", raw)
        nonzero = [(idx, w) for idx, w in enumerate(words) if w != 0]
        print(f"  buf[{i}]: {len(nonzero)}/{len(words)} non-zero words")
        if nonzero:
            print(f"    first 4 non-zero: {[(idx, hex(w)) for idx, w in nonzero[:4]]}")
            print(f"    last  4 non-zero: {[(idx, hex(w)) for idx, w in nonzero[-4:]]}")
        # Q[0] is at word 16 (bytes 64-67) of packet 0
        q0 = words[16] if len(words) > 16 else None
        print(f"    Q[0] of pkt0 (word 16, offset 64) = {q0:#010x}")

    # ------------------------------------------------------------------
    # D: Fresh /dev/mem fd read of STATUS
    # ------------------------------------------------------------------
    print("\n=== D: Fresh /dev/mem fd read of BD STATUS ===")
    fd2 = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
    bd_ring_bytes = N_BUFFERS * 64
    mm2 = _map_sync(fd2, bd_phys, bd_ring_bytes)
    print(f"  Fresh mmap at phys={bd_phys:#010x}")
    for i in range(N_BUFFERS):
        sta2 = read32(mm2, i*64 + 0x1C)
        print(f"  BD[{i}].STATUS via fresh fd = {sta2:#010x}  Cmplt={int(bool(sta2>>31))}  bytes_rx={sta2 & 0x3FFFFFF}")
    mm2.close()
    os.close(fd2)

    # ------------------------------------------------------------------
    # DMA status summary
    # ------------------------------------------------------------------
    print("\n=== DMA register summary ===")
    sg.status()

tx.close()
rx.close()
