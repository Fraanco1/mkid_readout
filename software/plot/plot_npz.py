#!/usr/bin/env python3
"""Plot an S21 sweep .npz file produced by s21.py sweep.

Usage examples
--------------
# Basic IF-axis plot:
    python plot_npz.py s21_sweep.npz

# Convert to RF axis with LO at 5080 MHz:
    python plot_npz.py s21_sweep.npz --lo-mhz 5080

# Mark expected resonances and apply median smoothing:
    python plot_npz.py s21_sweep.npz --lo-mhz 5080 \
        --resonances 5082.23 5084.89 --smooth 11

# Save figure instead of displaying:
    python plot_npz.py s21_sweep.npz --lo-mhz 5080 --out s21.png
"""

import argparse
import sys
from pathlib import Path

import numpy as np
import matplotlib.pyplot as plt
from scipy.signal import medfilt


def parse_args():
    p = argparse.ArgumentParser(
        description="Plot S21 sweep from .npz file",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    p.add_argument("files", nargs="+", help="one or more .npz files produced by s21.py sweep")
    p.add_argument("--lo-mhz", type=float, default=0.0,
                   metavar="MHz",
                   help="LO frequency in MHz; adds to IF to get RF axis (default: 0)")
    p.add_argument("--resonances", nargs="+", type=float, default=[],
                   metavar="MHz",
                   help="Expected resonance RF frequencies to mark with dashed lines")
    p.add_argument("--smooth", type=int, default=1,
                   metavar="N",
                   help="Median filter kernel size (odd integer; 1 = off, default: 1)")
    p.add_argument("--out", type=str, default=None,
                   metavar="FILE",
                   help="Save figure to FILE instead of displaying")
    return p.parse_args()


def main():
    args = parse_args()

    paths = [Path(p) for p in args.files]
    for path in paths:
        if not path.exists():
            sys.exit(f"error: file not found: {path}")

    fig, (ax1, ax2) = plt.subplots(2, 1, sharex=True, figsize=(10, 6))

    xlabel = "RF frequency (MHz)" if args.lo_mhz else "IF frequency (MHz)"

    # Plot each file, letting matplotlib cycle colors (`C0`, `C1`, ...)
    for i, path in enumerate(paths):
        d = np.load(path, allow_pickle=False)
        freqs_hz = d["freqs"]
        s21 = d["i"] + 1j * d["q"]
        amp_dB = 20 * np.log10(np.abs(s21) + 1e-30)
        phase_deg = np.degrees(np.angle(s21))

        f_mhz = freqs_hz / 1e6 + args.lo_mhz

        k = args.smooth
        if k > 1:
            if k % 2 == 0:
                k += 1
            amp_smooth = medfilt(amp_dB, kernel_size=k)
            phase_smooth = medfilt(phase_deg, kernel_size=k)
        else:
            amp_smooth = amp_dB
            phase_smooth = phase_deg

        color = f"C{i}"
        if k > 1:
            ax1.plot(f_mhz, amp_dB, color=color, alpha=0.20, lw=0.6)
            ax2.plot(f_mhz, phase_deg, color=color, alpha=0.20, lw=0.6)

        ax1.plot(f_mhz, amp_smooth, color=color, lw=1.5, label=path.name)
        ax2.plot(f_mhz, phase_smooth, color=color, lw=1.5)

        idx = np.argmin(amp_dB)
        f_min = f_mhz[idx]
        print(f"{path.name}  —  {len(freqs_hz)} points")
        print(f"  freq range : {f_mhz[0]:.4f} – {f_mhz[-1]:.4f} MHz")
        print(f"  |S21| min  : {amp_dB[idx]:.2f} dB  at {f_min:.4f} MHz")

    # Resonance markers (draw once)
    for fr in args.resonances:
        ax1.axvline(fr, color="black", ls="--", lw=1.0, label=f"{fr} MHz")
        ax2.axvline(fr, color="black", ls="--", lw=1.0)

    ax1.set_ylabel("|S21| (dB)")
    ax1.grid(True, alpha=0.4)

    # Deduplicate legend entries while preserving order
    handles, labels = ax1.get_legend_handles_labels()
    seen = set()
    unique_handles = []
    unique_labels = []
    for h, l in zip(handles, labels):
        if l in seen:
            continue
        seen.add(l)
        unique_handles.append(h)
        unique_labels.append(l)
    if unique_handles:
        ax1.legend(unique_handles, unique_labels, loc="upper right", fontsize=8)

    ax2.set_ylabel("Phase (deg)")
    ax2.set_xlabel(xlabel)
    ax2.grid(True, alpha=0.4)

    title = ", ".join(p.name for p in paths)
    if args.lo_mhz:
        title += f"   (LO = {args.lo_mhz:.3f} MHz)"
    fig.suptitle(title, fontsize=11)
    fig.tight_layout()

    if args.out:
        out = Path(args.out)
        fig.savefig(out, dpi=150)
        print(f"  saved      : {out}")
    else:
        plt.show()


if __name__ == "__main__":
    main()
