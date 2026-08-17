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

# Plot I vs Q:
    python plot_npz.py s21_sweep.npz --ivsq

# Save I vs Q figure:
    python plot_npz.py s21_sweep.npz --ivsq --out iq.png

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

    p.add_argument(
        "file",
        help=".npz produced by s21.py sweep"
    )

    p.add_argument(
        "--lo-mhz",
        type=float,
        default=0.0,
        metavar="MHz",
        help="LO frequency in MHz; adds to IF to get RF axis (default: 0)"
    )

    p.add_argument(
        "--resonances",
        nargs="+",
        type=float,
        default=[],
        metavar="MHz",
        help="Expected resonance RF frequencies to mark with dashed lines"
    )

    p.add_argument(
        "--smooth",
        type=int,
        default=1,
        metavar="N",
        help="Median filter kernel size (odd integer; 1 = off, default: 1)"
    )

    p.add_argument(
        "--ivsq",
        action="store_true",
        help="Plot I vs Q instead of the frequency-domain S21 plot"
    )
    p.add_argument(
        "--ivsq-start",
        type=float,
        default=None,
        metavar="MHz",
        help="Frecuencia inicial para el gráfico I vs Q"
    )

    p.add_argument(
        "--ivsq-stop",
        type=float,
        default=None,
        metavar="MHz",
        help="Frecuencia final para el gráfico I vs Q"
    )
    p.add_argument(
        "--out",
        type=str,
        default=None,
        metavar="FILE",
        help="Save figure to FILE instead of displaying"
    )

    return p.parse_args()


def main():
    args = parse_args()

    path = Path(args.file)
    if not path.exists():
        sys.exit(f"error: file not found: {path}")

    d = np.load(path, allow_pickle=False)

    freqs_hz = d["freqs"]
    i = d["i"]
    q = d["q"]

    # Construcción de S21 complejo
    s21 = i + 1j * q

    # Normalización igual a la original
    s21 = s21 / s21[np.argmax(np.abs(s21))]

    # ---------------------------------------------------------
    # Modo I vs Q
    # ---------------------------------------------------------
    if args.ivsq:

        f_mhz = freqs_hz / 1e6 + args.lo_mhz

        # Si se especificó rango, seleccionar solamente esos puntos
        if args.ivsq_start is not None or args.ivsq_stop is not None:

            f_start = (
                args.ivsq_start
                if args.ivsq_start is not None
                else f_mhz.min()
            )

            f_stop = (
                args.ivsq_stop
                if args.ivsq_stop is not None
                else f_mhz.max()
            )

            mask = (f_mhz >= f_start) & (f_mhz <= f_stop)

            if not np.any(mask):
                sys.exit(
                    f"error: no hay puntos entre "
                    f"{f_start} y {f_stop} MHz"
                )

            s21_plot = s21[mask]
            f_plot = f_mhz[mask]

        else:
            s21_plot = s21
            f_plot = f_mhz

        i_norm = np.real(s21_plot)
        q_norm = np.imag(s21_plot)

        fig, ax = plt.subplots(figsize=(7, 7))

        ax.scatter(
            i_norm,
            q_norm,
            s=10
        )

        ax.set_xlabel("I")
        ax.set_ylabel("Q")

        title = f"I vs Q — {path.name}"

        if args.ivsq_start is not None or args.ivsq_stop is not None:
            title += (
                f"\n{f_plot[0]:.4f} – {f_plot[-1]:.4f} MHz"
            )

        ax.set_title(title)

        ax.set_aspect("equal", adjustable="box")
        ax.grid(True, alpha=0.4)

        print(f"{path.name} — {len(s21_plot)} points")
        print(
            f"  frequency range : "
            f"{f_plot[0]:.4f} – {f_plot[-1]:.4f} MHz"
        )

        fig.tight_layout()

        if args.out:
            out = Path(args.out)
            fig.savefig(out, dpi=150)
            print(f"  saved : {out}")
        else:
            plt.show()

        return

    # ---------------------------------------------------------
    # Modo original: |S21| y fase
    # ---------------------------------------------------------

    amp_dB = 20 * np.log10(np.abs(s21) + 1e-30)
    phase_deg = np.degrees(np.angle(s21))

    f_mhz = freqs_hz / 1e6 + args.lo_mhz
    xlabel = (
        "RF frequency (MHz)"
        if args.lo_mhz
        else "IF frequency (MHz)"
    )

    k = args.smooth

    if k > 1:
        if k % 2 == 0:
            k += 1

        amp_smooth = medfilt(
            amp_dB,
            kernel_size=k
        )

        phase_smooth = medfilt(
            phase_deg,
            kernel_size=k
        )
    else:
        amp_smooth = amp_dB
        phase_smooth = phase_deg

    fig, (ax1, ax2) = plt.subplots(
        2,
        1,
        sharex=True,
        figsize=(10, 6)
    )

    if k > 1:
        ax1.plot(
            f_mhz,
            amp_dB,
            color="steelblue",
            alpha=0.25,
            lw=0.7,
            label="raw"
        )

        ax2.plot(
            f_mhz,
            phase_deg,
            color="tomato",
            alpha=0.25,
            lw=0.7
        )

    ax1.plot(
        f_mhz,
        amp_smooth,
        color="steelblue",
        lw=1.5,
        label=f"median-{k}" if k > 1 else "|S21|"
    )

    ax2.plot(
        f_mhz,
        phase_smooth,
        color="tomato",
        lw=1.5
    )

    for fr in args.resonances:
        ax1.axvline(
            fr,
            color="black",
            ls="--",
            lw=1.0,
            label=f"{fr} MHz"
        )

        ax2.axvline(
            fr,
            color="black",
            ls="--",
            lw=1.0
        )

    ax1.set_ylabel("|S21| (dB)")
    ax1.grid(True, alpha=0.4)

    if args.resonances or k > 1:
        ax1.legend(
            loc="upper right",
            fontsize=8
        )

    ax2.set_ylabel("Phase (deg)")
    ax2.set_xlabel(xlabel)
    ax2.grid(True, alpha=0.4)

    idx = np.argmin(amp_dB)
    f_min = f_mhz[idx]

    print(
        f"{path.name}  —  {len(freqs_hz)} points"
    )

    print(
        f"  freq range : "
        f"{f_mhz[0]:.4f} – {f_mhz[-1]:.4f} MHz"
    )

    print(
        f"  |S21| min  : "
        f"{amp_dB[idx]:.2f} dB  at {f_min:.4f} MHz"
    )

    title = path.name

    if args.lo_mhz:
        title += (
            f"   (LO = {args.lo_mhz:.3f} MHz)"
        )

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