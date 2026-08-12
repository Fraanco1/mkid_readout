# 07 — Software Guide

All Python software lives in the `software/` directory.  Every module accesses
FPGA peripherals via `/dev/mem` and requires **root privileges**.

```
software/
├── tone_control.py     TX: set NCO frequencies, enable tones
├── demod_control.py    RX: configure demodulator, read I/Q registers
├── dma_readout.py      RX: continuous I/Q streaming via AXI DMA
├── s21.py              High-level: VNA-style S21 measurement
└── plot/
    ├── plot_npz.py     Plot S21 sweep .npz files (amp + phase vs. frequency)
    └── plot_dma.py     Plot S21 timestream .npz files (amp + phase vs. time)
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

    # DMA stream gate (used by dma_readout internally)
    rx.stream_enable(True)       # open gate: TVALID enabled
    rx.stream_enable(False)      # close gate: TVALID=0, in-flight packet aborted

    # Number of packets before TLAST (used by dma_readout internally)
    rx.set_n_pkt(1000)           # TLAST fires only at end of 1000th packet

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
| `stream_enable(en)` | Open (`True`) or close (`False`) the AXI-Stream gate |
| `set_n_pkt(n)` | Set packets per DMA transfer before TLAST (1–65535) |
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

This module allocates a page-locked, physically-contiguous DDR buffer, programs
the DMA, and waits for the transfer to complete.  The CPU is free during the DMA
transfer.

### Class: DMAReadout

```python
from dma_readout   import DMAReadout
from demod_control import Demodulator

with DMAReadout(n_packets=1000) as dma, Demodulator() as rx:
    # Required sequence — must follow this order to avoid AXI bus lockup:
    rx.stream_enable(False)      # 1. close stream gate (hold TVALID=0)
    rx.set_n_pkt(500)            # 2. tell RTL how many packets before TLAST
    dma.arm(500)                 # 3. reset DMA, write RS=1 + DA + LENGTH
    rx.stream_enable(True)       # 4. open gate — data now flows into armed DMA
    data = dma.wait(timeout_s=5) # 5. poll DMASR.Idle; returns when done
    rx.stream_enable(False)      # 6. close gate between captures

    # data.shape = (500, 2, 16), dtype int32
    I = data[:, 0, :]   # shape (500, 16) — I per (window, channel)
    Q = data[:, 1, :]   # shape (500, 16) — Q per (window, channel)

    amplitude = np.sqrt(I.astype(float)**2 + Q.astype(float)**2)
    phase     = np.degrees(np.arctan2(Q.astype(float), I.astype(float)))
```

#### Constructor parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `n_packets` | 1000 | Maximum packets per capture (sets buffer size at construction) |
| `base` | 0x43C20000 | DMA peripheral base address |

#### Methods

| Method | Description |
|--------|-------------|
| `arm(n_packets, timeout_s)` | Reset DMA and arm for `n_packets` packets |
| `wait(timeout_s)` | Poll `DMASR.Idle` until done; return data array |
| `status()` | Print DMA register values and buffer addresses |

#### Output data layout

Each 128-byte packet from the FPGA contains 32 × int32 words:
- Words 0–15: `I_result[0..15]` (in-phase, signed 32-bit)
- Words 16–31: `Q_result[0..15]` (quadrature, signed 32-bit)

`wait()` returns a numpy array of shape `(n_packets, 2, 16)`:

```
data[t, 0, ch] = I_result[ch] at time window t
data[t, 1, ch] = Q_result[ch] at time window t
```

#### Timing

With `acc_len = 1000`:
- One packet every 8 µs
- 1000 packets → 8 ms total transfer time
- `wait()` polls at 100 µs intervals; CPU overhead is negligible

#### Why arm() + wait() instead of a single capture()?

The DMA must be armed **before** data flows.  `arm()` resets the DMA and writes
the destination address; `wait()` blocks until the transfer finishes.  Splitting
the two steps forces the caller to open the stream gate in between — the only safe
point to do so.

### CLI usage

```bash
# Capture 1000 packets, set demod, save to iq_capture.npz
sudo python3 dma_readout.py --n-packets 1000 --acc-len 1000 \
    --freqs 5 10 15 --out iq_capture.npz

