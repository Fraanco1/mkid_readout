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

6.  Continuous gapless S21 time series (scatter-gather DMA, requires SG bitstream):
        python s21.py timestream --freqs 4.0 4.1 --n-samples 1250000 --acc-len 1000

How it works
------------
S21(f) = (I_dut(f) + j·Q_dut(f)) / (I_ref(f) + j·Q_ref(f))

The fixed phase offset between the TX and RX NCOs (φ₀, set at power-on)
appears in both numerator and denominator and cancels in the division.
Cable delay φ_cable(f) = 2π·f·τ also cancels the same way.

DMA mode
--------
Pass --dma-n-pkt N to use AXI DMA for averaging instead of the polling
register-read path.  N packets are captured per frequency group and averaged
coherently.  This gives better SNR at the cost of longer capture time:
  N=100,  acc_len=10000 → 8 ms per group, SNR improvement ≈ 10×
  N=1000, acc_len=10000 → 80 ms per group, SNR improvement ≈ 32×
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
    def __init__(self, acc_len: int = 10_000, dma_n_pkt: int = 0):
        self.tx = ToneGenerator()
        self.rx = Demodulator()
        self.rx.set_acc_len(acc_len)
        self._acc_len   = acc_len
        self._dma_n_pkt = dma_n_pkt
        self._dma       = None
        if dma_n_pkt > 0:
            from dma_readout import DMAReadout
            self._dma = DMAReadout(n_packets=dma_n_pkt)

    def close(self):
        self.tx.close()
        self.rx.close()
        if self._dma is not None:
            self._dma.close()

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
        """Return averaged complex I+jQ[16] after waiting for accumulators to flush.

        Uses DMA if dma_n_pkt > 0 (n_avg is ignored in that case),
        otherwise uses polling register reads.
        """
        if self._dma is not None:
            return self._measure_iq_dma()
        time.sleep(2 * self._acc_len / 125e6)
        return self.rx.read_iq(n_avg)

    def _measure_iq_dma(self) -> np.ndarray:
        """Capture self._dma_n_pkt packets; return coherently averaged I+jQ[16]."""
        time.sleep(2 * self._acc_len / 125e6)  # flush accumulators after set_tones()
        self.rx.stream_enable(False)
        self.rx.set_n_pkt(self._dma_n_pkt)
        self._dma.arm(self._dma_n_pkt)
        self.rx.stream_enable(True)
        try:
            t_cap = self._dma_n_pkt * self._acc_len / 125e6
            data = self._dma.wait(timeout_s=t_cap * 3 + 5)
        finally:
            self.rx.stream_enable(False)
        # data shape: (n_pkt, 2, 16), dtype int32
        I_mean = data[:, 0, :].mean(axis=0).astype(float)
        Q_mean = data[:, 1, :].mean(axis=0).astype(float)
        return I_mean + 1j * Q_mean

    def sweep(self, freqs_hz, n_avg: int = 4, ref: dict = None):
        """
        Sweep through all requested frequencies in groups of 16.

        Parameters
        ----------
        freqs_hz : array-like
            Frequencies in Hz (any length; processed in chunks of N_TONES).
        n_avg    : int
            Accumulation windows averaged per point (polling path only).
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
        freqs   = np.asarray(freqs_hz, dtype=float)
        iq_meas = np.zeros(len(freqs), dtype=complex)

        for i, freq in enumerate(freqs):
            self.set_tones([freq], mask=1)
            iq = self.measure_iq(n_avg)
            iq_meas[i] = iq[0]

        if ref is not None:
            ref_f  = ref["freqs"].astype(float)
            ref_iq = ref["iq"]
            iq_ref = (np.interp(freqs, ref_f, ref_iq.real) +
                      1j * np.interp(freqs, ref_f, ref_iq.imag))
            s21 = iq_meas / iq_ref
        else:
            s21 = iq_meas

        amp_dB    = 20 * np.log10(np.abs(s21) + 1e-30)
        phase_deg = np.degrees(np.angle(s21))
        return freqs, s21, amp_dB, phase_deg


# ---------------------------------------------------------------------------
# Shared helpers
# ---------------------------------------------------------------------------
def _print_s21_table(freqs, amp_dB, phase_deg, label="|S21| (dB)"):
    print(f"\n{'Freq (MHz)':>12}  {label:>12}  {'Phase (deg)':>12}")
    print("-" * 42)
    for f, a, p in zip(freqs, amp_dB, phase_deg):
        print(f"  {f / 1e6:10.4f}  {a:12.2f}  {p:12.2f}")
    idx = np.argmin(amp_dB)
    print(f"\nMin at {freqs[idx] / 1e6:.4f} MHz  ({amp_dB[idx]:.2f} dB)  "
          f"φ = {phase_deg[idx]:.2f}°")


def _load_ref():
    if CALIB_FILE.exists():
        return dict(np.load(CALIB_FILE))
    print("Warning: no calibration file — showing raw amplitude")
    return None


# ---------------------------------------------------------------------------
# Sub-commands
# ---------------------------------------------------------------------------
def cmd_calibrate(args):
    freqs = np.array(args.freqs) * 1e6
    print(f"Calibrating {len(freqs)} tone(s) — TX must be looped back to RX")
    freqs_out = []
    iq_out    = []
    with MKIDReadout(acc_len=args.acc_len, dma_n_pkt=args.dma_n_pkt) as r:
        for freq in freqs:
            r.set_tones([freq], mask=1)
            iq = r.measure_iq(args.n_avg)
            freqs_out.append(freq)
            iq_out.append(iq[0])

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
    ref   = _load_ref()

    with MKIDReadout(acc_len=args.acc_len, dma_n_pkt=args.dma_n_pkt) as r:
        _, s21, amp_dB, phase_deg = r.sweep(freqs, args.n_avg, ref)

    label = "|S21| (dB)" if ref else "raw |A|"
    _print_s21_table(freqs, amp_dB, phase_deg, label)

    if args.out:
        out = Path(args.out)
        np.savez(out, freqs=freqs, s21=s21, amp_dB=amp_dB, phase_deg=phase_deg)
        print(f"Saved → {out}")


def cmd_sweep(args):
    freqs = np.linspace(args.fstart * 1e6, args.fstop * 1e6, args.n)
    ref   = _load_ref()

    n_windows = args.dma_n_pkt if args.dma_n_pkt > 0 else args.n_avg
    t_est     = len(freqs) * (2 + n_windows) * args.acc_len / 125e6
    print(f"Sweeping {args.n} points, one tone at a time  "
          f"(estimated {t_est:.1f} s) …")

    with MKIDReadout(acc_len=args.acc_len, dma_n_pkt=args.dma_n_pkt) as r:
        freqs, s21, amp_dB, phase_deg = r.sweep(freqs, args.n_avg, ref)

    out = Path(args.out)
    np.savez(out, freqs=freqs, s21=s21, amp_dB=amp_dB, phase_deg=phase_deg)
    print(f"Saved {len(freqs)}-point sweep → {out}")
    _print_s21_table(freqs, amp_dB, phase_deg)


def cmd_load(args):
    """Display a previously saved sweep .npz file."""
    d         = np.load(args.file, allow_pickle=False)
    freqs     = d["freqs"]
    amp_dB    = d["amp_dB"]
    phase_deg = d["phase_deg"]
    print(f"{args.file}  —  {len(freqs)}-point sweep")
    _print_s21_table(freqs, amp_dB, phase_deg)


def cmd_timestream(args):
    """Capture a gapless S21 time series at fixed frequencies via scatter-gather DMA."""
    from dma_sg_readout import DMAScatterGather

    import math
    freqs        = np.array(args.freqs) * 1e6
    ref          = _load_ref()
    mask         = (1 << len(freqs)) - 1
    n            = args.n_samples
    acc_len      = args.acc_len
    pkts_per_buf = args.pkts_per_buf
    dt           = acc_len / 125e6
    t_cap        = n * dt
    n_buffers    = math.ceil(n / pkts_per_buf)
    n_total      = n_buffers * pkts_per_buf   # may be slightly larger than n

    print(f"Recording {n} samples at {[round(f/1e6,4) for f in freqs]} MHz")
    print(f"  acc_len={acc_len}  dt={dt*1e6:.1f} µs/sample  total={t_cap:.2f} s")
    print(f"  {n_buffers} DMA buffers × {pkts_per_buf} pkts "
          f"({pkts_per_buf * 128 >> 10} KiB each)")

    with MKIDReadout(acc_len=acc_len) as r, \
         DMAScatterGather(n_buffers, pkts_per_buf) as sg:
        r.set_tones(freqs, mask)
        time.sleep(2 * dt)              # flush accumulators after set_tones
        r.rx.stream_enable(False)
        r.rx.set_n_pkt(pkts_per_buf)   # TLAST fires every pkts_per_buf packets
        sg.arm()
        r.rx.stream_enable(True)
        try:
            data = sg.wait(timeout_s=t_cap * 2 + 10)
        finally:
            r.rx.stream_enable(False)

    # data shape: (n_total, 2, 16) — truncate to requested n
    data = data[:n]
    I = data[:, 0, :len(freqs)].astype(float)
    Q = data[:, 1, :len(freqs)].astype(float)
    iq_arr = I + 1j * Q
    t_arr  = np.arange(n) * dt

    if ref is not None:
        ref_f  = ref["freqs"].astype(float)
        ref_iq = ref["iq"]
        iq_ref = (np.interp(freqs, ref_f, ref_iq.real) +
                  1j * np.interp(freqs, ref_f, ref_iq.imag))
        s21 = iq_arr / iq_ref[np.newaxis, :]
    else:
        s21 = iq_arr

    amp_dB    = 20 * np.log10(np.abs(s21) + 1e-30)
    phase_deg = np.degrees(np.angle(s21))

    out = Path(args.out)
    np.savez(out, t=t_arr, freqs=freqs, s21=s21, amp_dB=amp_dB, phase_deg=phase_deg)
    print(f"Saved {n} samples × {len(freqs)} freq(s) → {out}")


def cmd_monitor(args):
    """Continuously print amplitude and phase for a fixed set of tones.

    NOTE: This is suitable for slow monitoring (resonator tuning, thermal checks)
    only.  Linux time.sleep() resolution is ~100-500 µs regardless of acc_len,
    so many accumulator windows are skipped between reads.  Photon detection
    (pulse duration ~100 µs, requiring uninterrupted 8 µs sampling) requires
    AXI DMA streaming — this polling loop cannot replace that.
    """
    freqs = np.array(args.freqs) * 1e6
    ref   = _load_ref()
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

    def _add_common(p):
        p.add_argument("--acc-len",   type=int, default=10_000,
                       metavar="N", help="Accumulation length in samples (default: 10000)")
        p.add_argument("--n-avg",     type=int, default=4,
                       metavar="N", help="Windows averaged per freq (polling path, default: 4)")
        p.add_argument("--dma-n-pkt", type=int, default=0,
                       metavar="N",
                       help="Use DMA averaging: capture N packets per freq group "
                            "(0 = disabled, use polling register reads)")

    # calibrate
    p = sub.add_parser("calibrate", help="Loopback calibration (TX→RX patch cable)")
    p.add_argument("--freqs", nargs="+", type=float, required=True, metavar="MHz")
    _add_common(p)

    # measure
    p = sub.add_parser("measure", help="Measure S21 at specific frequencies")
    p.add_argument("--freqs", nargs="+", type=float, required=True, metavar="MHz")
    p.add_argument("--out", type=str, default=None,
                   help="Save results to .npz file")
    _add_common(p)

    # sweep
    p = sub.add_parser("sweep", help="Sweep S21 over a frequency range")
    p.add_argument("--fstart", type=float, required=True, metavar="MHz")
    p.add_argument("--fstop",  type=float, required=True, metavar="MHz")
    p.add_argument("--n",      type=int,   default=160,   metavar="POINTS")
    p.add_argument("--out",    type=str,   default="s21_sweep.npz",
                   help="Output .npz filename (default: s21_sweep.npz)")
    _add_common(p)

    # load
    p = sub.add_parser("load", help="Load and display a previously saved sweep .npz")
    p.add_argument("file", type=str, help=".npz file to display")

    # timestream
    p = sub.add_parser("timestream",
                       help="Continuous gapless S21 time series via scatter-gather DMA")
    p.add_argument("--freqs",        nargs="+", type=float, required=True, metavar="MHz")
    p.add_argument("--n-samples",    type=int,  default=10_000, metavar="N",
                   help="Total samples to capture (default: 10000)")
    p.add_argument("--acc-len",      type=int,  default=10_000, metavar="N",
                   help="Accumulation length in samples (default: 10000)")
    p.add_argument("--pkts-per-buf", type=int,  default=1024, metavar="N",
                   help="Packets per DMA buffer / TLAST period (default: 1024, ≈128 KiB)")
    p.add_argument("--out",          type=str,  default="s21_timestream.npz",
                   help="Output .npz filename (default: s21_timestream.npz)")

    # monitor
    p = sub.add_parser("monitor",
                       help="Continuously print amplitude/phase (slow monitoring only)")
    p.add_argument("--freqs",   nargs="+", type=float, required=True, metavar="MHz")
    p.add_argument("--acc-len", type=int,  default=10_000)

    args = parser.parse_args()
    {"calibrate":  cmd_calibrate,
     "measure":    cmd_measure,
     "sweep":      cmd_sweep,
     "load":       cmd_load,
     "timestream": cmd_timestream,
     "monitor":    cmd_monitor}[args.cmd](args)
