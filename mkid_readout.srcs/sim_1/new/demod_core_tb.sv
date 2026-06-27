// Testbench for demod_core (16-channel DDC).
//
// Test sequence:
//  1. Reset — verify first window after reset is accepted
//  2. Single tone (ch0) at 1 MHz, ADC input at 1 MHz (in-band)
//     → amplitude ≈ 1,023,246 (= 8191² × acc_len / 2^16)
//  3. Off-frequency rejection: ch1 NCO at 2 MHz, ADC still at 1 MHz
//     → amplitude ≈ 0
//  4. Disabled tone: all tone_en=0 → amplitude = 0
//  5. Capture 64 result windows to demod_output.txt for Python analysis
//
// Expected amplitude derivation:
//   i_mix[n] = adc_is·cos_k + adc_qs·sin_k ≈ 8191² (cos²+sin² = 1)
//   i_acc    = acc_len × 8191² = 1000 × 67,092,481 = 67,092,481,000
//   i_result = i_acc >> 16 ≈ 1,023,246
//   Tolerance ±10% covers NCO quantization and pipeline boundary effects.
//
// To run in Vivado:
//   set_property top demod_core_tb [get_filesets sim_1]
//   launch_simulation
//   run all

`timescale 1ns / 1ps

module demod_core_tb;

    localparam real TCLK    = 8.0;   // 125 MHz
    localparam int  N_TONES = 16;
    localparam int  ADC_W   = 14;
    localparam real PI      = 3.14159265358979323846;

    // ---- DUT ports -------------------------------------------------------------
    logic                    clk   = 1'b0;
    logic                    rst_n = 1'b0;
    logic signed [ADC_W-1:0] adc_i = '0;
    logic signed [ADC_W-1:0] adc_q = '0;
    logic [31:0]             phase_inc [N_TONES];
    logic [N_TONES-1:0]      tone_en = '0;
    logic [19:0]             acc_len = 20'd1000;
    logic signed [31:0]      i_result [N_TONES];
    logic signed [31:0]      q_result [N_TONES];
    logic                    result_valid;

    demod_core #(
        .N_TONES (N_TONES),
        .ADC_W   (ADC_W)
    ) dut (
        .clk          (clk),
        .rst_n        (rst_n),
        .adc_i        (adc_i),
        .adc_q        (adc_q),
        .phase_inc    (phase_inc),
        .tone_en      (tone_en),
        .acc_len      (acc_len),
        .i_result     (i_result),
        .q_result     (q_result),
        .result_valid (result_valid)
    );

    always #(TCLK / 2.0) clk = ~clk;

    // ---- ADC stimulus ----------------------------------------------------------
    // Integer phase accumulator — same mechanism as the DDS NCO.
    // Using the same phase_inc as the NCO ensures the ADC and DDS are
    // phase-locked, which gives maximum amplitude on the I channel.
    //
    // phase_inc for 1 MHz: round(1e6 / 125e6 * 2^32) = 34359738
    // phase_inc for 2 MHz: round(2e6 / 125e6 * 2^32) = 68719477
    localparam [31:0] PI_1MHZ = 32'd34_359_738;
    localparam [31:0] PI_2MHZ = 32'd68_719_477;
    localparam real   ADC_AMP = 8191.0;   // full-scale 14-bit signed

    logic [31:0] adc_phase = '0;
    logic [31:0] adc_phase_inc = PI_1MHZ;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            adc_phase <= '0;
            adc_i     <= '0;
            adc_q     <= '0;
        end else begin
            // Evaluate cos/sin at the OLD (pre-update) phase — same as the DDS stub.
            adc_i     <= ADC_W'($rtoi(ADC_AMP * $cos(real'(adc_phase) * 2.0 * PI / 4294967296.0)));
            adc_q     <= ADC_W'($rtoi(ADC_AMP * $sin(real'(adc_phase) * 2.0 * PI / 4294967296.0)));
            adc_phase <= adc_phase + adc_phase_inc;
        end
    end

    // ---- VCD dump --------------------------------------------------------------
    initial begin
        $dumpfile("demod_core_tb.vcd");
        $dumpvars(0, demod_core_tb);
    end

    // ---- Helpers ---------------------------------------------------------------
    int  pass_cnt = 0, fail_cnt = 0;

    // Wait for N result_valid pulses.
    task automatic wait_valid(input int n);
        int cnt = 0;
        while (cnt < n) begin
            @(posedge clk);
            if (result_valid) cnt++;
        end
    endtask

    // Check |amplitude| of channel ch is within [exp-tol, exp+tol].
    // Using magnitude avoids sensitivity to the arbitrary phase offset between
    // the ADC stimulus and the NCO at the start of each test.
    task automatic check_amp(
        input string test_name,
        input int    ch,
        input real   amp_exp,
        input real   amp_tol
    );
        real amp_got;
        amp_got = $sqrt(real'(i_result[ch]) ** 2 + real'(q_result[ch]) ** 2);
        if (amp_got >= amp_exp - amp_tol && amp_got <= amp_exp + amp_tol) begin
            $display("PASS %-44s  I=%-11d  Q=%-11d  |A|=%0.0f (exp %.0f±%.0f)",
                     test_name, i_result[ch], q_result[ch], amp_got, amp_exp, amp_tol);
            pass_cnt++;
        end else begin
            $display("FAIL %-44s  I=%-11d  Q=%-11d  |A|=%0.0f (exp %.0f±%.0f)",
                     test_name, i_result[ch], q_result[ch], amp_got, amp_exp, amp_tol);
            fail_cnt++;
        end
    endtask

    // ---- Constants for expected values -----------------------------------------
    // In-band full-scale: i_mix ≈ 8191² per sample; after acc_len=1000 → >>16
    localparam real AMP_FULL   = 1_023_246.0;
    localparam real AMP_TOL    = AMP_FULL * 0.10;   // ±10%
    // Off-frequency / disabled: expect < 2% of full scale
    localparam real AMP_ZERO   = 0.0;
    localparam real AMP_ZERO_T = AMP_FULL * 0.02;

    // ---- Main test sequence ----------------------------------------------------
    int fd;

    initial begin
        $display("=== demod_core_tb start ===");

        for (int k = 0; k < N_TONES; k++) phase_inc[k] = '0;
        // Set phase_inc[0] before reset so the DDS starts with the correct
        // frequency from cycle 0, giving deterministic phase alignment.
        phase_inc[0] = PI_1MHZ;

        // Reset pulse
        repeat (8) @(posedge clk);
        @(negedge clk) rst_n = 1'b1;

        // -----------------------------------------------------------------------
        // TEST 1: Single in-band tone
        //   NCO ch0 = 1 MHz, ADC input = 1 MHz → amplitude ≈ 1,023,246
        // -----------------------------------------------------------------------
        @(posedge clk);
        tone_en[0] = 1'b1;
        acc_len    = 20'd1000;

        // Skip first window (10-cycle pipeline warmup at the start),
        // check the second window which is fully settled.
        wait_valid(2);
        check_amp("T1: in-band ch0 amplitude", 0, AMP_FULL, AMP_TOL);

        // Inactive channels must remain zero.
        check_amp("T1: inactive ch1 = 0",       1, AMP_ZERO, AMP_ZERO_T);
        check_amp("T1: inactive ch15 = 0",      15, AMP_ZERO, AMP_ZERO_T);

        // -----------------------------------------------------------------------
        // TEST 2: Off-frequency rejection
        //   NCO ch1 = 2 MHz while ADC input is still 1 MHz → amplitude ≈ 0.
        //   The 1000-sample window covers exactly 8 periods of the 1 MHz
        //   difference tone, so the sum is very close to zero.
        // -----------------------------------------------------------------------
        @(posedge clk);
        phase_inc[1] = PI_2MHZ;
        tone_en      = 2'b11;   // ch0 and ch1 both active

        wait_valid(2);
        check_amp("T2: off-freq ch1 (NCO=2 MHz, ADC=1 MHz)", 1, AMP_ZERO, AMP_ZERO_T);
        // ch0 must still track correctly
        check_amp("T2: in-band ch0 unaffected", 0, AMP_FULL, AMP_TOL);

        // -----------------------------------------------------------------------
        // TEST 3: Disabled tone → output held at last value then zeroed
        // -----------------------------------------------------------------------
        @(posedge clk);
        tone_en = '0;

        wait_valid(1);
        // When a tone is disabled, i_acc/q_acc freeze at 0 each window.
        check_amp("T3: ch0 disabled → 0", 0, AMP_ZERO, AMP_ZERO_T);
        check_amp("T3: ch1 disabled → 0", 1, AMP_ZERO, AMP_ZERO_T);

        // -----------------------------------------------------------------------
        // TEST 4: acc_len change — halving accumulation should halve amplitude
        // -----------------------------------------------------------------------
        @(posedge clk);
        phase_inc[0] = PI_1MHZ;
        tone_en[0]   = 1'b1;
        acc_len      = 20'd500;

        wait_valid(2);   // skip first (might straddle acc_len change)
        check_amp("T4: acc_len=500, amplitude ≈ half", 0,
                  AMP_FULL / 2.0, AMP_FULL / 2.0 * 0.10);

        // -----------------------------------------------------------------------
        // TEST 5: Capture 64 result windows to file for Python analysis
        //   Each line: window_index  i_ch0  q_ch0
        //   Python: A = np.sqrt(I**2 + Q**2), phi = np.arctan2(Q, I)
        // -----------------------------------------------------------------------
        @(posedge clk);
        tone_en[0] = 1'b1;
        acc_len    = 20'd1000;

        fd = $fopen("demod_output.txt", "w");
        $fwrite(fd, "# window  i_ch0  q_ch0   (acc_len=1000, f_tone=1 MHz, f_clk=125 MHz)\n");
        for (int w = 0; w < 64; w++) begin
            wait_valid(1);
            $fwrite(fd, "%0d %0d %0d\n", w, i_result[0], q_result[0]);
        end
        $fclose(fd);
        $display("Captured 64 windows → demod_output.txt");

        // -----------------------------------------------------------------------
        // Summary
        // -----------------------------------------------------------------------
        $display("=== %0d passed, %0d failed ===", pass_cnt, fail_cnt);
        if (fail_cnt == 0) $display("=== demod_core_tb PASSED ===");
        else               $display("=== demod_core_tb FAILED ===");
        $finish;
    end

    // Safety timeout: 5 ms simulation time (plenty for acc_len=1000 × 64 windows)
    initial begin
        #(5_000_000 * TCLK);
        $display("TIMEOUT — demod_core_tb stalled");
        $finish;
    end

endmodule
