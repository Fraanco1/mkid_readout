"""Step 4: DMA streaming test.  Run on the RedPitaya as root."""

import sys, time
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))

from tone_control  import ToneGenerator
from demod_control import Demodulator
from dma_readout   import DMAReadout

freq    = 5e6     # Hz — must be looped back: OUT1 → IN1, OUT2 → IN2
acc_len = 1000    # 8 µs per window at 125 MHz
n_pkt   = 100     # packets to capture

with ToneGenerator() as tx, Demodulator() as rx, DMAReadout(n_packets=n_pkt) as dma:

    # 1. Ensure the AXI-Stream gate is closed before touching the DMA
    rx.stream_enable(False)

    # 2. Configure tone generator and demodulator
    tx.set_freqs([freq])
    tx.enable(0b1)

    rx.set_acc_len(acc_len)
    rx.set_freqs([freq])
    rx.enable(0b1)

    # 3. Arm DMA: reset → RS=1 → DA → LENGTH  (gate is still closed)
    print("Arming DMA...")
    dma.arm(n_pkt)
    dma.status()

    # 4. Open the stream gate — data now flows into the armed DMA
    print("Enabling stream...")
    rx.stream_enable(True)

    # 5. Wait for transfer complete
    t_est = n_pkt * acc_len / 125e6
    print(f"Waiting for {n_pkt} packets (~{t_est * 1e3:.1f} ms)...")
    try:
        t0   = time.monotonic()
        data = dma.wait(timeout_s=t_est * 3 + 5)
        dt   = time.monotonic() - t0
        print(f"Capture OK in {dt * 1e3:.1f} ms")
    except TimeoutError as e:
        print(f"TIMEOUT: {e}")
        dma.status()
        rx.stream_enable(False)
        sys.exit(1)
    finally:
        rx.stream_enable(False)

    # 6. Print per-channel summary
    import numpy as np
    I = data[:, 0, :]   # (n_pkt, 16) int32
    Q = data[:, 1, :]
    amp = np.sqrt(I.astype(float)**2 + Q.astype(float)**2)
    for ch in range(16):
        if amp[:, ch].mean() > 100:
            print(f"  ch[{ch:2d}]  |A| mean={amp[:, ch].mean():12.0f}  "
                  f"I_mean={I[:, ch].mean():+12.1f}  Q_mean={Q[:, ch].mean():+12.1f}")
