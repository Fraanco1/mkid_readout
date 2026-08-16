#!/usr/bin/env python3
"""Plot a timestream .npz produced by s21.py timestream.

Usage examples
--------------
    python plot_dma.py ts7.npz
    python plot_dma.py ts7.npz --notch 1550.3
    python plot_dma.py ts7.npz --notch 1550.3 --psd --out ts7.png
"""

import argparse
import sys
from pathlib import Path

import numpy as np
import matplotlib.pyplot as plt
from scipy.signal import iirnotch, filtfilt, welch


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
    p.add_argument("--trim", type=int, default=0, metavar="N",
                   help="Descarta las ultimas N muestras (corrupcion de cache)")
    p.add_argument("--notch", type=float, default=None, metavar="F0",
                   help="Frecuencia fundamental del espurio a notchear (Hz)")
    p.add_argument("--nharm", type=int, default=16, metavar="K",
                   help="Cantidad de armonicos a notchear (default 16)")
    p.add_argument("--q", type=float, default=50.0,
                   help="Q de cada notch (default 50)")
    p.add_argument("--psd", action="store_true",
                   help="Agrega una fila con la PSD de fase")
    return p.parse_args()


def peine(x, fs, f0, nharm, q):
    """Notchea f0 y sus armonicos. Devuelve la senal filtrada."""
    y = x.copy()
    for k in range(1, nharm + 1):
        fk = f0 * k
        if fk < fs / 2 * 0.95:
            b, a = iirnotch(fk, Q=q, fs=fs)
            y = filtfilt(b, a, y)
    return y


def main():
    args = parse_args()

    path = Path(args.file)
    if not path.exists():
        sys.exit(f"error: file not found: {path}")

    d     = np.load(path, allow_pickle=False)
    t     = d["t"]
    freqs = d["freqs"]
    s21   = d["i"] + 1j * d["q"]
    if args.trim:
        t   = t[:-args.trim]
        s21 = s21[:-args.trim]

    fs = 1.0 / (t[1] - t[0])

    # derrota cada canal para que la fase media quede en 0 y no haya wraps
    s21 = s21 * np.exp(-1j * np.angle(s21.mean(axis=0)))[None, :]

    amp_dB    = 20 * np.log10(np.abs(s21) + 1e-30)
    phase_deg = np.degrees(np.angle(s21))

    channels = args.channels if args.channels is not None else list(range(len(freqs)))

    print(f"{path.name}  —  {len(t)} samples  fs={fs:.1f} Hz  total={t[-1]:.3f} s")

    amp_f, ph_f = None, None
    if args.notch:
        amp_f = np.column_stack([peine(amp_dB[:, c], fs, args.notch, args.nharm, args.q)
                                 for c in range(amp_dB.shape[1])])
        ph_f  = np.column_stack([peine(phase_deg[:, c], fs, args.notch, args.nharm, args.q)
                                 for c in range(phase_deg.shape[1])])

    for ch in channels:
        msg = (f"  ch[{ch}] {freqs[ch]/1e6:.4f} MHz  "
               f"|S21| mean={amp_dB[:, ch].mean():.2f} dB  "
               f"std={amp_dB[:, ch].std():.4f} dB  "
               f"phase rms={phase_deg[:, ch].std():.4f} deg")
        if args.notch:
            msg += (f"\n           notcheado: std={amp_f[:, ch].std():.4f} dB  "
                    f"phase rms={ph_f[:, ch].std():.4f} deg")
        print(msg)

    n_row = 3 if args.psd else 2
    n_ch  = len(channels)
    fig, axes = plt.subplots(n_row, n_ch, figsize=(6 * n_ch, 3 * n_row), squeeze=False)

    for col, ch in enumerate(channels):
        ax_a, ax_p = axes[0, col], axes[1, col]

        '''ax_a.plot(t, amp_dB[:, ch], color="steelblue", lw=0.6,
                  alpha=0.4 if args.notch else 1.0,
                  label="crudo" if args.notch else None)
        '''
        if args.notch:
            ax_a.plot(t, amp_f[:, ch], color="navy", lw=0.8, label="notcheado")
            ax_a.legend(fontsize=8)
        ax_a.set(ylabel="|S21| (dB)", title=f"{freqs[ch]/1e6:.4f} MHz")
        ax_a.grid(True, alpha=0.4)

        ax_p.plot(t, phase_deg[:, ch], color="tomato", lw=0.6,
                  alpha=0.4 if args.notch else 1.0,
                  label="crudo" if args.notch else None)
        if args.notch:
            ax_p.plot(t, ph_f[:, ch], color="darkred", lw=0.8, label="notcheado")
            ax_p.legend(fontsize=8)
        ax_p.set(ylabel="Phase (deg)", xlabel="Time (s)")
        ax_p.grid(True, alpha=0.4)

        if args.psd:
            ax_s = axes[2, col]
            nper = min(len(t), 1 << int(np.log2(len(t) / 4)))
            f, P = welch(phase_deg[:, ch], fs, nperseg=nper)
            ax_s.semilogy(f, P, color="tomato", lw=0.6, alpha=0.5, label="crudo")
            if args.notch:
                f2, P2 = welch(ph_f[:, ch], fs, nperseg=nper)
                ax_s.semilogy(f2, P2, color="darkred", lw=0.8, label="notcheado")
            ax_s.set(xlabel="Hz", ylabel="deg$^2$/Hz", xlim=(0, fs / 2))
            ax_s.grid(True, alpha=0.4); ax_s.legend(fontsize=8)

    fig.suptitle(path.name, fontsize=11)
    fig.tight_layout()

    if args.out:
        fig.savefig(Path(args.out), dpi=150)
        print(f"  saved → {args.out}")
    else:
        plt.show()


if __name__ == "__main__":
    main()