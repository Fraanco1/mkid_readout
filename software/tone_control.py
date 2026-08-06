"""
MKID readout tone generator control.

Controls the tone_gen_axi peripheral (base 0x43C00000) via /dev/mem.
Register offsets match tone_gen_axi.rdl exactly.
"""

import mmap
import os
import struct

BASE_ADDR = 0x43C00000
FCLK_HZ   = 125_000_000
PAGE_SIZE  = 0x1000
N_TONES   = 16

# Register offsets (from tone_gen_axi.rdl)
_OFF_PHASE_INC = 0x00   # [0..15] × 4 bytes, stride 4, W
_OFF_TONE_EN   = 0x40   # 16-bit bitmask, W


class ToneGenerator:
    """Controls the tone_gen_axi peripheral via /dev/mem."""

    def __init__(self, base: int = BASE_ADDR, fclk: int = FCLK_HZ):
        self._base = base
        self._fclk = fclk
        self._fd   = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
        self._mem  = mmap.mmap(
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
    # Low-level register access

    def _write(self, offset: int, value: int):
        self._mem[offset:offset + 4] = struct.pack("<I", int(value) & 0xFFFFFFFF)

    def _read(self, offset: int) -> int:
        return struct.unpack("<I", self._mem[offset:offset + 4])[0]

    # ------------------------------------------------------------------
    # Public API

    def freq_to_phase_inc(self, freq_hz: float) -> int:
        return round(freq_hz / self._fclk * 2**32) & 0xFFFFFFFF

    def set_freq(self, tone_index: int, freq_hz: float):
        """Set the DDS frequency of one tone (does not change tone_en)."""
        if not 0 <= tone_index < N_TONES:
            raise ValueError(f"tone index must be 0..{N_TONES - 1}, got {tone_index}")
        self._write(_OFF_PHASE_INC + tone_index * 4, self.freq_to_phase_inc(freq_hz))

    def set_freqs(self, freqs_hz):
        """Set frequencies for channels 0..N-1 from a list."""
        for i, f in enumerate(freqs_hz):
            self.set_freq(i, f)

    def enable(self, mask: int = 0xFFFF):
        """Enable tones by bitmask (bit k enables tone k)."""
        self._write(_OFF_TONE_EN, mask & 0xFFFF)

    def disable_all(self):
        self._write(_OFF_TONE_EN, 0)

    def tone_en_mask(self) -> int:
        return self._read(_OFF_TONE_EN) & 0xFFFF

    def status(self):
        """Print the current state of all registers."""
        mask = self.tone_en_mask()
        print(f"tone_en = 0x{mask:04X}")
        for i in range(N_TONES):
            raw  = self._read(_OFF_PHASE_INC + i * 4)
            freq = raw * self._fclk / 2**32
            flag = "ON " if (mask >> i) & 1 else "off"
            print(f"  tone[{i:2d}]  {flag}  phase_inc=0x{raw:08X}  "
                  f"freq={freq / 1e6:.6f} MHz")


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------
if __name__ == "__main__":
    import argparse

    parser = argparse.ArgumentParser(description="MKID tone generator control")
    parser.add_argument("--freqs", nargs="+", type=float, metavar="MHz",
                        help=f"Tone frequencies in MHz (up to {N_TONES})")
    parser.add_argument("--mask", type=lambda x: int(x, 0), default=None,
                        metavar="0xHHHH",
                        help="Tone enable bitmask (default: enable all supplied tones)")
    parser.add_argument("--off",    action="store_true", help="Disable all tones")
    parser.add_argument("--status", action="store_true", help="Print register state")
    args = parser.parse_args()

    with ToneGenerator() as tg:
        if args.off:
            tg.disable_all()
            print("All tones disabled.")
        elif args.freqs:
            tg.set_freqs(f * 1e6 for f in args.freqs)
            mask = args.mask if args.mask is not None else (1 << len(args.freqs)) - 1
            tg.enable(mask)
            print(f"Set {len(args.freqs)} tone(s), tone_en=0x{mask:04X}")
        if args.status or not any([args.off, args.freqs]):
            tg.status()
