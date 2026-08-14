// Copyright 1986-2020 Xilinx, Inc. All Rights Reserved.
// --------------------------------------------------------------------------------
// Tool Version: Vivado v.2020.1 (lin64) Build 2902540 Wed May 27 19:54:35 MDT 2020
// Date        : Fri Aug 14 20:31:37 2026
// Host        : francoborg running 64-bit Debian GNU/Linux 12 (bookworm)
// Command     : write_verilog -force -mode synth_stub -rename_top decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix -prefix
//               decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_ mkid_bd_dac_oddr_0_0_stub.v
// Design      : mkid_bd_dac_oddr_0_0
// Purpose     : Stub declaration of top-level module interface
// Device      : xc7z010clg400-1
// --------------------------------------------------------------------------------

// This empty module with port declaration file causes synthesis tools to infer a black box for IP.
// The synthesis directives are for Synopsys Synplify support to prevent IO buffer insertion.
// Please paste the declaration into a Verilog source file or add the file as an additional source.
(* x_core_info = "dac_oddr,Vivado 2020.1" *)
module decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix(clk, clk_250, clk_250p, rst_n, i_in, q_in, dac_dat_o, 
  dac_clk_o, dac_wrt_o, dac_sel_o, dac_rst_o)
/* synthesis syn_black_box black_box_pad_pin="clk,clk_250,clk_250p,rst_n,i_in[13:0],q_in[13:0],dac_dat_o[13:0],dac_clk_o,dac_wrt_o,dac_sel_o,dac_rst_o" */;
  input clk;
  input clk_250;
  input clk_250p;
  input rst_n;
  input [13:0]i_in;
  input [13:0]q_in;
  output [13:0]dac_dat_o;
  output dac_clk_o;
  output dac_wrt_o;
  output dac_sel_o;
  output dac_rst_o;
endmodule
