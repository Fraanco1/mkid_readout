# Creates the Vivado block design for MKID readout.
#
# Hierarchy:
#   ps7 (Zynq PS7)
#     └─ M_AXI_GP0 ──► axi_smc (SmartConnect 1→2) ──► tone_gen_axi_0  (TX)
#                                                   └──► demod_axi_0    (RX)
#   adc_intf_0  → adc_i/q → demod_axi_0
#
# External ports created (TX):
#   dac_dat_o[13:0], dac_clk_o, dac_wrt_o, dac_sel_o, dac_rst_o
# External ports created (RX):
#   adc_clk_p, adc_clk_n (diff clock from ADC)
#   adc_dat_a[13:0], adc_dat_b[13:0] (ADC data)
#   adc_clk_o[1:0], adc_cdcs_o (clock and control to ADC)
#
# Usage (Vivado TCL console):
#   source scripts/create_bd.tcl

set bd_name "mkid_bd"

# Remove existing block design if present (Vivado 2020.1 has no remove_bd_design)
if {[llength [get_bd_designs -quiet $bd_name]] > 0} {
    puts "Removing existing block design '$bd_name'..."
    catch {close_bd_design $bd_name}

    # Remove the generated wrapper from the fileset before deleting the directory,
    # otherwise Vivado keeps a stale reference and reports [Project 1-19].
    set old_wrappers [get_files -quiet "*${bd_name}_wrapper*"]
    if {[llength $old_wrappers] > 0} {
        remove_files $old_wrappers
    }

    set bd_file [get_files -quiet "${bd_name}.bd"]
    if {$bd_file ne ""} {
        set bd_dir [file dirname $bd_file]
        remove_files $bd_file
        file delete -force $bd_dir
    }

    # Clean up the .gen tree (Vivado 2020+ stores generated outputs there)
    set gen_dir [file normalize \
        "[get_property DIRECTORY [current_project]]/mkid_readout.gen/sources_1/bd/${bd_name}"]
    if {[file exists $gen_dir]} {
        file delete -force $gen_dir
    }
}
create_bd_design $bd_name
current_bd_design $bd_name

# ---- Zynq PS7 -----------------------------------------------------------
create_bd_cell -type ip \
    -vlnv xilinx.com:ip:processing_system7:5.5 \
    ps7

set_property -dict [list \
    CONFIG.PCW_USE_M_AXI_GP0            {1}   \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {125} \
    CONFIG.PCW_EN_CLK0_PORT             {1}   \
    CONFIG.PCW_EN_RST0_PORT             {1}   \
] [get_bd_cells ps7]

# Creates DDR and FIXED_IO external ports required by PS7
apply_bd_automation \
    -rule xilinx.com:bd_rule:processing_system7 \
    -config {
        make_external      "FIXED_IO, DDR"
        apply_board_preset "0"
        Master             "Disable"
        Slave              "Disable"
    } [get_bd_cells ps7]

# The GP0 master clock must be driven by FCLK_CLK0
connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins ps7/M_AXI_GP0_ACLK]

# ---- Processor System Reset ---------------------------------------------
create_bd_cell -type ip \
    -vlnv xilinx.com:ip:proc_sys_reset:5.0 \
    rst_125M

connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins rst_125M/slowest_sync_clk]

connect_bd_net \
    [get_bd_pins ps7/FCLK_RESET0_N] \
    [get_bd_pins rst_125M/ext_reset_in]

# ---- AXI SmartConnect (1 master → 1 slave) ------------------------------
create_bd_cell -type ip \
    -vlnv xilinx.com:ip:smartconnect:1.0 \
    axi_smc

set_property CONFIG.NUM_SI {1} [get_bd_cells axi_smc]
set_property CONFIG.NUM_MI {2} [get_bd_cells axi_smc]

connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins axi_smc/aclk]

connect_bd_net \
    [get_bd_pins rst_125M/peripheral_aresetn] \
    [get_bd_pins axi_smc/aresetn]

connect_bd_intf_net \
    [get_bd_intf_pins ps7/M_AXI_GP0] \
    [get_bd_intf_pins axi_smc/S00_AXI]

