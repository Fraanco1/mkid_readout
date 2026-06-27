# 07 — Software Guide

All Python software lives in the `software/` directory.  Every module accesses
FPGA peripherals via `/dev/mem` and requires **root privileges**.

```
software/
├── tone_control.py     TX: set NCO frequencies, enable tones
├── demod_control.py    RX: configure demodulator, read I/Q registers
├── dma_readout.py      RX: continuous I/Q streaming via AXI DMA
└── s21.py              High-level: VNA-style S21 measurement
```

---

## tone_control.py — ToneGenerator

Controls the `tone_gen_axi` peripheral at base address `0x43C00000`.

### Class: ToneGenerator

```python
from tone_control import ToneGenerator

with ToneGenerator() as tx:
    tx.set_freq(0, 5e6)          # channel 0 at 5 MHz
    tx.set_freq(1, 10e6)         # channel 1 at 10 MHz
    tx.set_freqs([5e6, 10e6])    # equivalent shorthand
    tx.enable(0b11)              # enable channels 0 and 1
```

#### Methods

| Method | Description |
|--------|-------------|
| `set_freq(ch, freq_hz)` | Set NCO frequency for channel `ch` (0–15) |
| `set_freqs(freqs_hz)` | Set frequencies for channels 0..N-1 from a list |
| `enable(mask)` | Set tone enable bitmask (bit k = channel k) |
| `disable_all()` | Set `tone_en = 0` (silence all outputs) |
| `close()` | Release `/dev/mem` mapping |

#### Frequency calculation

Internally, frequencies are converted to 32-bit phase increment words:

```
phase_inc = round(freq_hz / 125e6 × 2³²)
```

The reverse: `freq_hz = phase_inc × 125e6 / 2³²`

---

## demod_control.py — Demodulator

Controls the `demod_axi` peripheral at base address `0x43C10000`.

This module provides two capabilities:
1. **Configuration**: set NCO frequencies, accumulation length, enable mask
2. **Register readout**: read I/Q results from the AXI-Lite registers (no DMA)

Register readout works for slow measurements (≪ 125 kHz update rate).  For
continuous data at full rate, use `dma_readout.py`.

### Class: Demodulator

```python
from demod_control import Demodulator

with Demodulator() as rx:
    rx.set_acc_len(10_000)       # 10000 samples = 80 µs per window
    rx.set_freq(0, 5e6)          # channel 0 NCO at 5 MHz
    rx.set_freqs([5e6, 10e6])    # channels 0 and 1
    rx.enable(0b11)              # enable channels 0 and 1

    # Read one I/Q snapshot (no averaging)
    I, Q = rx.read_iq_raw()      # numpy arrays, shape (16,), dtype int32

    # Read and average over 4 windows
    iq = rx.read_iq(n_avg=4)     # complex array, shape (16,)
    amplitude = np.abs(iq)
    phase = np.angle(iq, deg=True)

    # Print all register values
    rx.status()
```

#### Methods

| Method | Description |
|--------|-------------|
| `set_freq(ch, freq_hz)` | Set channel `ch` NCO frequency |
| `set_freqs(freqs_hz)` | Set multiple NCO frequencies from a list |
| `set_acc_len(n)` | Set accumulation length (1 to 1,048,575 samples) |
| `enable(mask)` | Enable channels by bitmask |
| `disable_all()` | Disable all channels |
| `wait_settle(n_windows)` | Sleep for `n_windows` accumulation periods |
| `read_iq_raw()` | Return `(I, Q)` as two int32 arrays of shape (16,) |
| `read_iq(n_avg)` | Average `n_avg` windows, return complex array of shape (16,) |
| `status()` | Print all register values, frequencies, and current I/Q |

#### About read_iq()

`read_iq(n_avg)` waits for `n_avg` complete accumulation windows by sleeping
`n_avg × acc_len / 125e6` seconds between reads.  This is approximate — the sleep
duration includes OS scheduler jitter — but is accurate enough for averaged
measurements.

**Do not use `read_iq()` for continuous high-speed capture.**  Use `dma_readout.py`.

---

## dma_readout.py — DMAReadout

Captures a configurable number of I/Q packets from the AXI DMA S2MM channel.

This module allocates a page-locked DDR buffer, programs the DMA, and waits for
the transfer to complete.  The CPU is free during the DMA transfer.

### Class: DMAReadout

```python
from dma_readout import DMAReadout

with DMAReadout(n_packets=1000) as dma:
    # Capture 1000 packets (= 1000 accumulation windows)
    data = dma.capture(n_packets=500)
    # data.shape = (500, 2, 16), dtype int32
    # data[:, 0, :] = I per (window, channel)
    # data[:, 1, :] = Q per (window, channel)

    I = data[:, 0, :]   # shape (500, 16)
    Q = data[:, 1, :]

    amplitude = np.sqrt(I.astype(float)**2 + Q.astype(float)**2)
    phase     = np.degrees(np.arctan2(Q.astype(float), I.astype(float)))
```

#### Constructor parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `n_packets` | 1000 | Maximum packets per capture (sets buffer size) |
| `base` | 0x43C20000 | DMA peripheral base address |

#### Methods

| Method | Description |
|--------|-------------|
| `capture(n_packets, timeout_s)` | Capture `n_packets` I/Q packets via DMA |
| `status()` | Print DMA register values and buffer addresses |

#### Output data layout

Each 128-byte packet from the FPGA contains 32 × int32 words:
- Words 0–15: `I_result[0..15]` (in-phase, signed 32-bit)
- Words 16–31: `Q_result[0..15]` (quadrature, signed 32-bit)

The `capture()` method returns this as a numpy array of shape `(n_packets, 2, 16)`:

```
data[t, 0, ch] = I_result[ch] at time window t
data[t, 1, ch] = Q_result[ch] at time window t
```

#### Timing

With `acc_len = 1000` (default):
- One packet every 8 µs
- 1000 packets = 8 ms total transfer time
- The DMA handles everything; `capture()` blocks for ~8 ms then returns

### CLI usage

```bash
# Capture 1000 packets and save to iq_capture.npz
sudo python dma_readout.py --n-packets 1000 --acc-len 1000 --out iq_capture.npz

# Print DMA register status
sudo python dma_readout.py --status
```

---

## s21.py — S21 measurement

Combines `ToneGenerator` and `Demodulator` to perform VNA-style S21 measurements.

S21 (scattering parameter S₂₁) quantifies transmission through a two-port network:
```
S21(f) = V_out(f) / V_in(f)   [complex ratio]
```

For an MKID resonator, |S21(f)| dips at the resonant frequency and the phase
∠S21(f) rotates by 2π around resonance.

### Calibration

Before measuring a DUT (Device Under Test, i.e., the MKID chip), a loopback
calibration removes the fixed phase offset and cable delay of the measurement system.

```bash
# Step 1: Connect loopback cable (TX OUT1 → RX IN1)
sudo python s21.py calibrate --freqs 4.0 4.1 4.2 4.3  # MHz
# Saves reference I/Q to s21_calibration.npz
```

Calibration measures `I_ref + jQ_ref` at each tone with a direct loopback.  Then,
when the DUT is inserted:

```
S21(f) = (I_dut + jQ_dut) / (I_ref + jQ_ref)
```

The division cancels:
- Fixed TX/RX phase offset (φ₀) — arises from the different initial phases of the TX and RX NCOs
- Cable delay (φ_cable = 2π·f·τ) — group delay of the cables and connectors

### Measurement commands

```bash
# Measure S21 at specific frequencies (requires calibration)
sudo python s21.py measure --freqs 4.0 4.1 4.2 4.3

# Sweep S21 over a range (160 points from 4 to 5 MHz, in groups of 16)
sudo python s21.py sweep --fstart 4.0 --fstop 5.0 --n 160

# Slow monitoring of amplitude and phase (for resonator tuning, not photon detection)
sudo python s21.py monitor --freqs 4.0 4.1 4.2 4.3 --acc-len 50000
```

### Class: MKIDReadout

```python
from s21 import MKIDReadout
import numpy as np

with MKIDReadout(acc_len=10_000) as r:
    # Set 4 tones on TX and RX simultaneously
    r.set_tones([4e6, 4.1e6, 4.2e6, 4.3e6])

    # Measure complex I+jQ (averaged over 4 windows)
    iq = r.measure_iq(n_avg=4)

    # Load calibration and compute S21
    ref = dict(np.load("s21_calibration.npz"))
    freqs, s21, amp_dB, phase_deg = r.sweep(
        np.linspace(4e6, 5e6, 160),
        n_avg=4,
        ref=ref
    )
```

### Why the monitor command is slow

The `monitor` sub-command uses `demod_control.py` register reads (not DMA), so it
is limited by Linux `time.sleep()` resolution (~100–500 µs).  It is suitable for:
- Checking that a tone is being received
- Slow thermal drift monitoring
- Verifying resonator tuning during cooldown

It is **not** suitable for photon detection, which requires uninterrupted 8 µs
time resolution — only achievable with the DMA streaming path.

---

## Common workflows

### Verify the TX is working (no board needed for code, only hardware for result)

```python
from tone_control import ToneGenerator

with ToneGenerator() as tx:
    tx.set_freqs([10e6])   # 10 MHz tone
    tx.enable(0b1)
    # Observe on oscilloscope: ~10 MHz sine on OUT1
```

### Quick ADC check (no DMA)

```python
from tone_control  import ToneGenerator
from demod_control import Demodulator
import time, numpy as np

with ToneGenerator() as tx, Demodulator() as rx:
    freq = 5e6   # 5 MHz test tone

    tx.set_freqs([freq])
    tx.enable(0b1)

    rx.set_acc_len(10_000)   # 80 µs windows for low noise
    rx.set_freqs([freq])
    rx.enable(0b1)

    time.sleep(0.01)         # let accumulators settle

    I, Q = rx.read_iq_raw()
    A = np.sqrt(float(I[0])**2 + float(Q[0])**2)
    phi = np.degrees(np.arctan2(float(Q[0]), float(I[0])))
    print(f"ch0: I={I[0]:+d}  Q={Q[0]:+d}  |A|={A:.0f}  φ={phi:.1f}°")
    # With loopback cable: |A| should be >> 0 (expect 100k–500k counts)
    # Without cable (noise only): |A| ≈ 0
```

### DMA streaming capture

```python
from tone_control  import ToneGenerator
from demod_control import Demodulator
from dma_readout   import DMAReadout
import numpy as np

freq = 5e6
acc_len = 1000   # 8 µs per window

with ToneGenerator() as tx, Demodulator() as rx, DMAReadout(n_packets=5000) as dma:
    tx.set_freqs([freq])
    tx.enable(0b1)

    rx.set_acc_len(acc_len)
    rx.set_freqs([freq])
    rx.enable(0b1)

    # Capture 5000 windows = 40 ms of data
    data = dma.capture(5000)   # blocks for ~40 ms

I = data[:, 0, 0]   # channel 0, I component, all 5000 time samples
Q = data[:, 1, 0]   # channel 0, Q component

np.savez("capture.npz", I=I, Q=Q)
print(f"Captured {len(I)} windows")
print(f"|A| mean = {np.sqrt(I.astype(float)**2 + Q.astype(float)**2).mean():.0f}")
```
