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
# get_bd_designs only sees BDs loaded in memory; open the file first if needed.
if {[llength [get_bd_designs -quiet $bd_name]] == 0} {
    set _existing [get_files -quiet "${bd_name}.bd"]
    if {$_existing ne ""} { catch {open_bd_design $_existing} }
}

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

# Module references require automatic compile order; switch if the project
# was left in manual mode (source_mgmt_mode = None).
set_property source_mgmt_mode All [current_project]
update_compile_order -fileset sources_1

# ---- Zynq PS7 -----------------------------------------------------------
create_bd_cell -type ip \
    -vlnv xilinx.com:ip:processing_system7:5.5 \
    ps7

set_property -dict [list \
    CONFIG.PCW_USE_M_AXI_GP0            {1}   \
    CONFIG.PCW_FPGA0_PERIPHERAL_FREQMHZ {125} \
    CONFIG.PCW_EN_CLK0_PORT             {1}   \
    CONFIG.PCW_EN_RST0_PORT             {1}   \
    CONFIG.PCW_USE_S_AXI_ACP            {1}   \
    CONFIG.PCW_USE_S_AXI_HP0            {1}   \
    CONFIG.PCW_S_AXI_HP0_DATA_WIDTH     {32}  \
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

# ACP slave clock — M_AXI_S2MM data writes go to DDR via ACP
connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins ps7/S_AXI_ACP_ACLK]

# HP0 slave clock — M_AXI_SG descriptor reads/writes go to DDR via HP0 (32-bit)
connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins ps7/S_AXI_HP0_ACLK]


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
set_property CONFIG.NUM_MI {3} [get_bd_cells axi_smc]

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

# ---- AXI DMA (S2MM only — stream-to-memory, no scatter-gather) ----------
#
# Data path: demod_axi_0 AXIS → axi_dma_0 → acp_smc → ps7 ACP → DDR
# Control:   ps7 GP0 → axi_smc M02 → axi_dma_0 S_AXI_LITE
# Interrupt: axi_dma_0 s2mm_introut → ps7 IRQ_F2P
#
# Packet size: 32 flits × 32 bits = 128 bytes (I[0..15] then Q[0..15]).
# M_AXI data width = 64 bit to match ACP's native 64-bit interface.
# acp_smc then only does AXI4→AXI3 protocol conversion (no width conversion),
# which avoids the startup AWREADY stall seen with 32-bit M_AXI + width upsizing.
# c_s2mm_tdata_width stays 32 bit; the DMA packs two 32-bit stream beats into
# each 64-bit AXI write internally.  Data layout in DDR is identical (LE int32).
create_bd_cell -type ip \
    -vlnv xilinx.com:ip:axi_dma:7.1 \
    axi_dma_0

set_property -dict [list \
    CONFIG.c_include_mm2s            {0}  \
    CONFIG.c_include_s2mm            {1}  \
    CONFIG.c_include_sg              {1}  \
    CONFIG.c_s2mm_burst_size         {16} \
    CONFIG.c_m_axi_s2mm_data_width   {64} \
    CONFIG.c_s2mm_tdata_width        {32} \
    CONFIG.c_sg_length_width         {23} \
    CONFIG.c_sg_use_stsapp_length    {0}  \
    CONFIG.c_sg_include_stscntrl_strm {0} \
] [get_bd_cells axi_dma_0]

# Clocks — single clock domain (125 MHz)
connect_bd_net [get_bd_pins ps7/FCLK_CLK0] [get_bd_pins axi_dma_0/s_axi_lite_aclk]
connect_bd_net [get_bd_pins ps7/FCLK_CLK0] [get_bd_pins axi_dma_0/m_axi_s2mm_aclk]
connect_bd_net [get_bd_pins ps7/FCLK_CLK0] [get_bd_pins axi_dma_0/m_axi_sg_aclk]

# s_axis_s2mm_aclk exists only in some IP versions; connect conditionally
set s2mm_axis_clk [get_bd_pins -quiet axi_dma_0/s_axis_s2mm_aclk]
if {$s2mm_axis_clk ne ""} {
    connect_bd_net [get_bd_pins ps7/FCLK_CLK0] $s2mm_axis_clk
}