# ---- tone_gen_axi_wrap (module reference) --------------------------------
# Vivado 2020.1 requires a plain Verilog (.v) file for module references.
# tone_gen_axi_wrap.v wraps the SystemVerilog implementation.
set wrap_file [file normalize \
    "[get_property DIRECTORY [current_project]]/mkid_readout.srcs/sources_1/new/tone_gen_axi_wrap.v"]
if {[llength [get_files -quiet $wrap_file]] == 0} {
    add_files -norecurse $wrap_file
}
update_compile_order -fileset sources_1

create_bd_cell -type module -reference tone_gen_axi_wrap tone_gen_axi_0

connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins tone_gen_axi_0/s_axi_aclk]

connect_bd_net \
    [get_bd_pins rst_125M/peripheral_aresetn] \
    [get_bd_pins tone_gen_axi_0/s_axi_aresetn]

connect_bd_intf_net \
    [get_bd_intf_pins axi_smc/M00_AXI] \
    [get_bd_intf_pins tone_gen_axi_0/S_AXI]

# ---- demod_axi_wrap and its SystemVerilog dependencies ------------------
# demod_axi.sv and demod_core.sv must be explicitly registered in the
# project fileset; they are not pulled in automatically from disk.
set proj_src "[get_property DIRECTORY [current_project]]/mkid_readout.srcs/sources_1/new"
foreach sv_file {demod_core.sv demod_axi.sv demod_axi_wrap.v} {
    set f [file normalize "$proj_src/$sv_file"]
    if {[llength [get_files -quiet $f]] == 0} {
        add_files -norecurse $f
    }
}
update_compile_order -fileset sources_1

create_bd_cell -type module -reference demod_axi_wrap demod_axi_0

connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins demod_axi_0/s_axi_aclk]

connect_bd_net \
    [get_bd_pins rst_125M/peripheral_aresetn] \
    [get_bd_pins demod_axi_0/s_axi_aresetn]

connect_bd_intf_net \
    [get_bd_intf_pins axi_smc/M01_AXI] \
    [get_bd_intf_pins demod_axi_0/S_AXI]

# ---- adc_intf (module reference) ----------------------------------------
set adc_file [file normalize \
    "[get_property DIRECTORY [current_project]]/mkid_readout.srcs/sources_1/new/adc_intf.v"]
if {[llength [get_files -quiet $adc_file]] == 0} {
    add_files -norecurse $adc_file
}
update_compile_order -fileset sources_1

create_bd_cell -type module -reference adc_intf adc_intf_0

connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins adc_intf_0/fclk]

# Connect ADC outputs to demodulator inputs
connect_bd_net \
    [get_bd_pins adc_intf_0/adc_i] \
    [get_bd_pins demod_axi_0/adc_i]
connect_bd_net \
    [get_bd_pins adc_intf_0/adc_q] \
    [get_bd_pins demod_axi_0/adc_q]

# ---- ADC external ports -------------------------------------------------
create_bd_port -dir I adc_clk_p
create_bd_port -dir I adc_clk_n
create_bd_port -dir I -from 13 -to 0 adc_dat_a
create_bd_port -dir I -from 13 -to 0 adc_dat_b
create_bd_port -dir O -from 1  -to 0 adc_clk_o
create_bd_port -dir O           adc_cdcs_o

connect_bd_net [get_bd_pins adc_intf_0/adc_clk_p]  [get_bd_ports adc_clk_p]
connect_bd_net [get_bd_pins adc_intf_0/adc_clk_n]  [get_bd_ports adc_clk_n]
connect_bd_net [get_bd_pins adc_intf_0/adc_dat_a]  [get_bd_ports adc_dat_a]
connect_bd_net [get_bd_pins adc_intf_0/adc_dat_b]  [get_bd_ports adc_dat_b]
connect_bd_net [get_bd_pins adc_intf_0/adc_clk_o]  [get_bd_ports adc_clk_o]
connect_bd_net [get_bd_pins adc_intf_0/adc_cdcs_o] [get_bd_ports adc_cdcs_o]

