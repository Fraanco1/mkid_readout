"""
MKID readout tone generator control.

Register offsets and field masks are derived at import time from the SystemRDL
source at registers/tone_gen_axi.rdl via the systemrdl-compiler package.
No hardcoded register addresses appear in this file.
"""

import mmap
import os
import struct
from pathlib import Path

import systemrdl
from systemrdl.node import RegNode

# ---------------------------------------------------------------------------
# Hardware base address and clock
# ---------------------------------------------------------------------------
BASE_ADDR = 0x43C00000
FCLK_HZ   = 125_000_000
PAGE_SIZE  = 0x1000

# ---------------------------------------------------------------------------
# Parse the SystemRDL description once at import time
# ---------------------------------------------------------------------------
_RDL_PATH = Path(__file__).resolve().parent.parent / "registers" / "tone_gen_axi.rdl"

def _parse_rdl(path: Path) -> dict:
    """Return a flat dict of register descriptors keyed by inst_name."""
    rdlc = systemrdl.RDLCompiler()
    rdlc.compile_file(str(path))
    root = rdlc.elaborate()
    top  = list(root.children())[0]

    regs = {}
    for node in top.children():
        if not isinstance(node, RegNode):
            continue
        fields = {f.inst_name: {"low": f.low, "mask": ((1 << f.width) - 1) << f.low}
                  for f in node.fields()}
        regs[node.inst_name] = {
            "base_offset": node.raw_address_offset,
            "is_array":    node.is_array,
            "n_elements":  node.n_elements  if node.is_array else 1,
            "stride":      node.array_stride if node.is_array else 0,
            "fields":      fields,
        }
    return regs

_REGS = _parse_rdl(_RDL_PATH)

# Convenient shortcuts derived from the RDL
_PI   = _REGS["phase_inc"]   # phase_inc array descriptor
_TE   = _REGS["tone_en"]     # tone_en register descriptor
_N    = _PI["n_elements"]    # 16
_EN_MASK = _TE["fields"]["en"]["mask"]   # 0x0000_FFFF


# ---------------------------------------------------------------------------
# ToneGenerator
# ---------------------------------------------------------------------------
class ToneGenerator:
    """Controls the tone_gen_axi peripheral via /dev/mem."""

    def __init__(self, base: int = BASE_ADDR, fclk: int = FCLK_HZ):
        self._base = base
        self._fclk = fclk
        self._fd   = os.open("/dev/mem", os.O_RDWR | os.O_SYNC)
        self._mem  = mmap.mmap(
            self._fd, PAGE_SIZE,
            mmap.MAP_SHARED,
            mmap.PROT_READ | mmap.PROT_WRITE,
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
        self._mem[offset: offset + 4] = struct.pack("<I", int(value) & 0xFFFFFFFF)

    def _read(self, offset: int) -> int:
        return struct.unpack("<I", self._mem[offset: offset + 4])[0]

    def _phase_inc_offset(self, n: int) -> int:
        if not 0 <= n < _N:
            raise ValueError(f"tone index must be 0..{_N - 1}, got {n}")
        return _PI["base_offset"] + n * _PI["stride"]

    # ------------------------------------------------------------------
    # Public API

    def freq_to_phase_inc(self, freq_hz: float) -> int:
        """Convert a frequency in Hz to a 32-bit DDS phase increment."""
        return round(freq_hz / self._fclk * 2**32) & 0xFFFFFFFF

    def set_freq(self, tone_index: int, freq_hz: float):
        """Set the DDS frequency of one tone (does not change tone_en)."""
        self._write(self._phase_inc_offset(tone_index),
                    self.freq_to_phase_inc(freq_hz))

    def set_freqs(self, freqs_hz):
        """Set frequencies for multiple tones.

        Args:
            freqs_hz: iterable of up to N_TONES frequencies in Hz.
        """
        for i, f in enumerate(freqs_hz):
            self.set_freq(i, f)

    def enable(self, mask: int = 0xFFFF):
        """Enable tones by bitmask (bit n enables tone n)."""
        self._write(_TE["base_offset"], mask & _EN_MASK)

    def disable_all(self):
        self._write(_TE["base_offset"], 0)

    def tone_en_mask(self) -> int:
        return self._read(_TE["base_offset"]) & _EN_MASK

    def status(self):
        """Print the current state of all registers."""
        mask = self.tone_en_mask()
        print(f"tone_en = 0x{mask:04X}")
        for i in range(_N):
            raw  = self._read(self._phase_inc_offset(i))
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
                        help=f"Tone frequencies in MHz (up to {_N})")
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
