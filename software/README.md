# Verification and Simulation

Two complementary tools verify the tone generator without access to physical hardware.

---

## Python numerical simulation — `simulate.py`

Models the RTL data path in numpy:

| RTL | Python model |
|---|---|
| 32-bit phase accumulator | `(acc + phase_inc) & 0xFFFF_FFFF` per sample |
| DDS Compiler 14-bit output | `round(8191 · cos/sin(2π · acc / 2³²))` |
| 18-bit signed adder tree | `sum()` across active tones |
| Top-14-bit truncation | `sum >> 4` |

The model uses ideal floating-point sine/cosine instead of the DDS lookup table, so its noise floor is lower than real hardware. Tone frequencies and amplitudes are correct.

### Usage

```bash
# Simulate 3 tones, show spectrum
python3 simulate.py --freqs 10 15 20

# Compare against RTL testbench output
python3 simulate.py --freqs 10 15 20 \
    --rtl ../mkid_readout.sim/sim_1/behav/xsim/tone_gen_output.txt \
    --freqs-retuned 25 15 20 \
    --rtl-retuned ../mkid_readout.sim/sim_1/behav/xsim/tone_gen_output_retuned.txt

# Headless (no plot window, still saves tone_spectrum.png)
python3 simulate.py --freqs 10 15 20 --no-plot
```

### Output

- Prints `PASS`/`FAIL` for each expected tone in both the Python model and the RTL output.
- Saves `tone_spectrum.png` with:
  - **Waveform panel**: I and Q time-domain signals (first 512 samples). Python sim (solid) and RTL (dashed) are overlaid. Note that the two are **not time-aligned** — the RTL capture starts after AXI write latency + 12-cycle pipeline fill, so the waveforms will have a sample offset. This panel shows signal shape and amplitude, not sample-level agreement.
  - **Spectrum panel**: FFT magnitude in dBFS. Python sim and RTL are overlaid. This comparison is phase-insensitive and is the primary correctness check.

---

## RTL testbench — `tb_tone_gen_axi.sv`

Drives `tone_gen_axi` directly through AXI4-Lite in Vivado XSim. Uses the actual DDS Compiler IP simulation model, so it reflects real hardware behaviour including LUT quantisation and phase dithering.

### Test sequence

| Step | Check |
|---|---|
| Reset | `i_out = q_out = 0` |
| Write 10/15/20 MHz + `tone_en = 0x7`, wait 17 cycles | Outputs non-zero |
| Capture 4096 samples | Written to `tone_gen_output.txt` |
| Retune tone 0: 10 → 25 MHz, wait 17 cycles | — |
| Capture 4096 samples | Written to `tone_gen_output_retuned.txt` |
| Write `tone_en = 0x0`, wait 17 cycles | `i_out = q_out = 0` |

### Running in Vivado

From the TCL console:

```tcl
set_property top tb_tone_gen_axi [get_filesets sim_1]
launch_simulation
run all
```

Or in batch mode from the project root:

```bash
/tools/Xilinx/Vivado/2020.1/bin/vivado -mode batch -source scripts/run_sim.tcl
```

Output files are written to `mkid_readout.sim/sim_1/behav/xsim/`.

---

## What the comparison tells you

| Agreement | Meaning |
|---|---|
| Spectrum peaks at same frequencies | Phase increment → DDS → adder → truncation pipeline is correct |
| RTL noise floor ~5–10 dB higher than Python | Expected: DDS LUT quantisation noise (not a bug) |
| Waveform amplitudes match | Scaling (ACC_W, OUT_BITS, adder tree depth) is correct |
| Waveforms not sample-aligned | Expected: RTL capture has a fixed offset due to pipeline latency |
