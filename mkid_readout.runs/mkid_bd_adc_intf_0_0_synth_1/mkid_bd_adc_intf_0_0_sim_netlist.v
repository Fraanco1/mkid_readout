// Copyright 1986-2020 Xilinx, Inc. All Rights Reserved.
// --------------------------------------------------------------------------------
// Tool Version: Vivado v.2020.1 (lin64) Build 2902540 Wed May 27 19:54:35 MDT 2020
// Date        : Fri Aug 14 20:31:38 2026
// Host        : francoborg running 64-bit Debian GNU/Linux 12 (bookworm)
// Command     : write_verilog -force -mode funcsim -rename_top decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix -prefix
//               decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_ mkid_bd_adc_intf_0_0_sim_netlist.v
// Design      : mkid_bd_adc_intf_0_0
// Purpose     : This verilog netlist is a functional simulation representation of the design and should not be modified
//               or synthesized. This netlist cannot be used for SDF annotated simulation.
// Device      : xc7z010clg400-1
// --------------------------------------------------------------------------------
`timescale 1 ps / 1 ps

module decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_adc_intf
   (adc_clk_o,
    adc_i,
    adc_q,
    adc_clk_p,
    adc_clk_n,
    fclk,
    adc_dat_a,
    adc_dat_b);
  output [1:0]adc_clk_o;
  output [13:0]adc_i;
  output [13:0]adc_q;
  input adc_clk_p;
  input adc_clk_n;
  input fclk;
  input [13:0]adc_dat_a;
  input [13:0]adc_dat_b;

  wire adc_clk_n;
  wire [1:0]adc_clk_o;
  wire adc_clk_p;
  wire [13:0]adc_dat_a;
  wire [13:0]adc_dat_a_iob;
  wire [13:0]adc_dat_b;
  wire [13:0]adc_dat_b_iob;
  wire [13:0]adc_i;
  wire [13:0]adc_q;
  wire fclk;
  wire NLW_ibufds_adc_clk_O_UNCONNECTED;
  wire NLW_oddr_clk_n_R_UNCONNECTED;
  wire NLW_oddr_clk_n_S_UNCONNECTED;
  wire NLW_oddr_clk_p_R_UNCONNECTED;
  wire NLW_oddr_clk_p_S_UNCONNECTED;

  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[0] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[0]),
        .Q(adc_dat_a_iob[0]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[10] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[10]),
        .Q(adc_dat_a_iob[10]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[11] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[11]),
        .Q(adc_dat_a_iob[11]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[12] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[12]),
        .Q(adc_dat_a_iob[12]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[13] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[13]),
        .Q(adc_dat_a_iob[13]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[1] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[1]),
        .Q(adc_dat_a_iob[1]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[2] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[2]),
        .Q(adc_dat_a_iob[2]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[3] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[3]),
        .Q(adc_dat_a_iob[3]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[4] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[4]),
        .Q(adc_dat_a_iob[4]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[5] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[5]),
        .Q(adc_dat_a_iob[5]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[6] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[6]),
        .Q(adc_dat_a_iob[6]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[7] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[7]),
        .Q(adc_dat_a_iob[7]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[8] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[8]),
        .Q(adc_dat_a_iob[8]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_a_iob_reg[9] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a[9]),
        .Q(adc_dat_a_iob[9]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[0] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[0]),
        .Q(adc_dat_b_iob[0]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[10] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[10]),
        .Q(adc_dat_b_iob[10]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[11] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[11]),
        .Q(adc_dat_b_iob[11]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[12] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[12]),
        .Q(adc_dat_b_iob[12]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[13] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[13]),
        .Q(adc_dat_b_iob[13]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[1] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[1]),
        .Q(adc_dat_b_iob[1]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[2] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[2]),
        .Q(adc_dat_b_iob[2]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[3] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[3]),
        .Q(adc_dat_b_iob[3]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[4] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[4]),
        .Q(adc_dat_b_iob[4]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[5] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[5]),
        .Q(adc_dat_b_iob[5]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[6] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[6]),
        .Q(adc_dat_b_iob[6]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[7] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[7]),
        .Q(adc_dat_b_iob[7]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[8] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[8]),
        .Q(adc_dat_b_iob[8]),
        .R(1'b0));
  (* IOB = "TRUE" *) 
  FDRE \adc_dat_b_iob_reg[9] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b[9]),
        .Q(adc_dat_b_iob[9]),
        .R(1'b0));
  FDRE \adc_i_reg[0] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[0]),
        .Q(adc_i[0]),
        .R(1'b0));
  FDRE \adc_i_reg[10] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[10]),
        .Q(adc_i[10]),
        .R(1'b0));
  FDRE \adc_i_reg[11] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[11]),
        .Q(adc_i[11]),
        .R(1'b0));
  FDRE \adc_i_reg[12] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[12]),
        .Q(adc_i[12]),
        .R(1'b0));
  FDRE \adc_i_reg[13] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[13]),
        .Q(adc_i[13]),
        .R(1'b0));
  FDRE \adc_i_reg[1] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[1]),
        .Q(adc_i[1]),
        .R(1'b0));
  FDRE \adc_i_reg[2] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[2]),
        .Q(adc_i[2]),
        .R(1'b0));
  FDRE \adc_i_reg[3] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[3]),
        .Q(adc_i[3]),
        .R(1'b0));
  FDRE \adc_i_reg[4] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[4]),
        .Q(adc_i[4]),
        .R(1'b0));
  FDRE \adc_i_reg[5] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[5]),
        .Q(adc_i[5]),
        .R(1'b0));
  FDRE \adc_i_reg[6] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[6]),
        .Q(adc_i[6]),
        .R(1'b0));
  FDRE \adc_i_reg[7] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[7]),
        .Q(adc_i[7]),
        .R(1'b0));
  FDRE \adc_i_reg[8] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[8]),
        .Q(adc_i[8]),
        .R(1'b0));
  FDRE \adc_i_reg[9] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_a_iob[9]),
        .Q(adc_i[9]),
        .R(1'b0));
  FDRE \adc_q_reg[0] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[0]),
        .Q(adc_q[0]),
        .R(1'b0));
  FDRE \adc_q_reg[10] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[10]),
        .Q(adc_q[10]),
        .R(1'b0));
  FDRE \adc_q_reg[11] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[11]),
        .Q(adc_q[11]),
        .R(1'b0));
  FDRE \adc_q_reg[12] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[12]),
        .Q(adc_q[12]),
        .R(1'b0));
  FDRE \adc_q_reg[13] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[13]),
        .Q(adc_q[13]),
        .R(1'b0));
  FDRE \adc_q_reg[1] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[1]),
        .Q(adc_q[1]),
        .R(1'b0));
  FDRE \adc_q_reg[2] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[2]),
        .Q(adc_q[2]),
        .R(1'b0));
  FDRE \adc_q_reg[3] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[3]),
        .Q(adc_q[3]),
        .R(1'b0));
  FDRE \adc_q_reg[4] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[4]),
        .Q(adc_q[4]),
        .R(1'b0));
  FDRE \adc_q_reg[5] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[5]),
        .Q(adc_q[5]),
        .R(1'b0));
  FDRE \adc_q_reg[6] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[6]),
        .Q(adc_q[6]),
        .R(1'b0));
  FDRE \adc_q_reg[7] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[7]),
        .Q(adc_q[7]),
        .R(1'b0));
  FDRE \adc_q_reg[8] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[8]),
        .Q(adc_q[8]),
        .R(1'b0));
  FDRE \adc_q_reg[9] 
       (.C(fclk),
        .CE(1'b1),
        .D(adc_dat_b_iob[9]),
        .Q(adc_q[9]),
        .R(1'b0));
  (* BOX_TYPE = "PRIMITIVE" *) 
  (* CAPACITANCE = "DONT_CARE" *) 
  (* DONT_TOUCH *) 
  (* IBUF_DELAY_VALUE = "0" *) 
  (* IFD_DELAY_VALUE = "AUTO" *) 
  IBUFDS ibufds_adc_clk
       (.I(adc_clk_p),
        .IB(adc_clk_n),
        .O(NLW_ibufds_adc_clk_O_UNCONNECTED));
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
    oddr_clk_n
       (.C(fclk),
        .CE(1'b1),
        .D1(1'b0),
        .D2(1'b1),
        .Q(adc_clk_o[1]),
        .R(NLW_oddr_clk_n_R_UNCONNECTED),
        .S(NLW_oddr_clk_n_S_UNCONNECTED));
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
    oddr_clk_p
       (.C(fclk),
        .CE(1'b1),
        .D1(1'b1),
        .D2(1'b0),
        .Q(adc_clk_o[0]),
        .R(NLW_oddr_clk_p_R_UNCONNECTED),
        .S(NLW_oddr_clk_p_S_UNCONNECTED));
endmodule

(* CHECK_LICENSE_TYPE = "mkid_bd_adc_intf_0_0,adc_intf,{}" *) (* downgradeipidentifiedwarnings = "yes" *) (* ip_definition_source = "module_ref" *) 
(* x_core_info = "adc_intf,Vivado 2020.1" *) 
(* NotValidForBitStream *)
module decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix
   (fclk,
    adc_clk_p,
    adc_clk_n,
    adc_dat_a,
    adc_dat_b,
    adc_clk_o,
    adc_cdcs_o,
    adc_i,
    adc_q);
  input fclk;
  (* x_interface_info = "xilinx.com:signal:clock:1.0 adc_clk_p CLK" *) (* x_interface_parameter = "XIL_INTERFACENAME adc_clk_p, FREQ_HZ 100000000, FREQ_TOLERANCE_HZ 0, PHASE 0.000, INSERT_VIP 0" *) input adc_clk_p;
  (* x_interface_info = "xilinx.com:signal:clock:1.0 adc_clk_n CLK" *) (* x_interface_parameter = "XIL_INTERFACENAME adc_clk_n, FREQ_HZ 100000000, FREQ_TOLERANCE_HZ 0, PHASE 0.000, INSERT_VIP 0" *) input adc_clk_n;
  input [13:0]adc_dat_a;
  input [13:0]adc_dat_b;
  output [1:0]adc_clk_o;
  output adc_cdcs_o;
  output [13:0]adc_i;
  output [13:0]adc_q;

  wire \<const1> ;
  (* DIFF_TERM = 0 *) (* IBUF_LOW_PWR *) (* IOSTANDARD = "DIFF_HSTL_I_18" *) wire adc_clk_n;
  wire [1:0]adc_clk_o;
  (* DIFF_TERM = 0 *) (* IBUF_LOW_PWR *) (* IOSTANDARD = "DIFF_HSTL_I_18" *) wire adc_clk_p;
  wire [13:0]adc_dat_a;
  wire [13:0]adc_dat_b;
  wire [13:0]adc_i;
  wire [13:0]adc_q;
  wire fclk;

  assign adc_cdcs_o = \<const1> ;
  decalper_eb_ot_sdeen_pot_pi_dehcac_xnilix_adc_intf U0
       (.adc_clk_n(adc_clk_n),
        .adc_clk_o(adc_clk_o),
        .adc_clk_p(adc_clk_p),
        .adc_dat_a(adc_dat_a),
        .adc_dat_b(adc_dat_b),
        .adc_i(adc_i),
        .adc_q(adc_q),
        .fclk(fclk));
  VCC VCC
       (.P(\<const1> ));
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
