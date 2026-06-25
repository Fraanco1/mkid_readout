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
| DAC | Analog Devices AD9767 — 14-bit, 125 MSPS (2 channels, interleaved DDR) |
| IQ Mixer | Marki Microwave MMIQ-0416LS (4–16 GHz RF/LO, DC–6 GHz IF) |

### Signal Chain

```
                    ┌──────────────────────────────────────┐
                    │              FPGA (PL)               │
                    │                                      │
  PS (ARM) ──AXI──► │  tone_gen_axi                       │
                    │   ├─ phase_inc[0..15] registers      │
                    │   ├─ tone_en register                │
                    │   └─ tone_generator                  │
                    │        └─ 16 × DDS cores             │
                    │             ↓ I(t)    ↓ Q(t)        │
                    │          dac_oddr (ODDR interleaved) │
                    └──────────┬───────────────────────────┘
                               │ dac_dat_o[13:0]  (DDR, 250 MHz)
                               │ dac_clk_o        (250 MHz, −45°)
                               │ dac_wrt_o        (250 MHz,   0°)
                               ▼
                         ┌─────────────────────┐
                         │   AD9767 dual DAC   │
                         │  OUT1=I  OUT2=Q     │
                         └──────┬──────────────┘
                                │
                         ┌─────────────────────┐
                         │   IQ Mixer (TX)     │◄── LO (4–16 GHz)
                         │   MMIQ-0416LS       │
                         └──────┬──────────────┘
                                │ RF probe comb
                                ▼
                        [ MKID resonators ]
                                │ RF (amplitude/phase modified)
                                ▼
                         ┌─────────────────────┐
                         │   IQ Mixer (RX)     │◄── LO (same)
                         │   MMIQ-0416LS       │
                         └──────┬──────────────┘
                                │
                    ┌───────────────────────────────────┐
                    │       FPGA (PL) — RX path         │
                    │   (demodulator — to be built)     │
                    └───────────────────────────────────┘
```

The FPGA operates entirely at IF frequencies (DC to ~60 MHz). The external IQ mixers handle upconversion and downconversion between IF and RF.

---

## Transmit Path (implemented)

### Architecture

The TX path generates a multi-tone IQ signal: a comb of up to 16 probe tones, each at an independently programmable IF frequency. The two DAC channels carry:

```
I(t) = Σ cos(ω_k · t)
Q(t) = Σ sin(ω_k · t)
```

After upconversion by the TX IQ mixer, the RF output becomes a comb at `f_RF,k = f_LO + f_IF,k`.

### Frequency Tuning

Each tone frequency is set by a 32-bit phase increment word:

```
phase_inc[k] = round( f_k / f_clk × 2^32 )
```

With `f_clk = 125 MHz`, the frequency resolution is `125e6 / 2^32 ≈ 29 mHz`.

### Module Hierarchy

```
mkid_bd_wrapper              (Vivado block design wrapper)
└── mkid_bd
    ├── ps7                  (Zynq PS7 — ARM cores, AXI master)
    ├── rst_125M             (proc_sys_reset)
    ├── axi_smc              (AXI SmartConnect)
    ├── tone_gen_axi_0       (tone_gen_axi_wrap.v → tone_gen_axi.sv)
    │   └── tone_generator   (16 × DDS + 4-stage adder tree)
    ├── clk_dac              (Clocking Wizard: 250 MHz + 250 MHz@−45°)
    └── dac_oddr_0           (dac_oddr.v — ODDR interface for AD9767)
```

#### `dds_tone` — Xilinx DDS Compiler v6.0

One instance per tone. Phase accumulator: 32 bits. Output: 14-bit signed sine and cosine. Phase dithering spreads quantisation spurs into broadband noise.

#### `tone_generator`

Instantiates 16 DDS cores. Extracts sine/cosine, sign-extends to 18 bits, and sums them through a 4-stage registered binary adder tree (12-cycle total pipeline: 8 DDS + 4 adder stages). The top 14 bits of the 18-bit sum are output — this implicitly divides by 16, preventing DAC clipping.

#### `dac_oddr`

Drives the AD9767 in interleaved DDR mode: both I (channel A) and Q (channel B) share the same 14 FPGA pins, time-multiplexed via ODDR primitives. The Clocking Wizard generates:
- 250 MHz (0°) → `dac_wrt_o` (write strobe)
- 250 MHz (−45°) → `dac_clk_o` (DAC sample clock, phase-shifted for setup margin)

### Register Map

Defined in `registers/tone_gen_axi.rdl`. AXI base address: `0x43C00000`.

| Offset | Register | Description |
|---|---|---|
| `0x00` | `phase_inc[0]` | DDS tuning word, tone 0 |
| `0x04` | `phase_inc[1]` | DDS tuning word, tone 1 |
| … | … | … |
| `0x3C` | `phase_inc[15]` | DDS tuning word, tone 15 |
| `0x40` | `tone_en` | Bit k = 1 enables tone k (bits [15:0]) |

### Resource Usage (Zynq 7010, post-implementation)

| Resource | Used | Available | % |
|---|---|---|---|
| Slice LUTs | 2680 | 17600 | 15% |
| Slice Registers | 4792 | 35200 | 14% |
| RAMB18 | 16 | 120 | 13% |
| DSP48 | 0 | 80 | 0% |
| OLOGIC (ODDR) | 18 | 100 | 18% |

Timing: WNS = +2.148 ns at 125 MHz. All constraints met.

---

## Project Structure

