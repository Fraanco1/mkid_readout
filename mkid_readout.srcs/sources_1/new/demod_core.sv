// 16-channel digital down-converter (DDC) for MKID readout.
//
// For each tone k the module computes the complex baseband amplitude:
//
//   I_bb[n] = adc_i[n]·cos(ω_k·n) + adc_q[n]·sin(ω_k·n)
//   Q_bb[n] = adc_q[n]·cos(ω_k·n) − adc_i[n]·sin(ω_k·n)
//
// where adc_i, adc_q carry I and Q from the RX IQ mixer at IF frequency ω_k.
// After accumulating acc_len samples the complex amplitude is:
//
//   I_acc ≈ (acc_len · A/2) · cos(φ)      ∝ Re(S21)
//   Q_acc ≈ (acc_len · A/2) · sin(φ)      ∝ Im(S21)
//
// Pipeline latency:  8 cycles (DDS) + 1 (multiply) + 1 (combine) = 10 cycles.
// The first accumulation window after reset contains a 10-sample warm-up
// transient at its start; for acc_len ≫ 10 this is negligible.
//
// Bit widths:
//   adc_i, adc_q  : ADC_W = 14 bit signed two's complement
//   cos_k, sin_k  : DDS_W = 14 bit signed (from dds_tone IP)
//   mul_*         : MUL_W = 28 bit signed product
//   i_mix, q_mix  : MIX_W = 29 bit signed (sum of two 28-bit products)
//   i_acc, q_acc  : ACC_W = 48 bit signed (supports acc_len up to 2^20 @ full scale)
//   i_result      : OUT_W = 32 bit signed (acc[47:16], normalised by 2^16)

