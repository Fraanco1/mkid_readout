# mkid_readout

Multiplexed readout of MKIDs using a RedPitaya STEMlab 125-14 (Zynq 7010).

## System Overview

MKIDs (Microwave Kinetic Inductance Detectors) are superconducting resonators whose resonant frequency and quality factor shift in response to incident radiation. To read them out, probe tones are sent through the device at each resonator's frequency, and the amplitude and phase of each transmitted tone are measured.

This project implements a heterodyne IQ readout system for up to 16 MKIDs simultaneously.

### Hardware

| Component | Part |
|---|---|
| FPGA board | RedPitaya STEMlab 125-14 |
| SoC | Xilinx Zynq XC7Z010-1CLG400C |
| ADC/DAC | 14-bit, 125 MSPS (2 channels each) |
| IQ Mixer | Marki Microwave MMIQ-0416LS (4–16 GHz RF/LO, DC–6 GHz IF) |

### Signal Chain

```
                    ┌─────────────────────────────────┐
                    │           FPGA (PL)             │
                    │                                 │
  PS (ARM) ──AXI──► │  tone_gen_axi                  │
                    │   ├─ phase_inc[0..15] registers │
                    │   └─ tone_generator             │
                    │        └─ 16 × DDS cores        │
                    │             ↓         ↓         │
                    │           I(t)       Q(t)       │
                    └──────────┬────────────┬─────────┘
                               │ DAC out1   │ DAC out2
                               ▼            ▼
                         ┌─────────────────────┐
                         │   IQ Mixer (TX)     │◄── LO (4–16 GHz)
                         │   MMIQ-0416LS       │
                         └──────────┬──────────┘
                                    │ RF (upconverted probe comb)
                                    ▼
                            [ MKID resonators ]
                                    │ RF (amplitude/phase modified)
                                    ▼
                         ┌─────────────────────┐
                         │   IQ Mixer (RX)     │◄── LO (same)
                         │   MMIQ-0416LS       │
                         └──────┬──────────────┘
                                │ ADC in1        ADC in2
                                ▼                ▼
                    ┌───────────────────────────────────┐
                    │       FPGA (PL) — RX path         │
                    │   (demodulator — to be built)     │
                    └───────────────────────────────────┘
```

The FPGA operates entirely at IF frequencies (DC to ~60 MHz, limited by the 125 MSPS ADC/DAC). The two external analog IQ mixers (MMIQ-0416LS) handle upconversion and downconversion between IF and RF. The LO is an external signal source in the 4–16 GHz range.

---

## Transmit Path (implemented)

### Architecture

The TX path generates a multi-tone IQ signal: a comb of up to 16 probe tones, each at an independently programmable IF frequency. The two DAC channels carry:

```
I(t) = Σ cos(ω_k · t)
Q(t) = Σ sin(ω_k · t)
```

After upconversion by the TX IQ mixer, the RF signal becomes:

```
s(t) = I(t)·cos(ω_LO·t) + Q(t)·sin(ω_LO·t)
     = Σ cos((ω_LO + ω_k)·t)
```

i.e., a comb of tones at `f_RF,k = f_LO + f_IF,k`.

### Frequency Tuning

Each tone frequency is set by a 32-bit phase increment word written by the PS:

```
phase_inc[k] = round( f_k / f_clk × 2^32 )
```

With `f_clk = 125 MHz`, the frequency resolution is `125e6 / 2^32 ≈ 29 mHz`.

**Example:** tone at 10 MHz:
```python
phase_inc = round(10e6 / 125e6 * 2**32)  # = 343_597_384
```

### Module Hierarchy

```
tone_gen_axi          (top-level, AXI4-Lite slave)
└── tone_generator    (multi-tone IQ generator)
    └── dds_tone ×16  (Xilinx DDS Compiler v6.0 IP)
```

#### `dds_tone` — Xilinx DDS Compiler IP

One instance per tone. Configured with:

| Parameter | Value |
|---|---|
| Phase accumulator width | 32 bits |
| Output width | 14 bits (signed) |
| Output selection | Sine and Cosine |
| Noise shaping | Phase Dithering |
| Frequency input | `s_axis_config` AXI4-Stream |

Phase Dithering adds small random perturbations to the LSBs of the phase accumulator, spreading quantization spurs into a low noise floor rather than discrete spectral lines.

The output `M_AXIS_DATA_TDATA` packs both channels into 32 bits:
- bits [13:0] — cosine (14-bit signed, right-justified)
- bits [29:16] — sine (14-bit signed, right-justified)

#### `tone_generator`

Instantiates 16 DDS cores in parallel. Extracts cosine and sine from each DDS output, sign-extends to 18 bits, and accumulates into I and Q sums. The top 14 bits of each 18-bit sum are registered to the output — this is equivalent to dividing by 16 (= N_TONES), preventing DAC clipping regardless of phase alignment between tones.

#### `tone_gen_axi`

Wraps `tone_generator` with an AXI4-Lite slave register interface so the PS can set each tone's frequency at runtime.

**Register map (byte addresses):**

| Address | Register | Description |
|---|---|---|
| 0x00 | `phase_inc[0]` | Frequency tuning word, tone 0 |
| 0x04 | `phase_inc[1]` | Frequency tuning word, tone 1 |
| ... | ... | ... |
| 0x3C | `phase_inc[15]` | Frequency tuning word, tone 15 |

The write path independently latches the AW (address) and W (data) channels, performing the register write only when both have been received — fully AXI4-Lite spec compliant. Byte write strobes are respected. Registers reset to 0 (output silence) on `aresetn`.

### Resource Usage (Zynq 7010, post-synthesis)

| Resource | Used | Available | % |
|---|---|---|---|
| LUT | ~2800 | 17600 | ~16% |
| FF | 4424 | 35200 | ~13% |
| BRAM18 | 16 | 120 | 13% |
| DSP48 | 0 | 80 | 0% |

Each DDS core uses one BRAM18 for its sin/cos quarter-wave lookup table.

---

## Project Structure

```
mkid_readout/
├── mkid_readout.xpr                  Vivado 2020.1 project (Zynq xc7z010clg400-1)
├── scripts/
│   └── create_dds_ip.tcl             Creates and configures the dds_tone IP
└── mkid_readout.srcs/
    └── sources_1/
        ├── ip/
        │   └── dds_tone/             Xilinx DDS Compiler v6.0 IP instance
        └── new/
            ├── tone_generator.sv     16-channel DDS bank + adder tree
            └── tone_gen_axi.sv       AXI4-Lite register file + tone_generator wrapper
```

## Setup

1. Open `mkid_readout.xpr` in Vivado 2020.1.
2. If the `dds_tone` IP is missing, run in the Vivado TCL console:
   ```tcl
   source scripts/create_dds_ip.tcl
   ```
3. In the IP Sources panel, right-click `dds_tone` → **Generate Output Products**.
4. Set `tone_gen_axi` as top and run Synthesis.

---

## To Do

- [ ] RX demodulator: 16-channel NCO + mixer + accumulator to extract I/Q per tone
- [ ] Block design: Zynq PS7 + AXI Interconnect + tone_gen_axi
- [ ] XDC constraints: DAC/ADC pin assignments for RedPitaya STEMlab 125-14
- [ ] PS software: Python/C to write phase increments and read back I/Q data
