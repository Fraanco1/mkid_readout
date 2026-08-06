"""
poll_capture.py — Software-polled I/Q capture (no AXI DMA required).

Reads demod_axi I/Q registers via GP0 once per accumulation window.
Effective sample rate = FCLK / acc_len (e.g. acc_len=12500 → 10 kHz).

Output format matches dma_readout: shape (n_samples, 2, N_TONES) int32
  data[:, 0, :] = I_result[window, channel]
  data[:, 1, :] = Q_result[window, channel]
"""

import sys, time, argparse
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parent))
from tone_control  import ToneGenerator
from demod_control import Demodulator, FCLK_HZ, N_TONES


def poll_capture(rx: Demodulator, n_samples: int) -> np.ndarray:
    """
    Capture n_samples I/Q windows by polling the demod registers.

    Timing: deadline-based loop at the accumulation rate.  The read of
    32 registers (~6 µs) is absorbed into each window period so the loop
    stays phase-locked to the hardware accumulation clock.

    Returns
    -------
    np.ndarray  shape (n_samples, 2, N_TONES)  dtype int32
    """
    dt    = rx._acc_len / FCLK_HZ   # seconds per window
    data  = np.zeros((n_samples, 2, N_TONES), dtype=np.int32)
    t_next = time.monotonic() + dt   # deadline for the first sample

    for i in range(n_samples):
        now = time.monotonic()
        if t_next > now:
            time.sleep(t_next - now)
        t_next += dt

        data[i, 0, :], data[i, 1, :] = rx.read_iq_raw()

    return data


def main():
    p = argparse.ArgumentParser(description="Software-polled I/Q capture")
    p.add_argument("--freq",      type=float, default=5.0,  metavar="MHz",
                   help="NCO frequency in MHz (default: 5)")
    p.add_argument("--acc-len",   type=int,   default=12500, metavar="N",
                   help="Accumulation length in samples (default: 12500 = 100 µs = 10 kHz)")
    p.add_argument("--n-samples", type=int,   default=1000,  metavar="N",
                   help="Number of windows to capture (default: 1000)")
    p.add_argument("--tones",     type=float, nargs="+",     metavar="MHz",
                   help="Override with multiple tone frequencies (MHz)")
    p.add_argument("--out",       type=str,   default="iq_poll.npz",
                   help="Output .npz file (default: iq_poll.npz)")
    args = p.parse_args()

    freqs   = [f * 1e6 for f in args.tones] if args.tones else [args.freq * 1e6]
    mask    = (1 << len(freqs)) - 1
    n       = args.n_samples
    dt      = args.acc_len / FCLK_HZ
    rate_hz = 1.0 / dt

    print(f"Tones    : {[f/1e6 for f in freqs]} MHz  (mask 0x{mask:04X})")
    print(f"acc_len  : {args.acc_len}  ({dt*1e6:.1f} µs per window, {rate_hz:.0f} Hz)")
    print(f"Samples  : {n}  ({n * dt * 1e3:.1f} ms total)")

    with ToneGenerator() as tx, Demodulator() as rx:
        # Configure TX
        tx.set_freqs(freqs)
        tx.enable(mask)

        # Configure RX
        rx.set_acc_len(args.acc_len)
        rx.set_freqs(freqs)
        rx.enable(mask)
        rx.stream_enable(False)    # keep DMA gate closed — not needed for polling

        # Settle for 2 windows before capturing
        rx.wait_settle(2)

        print(f"Capturing {n} samples …")
        t0   = time.monotonic()
        data = poll_capture(rx, n)
        dt_wall = time.monotonic() - t0

    print(f"Done in {dt_wall:.3f} s  (avg {dt_wall/n*1e3:.2f} ms/sample, "
          f"target {dt*1e3:.2f} ms/sample)")

    I = data[:, 0, :]
    Q = data[:, 1, :]

    # Save
    out = Path(args.out)
    np.savez(out, I=I, Q=Q, acc_len=args.acc_len, n_samples=n,
             freqs_hz=np.array(freqs))
    print(f"Saved  → {out}")

    # Per-channel summary (active channels only)
    amp = np.sqrt(I.astype(float)**2 + Q.astype(float)**2)
    any_active = False
    for ch in range(N_TONES):
        if amp[:, ch].mean() > 100:
            any_active = True
            print(f"  ch[{ch:2d}]  |A|={amp[:,ch].mean():12.0f}  "
                  f"I={I[:,ch].mean():+12.1f}  Q={Q[:,ch].mean():+12.1f}  "
                  f"φ={np.degrees(np.arctan2(Q[:,ch].mean(), I[:,ch].mean())):+7.2f}°")
    if not any_active:
        print("  (no active channels detected — check loopback cable and tone enable)")


if __name__ == "__main__":
    main()
