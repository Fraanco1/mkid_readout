# 04 — RX Signal Chain

The RX (receive) path digitizes the analog signal from IN1/IN2, demodulates it into
baseband I+jQ for each of 16 tones, and streams the results to DDR memory via DMA.

```
     IN1 (analog)
      │
  ADC (LTC2145)     ← 14-bit, 125 MSPS
      │  adc_dat_a[13:0]
  adc_intf           ← captures both ADC channels, provides synchronous 14-bit samples
      │  adc_i[13:0], adc_q[13:0]
  demod_core         ← 16-channel DDC + accumulator
      │  i_result[0..15], q_result[0..15]  (one update every acc_len cycles)
  demod_axi          ← AXI-Lite register interface + AXI Stream serializer
      │  128-byte AXI Stream packets
  AXI DMA            ← writes packets to DDR
      │
    DDR              ← read by Python
```

---

## ADC interface: adc_intf

**File**: `mkid_readout.srcs/sources_1/new/adc_intf.v`

The RedPitaya ADC (Analog Devices LTC2145) produces two 14-bit samples per clock
cycle — one for IN1 (`adc_dat_a`) and one for IN2 (`adc_dat_b`).

The `adc_intf` module:
- Captures the raw ADC bus data synchronously with the FPGA clock
- Outputs the samples as `adc_i` (IN1, I component from IQ mixer) and `adc_q` (IN2, Q component from IQ mixer)
- Also generates the ADC reference clock output and CDCS (clock duty cycle stabilizer)
  control signals

Both channels are active: IN1 receives the I output of the MMIQ-0416LS mixer and IN2
receives the Q output.  Together they carry the complex envelope of the received RF signal
after analog down-conversion to IF.

### ADC input ports (from RedPitaya hardware)

| Port | Description |
|------|-------------|
| `adc_clk_p`, `adc_clk_n` | LVDS clock from ADC |
| `adc_dat_a[13:0]` | 14-bit sample from IN1 |
| `adc_dat_b[13:0]` | 14-bit sample from IN2 |
| `adc_clk_o[1:0]` | Reference clock back to ADC |
| `adc_cdcs_o` | Clock duty cycle stabilizer enable |

---

## IQ demodulation — the core concept

To understand the demodulator, it helps to first understand what IQ demodulation does.

### What is a complex baseband signal?

Any narrowband signal centered near frequency `f₀` can be written as:

```
s(t) = A(t) · cos(2π·f₀·t + φ(t))
```

where `A(t)` is the slowly-varying amplitude and `φ(t)` is the slowly-varying phase.
For an MKID, `A` and `φ` change when a photon arrives — but these changes are slow
(microseconds to milliseconds) compared to the carrier `f₀` (MHz).

IQ demodulation extracts `A` and `φ` by multiplying the signal by a local reference
at `f₀` and low-pass filtering (accumulating).

**I channel** (In-phase): multiply by `cos(2π·f₀·t)` and integrate
**Q channel** (Quadrature): multiply by `sin(2π·f₀·t)` and integrate

The result after filtering:
```
I ≈ (A/2) · cos(φ)
Q ≈ (A/2) · sin(φ)
```

From these:
```
|A| = 2√(I² + Q²)       — amplitude
φ   = atan2(Q, I)       — phase
```

This is exactly what we want: the slowly-varying amplitude and phase of the
tone transmitted from each MKID resonator.

### Two-input IQ demodulation (complex DDC)

The demodulator uses both ADC channels simultaneously as the I and Q outputs of
the hardware IQ mixer (MMIQ-0416LS):

- **IN1 → `adc_i`**: I component of the down-converted IF signal
- **IN2 → `adc_q`**: Q component of the down-converted IF signal

The mixer produces a complex baseband signal: the RF signal transmitted from the MKID
array is mixed down by the LO, and the I and Q ports of the mixer carry the real and
imaginary parts respectively.  The demodulator then mixes these down a second time
(from IF to DC) using the digital NCO:

```
I_bb = adc_i · cos(ω·n) + adc_q · sin(ω·n)
Q_bb = adc_q · cos(ω·n) − adc_i · sin(ω·n)
```

This two-stage down-conversion (analog IQ mixer + digital NCO) is what allows the
system to probe MKID resonators in the GHz range with a single LO, while the FPGA
handles fine frequency discrimination across the 0–62.5 MHz IF band.

---

## demod_core — the DSP engine

**File**: `mkid_readout.srcs/sources_1/new/demod_core.sv`

`demod_core` implements the 16-channel DDC.  It runs entirely at 125 MHz and
processes one ADC sample per clock cycle.

### Pipeline stages

```
  ADC sample (14-bit, 125 MHz)
        │
        ├──────────────────────────────────────────────────────────┐
        │  Delay line [8 cycles]                                   │
        │  (aligns ADC samples with the 8-cycle DDS pipeline)      │
        ▼                                                          ▼
  DDS NCO × 16                                              ADC delayed
  (phase_inc[k] → cos[k], sin[k])                          (adc_is, adc_qs)
        │                                                          │
        └──────────────────────┬───────────────────────────────────┘
                               ▼
              Stage 1 (registered): four multiplications per tone
              mul_ic[k] = adc_is × cos[k]    (28-bit)
              mul_qs[k] = adc_qs × sin[k]    (28-bit)
              mul_qc[k] = adc_qs × cos[k]    (28-bit)
              mul_is[k] = adc_is × sin[k]    (28-bit)
                               │
                               ▼
              Stage 2 (registered): combine into baseband
              i_mix[k] = mul_ic[k] + mul_qs[k]   (29-bit)
              q_mix[k] = mul_qc[k] − mul_is[k]   (29-bit)
                               │
                               ▼
              Accumulator (acc_len cycles)
              i_acc[k] += i_mix[k]   (48-bit)
              q_acc[k] += q_mix[k]   (48-bit)
                               │
              Every acc_len cycles:
                               ▼
              Latch results (divide by 2¹⁶)
              i_result[k] = i_acc[k][47:16]   (32-bit signed)
              q_result[k] = q_acc[k][47:16]   (32-bit signed)
              result_valid = 1  (one-cycle pulse)
```

