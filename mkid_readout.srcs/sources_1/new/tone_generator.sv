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
// The sum is scaled down by N_TONES (right-shift by log2(N_TONES)) so the
// output never clips regardless of phase alignment between tones.

module tone_generator #(
    parameter int N_TONES  = 16,
    parameter int OUT_BITS = 14
) (
    input  logic        clk,
    input  logic        rst_n,   // active-low synchronous reset

    // Phase increment per tone — set by PS via register interface
    input  logic [31:0] phase_inc [N_TONES],

    // Signed IQ outputs, one sample per clock at f_clk
    output logic signed [OUT_BITS-1:0] i_out,
    output logic signed [OUT_BITS-1:0] q_out
);

    // DDS Compiler (dds_tone) output format for Output_Width=14, Output_Selection=Both:
    //   M_AXIS_DATA_TDATA[13:0]  = cosine  (14-bit signed, right-justified)
    //   M_AXIS_DATA_TDATA[15:14] = cosine sign extension
    //   M_AXIS_DATA_TDATA[29:16] = sine    (14-bit signed, right-justified)
    //   M_AXIS_DATA_TDATA[31:30] = sine sign extension
    localparam int DDS_W = 14;

    // Accumulator needs log2(N_TONES) extra bits to hold the sum without overflow
    localparam int ACC_W = DDS_W + $clog2(N_TONES); // 18 for N_TONES=16

    logic [31:0] dds_data [N_TONES];

    // --- DDS instances ---------------------------------------------------
    generate
        for (genvar k = 0; k < N_TONES; k++) begin : g_dds
            dds_tone u_dds (
                .aclk                (clk),
                .s_axis_config_tvalid (1'b1),
                .s_axis_config_tdata  (phase_inc[k]),
                .m_axis_data_tvalid  (),           // unused
                .m_axis_data_tdata   (dds_data[k])
            );
        end
    endgenerate

    // --- Extract signed cos/sin from packed TDATA ------------------------
    logic signed [DDS_W-1:0] cos_k [N_TONES];
    logic signed [DDS_W-1:0] sin_k [N_TONES];

    generate
        for (genvar k = 0; k < N_TONES; k++) begin : g_extract
            assign cos_k[k] = dds_data[k][DDS_W-1:0];          // bits [13:0]
            assign sin_k[k] = dds_data[k][DDS_W + 16 - 1 : 16]; // bits [29:16]
        end
    endgenerate

    // --- Adder tree (combinational) --------------------------------------
    logic signed [ACC_W-1:0] i_sum;
    logic signed [ACC_W-1:0] q_sum;

    always_comb begin
        i_sum = '0;
        q_sum = '0;
        for (int k = 0; k < N_TONES; k++) begin
            // Explicit sign extension to ACC_W bits before accumulating
            i_sum += {{(ACC_W-DDS_W){cos_k[k][DDS_W-1]}}, cos_k[k]};
            q_sum += {{(ACC_W-DDS_W){sin_k[k][DDS_W-1]}}, sin_k[k]};
        end
    end

    // --- Register output, keep top OUT_BITS (divides by N_TONES) --------
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            i_out <= '0;
            q_out <= '0;
        end else begin
            i_out <= i_sum[ACC_W-1 -: OUT_BITS];
            q_out <= q_sum[ACC_W-1 -: OUT_BITS];
        end
    end

endmodule
