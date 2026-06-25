"""
Numerical simulation of the MKID tone generator.

Models the same fixed-point arithmetic as the RTL:
  - 32-bit phase accumulator per tone
  - 14-bit signed DDS output (ideal sine/cosine)
  - Sign-extended to 18 bits, summed across active tones
  - Top 14 bits output (arithmetic >> 4)

Usage
-----
# Simulate 10 + 15 + 20 MHz, 4096 samples, show spectrum
python simulate.py --freqs 10 15 20

# Compare simulation against RTL testbench output files
python simulate.py --freqs 10 15 20 \
    --rtl tone_gen_output.txt --rtl-retuned tone_gen_output_retuned.txt

# 16 evenly spaced tones from 5 to 60 MHz
python simulate.py --freqs $(seq 5 3.67 60 | head -16)
"""

import argparse
import sys
from pathlib import Path

import numpy as np
import matplotlib.pyplot as plt

# ---------------------------------------------------------------------------
# Hardware constants — must match tone_gen_axi.sv / tone_generator.sv
# ---------------------------------------------------------------------------
FCLK_HZ  = 125_000_000    # sample clock, Hz
N_TONES  = 16              # maximum tone count
OUT_BITS = 14              # DAC word width
ACC_W    = 18              # adder accumulator width (sign-extended)
DDS_AMPL = (1 << (OUT_BITS - 1)) - 1  # 8191 — DDS full-scale signed max


# ---------------------------------------------------------------------------
# Core simulation
# ---------------------------------------------------------------------------

def phase_inc(freq_hz: float) -> int:
    """Convert frequency (Hz) to 32-bit DDS phase increment word."""
    return int(round(freq_hz / FCLK_HZ * 2**32)) & 0xFFFF_FFFF


def simulate(freqs_hz: list[float], n_samples: int, tone_en: int = None
             ) -> tuple[np.ndarray, np.ndarray]:
    """
    Run fixed-point simulation of the tone generator.

    Returns i_out, q_out as int16 arrays of length n_samples.
    Phase accumulators start at zero (hardware power-on default).
    """
    if tone_en is None:
        tone_en = (1 << len(freqs_hz)) - 1  # enable all supplied tones

    pincs = np.array([phase_inc(f) for f in freqs_hz], dtype=np.uint64)
    accs  = np.zeros(len(pincs), dtype=np.uint64)

    i_out = np.empty(n_samples, dtype=np.int32)
    q_out = np.empty(n_samples, dtype=np.int32)

    for s in range(n_samples):
        accs = (accs + pincs) & 0xFFFF_FFFF
        angles = 2.0 * np.pi * accs.astype(np.float64) / 2**32

        cos_k = np.round(DDS_AMPL * np.cos(angles)).astype(np.int32)
        sin_k = np.round(DDS_AMPL * np.sin(angles)).astype(np.int32)

        # Zero disabled tones
        en_bits = np.array([(tone_en >> k) & 1 for k in range(len(freqs_hz))],
                           dtype=np.int32)
        cos_k *= en_bits
        sin_k *= en_bits

        i_sum = int(np.sum(cos_k))
        q_sum = int(np.sum(sin_k))

        # Top 14 bits of 18-bit signed sum
        i_out[s] = max(-DDS_AMPL - 1, min(DDS_AMPL, i_sum >> 4))
        q_out[s] = max(-DDS_AMPL - 1, min(DDS_AMPL, q_sum >> 4))

    return i_out.astype(np.int16), q_out.astype(np.int16)


# ---------------------------------------------------------------------------
# FFT helpers
# ---------------------------------------------------------------------------

