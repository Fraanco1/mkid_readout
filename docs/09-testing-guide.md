# 09 — Testing Guide

This document describes how to test each stage of the signal chain, from the
simplest hardware test to full end-to-end operation.

---

## Hardware setup

### Required equipment

- RedPitaya STEMlab 125-14
- 1× SMA cable (for loopback: OUT1 → IN1)
- Ethernet cable (or WiFi) to your workstation
- Optionally: oscilloscope or spectrum analyzer to verify analog signals

### Normal operation connection (IQ mixer)

In normal operation, the MMIQ-0416LS IQ mixer sits between the RedPitaya and the
MKID array:

```
RedPitaya OUT1 (I) ──► IQ mixer I-port ──► RF ──► MKID array
RedPitaya OUT2 (Q) ──► IQ mixer Q-port         ◄── transmitted RF
RedPitaya IN1  (I) ◄── IQ mixer I-port ◄──────────────────────
RedPitaya IN2  (Q) ◄── IQ mixer Q-port
```

### Loopback connection (for bench testing without the mixer)

For software tests without the IQ mixer, connect two SMA cables:
- **OUT1 → IN1** (I channel loopback)
- **OUT2 → IN2** (Q channel loopback)

```
RedPitaya front panel:
  ┌──────────────────────────────┐
  │  [OUT1] ──cable── [IN1]      │
  │  [OUT2] ──cable── [IN2]      │
  └──────────────────────────────┘
```

With both cables connected, `adc_i` receives the cosine sum (from OUT1) and `adc_q`
receives the sine sum (from OUT2), exactly as the IQ mixer would provide in real
operation.  This is the most faithful bench test of the full signal chain.

---

## Step 0: Program the FPGA

All tests require the bitstream to be loaded:

```bash
ssh root@<redpitaya-ip>
cat /root/mkid_bd_wrapper.bit > /dev/xdevcfg
```

If the FPGA is not programmed, all register reads return `0xFFFFFFFF` or hang.

---

## Step 1: Test the TX output (analog verification)

**Goal**: verify that the DAC produces a tone on OUT1.

**With an oscilloscope**:
```bash
ssh root@<redpitaya-ip>
python3 << 'EOF'
from tone_control import ToneGenerator
with ToneGenerator() as tx:
    tx.set_freqs([1e6])   # 1 MHz
    tx.enable(0b1)
    input("Press Enter to stop...")
EOF
```

Expected: ~1 MHz sine wave on OUT1, amplitude ~0.5–1 Vpp.

**Without an oscilloscope** (software only):
- If the TX were broken, all subsequent RX tests would also fail, so a passing RX test
  implicitly validates the TX.

---

## Step 2: Test the ADC without DMA (register readout)

**Goal**: verify the ADC is receiving the TX signal and the demodulator accumulator
is producing non-zero I/Q values.

**Script**:
```python
from tone_control  import ToneGenerator
from demod_control import Demodulator
import time, numpy as np

freq    = 5e6     # 5 MHz test tone
acc_len = 10_000  # 80 µs per window — slow enough to read without DMA

with ToneGenerator() as tx, Demodulator() as rx:
    # Configure TX
    tx.set_freqs([freq])
    tx.enable(0b1)

    # Configure RX (same frequency)
    rx.set_acc_len(acc_len)
    rx.set_freqs([freq])
    rx.enable(0b1)

    # Wait for two accumulation windows to settle
    time.sleep(2 * acc_len / 125e6)

    # Read results
    I, Q = rx.read_iq_raw()
    A = np.sqrt(float(I[0])**2 + float(Q[0])**2)
    phi = np.degrees(np.arctan2(float(Q[0]), float(I[0])))

    print(f"Channel 0:")
    print(f"  I = {I[0]:+12d}")
    print(f"  Q = {Q[0]:+12d}")
    print(f"  |A| = {A:12.0f}")
    print(f"  φ   = {phi:+.1f}°")
```

**Expected results** (with loopback cable):
- `|A|` should be **100,000 – 600,000** (depends on cable loss and impedance matching)
- `φ` will be some fixed angle (depends on NCO initial phases) — it should be stable
  across repeated reads

**If |A| ≈ 0**:
- Check that the loopback cable is connected
- Check that the bitstream is loaded (`cat /dev/xdevcfg` should not error)
- Try a different frequency
- Check `rx.status()` to verify registers are set correctly

**If |A| fluctuates wildly**:
- The TX and RX NCOs may be at slightly different frequencies (check `set_freq` arguments)
- There may be a timing issue in the block design

---

## Step 3: Test multiple channels simultaneously

**Goal**: verify all 16 channels can be configured and read independently.

```python
from tone_control  import ToneGenerator
from demod_control import Demodulator
import time, numpy as np

freqs   = [1e6 * (k + 1) for k in range(16)]  # 1, 2, ..., 16 MHz
acc_len = 10_000

with ToneGenerator() as tx, Demodulator() as rx:
    tx.set_freqs(freqs)
    tx.enable(0xFFFF)       # all 16 channels

    rx.set_acc_len(acc_len)
    rx.set_freqs(freqs)
    rx.enable(0xFFFF)

    time.sleep(2 * acc_len / 125e6)
    rx.status()             # prints all 16 channels
```

**Expected**: all enabled channels should show non-zero `|A|`.  The amplitude will
be lower than in Step 2 (roughly 1/16th, since the DAC power is shared among 16 tones).

---

## Step 4: Test the DMA streaming

**Goal**: verify the AXI DMA correctly transfers I/Q packets to DDR.

