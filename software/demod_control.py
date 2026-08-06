"""
MKID readout demodulator control.

Controls the demod_axi peripheral (base 0x43C10000) via /dev/mem.
Register offsets match demod_axi.rdl exactly.
"""

import mmap
import os
import struct
import time
import numpy as np

BASE_ADDR = 0x43C10000
FCLK_HZ   = 125_000_000
PAGE_SIZE  = 0x1000
N_TONES   = 16

# Register offsets (from demod_axi.rdl / demod_axi.h)
_OFF_PHASE_INC = 0x000   # [0..15] × 4 bytes, W
_OFF_TONE_EN   = 0x040   # 16-bit bitmask,     W
_OFF_ACC_LEN   = 0x044   # 20-bit,              W  (default 1000)
_OFF_STREAM_EN = 0x048   # bit 0: AXI-Stream gate (0=disabled, 1=enabled)
_OFF_N_PKT     = 0x04C   # 16-bit packets per DMA transfer (default 1); must match dma.arm(n)
_OFF_I_RESULT  = 0x080   # [0..15] × 4 bytes,  R  signed int32
_OFF_Q_RESULT  = 0x0C0   # [0..15] × 4 bytes,  R  signed int32


class Demodulator:
    """Controls the demod_axi peripheral via /dev/mem."""

    def __init__(self, base: int = BASE_ADDR, fclk: int = FCLK_HZ):
        self._base     = base
        self._fclk     = fclk
        self._acc_len  = 1000
        self._fd  = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
        self._mem = mmap.mmap(
            self._fd, PAGE_SIZE,
            mmap.MAP_SHARED, mmap.PROT_READ | mmap.PROT_WRITE,
            offset=base,
        )

    def close(self):
        self._mem.close()
        os.close(self._fd)

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()

    # ------------------------------------------------------------------
    # Low-level access

    def _write(self, offset: int, value: int):
        self._mem[offset:offset + 4] = struct.pack("<I", int(value) & 0xFFFFFFFF)

    def _read_u32(self, offset: int) -> int:
        return struct.unpack("<I", self._mem[offset:offset + 4])[0]

    def _read_s32(self, offset: int) -> int:
        v = self._read_u32(offset)
        return v if v < 0x80000000 else v - 0x100000000

    # ------------------------------------------------------------------
    # Configuration

    def freq_to_phase_inc(self, freq_hz: float) -> int:
        return round(freq_hz / self._fclk * 2**32) & 0xFFFFFFFF

    def set_freq(self, ch: int, freq_hz: float):
        if not 0 <= ch < N_TONES:
            raise ValueError(f"channel must be 0..{N_TONES - 1}, got {ch}")
        self._write(_OFF_PHASE_INC + ch * 4, self.freq_to_phase_inc(freq_hz))

    def set_freqs(self, freqs_hz):
        for ch, f in enumerate(freqs_hz):
            self.set_freq(ch, f)

    def set_acc_len(self, n: int):
        """Set accumulation length (number of ADC samples per I/Q output).
        Time resolution = n / 125e6.  Default 1000 → 8 µs."""
        if not 1 <= n <= 0xFFFFF:
            raise ValueError("acc_len must be 1..1_048_575")
        self._acc_len = n
        self._write(_OFF_ACC_LEN, n)

    def enable(self, mask: int = 0xFFFF):
        self._write(_OFF_TONE_EN, mask & 0xFFFF)

    def disable_all(self):
        self._write(_OFF_TONE_EN, 0)

    def stream_enable(self, en: bool = True):
        """Enable (True) or disable (False) the AXI-Stream output to the DMA.
        Must be called AFTER the DMA is fully armed (DA + LENGTH written)."""
        self._write(_OFF_STREAM_EN, 1 if en else 0)

    def set_n_pkt(self, n: int):
        """Set number of packets per DMA transfer.
        Must match the n_packets argument passed to dma.arm().
        TLAST is asserted only on the last flit of the n-th packet."""
        if not 1 <= n <= 0xFFFF:
            raise ValueError("n_pkt must be 1..65535")
        self._write(_OFF_N_PKT, n & 0xFFFF)

    # ------------------------------------------------------------------
    # Readout

    def wait_settle(self, n_windows: int = 2):
        """Wait for n complete accumulation windows."""
        time.sleep(n_windows * self._acc_len / self._fclk)

    def read_iq_raw(self):
        """Read I and Q for all 16 channels (int32 arrays, no averaging)."""
        I = np.array([self._read_s32(_OFF_I_RESULT + ch * 4) for ch in range(N_TONES)],
                     dtype=np.int32)
        Q = np.array([self._read_s32(_OFF_Q_RESULT + ch * 4) for ch in range(N_TONES)],
                     dtype=np.int32)
        return I, Q

    def read_iq(self, n_avg: int = 4) -> np.ndarray:
        """Wait for n_avg windows and return averaged complex I+jQ per channel.
        Returns complex128 array of shape (N_TONES,)."""
        acc = np.zeros(N_TONES, dtype=complex)
        for _ in range(n_avg):
            self.wait_settle(1)
            I, Q = self.read_iq_raw()
            acc += I.astype(np.float64) + 1j * Q.astype(np.float64)
        return acc / n_avg

    # ------------------------------------------------------------------
    # Status

    def status(self):
        mask      = self._read_u32(_OFF_TONE_EN)   & 0xFFFF
        acc_len   = self._read_u32(_OFF_ACC_LEN)   & 0xFFFFF
        stream_en = self._read_u32(_OFF_STREAM_EN) & 0x1
        n_pkt     = self._read_u32(_OFF_N_PKT)     & 0xFFFF
        print(f"acc_len   = {acc_len}  ({acc_len / self._fclk * 1e6:.1f} µs per window)")
        print(f"tone_en   = 0x{mask:04X}")
        print(f"stream_en = {stream_en}")
        print(f"n_pkt     = {n_pkt}")
        I, Q = self.read_iq_raw()
        for ch in range(N_TONES):
            raw  = self._read_u32(_OFF_PHASE_INC + ch * 4)
            freq = raw * self._fclk / 2**32
            A    = np.sqrt(float(I[ch])**2 + float(Q[ch])**2)
            phi  = np.degrees(np.arctan2(float(Q[ch]), float(I[ch])))
            flag = "ON " if (mask >> ch) & 1 else "off"
            print(f"  ch[{ch:2d}]  {flag}  {freq / 1e6:10.6f} MHz  "
                  f"I={I[ch]:11d}  Q={Q[ch]:11d}  |A|={A:>10.0f}  φ={phi:7.2f}°")


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description="MKID demodulator control")
    parser.add_argument("--freqs",   nargs="+", type=float, metavar="MHz",
                        help=f"NCO frequencies in MHz (up to {N_TONES})")
    parser.add_argument("--acc-len", type=int,  default=None, metavar="N",
                        help="Accumulation length (samples)")
    parser.add_argument("--mask",    type=lambda x: int(x, 0), default=None,
                        metavar="0xHHHH", help="Tone enable bitmask")
    parser.add_argument("--off",     action="store_true", help="Disable all tones")
    parser.add_argument("--status",  action="store_true", help="Print register state")
    args = parser.parse_args()

    with Demodulator() as dm:
        if args.acc_len is not None:
            dm.set_acc_len(args.acc_len)
        if args.off:
            dm.disable_all()
            print("All tones disabled.")
        elif args.freqs:
            dm.set_freqs(f * 1e6 for f in args.freqs)
            mask = args.mask if args.mask is not None else (1 << len(args.freqs)) - 1
            dm.enable(mask)
            print(f"Set {len(args.freqs)} NCO(s), tone_en=0x{mask:04X}")
        if args.status or not any([args.off, args.freqs]):
            dm.status()