# Reset (active-low)
connect_bd_net \
    [get_bd_pins rst_125M/peripheral_aresetn] \
    [get_bd_pins axi_dma_0/axi_resetn]

# Control registers: PS GP0 → SmartConnect M02 → DMA S_AXI_LITE
connect_bd_intf_net \
    [get_bd_intf_pins axi_smc/M02_AXI] \
    [get_bd_intf_pins axi_dma_0/S_AXI_LITE]

# Data path: M_AXI_S2MM (64-bit) → acp_smc (NUM_SI=1) → ps7 ACP (64-bit) → DDR
#
# Single-master SmartConnect: no arbiter, only AXI4→AXI3 protocol conversion.
# DMA writes I/Q data non-coherently (AWUSER=0) straight to DDR.
# CPU reads data via /dev/mem O_SYNC — also straight DDR. No cache involved.
create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 acp_smc
set_property CONFIG.NUM_SI {1} [get_bd_cells acp_smc]
set_property CONFIG.NUM_MI {1} [get_bd_cells acp_smc]

connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins acp_smc/aclk]
connect_bd_net \
    [get_bd_pins rst_125M/peripheral_aresetn] \
    [get_bd_pins acp_smc/aresetn]
connect_bd_intf_net \
    [get_bd_intf_pins axi_dma_0/M_AXI_S2MM] \
    [get_bd_intf_pins acp_smc/S00_AXI]
connect_bd_intf_net \
    [get_bd_intf_pins acp_smc/M00_AXI] \
    [get_bd_intf_pins ps7/S_AXI_ACP]

# SG descriptor path: M_AXI_SG (32-bit) → sg_smc (NUM_SI=1) → ps7 HP0 (32-bit) → DDR
#
# HP0 configured as 32-bit (PCW_S_AXI_HP0_DATA_WIDTH=32) so the SmartConnect
# only does AXI4→AXI3 protocol conversion — no data-width upsizing at all.
# This eliminates the SmartConnect WSTRB alignment bug that dropped BD STATUS
# writes when upsizing from 32-bit M_AXI_SG to a 64-bit port.
# CPU writes descriptors via O_SYNC (→ DDR directly); DMA reads via HP0 (→ DDR).
create_bd_cell -type ip -vlnv xilinx.com:ip:smartconnect:1.0 sg_smc
set_property CONFIG.NUM_SI {1} [get_bd_cells sg_smc]
set_property CONFIG.NUM_MI {1} [get_bd_cells sg_smc]

connect_bd_net \
    [get_bd_pins ps7/FCLK_CLK0] \
    [get_bd_pins sg_smc/aclk]
connect_bd_net \
    [get_bd_pins rst_125M/peripheral_aresetn] \
    [get_bd_pins sg_smc/aresetn]
connect_bd_intf_net \
    [get_bd_intf_pins axi_dma_0/M_AXI_SG] \
    [get_bd_intf_pins sg_smc/S00_AXI]
connect_bd_intf_net \
    [get_bd_intf_pins sg_smc/M00_AXI] \
    [get_bd_intf_pins ps7/S_AXI_HP0]

# AXI Stream: demod_axi_0 → DMA input
# Vivado infers an AXI Stream interface bundle (M_AXIS) from the m_axis_t*
# port names on the module reference — use connect_bd_intf_net, not pin-by-pin.
# m_axis_tkeep is hardwired to 4'hF inside demod_axi.sv.
connect_bd_intf_net \
    [get_bd_intf_pins demod_axi_0/m_axis] \
    [get_bd_intf_pins axi_dma_0/S_AXIS_S2MM]
# FREQ_HZ propagation is handled by X_INTERFACE_PARAMETER in demod_axi_wrap.v:
# s_axi_aclk is declared with ASSOCIATED_BUSIF "s_axi:m_axis", so Vivado's
# clock propagation assigns 125 MHz to m_axis during validate_bd_design.