### Bit width design

Careful bit width management prevents overflow at every stage:

| Signal | Width | Max value | Reason |
|--------|-------|-----------|--------|
| `adc_i/q` | 14-bit signed | ±8191 | ADC resolution |
| `cos_k/sin_k` (DDS output) | 14-bit signed | ±8191 | DDS Compiler output |
| `mul_*` | 28-bit signed | ±67M | product of two 14-bit values |
| `i_mix/q_mix` | 29-bit signed | ±134M | sum of two 28-bit values (needs one extra bit) |
| `i_acc/q_acc` | 48-bit signed | ±140T | 29-bit × 2²⁰ (max acc_len) |
| `i_result/q_result` | 32-bit signed | ±2.1B | upper 32 of 48 bits (÷ 2¹⁶) |

### The acc_len normalization

After accumulating `acc_len` samples, the result is divided by 2¹⁶ by taking
the upper 32 bits of the 48-bit accumulator (`acc[47:16]`).  This keeps the result
in a convenient 32-bit signed range regardless of `acc_len`.

For a full-scale sinusoidal input with acc_len = 1000:
```
|I_result| ≈ (8191 × 8191 × 1000) / 2 / 2¹⁶ ≈ 512,000
```

### Timing fix: registered acc_done

The comparison `acc_cnt == acc_len - 1` followed by a 48-bit accumulator update
forms a 21-level carry chain that exceeds the 8 ns clock period.  The fix is to
register the done signal one cycle early:

```
Stage A: acc_cnt == acc_len − 1  →  acc_done FF    (short path, ~5 levels)
Stage B: acc_done → latch results, restart acc      (path starting from a FF)
```

This adds one sample of latency per window, negligible for acc_len ≥ 1000.

---

## demod_axi — register interface + AXI Stream serializer

**Files**: `mkid_readout.srcs/sources_1/new/demod_axi.sv`,
           `mkid_readout.srcs/sources_1/new/demod_axi_wrap.v`

`demod_axi` wraps `demod_core` with two functions:

1. An **AXI-Lite register interface** for the CPU to read/write configuration and
   result registers
2. An **AXI Stream serializer** that converts the parallel `result_valid` pulse into
   a serial packet for the DMA engine

### AXI-Lite register map

Base address: `0x43C10000`

| Byte offset | Register | Access | Description |
|-------------|----------|--------|-------------|
| `0x000–0x03C` | `phase_inc[0..15]` | R/W | NCO tuning words (32-bit). `f = phase_inc × 125e6 / 2³²` |
| `0x040` | `tone_en[15:0]` | R/W | Enable bitmask: bit k enables channel k |
| `0x044` | `acc_len[19:0]` | R/W | Integration window length in samples (default: 1000 = 8 µs) |
| `0x080–0x0BC` | `i_result[0..15]` | R only | Accumulated I per tone (int32, signed) |
| `0x0C0–0x0FC` | `q_result[0..15]` | R only | Accumulated Q per tone (int32, signed) |

**Note**: The result registers can be read directly by the CPU (without DMA) using
`demod_control.py`.  This is useful for slow monitoring — but for continuous data
capture at the full 125 kHz rate (with acc_len=1000), DMA is required.

### AXI Stream serializer

When `result_valid` fires (once per `acc_len` cycles), the serializer emits a
32-flit packet onto the AXI Stream interface:

```
Flit  0: I_result[0]    (32-bit signed)
Flit  1: I_result[1]
  ...
Flit 15: I_result[15]
Flit 16: Q_result[0]
Flit 17: Q_result[1]
  ...
Flit 31: Q_result[15]   ← TLAST=1 (marks end of packet)
```

Total packet size: 32 × 4 bytes = **128 bytes**.

The serializer uses a 5-bit counter:
- `tx_cnt[4] = 0` → output `I_result[tx_cnt[3:0]]`
- `tx_cnt[4] = 1` → output `Q_result[tx_cnt[3:0]]`

It respects AXI Stream back-pressure: if the DMA is not ready (`TREADY=0`), the
serializer pauses (holds `TVALID=1` with the current data) until the DMA accepts it.

### Safety note

The serializer takes up to 32 clock cycles to emit one packet (assuming the DMA
accepts every flit immediately).  The next `result_valid` arrives after `acc_len`
cycles.  For acc_len ≥ 32, the serializer always completes before the next packet,
so no data is lost.  For acc_len < 32, packets could be dropped — avoid this in practice.

---

## Integration time and bandwidth trade-off

`acc_len` is the single most important configuration parameter:

| acc_len | Integration time | Update rate | I/Q data rate |
|---------|-----------------|-------------|---------------|
| 125 | 1 µs | 1 MHz | 16 MB/s |
| 1,000 | 8 µs | 125 kHz | 2 MB/s |
| 12,500 | 100 µs | 10 kHz | 200 KB/s |
| 125,000 | 1 ms | 1 kHz | 20 KB/s |

For photon detection in MKIDs, the pulse duration is ~100 µs, so acc_len = 1000
(8 µs per point) provides ~12 samples across a photon pulse — enough to detect the
pulse and measure its shape.

For VNA-style S21 sweeps (no photon detection), acc_len = 10,000–100,000 gives
lower noise per measurement at the cost of slower sweep speed.