```python
from tone_control  import ToneGenerator
from demod_control import Demodulator
from dma_readout   import DMAReadout
import numpy as np, time

freq    = 5e6
acc_len = 1000   # 8 µs per window
n_pkt   = 1000

with ToneGenerator() as tx, Demodulator() as rx, DMAReadout(n_packets=n_pkt) as dma:
    tx.set_freqs([freq])
    tx.enable(0b1)

    rx.set_acc_len(acc_len)
    rx.set_freqs([freq])
    rx.enable(0b1)

    time.sleep(2 * acc_len / 125e6)   # let accumulators flush

    # Required capture sequence (order matters to avoid AXI bus lockup)
    rx.stream_enable(False)
    rx.set_n_pkt(n_pkt)
    dma.arm(n_pkt)
    rx.stream_enable(True)
    try:
        print(f"Capturing {n_pkt} packets via DMA...")
        data = dma.wait(timeout_s=10.0)
    finally:
        rx.stream_enable(False)

    I = data[:, 0, 0].astype(float)
    Q = data[:, 1, 0].astype(float)
    A = np.sqrt(I**2 + Q**2)
    phi = np.degrees(np.arctan2(Q, I))

    print(f"\nChannel 0 statistics over {n_pkt} windows:")
    print(f"  |A| mean = {A.mean():.0f}  std = {A.std():.0f}")
    print(f"  φ   mean = {phi.mean():.1f}°  std = {phi.std():.2f}°")
    print(f"\nFirst 5 packets:")
    for t in range(5):
        print(f"  t={t}: I={data[t,0,0]:+10d}  Q={data[t,1,0]:+10d}")
```

**Expected results**:
- `|A| mean`: same order of magnitude as Step 2 (100k–600k)
- `|A| std`: should be < 1% of the mean (thermal noise limited)
- `φ std`: should be < 0.1° (phase noise limited)
- First 5 packets: all should have similar |A|, stable phase

**If DMA times out**:
- Check that `demod_axi` is enabled (`rx.enable(...)` was called)
- Check `dma.status()` to see DMA register state
- Verify the bitstream includes the DMA (`0x43C20000` should read back valid registers)

**If all I/Q values are zero**:
- The DMA buffer may not be filled — check `S2MM_DMASR` for error bits
- Verify the AXI Stream connection from `demod_axi_0/M_AXIS` to `axi_dma_0/S_AXIS_S2MM`
  in the block design

---

## Step 5: S21 loopback calibration and measurement

**Goal**: perform a full VNA-style S21 calibration and measurement.

```bash
# With loopback cable still connected:
sudo python3 s21.py calibrate --freqs 1 2 3 4 5 6 7 8  # 1–8 MHz

# Remove loopback, connect your DUT (or keep loopback for sanity check):
sudo python3 s21.py measure --freqs 1 2 3 4 5 6 7 8
# With loopback: |S21| should be ≈ 0 dB (within ±1 dB) for all frequencies
# Phase should be ≈ 0° for all frequencies
```

**Sweep example**:
```bash
sudo python3 s21.py sweep --fstart 1.0 --fstop 10.0 --n 144 --out sweep.npz

# Copy sweep.npz to your workstation, then plot with:
python3 plot/plot_npz.py sweep.npz --out sweep.png
```

**Expected with loopback**: flat |S21| ≈ 0 dB, flat phase ≈ 0° across the band.

**Expected with an MKID resonator**: a dip in |S21| at the resonant frequency, with a
characteristic 360° phase rotation (or 180° for a notch resonator) centered on the dip.

---

## Step 6: S21 timestream (gapless DMA time series)

**Goal**: capture a continuous, gapless time series of S21 at fixed frequencies.

The `timestream` subcommand captures all samples in a single DMA transfer — no
gaps between samples.  Use this to track resonator dynamics over time.

```bash
# Capture 2000 samples at two frequencies, acc_len=1000 (dt = 8 µs)
# Total capture: 2000 × 8 µs = 16 ms
sudo python3 s21.py timestream --freqs 4.0 4.1 --n-samples 2000 \
    --acc-len 1000 --out timestream.npz

# Copy to workstation and plot
python3 plot/plot_dma.py timestream.npz
```

**If the DMA allocation fails** (`RuntimeError: No N-page contiguous physical region`):
```bash
sync && echo 3 > /proc/sys/vm/drop_caches
```
Then retry.  The pool is limited to ~128 KB by default; reduce `--n-samples` if
defragmentation does not help.

**Expected with loopback**: amplitude ≈ 0 dB (flat), phase ≈ 0° (stable).
There will be a slow IQ phasor rotation (~0.1–1 Hz) from TX/RX NCO frequency
mismatch if the tones are not perfectly on-grid.

---

## Troubleshooting checklist

| Symptom | Likely cause | Check |
|---------|-------------|-------|
| All registers read 0xFFFFFFFF | FPGA not programmed | `cat bitstream.bit > /dev/xdevcfg` |
| `|A|` ≈ 0 at all frequencies | No loopback cable, or TX disabled | Cable connected? `tx.enable(mask)` called? |
| `|A|` fluctuates | Frequency mismatch TX≠RX | `tx.set_freqs` and `rx.set_freqs` same value? |
| DMA timeout | DMA not receiving stream | `rx.enable()` called? `dma.status()` for DMASR |
| DMA data all zeros | Physical address wrong | Run as root? MAP_LOCKED succeeded? |
| `RuntimeError: No N-page contiguous region` | Fragmented DDR | `sync && echo 3 > /proc/sys/vm/drop_caches` |
| S21 not flat | Cable reflections or impedance mismatch | Recalibrate; check SMA connector torque |
| Vivado timing failure | RTL path too slow | See `report_timing_summary` in build |
