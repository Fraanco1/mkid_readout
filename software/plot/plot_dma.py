#!/usr/bin/env python3
"""Plot a timestream .npz produced by s21.py timestream.

Usage examples
--------------
# Plot all frequencies:
    python plot_dma.py s21_timestream.npz

# Plot specific frequency indices:
    python plot_dma.py s21_timestream.npz --channels 0 1

# Save figure:
    python plot_dma.py s21_timestream.npz --out timestream.png
"""

import argparse
import sys
from pathlib import Path

import numpy as np
import matplotlib.pyplot as plt


def parse_args():
    p = argparse.ArgumentParser(
        description="Plot S21 timestream from s21.py timestream",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog=__doc__,
    )
    p.add_argument("file", help=".npz produced by s21.py timestream")
    p.add_argument("--channels", nargs="+", type=int, default=None,
                   metavar="CH", help="Frequency indices to plot (default: all)")
    p.add_argument("--out", type=str, default=None,
                   metavar="FILE", help="Save figure to FILE instead of displaying")
    return p.parse_args()


def main():
    args = parse_args()

    path = Path(args.file)
    if not path.exists():
        sys.exit(f"error: file not found: {path}")

    d         = np.load(path, allow_pickle=False)
    t         = d["t"]
    freqs     = d["freqs"]
    s21       = d["i"] + 1j * d["q"]   # (n_samples, n_freqs)
    amp_dB    = 20 * np.log10(np.abs(s21) + 1e-30)
    phase_deg = np.degrees(np.angle(s21))

    channels = args.channels if args.channels is not None else list(range(len(freqs)))

    print(f"{path.name}  —  {len(t)} samples  dt={( t[1]-t[0])*1e3:.3f} ms  "
          f"total={t[-1]:.2f} s")
    for ch in channels:
        print(f"  ch[{ch}] {freqs[ch]/1e6:.4f} MHz  "
              f"|S21| mean={amp_dB[:, ch].mean():.2f} dB  "
              f"std={amp_dB[:, ch].std():.3f} dB")

    n_ch = len(channels)
    fig, axes = plt.subplots(2, n_ch, figsize=(5 * n_ch, 6), squeeze=False)

    for col, ch in enumerate(channels):
        ax_amp   = axes[0, col]
        ax_phase = axes[1, col]

        ax_amp.plot(t, amp_dB[:, ch], color="steelblue", lw=0.8)
        ax_amp.set_ylabel("|S21| (dB)")
        ax_amp.set_title(f"{freqs[ch]/1e6:.4f} MHz")
        ax_amp.grid(True, alpha=0.4)

        ax_phase.plot(t, phase_deg[:, ch], color="tomato", lw=0.8)
        ax_phase.set_ylabel("Phase (deg)")
        ax_phase.set_xlabel("Time (s)")
        ax_phase.grid(True, alpha=0.4)

    fig.suptitle(path.name, fontsize=11)
    fig.tight_layout()

    if args.out:
        out = Path(args.out)
        fig.savefig(out, dpi=150)
        print(f"  saved → {out}")
    else:
        plt.show()


if __name__ == "__main__":
    main()
