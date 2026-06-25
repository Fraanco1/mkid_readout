# Pin constraints for Red Pitaya STEMlab 125-14
# Device: XC7Z010-1CLG400C
#
# DAC: Analog Devices AD9767 dual 14-bit DAC, interleaved DDR mode.
#   OUT1 (I, channel A) and OUT2 (Q, channel B) share the same 14-bit bus.
#   The FPGA drives both channels via ODDR primitives in dac_oddr.v:
#     clk rising  half → channel B data (Q, OUT2)
#     clk falling half → channel A data (I, OUT1)
#   dac_clk_o and dac_wrt_o run at 250 MHz; dac_clk_o is phase-shifted −45°
#   relative to dac_wrt_o for correct DAC setup/hold margins.
#   Timing is controlled by the MMCM phase; false_path is used instead of
#   output delay constraints.
#
# Pin source: RedPitaya STEMlab 125-14 FPGA schematic
# Reference:  https://github.com/lneuhaus/pyrpl (pyrpl/fpga/sdc/red_pitaya.xdc)

# ---- DAC shared data bus -------------------------------------------------
set_property PACKAGE_PIN M19 [get_ports {dac_dat_o[0]}]
set_property PACKAGE_PIN M20 [get_ports {dac_dat_o[1]}]
set_property PACKAGE_PIN L19 [get_ports {dac_dat_o[2]}]
set_property PACKAGE_PIN L20 [get_ports {dac_dat_o[3]}]
set_property PACKAGE_PIN K19 [get_ports {dac_dat_o[4]}]
set_property PACKAGE_PIN J19 [get_ports {dac_dat_o[5]}]
set_property PACKAGE_PIN J20 [get_ports {dac_dat_o[6]}]
set_property PACKAGE_PIN H20 [get_ports {dac_dat_o[7]}]
set_property PACKAGE_PIN G19 [get_ports {dac_dat_o[8]}]
set_property PACKAGE_PIN G20 [get_ports {dac_dat_o[9]}]
set_property PACKAGE_PIN F19 [get_ports {dac_dat_o[10]}]
set_property PACKAGE_PIN F20 [get_ports {dac_dat_o[11]}]
set_property PACKAGE_PIN D20 [get_ports {dac_dat_o[12]}]
set_property PACKAGE_PIN D19 [get_ports {dac_dat_o[13]}]
set_property IOSTANDARD LVCMOS33 [get_ports {dac_dat_o[*]}]
set_property SLEW       FAST     [get_ports {dac_dat_o[*]}]
set_property DRIVE      8        [get_ports {dac_dat_o[*]}]

# ---- DAC control signals ------------------------------------------------
set_property PACKAGE_PIN M18 [get_ports dac_clk_o]
set_property PACKAGE_PIN M17 [get_ports dac_wrt_o]
set_property PACKAGE_PIN N16 [get_ports dac_sel_o]
set_property PACKAGE_PIN N15 [get_ports dac_rst_o]
set_property IOSTANDARD LVCMOS33 [get_ports {dac_clk_o dac_wrt_o dac_sel_o dac_rst_o}]
set_property SLEW       FAST     [get_ports {dac_clk_o dac_wrt_o dac_sel_o dac_rst_o}]
set_property DRIVE      8        [get_ports {dac_clk_o dac_wrt_o dac_sel_o dac_rst_o}]

# ---- Timing: ODDR outputs timed by MMCM phase; skip standard analysis ----
set_false_path -to [get_ports {dac_dat_o[*] dac_clk_o dac_wrt_o dac_sel_o dac_rst_o}]

# ============================================================================
# ADC: LTC2145-14 dual-channel 14-bit ADC (LVCMOS18)
#
# Clock scheme:
#   FPGA sends 125 MHz via ODDR → adc_clk_o[0/1] (N20/P20, LVCMOS18).
#   ADC returns a differential clock on adc_clk_p/n (U18/U19, DIFF_HSTL_I_18)
#   used here only as a timing reference for create_clock.
#   Data is captured on fclk with IOB-placed flip-flops (see adc_intf.v).
#   Round-trip delay ≈ 5–6 ns; set_false_path is used because both clock
#   domains are the same 125 MHz source with a deterministic phase offset.
#
# Pin mapping: LTC2145 physical bus [15:2] → FPGA ports adc_dat_a/b[13:0]
#   (physical [1] is unused, [0] is OR output; we drive [15:2] as [13:0]).
# ============================================================================

