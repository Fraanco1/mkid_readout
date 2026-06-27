"""
MKID readout — VNA-style S21 measurement.

Workflow
--------
1.  Connect a patch cable: TX SMA output → RX SMA input (loopback).

2.  Calibrate (captures I_ref + jQ_ref for each tone):
        python s21.py calibrate --freqs 4.0 4.1 4.2 4.3  # MHz

3.  Install your DUT (MKID chip / resonator array).

4.  Measure S21 at specific tones:
        python s21.py measure --freqs 4.0 4.1 4.2 4.3

5.  Or sweep a continuous range (groups of 16 tones):
        python s21.py sweep --fstart 4.0 --fstop 5.0 --n 160

How it works
------------
S21(f) = (I_dut(f) + j·Q_dut(f)) / (I_ref(f) + j·Q_ref(f))

The fixed phase offset between the TX and RX NCOs (φ₀, set at power-on)
appears in both numerator and denominator and cancels in the division.
Cable delay φ_cable(f) = 2π·f·τ also cancels the same way.
"""

import argparse
import sys
import time
from pathlib import Path

import numpy as np

_SW = Path(__file__).resolve().parent
sys.path.insert(0, str(_SW))

from tone_control  import ToneGenerator
from demod_control import Demodulator

CALIB_FILE = _SW / "s21_calibration.npz"
N_TONES    = 16


# ---------------------------------------------------------------------------
# Combined TX + RX controller
# ---------------------------------------------------------------------------
class MKIDReadout:
    def __init__(self, acc_len: int = 10_000):
        self.tx = ToneGenerator()
        self.rx = Demodulator()
        self.rx.set_acc_len(acc_len)
        self._acc_len = acc_len

    def close(self):
        self.tx.close()
        self.rx.close()

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.close()

    def set_tones(self, freqs_hz, mask: int = None):
        """Write the same frequencies to TX NCO and RX NCO simultaneously."""
        freqs = list(freqs_hz)
        if len(freqs) > N_TONES:
            raise ValueError(f"max {N_TONES} tones per group")
        if mask is None:
            mask = (1 << len(freqs)) - 1
        self.tx.set_freqs(freqs)
        self.rx.set_freqs(freqs)
        self.tx.enable(mask)
        self.rx.enable(mask)

    def measure_iq(self, n_avg: int = 4) -> np.ndarray:
        """Return averaged complex I+jQ[16] after waiting 2 settling windows."""
        time.sleep(2 * self._acc_len / 125e6)   # let the accumulators flush
        return self.rx.read_iq(n_avg)

    def sweep(self, freqs_hz, n_avg: int = 4, ref: dict = None):
        """
        Sweep through all requested frequencies in groups of 16.

        Parameters
        ----------
        freqs_hz : array-like
            Frequencies in Hz (any length; processed in chunks of N_TONES).
        n_avg    : int
            Accumulation windows averaged per point.
        ref      : dict or None
            Calibration data from calibrate().  If provided, returns
            S21 = meas/ref.  If None, returns raw I+jQ.

        Returns
        -------
        freqs    : np.ndarray  (Hz)
        s21      : np.ndarray  complex128
        amp_dB   : np.ndarray  dB
        phase_deg: np.ndarray  degrees
        """
        freqs    = np.asarray(freqs_hz, dtype=float)
        iq_meas  = np.zeros(len(freqs), dtype=complex)

        for start in range(0, len(freqs), N_TONES):
            chunk = freqs[start:start + N_TONES]
            mask  = (1 << len(chunk)) - 1
            self.set_tones(chunk, mask)
            iq = self.measure_iq(n_avg)
            iq_meas[start:start + len(chunk)] = iq[:len(chunk)]

        if ref is not None:
            ref_f  = ref["freqs"].astype(float)
            ref_iq = ref["iq"]
            # Interpolate reference to the measured frequencies
            iq_ref = (np.interp(freqs, ref_f, ref_iq.real) +
                      1j * np.interp(freqs, ref_f, ref_iq.imag))
            s21 = iq_meas / iq_ref
        else:
            s21 = iq_meas

        amp_dB   = 20 * np.log10(np.abs(s21) + 1e-30)
        phase_deg = np.degrees(np.angle(s21))
        return freqs, s21, amp_dB, phase_deg


# ---------------------------------------------------------------------------
# Sub-commands
# ---------------------------------------------------------------------------
def cmd_calibrate(args):
    freqs = np.array(args.freqs) * 1e6
    print(f"Calibrating {len(freqs)} tone(s) — TX must be looped back to RX")
    freqs_out = []
    iq_out    = []
    with MKIDReadout(acc_len=args.acc_len) as r:
        for start in range(0, len(freqs), N_TONES):
            chunk = freqs[start:start + N_TONES]
            mask  = (1 << len(chunk)) - 1
            r.set_tones(chunk, mask)
            iq = r.measure_iq(args.n_avg)
            freqs_out.extend(chunk.tolist())
            iq_out.extend(iq[:len(chunk)].tolist())

    freqs_out = np.array(freqs_out)
    iq_out    = np.array(iq_out)
    np.savez(CALIB_FILE, freqs=freqs_out, iq=iq_out)
    print(f"Saved calibration → {CALIB_FILE}")
    print(f"\n{'Freq (MHz)':>12}  {'|A_ref|':>12}  {'φ_ref (deg)':>12}")
    print("-" * 42)
    for f, z in zip(freqs_out, iq_out):
        print(f"  {f / 1e6:10.4f}  {abs(z):12.0f}  {np.degrees(np.angle(z)):12.2f}")