module demod_core #(
    parameter int N_TONES = 16,
    parameter int ADC_W   = 14,
    parameter int DDS_W   = 14,
    parameter int ACC_W   = 48,
    parameter int OUT_W   = 32
) (
    input  logic        clk,
    input  logic        rst_n,

    // ADC inputs (two's complement, from adc_intf)
    input  logic signed [ADC_W-1:0] adc_i,
    input  logic signed [ADC_W-1:0] adc_q,

    // NCO configuration (written by demod_axi)
    input  logic [31:0]        phase_inc [N_TONES],
    input  logic [N_TONES-1:0] tone_en,
    input  logic [19:0]        acc_len,

    // Results — updated every acc_len samples, held until next update
    output logic signed [OUT_W-1:0] i_result [N_TONES],
    output logic signed [OUT_W-1:0] q_result [N_TONES],
    output logic                    result_valid   // single-cycle pulse on each update
);

    localparam int MUL_W  = ADC_W + DDS_W;   // 28
    localparam int MIX_W  = MUL_W + 1;       // 29
    localparam int DDS_LAT = 8;              // DDS Compiler v6.0 pipeline depth

    // ----- DDS NCO instances (one per tone) --------------------------------
    logic [31:0] dds_data [N_TONES];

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

    // dds_tone TDATA: [DDS_W-1:0] = cosine, [DDS_W+15:16] = sine
    logic signed [DDS_W-1:0] cos_k [N_TONES];
    logic signed [DDS_W-1:0] sin_k [N_TONES];

    generate
        for (genvar k = 0; k < N_TONES; k++) begin : g_extract
            assign cos_k[k] = dds_data[k][DDS_W-1:0];
            assign sin_k[k] = dds_data[k][DDS_W + 16 - 1 : 16];
        end
    endgenerate

    // ----- ADC delay line (align ADC samples with DDS pipeline output) -----
    logic signed [ADC_W-1:0] adc_i_d [DDS_LAT];
    logic signed [ADC_W-1:0] adc_q_d [DDS_LAT];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int j = 0; j < DDS_LAT; j++) begin
                adc_i_d[j] <= '0;
                adc_q_d[j] <= '0;
            end
        end else begin
            adc_i_d[0] <= adc_i;
            adc_q_d[0] <= adc_q;
            for (int j = 1; j < DDS_LAT; j++) begin
                adc_i_d[j] <= adc_i_d[j-1];
                adc_q_d[j] <= adc_q_d[j-1];
            end
        end
    end

    // Delayed ADC samples, time-aligned with DDS output
    wire signed [ADC_W-1:0] adc_is = adc_i_d[DDS_LAT-1];
    wire signed [ADC_W-1:0] adc_qs = adc_q_d[DDS_LAT-1];

    // ----- Stage 1: Four multiplications per tone (registered) ------------
    logic signed [MUL_W-1:0] mul_ic [N_TONES]; // adc_i * cos
    logic signed [MUL_W-1:0] mul_qs [N_TONES]; // adc_q * sin
    logic signed [MUL_W-1:0] mul_qc [N_TONES]; // adc_q * cos
    logic signed [MUL_W-1:0] mul_is [N_TONES]; // adc_i * sin

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int k = 0; k < N_TONES; k++) begin
                mul_ic[k] <= '0; mul_qs[k] <= '0;
                mul_qc[k] <= '0; mul_is[k] <= '0;
            end
        end else begin
            for (int k = 0; k < N_TONES; k++) begin
                mul_ic[k] <= adc_is * cos_k[k];
                mul_qs[k] <= adc_qs * sin_k[k];
                mul_qc[k] <= adc_qs * cos_k[k];
                mul_is[k] <= adc_is * sin_k[k];
            end
        end
    end

    // ----- Stage 2: Combine into baseband I and Q (registered) -----------
    // Sign-extend MUL_W → MIX_W before adding to avoid overflow.
    // (max |adc| = 8192, max |nco| = 8192, max |sum of two products| = 2×8192² = 2^27,
    //  which fits in MIX_W=29 bits signed but NOT in MUL_W=28 bits signed.)
    logic signed [MIX_W-1:0] i_mix [N_TONES];
    logic signed [MIX_W-1:0] q_mix [N_TONES];

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            for (int k = 0; k < N_TONES; k++) begin
                i_mix[k] <= '0;
                q_mix[k] <= '0;
            end
        end else begin
            for (int k = 0; k < N_TONES; k++) begin
                // Sign-extend each 28-bit product to 29 bits before summing
                i_mix[k] <= {{1{mul_ic[k][MUL_W-1]}}, mul_ic[k]} +
                             {{1{mul_qs[k][MUL_W-1]}}, mul_qs[k]};
                q_mix[k] <= {{1{mul_qc[k][MUL_W-1]}}, mul_qc[k]} -
                             {{1{mul_is[k][MUL_W-1]}}, mul_is[k]};
            end
        end
    end

    // ----- Accumulate over acc_len samples and latch results ---------------
    // The comparison (acc_cnt == acc_len-1) and the 48-bit accumulator update
    // together form a 21-level carry chain that misses 125 MHz timing by ~0.2 ns.
    // Fix: register acc_done one cycle early, splitting the path in two:
    //   Stage A: compare → acc_done FF      (~5 CARRY4, comfortably fits 8 ns)
    //   Stage B: acc_done → latch/restart   (~12 CARRY4, comfortably fits 8 ns)
    // This adds 1 sample of boundary latency per window; negligible for acc_len ≥ 1000.

    logic [19:0]              acc_cnt;
    logic                     acc_done;  // registered: high for 1 cycle after window ends
    logic signed [ACC_W-1:0] i_acc [N_TONES];
    logic signed [ACC_W-1:0] q_acc [N_TONES];

    // Stage A: counter + pre-registered done pulse
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            acc_cnt  <= '0;
            acc_done <= 1'b0;
        end else begin
            if (acc_cnt == acc_len - 1) begin
                acc_cnt  <= '0;
                acc_done <= 1'b1;
            end else begin
                acc_cnt  <= acc_cnt + 1'b1;
                acc_done <= 1'b0;
            end
        end
    end

    // Stage B: accumulate / latch results (acc_done is a registered signal here)
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            result_valid <= 1'b0;
            for (int k = 0; k < N_TONES; k++) begin
                i_acc[k]    <= '0;
                q_acc[k]    <= '0;
                i_result[k] <= '0;
                q_result[k] <= '0;
            end
        end else begin
            result_valid <= acc_done;
            for (int k = 0; k < N_TONES; k++) begin
                if (acc_done) begin
                    // Latch upper OUT_W bits (divides by 2^(ACC_W-OUT_W) = 2^16)
                    i_result[k] <= i_acc[k][ACC_W-1 -: OUT_W];
                    q_result[k] <= q_acc[k][ACC_W-1 -: OUT_W];
                    // Restart accumulator with the first sample of the new window
                    i_acc[k] <= tone_en[k] ? ACC_W'(i_mix[k]) : '0;
                    q_acc[k] <= tone_en[k] ? ACC_W'(q_mix[k]) : '0;
                end else begin
                    if (tone_en[k]) begin
                        i_acc[k] <= i_acc[k] + ACC_W'(i_mix[k]);
                        q_acc[k] <= q_acc[k] + ACC_W'(q_mix[k]);
                    end
                end
            end
        end
    end

endmodule
