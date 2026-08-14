// Copyright 1986-2020 Xilinx, Inc. All Rights Reserved.
// --------------------------------------------------------------------------------
// Tool Version: Vivado v.2020.1 (lin64) Build 2902540 Wed May 27 19:54:35 MDT 2020
// Date        : Fri Aug 14 20:31:38 2026
// Host        : francoborg running 64-bit Debian GNU/Linux 12 (bookworm)
// Command     : write_verilog -force -mode synth_stub -rename_top decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix -prefix
//               decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_ mkid_bd_adc_intf_0_0_stub.v
// Design      : mkid_bd_adc_intf_0_0
// Purpose     : Stub declaration of top-level module interface
// Device      : xc7z010clg400-1
// --------------------------------------------------------------------------------

// This empty module with port declaration file causes synthesis tools to infer a black box for IP.
// The synthesis directives are for Synopsys Synplify support to prevent IO buffer insertion.
// Please paste the declaration into a Verilog source file or add the file as an additional source.
(* x_core_info = "adc_intf,Vivado 2020.1" *)
module decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix(fclk, adc_clk_p, adc_clk_n, adc_dat_a, adc_dat_b, 
  adc_clk_o, adc_cdcs_o, adc_i, adc_q)
/* synthesis syn_black_box black_box_pad_pin="fclk,adc_clk_p,adc_clk_n,adc_dat_a[13:0],adc_dat_b[13:0],adc_clk_o[1:0],adc_cdcs_o,adc_i[13:0],adc_q[13:0]" */;
  input fclk;
  input adc_clk_p;
  input adc_clk_n;
  input [13:0]adc_dat_a;
  input [13:0]adc_dat_b;
  output [1:0]adc_clk_o;
  output adc_cdcs_o;
  output [13:0]adc_i;
  output [13:0]adc_q;
endmodule
