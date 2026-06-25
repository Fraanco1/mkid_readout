// Tone generator with AXI4-Lite register interface.
//
// Register map (byte addresses, 32-bit words):
//   0x00–0x3C : phase_inc[0..15]   f_k = phase_inc[k] * f_clk / 2^32
//   0x40      : tone_en[15:0]      bit k = 1 enables tone k (resets to 0 = all silent)

module tone_gen_axi #(
    parameter int N_TONES  = 16,
    parameter int OUT_BITS = 14
) (
    // AXI4-Lite clock and active-low reset
    input  logic        s_axi_aclk,
    input  logic        s_axi_aresetn,

    // Write address channel
    input  logic [6:0]  s_axi_awaddr,
    input  logic [2:0]  s_axi_awprot,
    input  logic        s_axi_awvalid,
    output logic        s_axi_awready,

    // Write data channel
    input  logic [31:0] s_axi_wdata,
    input  logic [3:0]  s_axi_wstrb,
    input  logic        s_axi_wvalid,
    output logic        s_axi_wready,

    // Write response channel
    output logic [1:0]  s_axi_bresp,
    output logic        s_axi_bvalid,
    input  logic        s_axi_bready,

    // Read address channel
    input  logic [6:0]  s_axi_araddr,
    input  logic [2:0]  s_axi_arprot,
    input  logic        s_axi_arvalid,
    output logic        s_axi_arready,

    // Read data channel
    output logic [31:0] s_axi_rdata,
    output logic [1:0]  s_axi_rresp,
    output logic        s_axi_rvalid,
    input  logic        s_axi_rready,

    // IQ outputs for DAC
    output logic signed [OUT_BITS-1:0] i_out,
    output logic signed [OUT_BITS-1:0] q_out
);

    logic [31:0]        phase_inc [N_TONES];
    logic [N_TONES-1:0] tone_en;

    // Write-path state
    // aw_addr_lat[4]=0 → phase_inc[aw_addr_lat[3:0]]  (0x00–0x3C)
    // aw_addr_lat[4]=1 → tone_en                       (0x40)
    logic [4:0]  aw_addr_lat;
    logic [31:0] w_data_lat;
    logic [3:0]  w_strb_lat;
    logic        aw_done;
    logic        w_done;

    wire do_write = aw_done & w_done;

    // --- Write address channel ----------------------------------------
    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            s_axi_awready <= 1'b1;
            aw_addr_lat   <= '0;
            aw_done       <= 1'b0;
        end else if (s_axi_awvalid && s_axi_awready) begin
            aw_addr_lat   <= s_axi_awaddr[6:2];
            aw_done       <= 1'b1;
            s_axi_awready <= 1'b0;
        end else if (do_write) begin
            aw_done       <= 1'b0;
            s_axi_awready <= 1'b1;
        end
    end

    // --- Write data channel -------------------------------------------
    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            s_axi_wready <= 1'b1;
            w_data_lat   <= '0;
            w_strb_lat   <= '0;
            w_done       <= 1'b0;
        end else if (s_axi_wvalid && s_axi_wready) begin
            w_data_lat   <= s_axi_wdata;
            w_strb_lat   <= s_axi_wstrb;
            w_done       <= 1'b1;
            s_axi_wready <= 1'b0;
        end else if (do_write) begin
            w_done       <= 1'b0;
            s_axi_wready <= 1'b1;
        end
    end

    // --- Register write + write response ------------------------------
    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            s_axi_bvalid <= 1'b0;
            s_axi_bresp  <= 2'b00;
            for (int i = 0; i < N_TONES; i++) phase_inc[i] <= '0;
            tone_en <= '0;
        end else begin
            if (do_write) begin
                if (aw_addr_lat[4]) begin
                    // 0x40 — tone_en (lower 16 bits, byte-strobed)
                    if (w_strb_lat[0]) tone_en[ 7:0] <= w_data_lat[ 7:0];
                    if (w_strb_lat[1]) tone_en[15:8] <= w_data_lat[15:8];
                end else begin
                    // 0x00–0x3C — phase_inc registers
                    for (int b = 0; b < 4; b++)
                        if (w_strb_lat[b])
                            phase_inc[aw_addr_lat[3:0]][8*b +: 8] <= w_data_lat[8*b +: 8];
                end
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= 2'b00;
            end
            if (s_axi_bvalid && s_axi_bready)
                s_axi_bvalid <= 1'b0;
        end
    end

    // --- Read path ---------------------------------------------------
    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            s_axi_arready <= 1'b1;
            s_axi_rvalid  <= 1'b0;
            s_axi_rdata   <= '0;
            s_axi_rresp   <= 2'b00;
        end else begin
            if (s_axi_arvalid && s_axi_arready) begin
                s_axi_arready <= 1'b0;
                s_axi_rvalid  <= 1'b1;
                s_axi_rresp   <= 2'b00;
                if (s_axi_araddr[6])
                    s_axi_rdata <= {16'h0, tone_en};
                else
                    s_axi_rdata <= phase_inc[s_axi_araddr[5:2]];
            end
            if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid  <= 1'b0;
                s_axi_arready <= 1'b1;
            end
        end
    end

    // --- Tone generator ----------------------------------------------
    tone_generator #(
        .N_TONES  (N_TONES),
        .OUT_BITS (OUT_BITS)
    ) u_tone_gen (
        .clk       (s_axi_aclk),
        .rst_n     (s_axi_aresetn),
        .phase_inc (phase_inc),
        .tone_en   (tone_en),
        .i_out     (i_out),
        .q_out     (q_out)
    );

endmodule