def compute_spectrum(samples: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """Return (freq_axis_MHz, magnitude_dBFS) for a real or complex array."""
    n = len(samples)
    win = np.hanning(n)
    if np.iscomplexobj(samples):
        spec = np.fft.fftshift(np.fft.fft(samples * win))
        freqs = np.fft.fftshift(np.fft.fftfreq(n, 1.0 / FCLK_HZ))
    else:
        spec  = np.fft.rfft(samples * win)
        freqs = np.fft.rfftfreq(n, 1.0 / FCLK_HZ)

    mag = np.abs(spec)
    mag_db = 20 * np.log10(mag / mag.max() + 1e-12)  # dBFS (max=0)
    return freqs / 1e6, mag_db


def find_peaks(freq_mhz: np.ndarray, mag_db: np.ndarray,
               threshold_db: float = -30.0) -> list[float]:
    """Return frequencies (MHz) of spectral peaks above threshold_db."""
    above = mag_db > threshold_db
    peaks = []
    for i in range(1, len(mag_db) - 1):
        if above[i] and mag_db[i] > mag_db[i - 1] and mag_db[i] > mag_db[i + 1]:
            peaks.append(float(freq_mhz[i]))
    return peaks


def load_rtl_output(path: str) -> tuple[np.ndarray, np.ndarray]:
    """Load tab/space-separated i q columns from testbench $fwrite output."""
    i_vals, q_vals = [], []
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split()
            i_vals.append(int(parts[0]))
            q_vals.append(int(parts[1]))
    return np.array(i_vals, dtype=np.int16), np.array(q_vals, dtype=np.int16)


# ---------------------------------------------------------------------------
# Verification
# ---------------------------------------------------------------------------

def verify_peaks(found_mhz: list[float], expected_mhz: list[float],
                 tol_mhz: float, label: str) -> int:
    """Check each expected frequency has a matching peak. Return error count."""
    errors = 0
    freq_res = FCLK_HZ / 1e6  # bin width in MHz
    tol_eff  = max(tol_mhz, freq_res)
    for exp in expected_mhz:
        matched = any(abs(f - exp) <= tol_eff for f in found_mhz)
        status  = "PASS" if matched else "FAIL"
        if not matched:
            errors += 1
        print(f"  [{label}] {status}  {exp:.3f} MHz  "
              f"(nearest: {min(found_mhz, key=lambda f: abs(f-exp)):.3f} MHz)")
    return errors


# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------

def main():
    parser = argparse.ArgumentParser(
        description="Numerical simulation of MKID tone generator"
    )
    parser.add_argument(
        "--freqs", nargs="+", type=float, metavar="MHz", required=True,
        help="Tone frequencies in MHz (up to 16, < 62.5 MHz)"
    )
    parser.add_argument(
        "--samples", type=int, default=4096,
        help="Number of samples to simulate (default: 4096)"
    )
    parser.add_argument(
        "--rtl", metavar="FILE",
        help="Testbench output file (tone_gen_output.txt) for comparison"
    )
    parser.add_argument(
        "--rtl-retuned", metavar="FILE",
        help="Second testbench output file (after frequency retune)"
    )
    parser.add_argument(
        "--freqs-retuned", nargs="+", type=float, metavar="MHz",
        help="Expected tone frequencies after retune (for RTL comparison)"
    )
    parser.add_argument(
        "--no-plot", action="store_true",
        help="Skip matplotlib plot (for CI / headless environments)"
    )
    parser.add_argument(
        "--tol", type=float, default=1.0,
        help="Peak detection tolerance in MHz (default: 1.0)"
    )
    args = parser.parse_args()

    freqs  = [f * 1e6 for f in args.freqs]  # to Hz
    n      = args.samples

    if len(freqs) > N_TONES:
        sys.exit(f"Error: at most {N_TONES} tones supported, got {len(freqs)}")
    if any(f >= FCLK_HZ / 2 for f in freqs):
        sys.exit("Error: tone frequency must be below Nyquist (62.5 MHz)")

    errors = 0

    print(f"\nSimulating {len(freqs)} tone(s) at: "
          f"{', '.join(f'{f/1e6:.3f}' for f in freqs)} MHz")
    print(f"Samples: {n}, Fs = {FCLK_HZ/1e6:.0f} MHz, "
          f"Freq resolution: {FCLK_HZ/n/1e6:.4f} MHz\n")

    # -----------------------------------------------------------------------
    # Run Python simulation
    # -----------------------------------------------------------------------
    i_sim, q_sim = simulate(freqs, n)
    cplx_sim  = i_sim.astype(np.float64) + 1j * q_sim.astype(np.float64)
    sim_f, sim_db = compute_spectrum(cplx_sim)

    sim_peaks = find_peaks(sim_f, sim_db)
    print("Python simulation — spectral peaks:")
    errors += verify_peaks(sim_peaks, args.freqs, args.tol, "SIM")

    # -----------------------------------------------------------------------
    # Load RTL testbench output (if supplied)
    # -----------------------------------------------------------------------
    rtl_f, rtl_db, rtl_peaks = None, None, None
    if args.rtl:
        path = Path(args.rtl)
        if not path.exists():
            print(f"\nWarning: RTL file not found: {path}")
            print("  → Run the Vivado testbench first to generate this file.")
        else:
            i_rtl, q_rtl = load_rtl_output(str(path))
            cplx_rtl      = i_rtl.astype(np.float64) + 1j * q_rtl.astype(np.float64)
            rtl_f, rtl_db = compute_spectrum(cplx_rtl)
            rtl_peaks     = find_peaks(rtl_f, rtl_db)
            print("\nRTL testbench output — spectral peaks:")
            errors += verify_peaks(rtl_peaks, args.freqs, args.tol, "RTL")

    # -----------------------------------------------------------------------
    # Retuned comparison (optional)
    # -----------------------------------------------------------------------
    ret_sim_f, ret_sim_db = None, None
    ret_rtl_f, ret_rtl_db = None, None
    i_ret, q_ret = None, None
    i_rr,  q_rr  = None, None
    freqs_ret = None

    if args.freqs_retuned:
        freqs_ret   = [f * 1e6 for f in args.freqs_retuned]
        i_ret, q_ret = simulate(freqs_ret, n)
        cplx_ret     = i_ret.astype(np.float64) + 1j * q_ret.astype(np.float64)
        ret_sim_f, ret_sim_db = compute_spectrum(cplx_ret)
        ret_peaks = find_peaks(ret_sim_f, ret_sim_db)
        print("\nPython simulation (retuned) — spectral peaks:")
        errors += verify_peaks(ret_peaks, args.freqs_retuned, args.tol, "SIM-RET")

    if args.rtl_retuned:
        path = Path(args.rtl_retuned)
        if path.exists():
            i_rr, q_rr = load_rtl_output(str(path))
            cplx_rr      = i_rr.astype(np.float64) + 1j * q_rr.astype(np.float64)
            ret_rtl_f, ret_rtl_db = compute_spectrum(cplx_rr)
            ret_rtl_peaks = find_peaks(ret_rtl_f, ret_rtl_db)
            expected = args.freqs_retuned if args.freqs_retuned else args.freqs
            print("\nRTL testbench output (retuned) — spectral peaks:")
            errors += verify_peaks(ret_rtl_peaks, expected, args.tol, "RTL-RET")

    # -----------------------------------------------------------------------
    # Summary
    # -----------------------------------------------------------------------
    print(f"\n{'PASSED' if errors == 0 else 'FAILED'}: {errors} error(s)")

    # -----------------------------------------------------------------------
    # Plot — Python sim and RTL overlaid on the same axes
    # -----------------------------------------------------------------------
    if not args.no_plot:
        has_retuned = ret_sim_f is not None or ret_rtl_f is not None
        # Layout: waveform row + spectrum row, repeated for retuned if present
        n_rows = 4 if has_retuned else 2
        fig, axes = plt.subplots(n_rows, 1, figsize=(12, 4 * n_rows), squeeze=False)

        t_ns = np.arange(n) / FCLK_HZ * 1e9  # time axis in nanoseconds
        n_show = min(n, 512)                   # show first 512 samples in waveform

        def _decorate_spectrum(ax, ref_freqs, title):
            for f in ref_freqs:
                ax.axvline(f, color="r", ls="--", lw=0.6, alpha=0.7)
            ax.set_title(title)
            ax.set_xlabel("Frequency (MHz)")
            ax.set_ylabel("Magnitude (dBFS)")
            ax.set_xlim(-FCLK_HZ / 2e6, FCLK_HZ / 2e6)
            ax.set_ylim(-80, 5)
            ax.grid(True, alpha=0.3)
            ax.legend()

        def _decorate_waveform(ax, title):
            ax.set_title(title)
            ax.set_xlabel("Time (ns)")
            ax.set_ylabel("Amplitude (counts)")
            ax.set_xlim(0, t_ns[n_show - 1])
            ax.set_ylim(-DDS_AMPL - 200, DDS_AMPL + 200)
            ax.grid(True, alpha=0.3)
            ax.legend()

        # ---- Initial tones ----

        # Waveform
        ax = axes[0][0]
        ax.plot(t_ns[:n_show], i_sim[:n_show], lw=0.8, label="I (Python sim)")
        ax.plot(t_ns[:n_show], q_sim[:n_show], lw=0.8, label="Q (Python sim)", alpha=0.7)
        if rtl_f is not None:
            i_rtl_w, q_rtl_w = load_rtl_output(args.rtl)
            ax.plot(t_ns[:n_show], i_rtl_w[:n_show], lw=0.8, ls="--",
                    color="C2", label="I (RTL)", alpha=0.8)
            ax.plot(t_ns[:n_show], q_rtl_w[:n_show], lw=0.8, ls="--",
                    color="C3", label="Q (RTL)", alpha=0.8)
        _decorate_waveform(ax,
            f"Waveform — {', '.join(str(f) for f in args.freqs)} MHz  "
            f"(first {n_show} samples)")

        # Spectrum
        ax = axes[1][0]
        ax.plot(sim_f, sim_db, lw=0.8, label="Python sim")
        if rtl_f is not None:
            ax.plot(rtl_f, rtl_db, lw=0.8, color="C1", alpha=0.85, label="RTL (xsim)")
        _decorate_spectrum(ax, args.freqs,
            f"IQ Spectrum — {', '.join(str(f) for f in args.freqs)} MHz")

        # ---- Retuned tones ----
        if has_retuned:
            ref_freqs = args.freqs_retuned if args.freqs_retuned else args.freqs

            # Waveform
            ax = axes[2][0]
            if i_ret is not None:
                ax.plot(t_ns[:n_show], i_ret[:n_show], lw=0.8,
                        label="I (Python sim, retuned)")
                ax.plot(t_ns[:n_show], q_ret[:n_show], lw=0.8, alpha=0.7,
                        label="Q (Python sim, retuned)")
            if i_rr is not None:
                ax.plot(t_ns[:n_show], i_rr[:n_show], lw=0.8, ls="--",
                        color="C2", label="I (RTL, retuned)", alpha=0.8)
                ax.plot(t_ns[:n_show], q_rr[:n_show], lw=0.8, ls="--",
                        color="C3", label="Q (RTL, retuned)", alpha=0.8)
            _decorate_waveform(ax,
                f"Waveform (retuned) — {', '.join(str(f) for f in ref_freqs)} MHz  "
                f"(first {n_show} samples)")

            # Spectrum
            ax = axes[3][0]
            if ret_sim_f is not None:
                ax.plot(ret_sim_f, ret_sim_db, lw=0.8, label="Python sim (retuned)")
            if ret_rtl_f is not None:
                ax.plot(ret_rtl_f, ret_rtl_db, lw=0.8, color="C1", alpha=0.85,
                        label="RTL (xsim, retuned)")
            _decorate_spectrum(ax, ref_freqs,
                f"IQ Spectrum (retuned) — {', '.join(str(f) for f in ref_freqs)} MHz")

        plt.tight_layout()
        plt.savefig("tone_spectrum.png", dpi=150)
        print("Spectrum saved → tone_spectrum.png")
        plt.show()

    return errors


if __name__ == "__main__":
    sys.exit(main())
