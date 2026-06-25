// Multi-tone IQ signal generator.
//
// Produces:
//   i_out(t) = sum_k  cos(omega_k * t)   (14-bit signed, for DAC I channel)
//   q_out(t) = sum_k  sin(omega_k * t)   (14-bit signed, for DAC Q channel)
//
// Frequency tuning:
//   phase_inc[k] = round( f_k / f_clk * 2^32 )
//   e.g. f_k = 10 MHz, f_clk = 125 MHz -> phase_inc = round(10/125 * 2^32) = 343_597_384
//
// Tone enable:
//   tone_en[k] = 1 includes tone k in the sum
//   tone_en[k] = 0 forces tone k to zero (DDS keeps running but output is gated)
//   Resets to 0 (all silent) — set phase_inc then enable.
//
// Pipeline latency: 8 cycles (DDS) + 4 cycles (adder tree) = 12 cycles total.
// The adder tree uses a 4-stage registered binary tree so each stage only
// needs to perform one addition, meeting 125 MHz timing.

module tone_generator #(
    parameter int N_TONES  = 16,
    parameter int OUT_BITS = 14
) (
    input  logic        clk,
    input  logic        rst_n,

    input  logic [31:0]        phase_inc [N_TONES],
    input  logic [N_TONES-1:0] tone_en,

    output logic signed [OUT_BITS-1:0] i_out,
    output logic signed [OUT_BITS-1:0] q_out
);

    // DDS Compiler output format for Output_Width=14, Output_Selection=Both:
    //   TDATA[13:0]  = cosine  (14-bit signed)
    //   TDATA[29:16] = sine    (14-bit signed)
    localparam int DDS_W = 14;
    // ACC_W = 18: fits the maximum signed sum of 16 × ±8191 = ±131056 < 2^17
    localparam int ACC_W = DDS_W + $clog2(N_TONES);

    logic [31:0] dds_data [N_TONES];

    // --- DDS instances ---------------------------------------------------
    generate
        for (genvar k = 0; k < N_TONES; k++) begin : g_dds
            dds_tone u_dds (
                .aclk                 (clk),
                .s_axis_config_tvalid (1'b1),
                .s_axis_config_tdata  (phase_inc[k]),
                .m_axis_data_tvalid   (),
                .m_axis_data_tdata    (dds_data[k])
            );
        end
    endgenerate

    // --- Extract signed cos/sin from packed TDATA ------------------------
    logic signed [DDS_W-1:0] cos_k [N_TONES];
    logic signed [DDS_W-1:0] sin_k [N_TONES];

    generate
        for (genvar k = 0; k < N_TONES; k++) begin : g_extract
            assign cos_k[k] = dds_data[k][DDS_W-1:0];
            assign sin_k[k] = dds_data[k][DDS_W + 16 - 1 : 16];
        end
    endgenerate

    // --- 4-stage pipelined binary adder tree -----------------------------
    // Stage 0 (combinational): sign-extend to ACC_W and gate by tone_en
    logic signed [ACC_W-1:0] p0_i [N_TONES];
    logic signed [ACC_W-1:0] p0_q [N_TONES];

    generate
        for (genvar k = 0; k < N_TONES; k++) begin : g_gate
            assign p0_i[k] = tone_en[k]
                ? {{(ACC_W-DDS_W){cos_k[k][DDS_W-1]}}, cos_k[k]}
                : '0;
            assign p0_q[k] = tone_en[k]
                ? {{(ACC_W-DDS_W){sin_k[k][DDS_W-1]}}, sin_k[k]}
                : '0;
        end
    endgenerate

    // Stage 1 register: 16 → 8 (max pair sum = ±16382, fits in ACC_W)
    logic signed [ACC_W-1:0] p1_i [N_TONES/2];
    logic signed [ACC_W-1:0] p1_q [N_TONES/2];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int j = 0; j < N_TONES/2; j++) begin
                p1_i[j] <= '0;
                p1_q[j] <= '0;
            end
        end else begin
            for (int j = 0; j < N_TONES/2; j++) begin
                p1_i[j] <= p0_i[2*j] + p0_i[2*j+1];
                p1_q[j] <= p0_q[2*j] + p0_q[2*j+1];
            end
        end
    end

    // Stage 2 register: 8 → 4 (max sum = ±32764, fits in ACC_W)
    logic signed [ACC_W-1:0] p2_i [N_TONES/4];
    logic signed [ACC_W-1:0] p2_q [N_TONES/4];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int j = 0; j < N_TONES/4; j++) begin
                p2_i[j] <= '0;
                p2_q[j] <= '0;
            end
        end else begin
            for (int j = 0; j < N_TONES/4; j++) begin
                p2_i[j] <= p1_i[2*j] + p1_i[2*j+1];
                p2_q[j] <= p1_q[2*j] + p1_q[2*j+1];
            end
        end
    end

    // Stage 3 register: 4 → 2 (max sum = ±65528, fits in ACC_W)
    logic signed [ACC_W-1:0] p3_i [N_TONES/8];
    logic signed [ACC_W-1:0] p3_q [N_TONES/8];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int j = 0; j < N_TONES/8; j++) begin
                p3_i[j] <= '0;
                p3_q[j] <= '0;
            end
        end else begin
            for (int j = 0; j < N_TONES/8; j++) begin
                p3_i[j] <= p2_i[2*j] + p2_i[2*j+1];
                p3_q[j] <= p2_q[2*j] + p2_q[2*j+1];
            end
        end
    end

    // Stage 4 (output register): 2 → 1, then keep top OUT_BITS (= /N_TONES)
    // max final sum = ±131056 = ±(16×8191), fits exactly in signed ACC_W=18 bits
    logic signed [ACC_W-1:0] p4_i_d;
    logic signed [ACC_W-1:0] p4_q_d;

    assign p4_i_d = p3_i[0] + p3_i[1];
    assign p4_q_d = p3_q[0] + p3_q[1];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            i_out <= '0;
            q_out <= '0;
        end else begin
            i_out <= p4_i_d[ACC_W-1 -: OUT_BITS];
            q_out <= p4_q_d[ACC_W-1 -: OUT_BITS];
        end
    end

endmodule