# ---- ADC differential clock input (returned from ADC, used for timing only)
set_property PACKAGE_PIN U18 [get_ports adc_clk_p]
set_property PACKAGE_PIN U19 [get_ports adc_clk_n]
set_property IOSTANDARD DIFF_HSTL_I_18 [get_ports {adc_clk_p adc_clk_n}]

# ---- ADC clock output (FPGA → ADC, driven by ODDR in adc_intf.v)
set_property PACKAGE_PIN N20 [get_ports {adc_clk_o[0]}]
set_property PACKAGE_PIN P20 [get_ports {adc_clk_o[1]}]
set_property IOSTANDARD LVCMOS18 [get_ports {adc_clk_o[*]}]

# ---- ADC clock duty-cycle stabilizer enable
set_property PACKAGE_PIN V18 [get_ports adc_cdcs_o]
set_property IOSTANDARD LVCMOS18 [get_ports adc_cdcs_o]

# ---- ADC data — Channel A (I from RX mixer) — LVCMOS18, IOB=TRUE
# Physical pins [15:2] of the LTC2145 bus mapped as adc_dat_a[13:0]
set_property PACKAGE_PIN Y17  [get_ports {adc_dat_a[0]}]
set_property PACKAGE_PIN W16  [get_ports {adc_dat_a[1]}]
set_property PACKAGE_PIN Y16  [get_ports {adc_dat_a[2]}]
set_property PACKAGE_PIN W15  [get_ports {adc_dat_a[3]}]
set_property PACKAGE_PIN W14  [get_ports {adc_dat_a[4]}]
set_property PACKAGE_PIN Y14  [get_ports {adc_dat_a[5]}]
set_property PACKAGE_PIN W13  [get_ports {adc_dat_a[6]}]
set_property PACKAGE_PIN V12  [get_ports {adc_dat_a[7]}]
set_property PACKAGE_PIN V13  [get_ports {adc_dat_a[8]}]
set_property PACKAGE_PIN T14  [get_ports {adc_dat_a[9]}]
set_property PACKAGE_PIN T15  [get_ports {adc_dat_a[10]}]
set_property PACKAGE_PIN V15  [get_ports {adc_dat_a[11]}]
set_property PACKAGE_PIN T16  [get_ports {adc_dat_a[12]}]
set_property PACKAGE_PIN V16  [get_ports {adc_dat_a[13]}]
set_property IOSTANDARD LVCMOS18 [get_ports {adc_dat_a[*]}]

# ---- ADC data — Channel B (Q from RX mixer) — LVCMOS18, IOB=TRUE
set_property PACKAGE_PIN R18  [get_ports {adc_dat_b[0]}]
set_property PACKAGE_PIN P16  [get_ports {adc_dat_b[1]}]
set_property PACKAGE_PIN P18  [get_ports {adc_dat_b[2]}]
set_property PACKAGE_PIN N17  [get_ports {adc_dat_b[3]}]
set_property PACKAGE_PIN R19  [get_ports {adc_dat_b[4]}]
set_property PACKAGE_PIN T20  [get_ports {adc_dat_b[5]}]
set_property PACKAGE_PIN T19  [get_ports {adc_dat_b[6]}]
set_property PACKAGE_PIN U20  [get_ports {adc_dat_b[7]}]
set_property PACKAGE_PIN V20  [get_ports {adc_dat_b[8]}]
set_property PACKAGE_PIN W20  [get_ports {adc_dat_b[9]}]
set_property PACKAGE_PIN W19  [get_ports {adc_dat_b[10]}]
set_property PACKAGE_PIN Y19  [get_ports {adc_dat_b[11]}]
set_property PACKAGE_PIN W18  [get_ports {adc_dat_b[12]}]
set_property PACKAGE_PIN Y18  [get_ports {adc_dat_b[13]}]
set_property IOSTANDARD LVCMOS18 [get_ports {adc_dat_b[*]}]

# ---- ADC timing ----
# Define adc_clk as a 125 MHz reference clock on the returned diff pair.
# Data is captured on fclk (same frequency, known phase offset from ODDR round-trip).
# set_false_path suppresses the cross-domain check; physical timing is ensured by
# the IOB placement and the ~5–6 ns round-trip being well within the 8 ns period.
create_clock -period 8.000 -name adc_clk [get_ports adc_clk_p]
set_input_delay -clock adc_clk -max 3.4 [get_ports {adc_dat_a[*] adc_dat_b[*]}]
set_input_delay -clock adc_clk -min 0.0 [get_ports {adc_dat_a[*] adc_dat_b[*]}]
set_false_path -from [get_clocks adc_clk] -to [get_clocks clk_fpga_0]
