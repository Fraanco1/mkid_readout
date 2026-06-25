// Verilog wrapper around tone_gen_axi (SystemVerilog).
// Vivado 2020.1 does not allow .sv files as block design module references;
// this .v file is the entry point for the block design.
// All logic lives in tone_gen_axi.sv / tone_generator.sv.

module tone_gen_axi_wrap #(
    parameter N_TONES  = 16,
    parameter OUT_BITS = 14
) (
    input         s_axi_aclk,
    input         s_axi_aresetn,

    // 12-bit address (standard AXI4-Lite minimum); internal decode uses [6:2]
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

    output [OUT_BITS-1:0] i_out,
    output [OUT_BITS-1:0] q_out
);

    // AD9767 expects offset binary: flip MSB to convert two's complement → OB
    wire [OUT_BITS-1:0] i_raw, q_raw;
    assign i_out = {~i_raw[OUT_BITS-1], i_raw[OUT_BITS-2:0]};
    assign q_out = {~q_raw[OUT_BITS-1], q_raw[OUT_BITS-2:0]};

    tone_gen_axi #(
        .N_TONES  (N_TONES),
        .OUT_BITS (OUT_BITS)
    ) u (
        .s_axi_aclk    (s_axi_aclk),
        .s_axi_aresetn (s_axi_aresetn),
        .s_axi_awaddr  (s_axi_awaddr[6:0]),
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
        .s_axi_araddr  (s_axi_araddr[6:0]),
        .s_axi_arprot  (s_axi_arprot),
        .s_axi_arvalid (s_axi_arvalid),
        .s_axi_arready (s_axi_arready),
        .s_axi_rdata   (s_axi_rdata),
        .s_axi_rresp   (s_axi_rresp),
        .s_axi_rvalid  (s_axi_rvalid),
        .s_axi_rready  (s_axi_rready),
        .i_out         (i_raw),
        .q_out         (q_raw)
    );

endmodule