```
mkid_readout/
├── mkid_readout.xpr              Vivado 2020.1 project file
├── mkid_readout.srcs/
│   ├── sources_1/
│   │   ├── ip/dds_tone/              Xilinx DDS Compiler v6.0 IP instance
│   │   └── new/
│   │       ├── tone_generator.sv     16-channel DDS bank + adder tree
│   │       ├── tone_gen_axi.sv       AXI4-Lite register file
│   │       ├── tone_gen_axi_wrap.v   Plain-Verilog BD wrapper
│   │       └── dac_oddr.v            AD9767 interleaved DDR interface
│   ├── constrs_1/
│   │   └── new/
│   │       └── redpitaya_125_14.xdc  Pin constraints (XC7Z010 CLG400C)
│   └── sim_1/
│       └── new/
│           └── tb_tone_gen_axi.sv    RTL testbench (AXI writes + 4096-sample capture)
├── scripts/
│   ├── create_bd.tcl             Rebuilds the full block design from scratch
│   └── create_dds_ip.tcl         Creates and configures the dds_tone IP
├── registers/
│   ├── tone_gen_axi.rdl          SystemRDL register description
│   └── tone_gen_axi.h            Generated C header (peakrdl-cheader)
└── software/
    ├── tone_control.py           Board control script (uses /dev/mem + systemrdl)
    └── simulate.py               Numerical simulation + FFT spectrum verification
```

---

## Setup

### Prerequisites

- Vivado 2020.1
- Python 3 with `systemrdl-compiler` (`pip install systemrdl-compiler`)

### Building the bitstream

1. Open `mkid_readout.xpr` in Vivado 2020.1.

2. If the block design is missing, rebuild it from the TCL console:
   ```tcl
   source [get_property DIRECTORY [current_project]]/scripts/create_bd.tcl
   ```

3. Run synthesis and implementation:
   ```tcl
   launch_runs synth_1 -jobs 8
   wait_on_run synth_1
   launch_runs impl_1 -to_step write_bitstream -jobs 8
   wait_on_run impl_1
   ```

   The bitstream is written to `mkid_readout.runs/impl_1/mkid_bd_wrapper.bit`.

### Programming the board

RedPitaya OS 2.00+ requires a `.bit.bin` file instead of a raw `.bit` file.
Convert using the `bootgen` tool (included with Vivado):

```bash
# 1. Convert .bit → .bit.bin (run on the host machine)
cd mkid_readout.runs/impl_1/
echo "all:{ mkid_bd_wrapper.bit }" > mkid_bd_wrapper.bif
bootgen -image mkid_bd_wrapper.bif -arch zynq -process_bitstream bin \
    -o mkid_bd_wrapper.bit.bin -w

# 2. Copy bitstream and software to the RedPitaya
scp mkid_bd_wrapper.bit.bin root@<ip>:/root/
scp -r registers software root@<ip>:/root/mkid_readout/

# 3. On the RedPitaya: load the bitstream
fpgautil -b /root/mkid_bd_wrapper.bit.bin

# 4. Verify it loaded
cat /sys/class/fpga_manager/fpga0/state   # should print "operating"

# 5. Configure tones (example: 16 tones from 10 to 25 MHz)
cd /root/mkid_readout
python3 software/tone_control.py --freqs 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24 25
```

To reload the default RedPitaya bitstream:
```bash
/opt/redpitaya/sbin/overlay.sh v0.94
```

### Updating the C header

If `tone_gen_axi.rdl` changes, regenerate `tone_gen_axi.h`:

```bash
peakrdl cheader registers/tone_gen_axi.rdl -o registers/tone_gen_axi.h
```

---

## Verification (without hardware)

### Python numerical simulation

Models the same fixed-point arithmetic as the RTL (32-bit phase accumulator,
14-bit DDS output, 18-bit adder sum, top-14-bit truncation):

```bash
# Verify 3-tone comb at 10, 15, 20 MHz
python3 software/simulate.py --freqs 10 15 20

# Full 16-tone comb, save spectrum to tone_spectrum.png
python3 software/simulate.py --freqs 5 8.67 12.34 16.01 19.68 23.35 \
    27.02 30.69 34.36 38.03 41.70 45.37 49.04 52.71 56.38 60.05

# After running the RTL testbench, compare against its output
python3 software/simulate.py --freqs 10 15 20 \
    --rtl tone_gen_output.txt \
    --freqs-retuned 25 15 20 \
    --rtl-retuned tone_gen_output_retuned.txt
```

Produces a `tone_spectrum.png` with the IQ FFT spectrum, and prints
PASS/FAIL for each expected tone.

### RTL testbench (Vivado)

`tb_tone_gen_axi.sv` drives `tone_gen_axi` through AXI4-Lite and checks:

1. Reset — outputs are zero
2. 3-tone comb (10, 15, 20 MHz) — outputs non-zero after 12-cycle pipeline fill
3. 4096-sample capture → `tone_gen_output.txt`
4. Live retune of tone 0 from 10 → 25 MHz, 4096 more samples → `tone_gen_output_retuned.txt`
5. `tone_en = 0` — outputs return to zero

To run in Vivado TCL console:

```tcl
set_property top tb_tone_gen_axi [get_filesets sim_1]
launch_simulation
run all
```

The `.txt` output files can then be loaded into `simulate.py --rtl` for
FFT comparison with the Python model.

---

## To Do

- [ ] RX demodulator: 16-channel NCO + mixer + accumulator to extract I/Q per tone
- [ ] ADC path integration (block design + constraints)
- [ ] Amplitude scaling per tone
