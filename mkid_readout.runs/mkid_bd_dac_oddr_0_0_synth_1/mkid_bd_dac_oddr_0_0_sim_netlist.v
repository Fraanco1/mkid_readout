// Copyright 1986-2020 Xilinx, Inc. All Rights Reserved.
// --------------------------------------------------------------------------------
// Tool Version: Vivado v.2020.1 (lin64) Build 2902540 Wed May 27 19:54:35 MDT 2020
// Date        : Fri Aug 14 17:35:18 2026
// Host        : francoborg running 64-bit Debian GNU/Linux 12 (bookworm)
// Command     : write_verilog -force -mode funcsim -rename_top decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix -prefix
//               decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_ mkid_bd_dac_oddr_0_0_sim_netlist.v
// Design      : mkid_bd_dac_oddr_0_0
// Purpose     : This verilog netlist is a functional simulation representation of the design and should not be modified
//               or synthesized. This netlist cannot be used for SDF annotated simulation.
// Device      : xc7z010clg400-1
// --------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_dac_oddr
   (dac_clk_o,
    dac_wrt_o,
    dac_sel_o,
    dac_rst_o,
    dac_dat_o,
    clk_250p,
    clk_250,
    clk,
    q_in,
    i_in,
    rst_n);
  output dac_clk_o;
  output dac_wrt_o;
  output dac_sel_o;
  output dac_rst_o;
  output [13:0]dac_dat_o;
  input clk_250p;
  input clk_250;
  input clk;
  input [13:0]q_in;
  input [13:0]i_in;
  input rst_n;

  wire clk;
  wire clk_250;
  wire clk_250p;
  wire dac_clk_o;
  wire [13:0]dac_dat_o;
  wire dac_rst_o;
  wire dac_sel_o;
  wire dac_wrt_o;
  wire [13:0]i_in;
  wire [13:0]q_in;
  wire rst;
  wire rst_n;
  wire \NLW_g_dat[0].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[10].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[11].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[12].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[13].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[1].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[2].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[3].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[4].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[5].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[6].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[7].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[8].u_dat_S_UNCONNECTED ;
  wire \NLW_g_dat[9].u_dat_S_UNCONNECTED ;
  wire NLW_u_clk_R_UNCONNECTED;
  wire NLW_u_clk_S_UNCONNECTED;
  wire NLW_u_rst_R_UNCONNECTED;
  wire NLW_u_rst_S_UNCONNECTED;
  wire NLW_u_sel_S_UNCONNECTED;
  wire NLW_u_wrt_R_UNCONNECTED;
  wire NLW_u_wrt_S_UNCONNECTED;

  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[0].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[0]),
        .D2(i_in[0]),
        .Q(dac_dat_o[0]),
        .R(rst),
        .S(\NLW_g_dat[0].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[10].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[10]),
        .D2(i_in[10]),
        .Q(dac_dat_o[10]),
        .R(rst),
        .S(\NLW_g_dat[10].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[11].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[11]),
        .D2(i_in[11]),
        .Q(dac_dat_o[11]),
        .R(rst),
        .S(\NLW_g_dat[11].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[12].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[12]),
        .D2(i_in[12]),
        .Q(dac_dat_o[12]),
        .R(rst),
        .S(\NLW_g_dat[12].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[13].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[13]),
        .D2(i_in[13]),
        .Q(dac_dat_o[13]),
        .R(rst),
        .S(\NLW_g_dat[13].u_dat_S_UNCONNECTED ));
  LUT1 #(
    .INIT(2'h1)) 
    \g_dat[13].u_dat_i_1 
       (.I0(rst_n),
        .O(rst));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[1].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[1]),
        .D2(i_in[1]),
        .Q(dac_dat_o[1]),
        .R(rst),
        .S(\NLW_g_dat[1].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[2].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[2]),
        .D2(i_in[2]),
        .Q(dac_dat_o[2]),
        .R(rst),
        .S(\NLW_g_dat[2].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[3].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[3]),
        .D2(i_in[3]),
        .Q(dac_dat_o[3]),
        .R(rst),
        .S(\NLW_g_dat[3].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[4].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[4]),
        .D2(i_in[4]),
        .Q(dac_dat_o[4]),
        .R(rst),
        .S(\NLW_g_dat[4].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[5].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[5]),
        .D2(i_in[5]),
        .Q(dac_dat_o[5]),
        .R(rst),
        .S(\NLW_g_dat[5].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[6].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[6]),
        .D2(i_in[6]),
        .Q(dac_dat_o[6]),
        .R(rst),
        .S(\NLW_g_dat[6].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[7].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[7]),
        .D2(i_in[7]),
        .Q(dac_dat_o[7]),
        .R(rst),
        .S(\NLW_g_dat[7].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[8].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[8]),
        .D2(i_in[8]),
        .Q(dac_dat_o[8]),
        .R(rst),
        .S(\NLW_g_dat[8].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    \g_dat[9].u_dat 
       (.C(clk),
        .CE(1'b1),
        .D1(q_in[9]),
        .D2(i_in[9]),
        .Q(dac_dat_o[9]),
        .R(rst),
        .S(\NLW_g_dat[9].u_dat_S_UNCONNECTED ));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "TRUE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    u_clk
       (.C(clk_250p),
        .CE(1'b1),
        .D1(1'b0),
        .D2(1'b1),
        .Q(dac_clk_o),
        .R(NLW_u_clk_R_UNCONNECTED),
        .S(NLW_u_clk_S_UNCONNECTED));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "TRUE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b1),
    .IS_D2_INVERTED(1'b1),
    .SRTYPE("SYNC")) 
    u_rst
       (.C(clk),
        .CE(1'b1),
        .D1(rst_n),
        .D2(rst_n),
        .Q(dac_rst_o),
        .R(NLW_u_rst_R_UNCONNECTED),
        .S(NLW_u_rst_S_UNCONNECTED));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "FALSE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    u_sel
       (.C(clk),
        .CE(1'b1),
        .D1(1'b1),
        .D2(1'b0),
        .Q(dac_sel_o),
        .R(rst),
        .S(NLW_u_sel_S_UNCONNECTED));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* OPT_MODIFIED = "MLO" *) 
  (* __SRVAL = "TRUE" *) 
  ODDR #(
    .DDR_CLK_EDGE("SAME_EDGE"),
    .INIT(1'b0),
    .IS_C_INVERTED(1'b0),
    .IS_D1_INVERTED(1'b0),
    .IS_D2_INVERTED(1'b0),
    .SRTYPE("SYNC")) 
    u_wrt
       (.C(clk_250),
        .CE(1'b1),
        .D1(1'b0),
        .D2(1'b1),
        .Q(dac_wrt_o),
        .R(NLW_u_wrt_R_UNCONNECTED),
        .S(NLW_u_wrt_S_UNCONNECTED));
endmodule

(* CHECK_LICENSE_TYPE = "mkid_bd_dac_oddr_0_0,dac_oddr,{}" *) (* downgradeipidentifiedwarnings = "yes" *) (* ip_definition_source = "module_ref" *) 
(* x_core_info = "dac_oddr,Vivado 2020.1" *) 
(* NotValidForBitStream *)
module decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix
   (clk,
    clk_250,
    clk_250p,
    rst_n,
    i_in,
    q_in,
    dac_dat_o,
    dac_clk_o,
    dac_wrt_o,
    dac_sel_o,
    dac_rst_o);
  (* x_interface_info = "xilinx.com:signal:clock:1.0 clk CLK" *) (* x_interface_parameter = "FREQ_HZ 125000000, ASSOCIATED_RESET rst_n" *) input clk;
  (* x_interface_info = "xilinx.com:signal:clock:1.0 clk_250 CLK" *) (* x_interface_parameter = "FREQ_HZ 250000000" *) input clk_250;
  (* x_interface_info = "xilinx.com:signal:clock:1.0 clk_250p CLK" *) (* x_interface_parameter = "FREQ_HZ 250000000" *) input clk_250p;
  (* x_interface_info = "xilinx.com:signal:reset:1.0 rst_n RST" *) (* x_interface_parameter = "XIL_INTERFACENAME rst_n, POLARITY ACTIVE_LOW, INSERT_VIP 0" *) input rst_n;
  input [13:0]i_in;
  input [13:0]q_in;
  output [13:0]dac_dat_o;
  output dac_clk_o;
  output dac_wrt_o;
  output dac_sel_o;
  output dac_rst_o;

  wire clk;
  wire clk_250;
  wire clk_250p;
  wire dac_clk_o;
  wire [13:0]dac_dat_o;
  wire dac_rst_o;
  wire dac_sel_o;
  wire dac_wrt_o;
  wire [13:0]i_in;
  wire [13:0]q_in;
  wire rst_n;

  decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_dac_oddr U0
       (.clk(clk),
        .clk_250(clk_250),
        .clk_250p(clk_250p),
        .dac_clk_o(dac_clk_o),
        .dac_dat_o(dac_dat_o),
        .dac_rst_o(dac_rst_o),
        .dac_sel_o(dac_sel_o),
        .dac_wrt_o(dac_wrt_o),
        .i_in(i_in),
        .q_in(q_in),
        .rst_n(rst_n));
endmodule
`ifndef GLBL
`define GLBL
`timescale  1 ps / 1 ps

module glbl ();

    parameter ROC_WIDTH = 100000;
    parameter TOC_WIDTH = 0;
    parameter GRES_WIDTH = 10000;
    parameter GRES_START = 10000;

//--------   STARTUP Globals --------------
    wire GSR;
    wire GTS;
    wire GWE;
    wire PRLD;
    wire GRESTORE;
    tri1 p_up_tmp;
    tri (weak1, strong0) PLL_LOCKG = p_up_tmp;

    wire PROGB_GLBL;
    wire CCLKO_GLBL;
    wire FCSBO_GLBL;
    wire [3:0] DO_GLBL;
    wire [3:0] DI_GLBL;
   
    reg GSR_int;
    reg GTS_int;
    reg PRLD_int;
    reg GRESTORE_int;

//--------   JTAG Globals --------------
    wire JTAG_TDO_GLBL;
    wire JTAG_TCK_GLBL;
    wire JTAG_TDI_GLBL;
    wire JTAG_TMS_GLBL;
    wire JTAG_TRST_GLBL;

    reg JTAG_CAPTURE_GLBL;
    reg JTAG_RESET_GLBL;
    reg JTAG_SHIFT_GLBL;
    reg JTAG_UPDATE_GLBL;
    reg JTAG_RUNTEST_GLBL;

    reg JTAG_SEL1_GLBL = 0;
    reg JTAG_SEL2_GLBL = 0 ;
    reg JTAG_SEL3_GLBL = 0;
    reg JTAG_SEL4_GLBL = 0;

    reg JTAG_USER_TDO1_GLBL = 1'bz;
    reg JTAG_USER_TDO2_GLBL = 1'bz;
    reg JTAG_USER_TDO3_GLBL = 1'bz;
    reg JTAG_USER_TDO4_GLBL = 1'bz;

    assign (strong1, weak0) GSR = GSR_int;
    assign (strong1, weak0) GTS = GTS_int;
    assign (weak1, weak0) PRLD = PRLD_int;
    assign (strong1, weak0) GRESTORE = GRESTORE_int;

    initial begin
	GSR_int = 1'b1;
	PRLD_int = 1'b1;
	#(ROC_WIDTH)
	GSR_int = 1'b0;
	PRLD_int = 1'b0;
    end

    initial begin
	GTS_int = 1'b1;
	#(TOC_WIDTH)
	GTS_int = 1'b0;
    end

    initial begin 
	GRESTORE_int = 1'b0;
	#(GRES_START);
	GRESTORE_int = 1'b1;
	#(GRES_WIDTH);
	GRESTORE_int = 1'b0;
    end

endmodule
`endif
