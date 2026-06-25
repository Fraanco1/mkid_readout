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