# ---- Clocking Wizard: 250 MHz + 250 MHz@-45 deg for DAC ODDR -----------
# MMCM: 125 MHz in → 250 MHz (WRT) + 250 MHz@-45 deg (CLK)
# The -45 deg phase on clk_250p ensures DAC data is stable before CLK edge.
create_bd_cell -type ip \
    -vlnv xilinx.com:ip:clk_wiz:6.0 \
    clk_dac

# Sequential set_property required: NUM_OUT_CLKS must be committed before
# CLKOUT2_* params are visible (Vivado disables them when N=1 at create time).
set_property CONFIG.PRIM_IN_FREQ {125.000} [get_bd_cells clk_dac]
set_property CONFIG.NUM_OUT_CLKS {2}       [get_bd_cells clk_dac]
set_property CONFIG.CLKOUT2_USED {true}    [get_bd_cells clk_dac]
set_property CONFIG.CLKOUT1_REQUESTED_OUT_FREQ {250.000} [get_bd_cells clk_dac]
set_property CONFIG.CLKOUT1_REQUESTED_PHASE    {0.000}   [get_bd_cells clk_dac]
set_property CONFIG.CLKOUT2_REQUESTED_OUT_FREQ {250.000} [get_bd_cells clk_dac]
set_property CONFIG.CLKOUT2_REQUESTED_PHASE    {-45.000} [get_bd_cells clk_dac]

connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins clk_dac/clk_in1]

# Drive clk_wiz reset LOW (no external reset needed; MMCM has POR)
set cw_rst [get_bd_pins -quiet clk_dac/reset]
if {$cw_rst ne ""} {
    create_bd_cell -type ip -vlnv xilinx.com:ip:xlconstant:1.1 const_gnd
    set_property CONFIG.CONST_VAL {0} [get_bd_cells const_gnd]
    connect_bd_net [get_bd_pins const_gnd/dout] $cw_rst
}

# ---- dac_oddr: ODDR wrapper for AD9767 interleaved DDR interface ---------
set oddr_file [file normalize \
    "[get_property DIRECTORY [current_project]]/mkid_readout.srcs/sources_1/new/dac_oddr.v"]
if {[llength [get_files -quiet $oddr_file]] == 0} {
    add_files -norecurse $oddr_file
}
update_compile_order -fileset sources_1

create_bd_cell -type module -reference dac_oddr dac_oddr_0

# Clocks
connect_bd_net [get_bd_pins ps7/FCLK_CLK0]       [get_bd_pins dac_oddr_0/clk]
connect_bd_net [get_bd_pins clk_dac/clk_out1]    [get_bd_pins dac_oddr_0/clk_250]
connect_bd_net [get_bd_pins clk_dac/clk_out2]    [get_bd_pins dac_oddr_0/clk_250p]

# Reset: active-LOW from proc_sys_reset
connect_bd_net \
    [get_bd_pins rst_125M/peripheral_aresetn] \
    [get_bd_pins dac_oddr_0/rst_n]

# IQ data from tone generator (already offset binary from the wrapper)
connect_bd_net [get_bd_pins tone_gen_axi_0/i_out] [get_bd_pins dac_oddr_0/i_in]
connect_bd_net [get_bd_pins tone_gen_axi_0/q_out] [get_bd_pins dac_oddr_0/q_in]

# ---- DAC output ports ---------------------------------------------------
create_bd_port -dir O -from 13 -to 0 dac_dat_o
create_bd_port -dir O dac_clk_o
create_bd_port -dir O dac_wrt_o
create_bd_port -dir O dac_sel_o
create_bd_port -dir O dac_rst_o

connect_bd_net [get_bd_pins dac_oddr_0/dac_dat_o] [get_bd_ports dac_dat_o]
connect_bd_net [get_bd_pins dac_oddr_0/dac_clk_o] [get_bd_ports dac_clk_o]
connect_bd_net [get_bd_pins dac_oddr_0/dac_wrt_o] [get_bd_ports dac_wrt_o]
connect_bd_net [get_bd_pins dac_oddr_0/dac_sel_o] [get_bd_ports dac_sel_o]
connect_bd_net [get_bd_pins dac_oddr_0/dac_rst_o] [get_bd_ports dac_rst_o]