# Capture without reconfiguring the demod (uses current register values)
sudo python3 dma_readout.py --n-packets 500 --out iq_500.npz

# Load and print a previously saved file (full per-packet table)
sudo python3 dma_readout.py --load iq_capture.npz

# Print DMA and demod register status
sudo python3 dma_readout.py --status
```

#### CLI arguments

| Argument | Description |
|----------|-------------|
| `--n-packets N` | Number of packets to capture (default: 1000) |
| `--acc-len N` | Set demod accumulation length before capture |
| `--freqs MHz...` | Set demod NCO frequencies (MHz) before capture |
| `--mask 0xHHHH` | Override tone enable bitmask (default: all supplied freqs) |
| `--out FILE` | Output `.npz` filename (default: `iq_capture.npz`) |
| `--load FILE` | Load and display a saved `.npz` file; exit without capturing |
| `--status` | Print DMA and demod register state; exit without capturing |

The `.npz` file contains arrays `I` and `Q` (shape `(n_packets, 16)`, dtype
`int32`) plus scalars `acc_len` and `n_packets`.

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
# Calibrate (loopback cable must be connected: TX OUT1/OUT2 → RX IN1/IN2)
sudo python s21.py calibrate --freqs 4.0 4.1 4.2 4.3  # MHz

# Measure S21 at specific frequencies (print to terminal)
sudo python s21.py measure --freqs 4.0 4.1 4.2 4.3

# Measure and save to a .npz file
sudo python s21.py measure --freqs 4.0 4.1 4.2 4.3 --out measure.npz

# Sweep S21 over a frequency range (one tone at a time, saves automatically)
# Each point sends only one tone to the DUT — the DUT sees a single-tone signal.
sudo python s21.py sweep --fstart 4.0 --fstop 5.0 --n 160 --out sweep.npz

# Capture a time series (S21 vs time) at fixed frequencies via DMA
# All n_samples are captured in a single, gapless DMA transfer.
sudo python s21.py timestream --freqs 4.0 4.1 --n-samples 5000 \
    --acc-len 1000 --out timestream.npz

# Slow real-time monitoring (for resonator tuning or thermal checks, not photon detection)
sudo python s21.py monitor --freqs 4.0 4.1 4.2 4.3 --acc-len 50000
```

#### `timestream` — continuous gapless DMA time series

The `timestream` subcommand captures S21 at fixed frequencies over time using
**scatter-gather DMA** (SG-DMA).  Instead of one giant contiguous buffer (which
fails on fragmented DDR), SG-DMA chains many small independently-allocated buffers.
The DMA engine fills them sequentially with no gap between buffers.

> **Bitstream requirement**: `timestream` requires the SG-capable bitstream
> (`c_include_sg=1` in the AXI DMA IP).  Rebuild with `scripts/create_bd.tcl`
> and `scripts/build_bitstream.tcl`.

| Parameter | Default | Description |
|-----------|---------|-------------|
| `--freqs MHz...` | required | Frequencies to monitor (up to 16) |
| `--n-samples N` | 10000 | Total time samples to capture |
| `--acc-len N` | 10000 | Accumulation length (sets sample rate: dt = acc_len / 125 MHz) |
| `--pkts-per-buf N` | 1024 | Packets per DMA buffer = TLAST period (128 KiB per buffer) |
| `--out FILE` | `s21_timestream.npz` | Output filename |

**Sample rate and capture length**:

```
dt (s/sample) = acc_len / 125e6
t_total (s)   = n_samples × dt
n_buffers     = ceil(n_samples / pkts_per_buf)
mem_total     = n_buffers × pkts_per_buf × 128 B  (spread across n_buffers small allocs)
```

