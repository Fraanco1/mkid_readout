# 03 — TX Signal Chain

The TX (transmit) path generates up to 16 simultaneous sinusoidal tones and drives
them to the DAC output (OUT1/OUT2 on the RedPitaya).

```
Python (tone_control.py)
        │  AXI-Lite writes
        ▼
  tone_gen_axi        ← AXI-Lite register interface
  (16 × DDS NCO)      ← generates I and Q components per tone
  sum I[0..15]        ← superposition of all tones
  sum Q[0..15]
        │  14-bit signed
        ▼
   dac_oddr           ← serializes to DAC at 250 MHz interleaved
        │
  DAC (AD9767)        ← digital-to-analog conversion
        │
      OUT1            ← analog output (0 to 62.5 MHz bandwidth)
```

---

## Direct Digital Synthesis (DDS)

A **DDS (Direct Digital Synthesis)** engine generates a sinusoid digitally by
walking through a lookup table of pre-computed sine/cosine values.

### How a DDS NCO works

The key component is a **phase accumulator** — a register that increments by a
fixed amount (`phase_inc`) every clock cycle.  The accumulated phase is used as
an address into a sine/cosine lookup table.

```
Clock:  │‾│_│‾│_│‾│_│‾│_│‾│_│‾│_
         ▼  ▼  ▼  ▼  ▼  ▼  ▼  ▼
phase:   0  Δ 2Δ 3Δ 4Δ 5Δ 6Δ  ...  (wraps around at 2³²)
         ▼
cos(2π·phase/2³²)  →  sine wave output
```

The output frequency is:

```
f_out = phase_inc × f_clk / 2³²
```

So to generate a tone at 1 MHz with a 125 MHz clock:

```
phase_inc = 1e6 × 2³² / 125e6 = 34,359,738 ≈ 0x020C49BA
```

This gives sub-Hz frequency resolution over the full 0–62.5 MHz bandwidth.

The Xilinx **DDS Compiler v6.0** IP core implements this with a fully pipelined
8-stage architecture and outputs both cosine and sine simultaneously (as separate
fields within a single 32-bit word).

### Multiple tones by superposition

To generate 16 simultaneous tones, 16 independent DDS instances run in parallel,
each at a different `phase_inc`.  Their outputs are summed:

```
output_I = cos(f₀) + cos(f₁) + ... + cos(f₁₅)
output_Q = sin(f₀) + sin(f₁) + ... + sin(f₁₅)
```

The sum is accumulated in wider arithmetic (to avoid overflow) and then truncated
back to 14 bits for the DAC.  With 16 tones at full scale, each tone contributes
about 1/16th of the full-scale amplitude.

---

## tone_gen_axi module

**Files**: `mkid_readout.srcs/sources_1/new/tone_gen_axi.sv`,
           `mkid_readout.srcs/sources_1/new/tone_gen_axi_wrap.v`

The `tone_gen_axi` module wraps the DDS instances and exposes them through an
AXI-Lite register interface.

### Register map

Base address: `0x43C00000`

| Byte offset | Register | Access | Description |
|-------------|----------|--------|-------------|
| `0x00–0x3C` | `phase_inc[0..15]` | R/W | NCO tuning words (32-bit each). `f = phase_inc × 125e6 / 2³²` |
| `0x40` | `tone_en[15:0]` | R/W | Bitmask: bit k=1 enables tone k |
| `0x44` | `scale[7:0]` | R/W | Output amplitude scale (0=off, 255=full scale) |

### Outputs

- `i_out [13:0]` — combined I (cosine sum), 14-bit signed
- `q_out [13:0]` — combined Q (sine sum), 14-bit signed

These connect directly to the `dac_oddr` module.

---

## DAC interface: dac_oddr

**File**: `mkid_readout.srcs/sources_1/new/dac_oddr.v`

The RedPitaya DAC (AD9767) is an **interleaved** DAC: it uses one 14-bit bus but
accepts alternating I and Q samples at **250 MHz**.  This doubles the effective
sample rate without doubling the pin count.

The timing is:

```
250 MHz clock:  ___╱‾╲___╱‾╲___╱‾╲___╱‾╲
                   ↑     ↑     ↑     ↑
DAC data:         I[n]  Q[n]  I[n+1] Q[n+1]
```

The `dac_oddr` module converts the 125 MHz parallel I/Q outputs from `tone_gen_axi`
into this 250 MHz interleaved stream using **ODDR (Output Double-Data-Rate)** flip-flops
— special FPGA primitives that can register data on both the rising and falling edge
of a clock.

The clk_wiz IP generates:
- `clk_out1` at 250 MHz (0° phase) — used to clock the data
- `clk_out2` at 250 MHz (−45° phase) — used as the DAC clock output signal (phase
  shifted to center the data eye at the DAC input)

### DAC output ports (connected to RedPitaya hardware)

| Port | Description |
|------|-------------|
| `dac_dat_o[13:0]` | Interleaved I/Q data to DAC |
| `dac_clk_o` | 250 MHz clock to DAC |
| `dac_wrt_o` | Write strobe to DAC |
| `dac_sel_o` | Channel select (toggles each clock) |
| `dac_rst_o` | DAC reset (held low = active) |

---

## Python control: tone_control.py

**File**: `software/tone_control.py`

The `ToneGenerator` class maps the FPGA registers to Python methods via `/dev/mem`:

```python
from tone_control import ToneGenerator

tx = ToneGenerator()

# Set tone 0 to 5 MHz, tone 1 to 10 MHz
tx.set_freq(0, 5e6)
tx.set_freq(1, 10e6)

# Or set all at once
tx.set_freqs([5e6, 10e6, 15e6])

# Enable the first 3 tones
tx.enable(0b0111)   # bitmask: bits 0,1,2 = tones 0,1,2

tx.close()
```

### How /dev/mem works

`/dev/mem` is a Linux special file that provides direct read/write access to physical
memory addresses.  By mapping the FPGA peripheral's address range (`0x43C00000`) into
the process's virtual address space using `mmap()`, Python can read and write FPGA
registers as if they were ordinary memory.

This requires root privileges because unrestricted physical memory access is dangerous
if misused.

---

## Frequency resolution and range

| Parameter | Value |
|-----------|-------|
| Clock frequency | 125 MHz |
| Phase accumulator width | 32 bits |
| Frequency resolution | 125e6 / 2³² = **0.029 Hz** |
| Maximum frequency | 62.5 MHz (Nyquist) |
| Number of simultaneous tones | 16 |
| Tone enable granularity | Per-tone bitmask |

The 0.029 Hz frequency resolution is far finer than the MKID resonance linewidth
(typically 1–100 kHz), so quantization of the probe frequency is negligible.