# ---- AXI address assignment ---------------------------------------------
# Assign AXI addresses:
#   tone_gen_axi_0 → 0x43C00000 (256 B)
#   demod_axi_0    → 0x43C10000 (4 KB)
#
# assign_bd_address auto-places the two IPs; the order is non-deterministic
# and direct assignment would cause a conflict if they land at the same address.
# Use a 3-step move via a temporary address to avoid the overlap error.
assign_bd_address

set seg_tone [lindex [get_bd_addr_segs \
    -of_objects [get_bd_addr_spaces ps7/Data] \
    -filter {NAME =~ "*tone_gen_axi*"}] 0]
set seg_demod [lindex [get_bd_addr_segs \
    -of_objects [get_bd_addr_spaces ps7/Data] \
    -filter {NAME =~ "*demod_axi*"}] 0]

if {$seg_tone ne "" && $seg_demod ne ""} {
    # Step 1: Move demod to a temporary free address (vacates its current slot)
    set_property range  4096       $seg_demod
    set_property offset 0x43C20000 $seg_demod
    # Step 2: Place tone_gen at its final address (now definitely free)
    set_property range  256        $seg_tone
    set_property offset 0x43C00000 $seg_tone
    # Step 3: Place demod at its final address (tone has left 0x43C10000)
    set_property offset 0x43C10000 $seg_demod
    puts "Assigned tone_gen_axi_0 to 0x43C00000, range 256 B"
    puts "Assigned demod_axi_0    to 0x43C10000, range 4 KB"
} elseif {$seg_tone ne ""} {
    set_property range  256        $seg_tone
    set_property offset 0x43C00000 $seg_tone
    puts "Assigned tone_gen_axi_0 to 0x43C00000, range 256 B"
    puts "WARNING: demod_axi_0 segment not found — assign manually."
} else {
    puts "WARNING: Address segments not found. Assign manually in the Address Editor."
}

# ---- Validate and save --------------------------------------------------
validate_bd_design
save_bd_design

# ---- Generate wrapper and set as synthesis top --------------------------
make_wrapper \
    -files [get_files ${bd_name}.bd] \
    -top

set wrapper [glob -nocomplain \
    [get_property DIRECTORY [current_project]]/mkid_readout.gen/sources_1/bd/${bd_name}/hdl/${bd_name}_wrapper.{v,vhd}]

if {[llength $wrapper] == 0} {
    # Older Vivado puts generated files under srcs instead of .gen
    set wrapper [glob -nocomplain \
        [get_property DIRECTORY [current_project]]/mkid_readout.srcs/sources_1/bd/${bd_name}/hdl/${bd_name}_wrapper.{v,vhd}]
}

if {[llength $wrapper] > 0} {
    add_files -norecurse [lindex $wrapper 0]
    set_property top mkid_bd_wrapper [current_fileset]
    update_compile_order -fileset sources_1
    puts "Top set to 'mkid_bd_wrapper'. Ready for synthesis."
} else {
    puts "WARNING: Wrapper file not found. Add it manually from the Sources panel."
    puts "Right-click the block design in Sources → Create HDL Wrapper."
}

puts ""
puts "Done. Block design summary:"
puts "  PS7 FCLK0               = 125 MHz"
puts "  tone_gen_axi base addr  = 0x43C00000  (256 B)"
puts "  demod_axi    base addr  = 0x43C10000  (4 KB)"
puts "  AXI GP0 data width      = 32 bit"
puts "  MMCM (clk_dac)          : 250 MHz + 250 MHz@-45 deg"
puts "  DAC ports (interleaved) : dac_dat_o\[13:0\], dac_clk_o, dac_wrt_o, dac_sel_o, dac_rst_o"
puts "  ADC ports               : adc_clk_p/n, adc_dat_a\[13:0\], adc_dat_b\[13:0\]"
puts "                            adc_clk_o\[1:0\], adc_cdcs_o"