| acc_len | dt | f_s | 10 s capture | n_buffers (pkts_per_buf=1024) |
|---------|----|-----|--------------|-------------------------------|
| 1 000 | 8 µs | 125 kHz | 1,250,000 pkts | 1 221 |
| 10 000 | 80 µs | 12.5 kHz | 125,000 pkts | 123 |
| 100 000 | 0.8 ms | 1.25 kHz | 12,500 pkts | 13 |

**How scatter-gather avoids the contiguous-memory limit**:

Each DMA buffer is 1024 × 128 = 128 KB, allocated independently.  Even a
heavily fragmented DDR system can provide many 128 KB contiguous regions.
The SG engine reads a descriptor ring (stored in a ~78 KB contiguous region)
and fills each buffer in sequence, with zero gap between them.

**Output `.npz` arrays**:

| Array | Shape | Description |
|-------|-------|-------------|
| `t` | (n_samples,) | Time axis (s) |
| `freqs` | (n_freqs,) | Tone frequencies (Hz) |
| `s21` | (n_samples, n_freqs) | Complex S21 |
| `amp_dB` | (n_samples, n_freqs) | \|S21\| in dB |
| `phase_deg` | (n_samples, n_freqs) | ∠S21 in degrees |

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

## dma_sg_readout.py — DMAScatterGather

Continuous, gapless I/Q streaming via AXI DMA scatter-gather mode.  Requires
the SG-capable bitstream (`c_include_sg=1`).

### How scatter-gather DMA works

The AXI DMA SG engine maintains a linked list of **buffer descriptors** (BDs)
stored in DDR.  Each BD points to a data buffer and a next-BD address.  The DMA
reads each BD, fills its data buffer, marks the BD complete, and moves to the
next one — all without CPU intervention between buffers.

```
BD[0] ──► data_buf[0] (128 KiB)     \
BD[1] ──► data_buf[1] (128 KiB)      ├── each BD/buffer allocated independently
…                                     │   (no giant contiguous region needed)
BD[N] ──► data_buf[N] (128 KiB)     /
```

The FPGA serializer (`demod_axi`) generates TLAST every `n_pkt` packets (set via
`rx.set_n_pkt(pkts_per_buf)`).  Each TLAST completes one BD and triggers the SG
engine to move to the next BD.  The stream never pauses between BDs.

### Class: DMAScatterGather

```python
from dma_sg_readout import DMAScatterGather
from demod_control  import Demodulator
import math, time

freq         = 5e6
acc_len      = 1000     # 8 µs per sample
n_samples    = 1_250_000  # 10 seconds
pkts_per_buf = 1024
n_buffers    = math.ceil(n_samples / pkts_per_buf)

with DMAScatterGather(n_buffers, pkts_per_buf) as sg, Demodulator() as rx:
    rx.set_acc_len(acc_len)
    rx.set_freqs([freq]); rx.enable(0b1)

    # Required sequence
    rx.stream_enable(False)
    rx.set_n_pkt(pkts_per_buf)   # TLAST period = pkts_per_buf packets
    sg.arm()                      # reset DMA, configure CURDESC/TAILDESC
    rx.stream_enable(True)        # data flows continuously into descriptor chain
    data = sg.wait(timeout_s=15)  # blocks until all BDs complete
    rx.stream_enable(False)

# data.shape = (n_buffers × pkts_per_buf, 2, 16)
I = data[:n_samples, 0, 0]   # channel 0, I component, all time samples
Q = data[:n_samples, 1, 0]
```

#### Constructor parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `n_buffers` | — | Number of DMA buffers to chain |
| `pkts_per_buf` | 1024 | Packets per buffer; must match `rx.set_n_pkt()` |
| `base` | 0x43C20000 | DMA peripheral base address |

#### Methods