def cmd_measure(args):
    freqs = np.array(args.freqs) * 1e6
    ref   = dict(np.load(CALIB_FILE)) if CALIB_FILE.exists() else None
    if ref is None:
        print("Warning: no calibration file — showing raw I+jQ amplitude")
    else:
        print(f"Using calibration from {CALIB_FILE}")

    with MKIDReadout(acc_len=args.acc_len) as r:
        _, s21, amp_dB, phase_deg = r.sweep(freqs, args.n_avg, ref)

    label = "|S21| (dB)" if ref else "raw |A|"
    print(f"\n{'Freq (MHz)':>12}  {label:>12}  {'Phase (deg)':>12}")
    print("-" * 42)
    for f, a, p in zip(freqs, amp_dB, phase_deg):
        print(f"  {f / 1e6:10.4f}  {a:12.2f}  {p:12.2f}")


def cmd_sweep(args):
    freqs = np.linspace(args.fstart * 1e6, args.fstop * 1e6, args.n)
    ref   = dict(np.load(CALIB_FILE)) if CALIB_FILE.exists() else None
    if ref is None:
        print("Warning: no calibration file — output is raw amplitude")

    n_groups = (len(freqs) + N_TONES - 1) // N_TONES
    t_est    = n_groups * (2 + args.n_avg) * args.acc_len / 125e6
    print(f"Sweeping {args.n} points in {n_groups} groups  "
          f"(estimated {t_est:.1f} s) …")

    with MKIDReadout(acc_len=args.acc_len) as r:
        freqs, s21, amp_dB, phase_deg = r.sweep(freqs, args.n_avg, ref)

    out = Path("s21_sweep.npz")
    np.savez(out, freqs=freqs, s21=s21, amp_dB=amp_dB, phase_deg=phase_deg)
    print(f"Saved {len(freqs)}-point sweep → {out}")

    idx = np.argmin(amp_dB)
    print(f"Min |S21| at {freqs[idx] / 1e6:.4f} MHz  ({amp_dB[idx]:.2f} dB)  "
          f"φ = {phase_deg[idx]:.2f}°")


def cmd_monitor(args):
    """Continuously print amplitude and phase for a fixed set of tones.

    NOTE: This is suitable for slow monitoring (resonator tuning, thermal checks)
    only.  Linux time.sleep() resolution is ~100-500 µs regardless of acc_len,
    so many accumulator windows are skipped between reads.  Photon detection
    (pulse duration ~100 µs, requiring uninterrupted 8 µs sampling) requires
    AXI DMA streaming — this polling loop cannot replace that.
    """
    freqs = np.array(args.freqs) * 1e6
    ref   = dict(np.load(CALIB_FILE)) if CALIB_FILE.exists() else None
    mask  = (1 << len(freqs)) - 1

    with MKIDReadout(acc_len=args.acc_len) as r:
        r.set_tones(freqs, mask)
        print(f"Monitoring {len(freqs)} tone(s)  (Ctrl-C to stop)")
        header = "  ".join(f"ch{i:02d}  A(dB)   φ(°)" for i in range(len(freqs)))
        print(header)
        try:
            while True:
                iq = r.rx.read_iq(n_avg=1)[:len(freqs)]
                if ref is not None:
                    ref_f  = ref["freqs"].astype(float)
                    ref_iq = ref["iq"]
                    iq_ref = (np.interp(freqs, ref_f, ref_iq.real) +
                              1j * np.interp(freqs, ref_f, ref_iq.imag))
                    iq = iq / iq_ref
                parts = []
                for z in iq:
                    a = 20 * np.log10(abs(z) + 1e-30)
                    p = np.degrees(np.angle(z))
                    parts.append(f"{a:+7.2f} {p:+8.2f}")
                print("  ".join(parts), end="\r")
        except KeyboardInterrupt:
            print()


# ---------------------------------------------------------------------------
# Entry point
# ---------------------------------------------------------------------------
if __name__ == "__main__":
    parser = argparse.ArgumentParser(
        description="MKID VNA-style S21 measurement",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    sub = parser.add_subparsers(dest="cmd", required=True)

    # calibrate
    p = sub.add_parser("calibrate", help="Loopback calibration (TX→RX patch cable)")
    p.add_argument("--freqs",   nargs="+", type=float, required=True, metavar="MHz")
    p.add_argument("--acc-len", type=int,  default=10_000)
    p.add_argument("--n-avg",   type=int,  default=4)

    # measure
    p = sub.add_parser("measure", help="Measure S21 at specific frequencies")
    p.add_argument("--freqs",   nargs="+", type=float, required=True, metavar="MHz")
    p.add_argument("--acc-len", type=int,  default=10_000)
    p.add_argument("--n-avg",   type=int,  default=4)

    # sweep
    p = sub.add_parser("sweep", help="Sweep S21 over a frequency range")
    p.add_argument("--fstart",  type=float, required=True, metavar="MHz")
    p.add_argument("--fstop",   type=float, required=True, metavar="MHz")
    p.add_argument("--n",       type=int,   default=160,   metavar="POINTS")
    p.add_argument("--acc-len", type=int,   default=10_000)
    p.add_argument("--n-avg",   type=int,   default=4)

    # monitor
    p = sub.add_parser("monitor",
                       help="Continuously print amplitude/phase (slow monitoring only, "
                            "not suitable for photon detection — use AXI DMA for that)")
    p.add_argument("--freqs",   nargs="+", type=float, required=True, metavar="MHz")
    p.add_argument("--acc-len", type=int,  default=10_000,
                   help="Use a large acc_len (≥10000) to stay within OS sleep resolution")

    args = parser.parse_args()
    {"calibrate": cmd_calibrate,
     "measure":   cmd_measure,
     "sweep":     cmd_sweep,
     "monitor":   cmd_monitor}[args.cmd](args)
