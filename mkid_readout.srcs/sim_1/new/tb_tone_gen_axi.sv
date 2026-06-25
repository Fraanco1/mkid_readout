// Testbench for tone_gen_axi (AXI4-Lite tone generator).
//
// Test sequence:
//  1. Reset — verify outputs are zero
//  2. Write phase_inc[0..2] for 10/15/20 MHz, enable those three tones
//  3. Wait for pipeline (12 cycles) + margin, verify non-zero output
//  4. Capture 4096 samples to tone_gen_output.txt for Python FFT analysis
//  5. Retune tone 0 from 10 → 25 MHz (phase-continuous hop), capture 4096 more
//
// To run in Vivado:
//   set_property top tb_tone_gen_axi [get_filesets sim_1]
//   launch_simulation
//   run all

`timescale 1ns / 1ps

module tb_tone_gen_axi;

    localparam real   TCLK         = 8.0;   // 125 MHz → 8 ns period
    localparam int    PIPELINE_LAT = 12;    // DDS (8) + adder tree (4)
    localparam int    N_CAPTURE    = 4096;  // samples per capture window

    // ---- Ports -----------------------------------------------------------------
    logic        clk   = 1'b0;
    logic        rst_n = 1'b0;

    logic [6:0]  awaddr  = '0;
    logic [2:0]  awprot  = '0;
    logic        awvalid = 1'b0;
    logic        awready;
    logic [31:0] wdata   = '0;
    logic [3:0]  wstrb   = '0;
    logic        wvalid  = 1'b0;
    logic        wready;
    logic [1:0]  bresp;
    logic        bvalid;
    logic        bready  = 1'b0;
    logic [6:0]  araddr  = '0;
    logic [2:0]  arprot  = '0;
    logic        arvalid = 1'b0;
    logic        arready;
    logic [31:0] rdata;
    logic [1:0]  rresp;
    logic        rvalid;
    logic        rready  = 1'b0;

    logic signed [13:0] i_out;
    logic signed [13:0] q_out;

    // ---- DUT -------------------------------------------------------------------
    tone_gen_axi #(
        .N_TONES  (16),
        .OUT_BITS (14)
    ) dut (
        .s_axi_aclk    (clk),
        .s_axi_aresetn (rst_n),
        .s_axi_awaddr  (awaddr),   .s_axi_awprot  (awprot),
        .s_axi_awvalid (awvalid),  .s_axi_awready (awready),
        .s_axi_wdata   (wdata),    .s_axi_wstrb   (wstrb),
        .s_axi_wvalid  (wvalid),   .s_axi_wready  (wready),
        .s_axi_bresp   (bresp),    .s_axi_bvalid  (bvalid),
        .s_axi_bready  (bready),
        .s_axi_araddr  (araddr),   .s_axi_arprot  (arprot),
        .s_axi_arvalid (arvalid),  .s_axi_arready (arready),
        .s_axi_rdata   (rdata),    .s_axi_rresp   (rresp),
        .s_axi_rvalid  (rvalid),   .s_axi_rready  (rready),
        .i_out (i_out),
        .q_out (q_out)
    );

    // ---- Clock -----------------------------------------------------------------
    always #(TCLK / 2) clk = ~clk;

    // ---- VCD waveform dump -----------------------------------------------------
    initial begin
        $dumpfile("tb_tone_gen_axi.vcd");
        $dumpvars(0, tb_tone_gen_axi);
    end

    // ---- AXI4-Lite write task --------------------------------------------------
    task automatic axi_write(input logic [6:0] addr, input logic [31:0] data);
        @(negedge clk);
        awaddr  = addr;    awvalid = 1'b1;    awprot = 3'b000;
        wdata   = data;    wvalid  = 1'b1;    wstrb  = 4'hF;
        bready  = 1'b1;
        @(posedge clk);
        @(negedge clk);
        awvalid = 1'b0;    wvalid = 1'b0;
        @(posedge clk);
        while (!bvalid) @(posedge clk);
        @(negedge clk);
        bready = 1'b0;
    endtask

    // ---- Capture task: write N samples to file ---------------------------------
    task automatic capture(input int fd, input int n);
        for (int k = 0; k < n; k++) begin
            @(posedge clk);
            #1;
            $fwrite(fd, "%0d %0d\n", $signed(i_out), $signed(q_out));
        end
    endtask

    // ---- Helpers ---------------------------------------------------------------
    // phase_inc = round(freq_hz / 125e6 * 2^32)
    // Pre-computed constants (avoid real arithmetic in synthesis-friendly style)
    //   10 MHz → 343_597_384   (0x147AE148)
    //   15 MHz → 515_396_075   (0x1EB851EB)
    //   20 MHz → 687_194_767   (0x28F5C28F)
    //   25 MHz → 858_993_459   (0x33333333)

    int fd;
    int errors;

    // ---- Main test -------------------------------------------------------------
    initial begin
        errors = 0;
        $display("=== tb_tone_gen_axi start ===");

        // -----------------------------------------------------------------------
        // 1. Reset
        // -----------------------------------------------------------------------
        rst_n = 1'b0;
        repeat (10) @(posedge clk);
        @(negedge clk); rst_n = 1'b1;
        repeat (5) @(posedge clk);

        // Immediately after reset, outputs must be zero
        @(posedge clk); #1;
        if (i_out !== 0 || q_out !== 0) begin
            $display("FAIL: outputs not zero after reset (i=%0d q=%0d)",
                     $signed(i_out), $signed(q_out));
            errors++;
        end else begin
            $display("PASS: outputs are zero after reset");
        end

        // -----------------------------------------------------------------------
        // 2. Programme tones — write phase_inc first, then enable
        // -----------------------------------------------------------------------
        axi_write(7'h00, 32'd343_597_384);  // tone 0 → 10 MHz
        axi_write(7'h04, 32'd515_396_075);  // tone 1 → 15 MHz
        axi_write(7'h08, 32'd687_194_767);  // tone 2 → 20 MHz
        axi_write(7'h40, 32'h0000_0007);    // tone_en: enable tones 0, 1, 2

        // -----------------------------------------------------------------------
        // 3. Wait for pipeline to fill, then spot-check
        // -----------------------------------------------------------------------
        repeat (PIPELINE_LAT + 5) @(posedge clk);
        #1;
        if (i_out === 0 && q_out === 0) begin
            $display("FAIL: outputs still zero after pipeline fill with tones enabled");
            errors++;
        end else begin
            $display("PASS: non-zero output after pipeline fill (i=%0d q=%0d)",
                     $signed(i_out), $signed(q_out));
        end

        // -----------------------------------------------------------------------
        // 4. Capture 4096 samples (3-tone comb: 10 + 15 + 20 MHz)
        // -----------------------------------------------------------------------
        fd = $fopen("tone_gen_output.txt", "w");
        $fwrite(fd, "# tones: 10 15 20 MHz  (phase_inc: 343597384 515396075 687194767)\n");
        capture(fd, N_CAPTURE);
        $fclose(fd);
        $display("Captured %0d samples → tone_gen_output.txt", N_CAPTURE);

        // -----------------------------------------------------------------------
        // 5. Retune tone 0: 10 → 25 MHz (phase-continuous, no glitch)
        //    tone_en stays at 0x0007
        // -----------------------------------------------------------------------
        axi_write(7'h00, 32'd858_993_459);  // tone 0 → 25 MHz
        repeat (PIPELINE_LAT + 5) @(posedge clk);

        fd = $fopen("tone_gen_output_retuned.txt", "w");
        $fwrite(fd, "# tones: 25 15 20 MHz  (after retune)\n");
        capture(fd, N_CAPTURE);
        $fclose(fd);
        $display("Captured %0d samples after retune → tone_gen_output_retuned.txt", N_CAPTURE);

        // -----------------------------------------------------------------------
        // 6. Disable all tones — outputs must return to zero
        // -----------------------------------------------------------------------
        axi_write(7'h40, 32'h0000_0000);
        repeat (PIPELINE_LAT + 5) @(posedge clk);
        #1;
        if (i_out !== 0 || q_out !== 0) begin
            $display("FAIL: outputs not zero after tone_en=0 (i=%0d q=%0d)",
                     $signed(i_out), $signed(q_out));
            errors++;
        end else begin
            $display("PASS: outputs return to zero when tone_en=0");
        end

        // -----------------------------------------------------------------------
        // Summary
        // -----------------------------------------------------------------------
        if (errors == 0)
            $display("=== tb_tone_gen_axi PASSED (%0d errors) ===", errors);
        else
            $display("=== tb_tone_gen_axi FAILED (%0d errors) ===", errors);

        $finish;
    end

endmodule