| Method | Description |
|--------|-------------|
| `arm()` | Reset DMA and configure CURDESC/TAILDESC; stream gate must be 0 |
| `wait(timeout_s)` | Poll last BD STATUS.Cmplt; return concatenated data array |
| `status()` | Print SG register values and BD completion count |

### Hardware path

```
demod_axi   m_axis  ──►  axi_dma_0 S_AXIS_S2MM  ──►  (data)  M_AXI_S2MM  ──►  acp_smc  ──►  PS7 ACP  ──►  DDR
                                                       (descs) M_AXI_SG    ──►  sg_smc   ──►  PS7 HP0  ──►  DDR
```

M_AXI_S2MM (data write): through ACP, cache-coherent, as before.
M_AXI_SG (descriptor read/write): through HP0, non-cached; CPU writes
descriptors via `/dev/mem` with `O_SYNC` (strongly-ordered, bypasses CPU cache).

---

## plot/ — visualization scripts

Two stand-alone scripts in `software/plot/` visualize the `.npz` files produced
by `s21.py`.  They run on any machine with matplotlib (not just the RedPitaya).

### plot_npz.py — S21 sweep

Plots amplitude and phase vs. frequency for `.npz` files from `s21.py sweep`
or `s21.py measure --out`.

```bash
# Basic plot (IF frequency axis)
python plot_npz.py s21_sweep.npz

# Convert to RF axis with LO at 5080 MHz
python plot_npz.py s21_sweep.npz --lo-mhz 5080

# Mark resonances and apply median smoothing
python plot_npz.py s21_sweep.npz --lo-mhz 5080 \
    --resonances 5082.23 5084.89 --smooth 11

# Save instead of displaying
python plot_npz.py s21_sweep.npz --out sweep.png
```

| Argument | Description |
|----------|-------------|
| `file` | `.npz` from `sweep` or `measure --out` |
| `--lo-mhz MHz` | Add LO offset to convert IF→RF axis |
| `--resonances MHz...` | Vertical dashed lines at expected resonances |
| `--smooth N` | Median filter kernel (odd integer; 1 = off) |
| `--out FILE` | Save figure to file instead of displaying |

### plot_dma.py — S21 timestream

Plots amplitude and phase vs. time for `.npz` files from `s21.py timestream`.

```bash
# Plot all frequency channels
python plot_dma.py s21_timestream.npz

# Plot only channels 0 and 1
python plot_dma.py s21_timestream.npz --channels 0 1

# Save figure
python plot_dma.py s21_timestream.npz --out timestream.png
```

| Argument | Description |
|----------|-------------|
| `file` | `.npz` from `timestream` |
| `--channels N...` | Frequency indices to plot (default: all) |
| `--out FILE` | Save figure to file instead of displaying |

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
import numpy as np, time

freq    = 5e6
acc_len = 1000   # 8 µs per window
n_pkt   = 5000   # 40 ms of data

with ToneGenerator() as tx, Demodulator() as rx, DMAReadout(n_packets=n_pkt) as dma:
    tx.set_freqs([freq])
    tx.enable(0b1)

    rx.set_acc_len(acc_len)
    rx.set_freqs([freq])
    rx.enable(0b1)

    # Required capture sequence
    rx.stream_enable(False)
    rx.set_n_pkt(n_pkt)
    dma.arm(n_pkt)
    rx.stream_enable(True)
    try:
        data = dma.wait(timeout_s=n_pkt * acc_len / 125e6 * 3 + 5)
    finally:
        rx.stream_enable(False)

I = data[:, 0, 0]   # channel 0, I component, all 5000 time samples
Q = data[:, 1, 0]   # channel 0, Q component

np.savez("capture.npz", I=I, Q=Q, acc_len=acc_len, n_packets=n_pkt)
print(f"Captured {len(I)} windows  "
      f"|A| mean = {np.sqrt(I.astype(float)**2 + Q.astype(float)**2).mean():.0f}")
```
