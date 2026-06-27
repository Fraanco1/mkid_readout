// Verilog wrapper around demod_axi (SystemVerilog).
// Vivado 2020.1 requires a plain .v file as the block design module reference;
// all logic lives in demod_axi.sv and demod_core.sv.

module demod_axi_wrap #(
    parameter N_TONES = 16,
    parameter ADC_W   = 14
) (
    (* X_INTERFACE_INFO      = "xilinx.com:signal:clock:1.0 s_axi_aclk CLK" *)
    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME s_axi_aclk, ASSOCIATED_BUSIF s_axi:m_axis, ASSOCIATED_RESET s_axi_aresetn" *)
    input         s_axi_aclk,
    (* X_INTERFACE_INFO      = "xilinx.com:signal:reset:1.0 s_axi_aresetn RST" *)
    (* X_INTERFACE_PARAMETER = "XIL_INTERFACENAME s_axi_aresetn, POLARITY ACTIVE_LOW" *)
    input         s_axi_aresetn,

    // 12-bit AXI4-Lite address; internal decode uses [9:2] (word address)
    input  [11:0] s_axi_awaddr,
    input  [2:0]  s_axi_awprot,
    input         s_axi_awvalid,
    output        s_axi_awready,

    input  [31:0] s_axi_wdata,
    input  [3:0]  s_axi_wstrb,
    input         s_axi_wvalid,
    output        s_axi_wready,

    output [1:0]  s_axi_bresp,
    output        s_axi_bvalid,
    input         s_axi_bready,

    input  [11:0] s_axi_araddr,
    input  [2:0]  s_axi_arprot,
    input         s_axi_arvalid,
    output        s_axi_arready,

    output [31:0] s_axi_rdata,
    output [1:0]  s_axi_rresp,
    output        s_axi_rvalid,
    input         s_axi_rready,

    // ADC inputs (two's complement, 14-bit — sign interpretation in demod_axi.sv)
    input  [ADC_W-1:0] adc_i,
    input  [ADC_W-1:0] adc_q,

    // AXI Stream master — 128-byte packets to AXI DMA (one per acc_len window)
    output        m_axis_tvalid,
    input         m_axis_tready,
    output [31:0] m_axis_tdata,
    output [3:0]  m_axis_tkeep,
    output        m_axis_tlast
);

    demod_axi #(
        .N_TONES (N_TONES),
        .ADC_W   (ADC_W)
    ) u (
        .s_axi_aclk    (s_axi_aclk),
        .s_axi_aresetn (s_axi_aresetn),
        .s_axi_awaddr  (s_axi_awaddr[9:0]),
        .s_axi_awprot  (s_axi_awprot),
        .s_axi_awvalid (s_axi_awvalid),
        .s_axi_awready (s_axi_awready),
        .s_axi_wdata   (s_axi_wdata),
        .s_axi_wstrb   (s_axi_wstrb),
        .s_axi_wvalid  (s_axi_wvalid),
        .s_axi_wready  (s_axi_wready),
        .s_axi_bresp   (s_axi_bresp),
        .s_axi_bvalid  (s_axi_bvalid),
        .s_axi_bready  (s_axi_bready),
        .s_axi_araddr  (s_axi_araddr[9:0]),
        .s_axi_arprot  (s_axi_arprot),
        .s_axi_arvalid (s_axi_arvalid),
        .s_axi_arready (s_axi_arready),
        .s_axi_rdata   (s_axi_rdata),
        .s_axi_rresp   (s_axi_rresp),
        .s_axi_rvalid  (s_axi_rvalid),
        .s_axi_rready  (s_axi_rready),
        .adc_i         (adc_i),
        .adc_q         (adc_q),
        .m_axis_tvalid (m_axis_tvalid),
        .m_axis_tready (m_axis_tready),
        .m_axis_tdata  (m_axis_tdata),
        .m_axis_tkeep  (m_axis_tkeep),
        .m_axis_tlast  (m_axis_tlast)
    );

endmodule