# s2mm_introut is NOT connected to IRQ_F2P.
# We poll DMASR.Idle (bit 1) from userspace with IOC_IrqEn=0.
# A level-triggered IRQ_F2P with no Linux handler causes an interrupt storm
# that locks the CPU whenever a transfer completes.

# ---- AXI address assignment ---------------------------------------------
# Slave addresses (PS GP0 view):
#   tone_gen_axi_0 → 0x43C00000  (256 B)
#   demod_axi_0    → 0x43C10000  (4 KB)
#   axi_dma_0      → 0x43C20000  (4 KB)
#
# Strategy: park all three at non-overlapping temp addresses first, then
# place each at its final address.  This avoids conflicts regardless of the
# order assign_bd_address chooses.
assign_bd_address

set seg_tone  [lindex [get_bd_addr_segs \
    -of_objects [get_bd_addr_spaces ps7/Data] \
    -filter {NAME =~ "*tone_gen_axi*"}] 0]
set seg_demod [lindex [get_bd_addr_segs \
    -of_objects [get_bd_addr_spaces ps7/Data] \
    -filter {NAME =~ "*demod_axi*"}] 0]
set seg_dma   [lindex [get_bd_addr_segs \
    -of_objects [get_bd_addr_spaces ps7/Data] \
    -filter {NAME =~ "*axi_dma*"}] 0]

# Step 1: Park all at temp addresses (0x43C3/4/5_0000 — well above final range)
if {$seg_tone  ne ""} { set_property range 4096 $seg_tone;  set_property offset 0x43C30000 $seg_tone  }
if {$seg_demod ne ""} { set_property range 4096 $seg_demod; set_property offset 0x43C40000 $seg_demod }
if {$seg_dma   ne ""} { set_property range 4096 $seg_dma;   set_property offset 0x43C50000 $seg_dma   }

# Step 2: Place each at its final address (no overlaps possible now)
if {$seg_tone  ne ""} {
    set_property range  256        $seg_tone
    set_property offset 0x43C00000 $seg_tone
    puts "Assigned tone_gen_axi_0 → 0x43C00000  (256 B)"
} else { puts "WARNING: tone_gen_axi_0 address segment not found." }

if {$seg_demod ne ""} {
    set_property range  4096       $seg_demod
    set_property offset 0x43C10000 $seg_demod
    puts "Assigned demod_axi_0    → 0x43C10000  (4 KB)"
} else { puts "WARNING: demod_axi_0 address segment not found." }

if {$seg_dma   ne ""} {
    set_property range  4096       $seg_dma
    set_property offset 0x43C20000 $seg_dma
    puts "Assigned axi_dma_0      → 0x43C20000  (4 KB)"
} else { puts "WARNING: axi_dma_0 address segment not found." }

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
puts "  tone_gen_axi base addr  = 0x43C00000  (256 B)   — TX NCO control"
puts "  demod_axi    base addr  = 0x43C10000  (4 KB)    — RX DDC control + I/Q regs"
puts "  axi_dma_0    base addr  = 0x43C20000  (4 KB)    — DMA control (S2MM)"
puts "  AXI GP0 data width      = 32 bit"
puts "  AXI ACP  (acp_smc)      = S2MM data only (NUM_SI=1, 64-bit, AXI4→AXI3)"
puts "  AXI HP0  (sg_smc)       = SG descriptors only (NUM_SI=1, 32-bit, no upsizing)"
puts "  DMA mode                = Scatter-Gather S2MM (c_include_sg=1)"
puts "  IRQ_F2P\[0\]              = not connected (poll DMASR.Idle / BD STATUS.Cmplt)"
puts "  DMA packet              = 128 bytes: I\[0..15\] + Q\[0..15\], one per acc_len window"
puts "  MMCM (clk_dac)          : 250 MHz + 250 MHz@-45 deg"
puts "  DAC ports (interleaved) : dac_dat_o\[13:0\], dac_clk_o, dac_wrt_o, dac_sel_o, dac_rst_o"
puts "  ADC ports               : adc_clk_p/n, adc_dat_a\[13:0\], adc_dat_b\[13:0\]"
puts "                            adc_clk_o\[1:0\], adc_cdcs_o"
