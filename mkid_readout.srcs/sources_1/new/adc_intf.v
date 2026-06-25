// ADC interface for LTC2145-14 on RedPitaya STEMlab 125-14.
//
// The LTC2145-14 outputs two's complement data on adc_dat_a/b[13:0]
// (mapped from physical pins [15:2]; pin [1] is unused, pin [0] is OR).
// No MSB inversion is needed (LTC2145 default is two's complement).
//
// Clock scheme:
//   fclk (125 MHz, from PS7) drives the ADC via ODDR → adc_clk_o[0/1].
//   The ADC returns data tAD after its clock edge (LTC2145: tAD ≈ 3.3 ns typ).
//   Round-trip: ODDR delay + PCB + tAD + PCB ≈ 5–6 ns.
//   IOB-placed FFs on fclk capture data with ≈2 ns setup margin at 8 ns period.
//   The returned diff clock (adc_clk_p/n, DIFF_HSTL_I_18) is buffered only to
//   satisfy DRC; its output is unused for logic.
//   Timing is declared via set_false_path in the XDC.

module adc_intf (
    input  wire        fclk,         // 125 MHz system clock (PS7 FCLK0)

    // ADC physical pins
    input  wire        adc_clk_p,    // U18 — returned diff clock (DRC termination only)
    input  wire        adc_clk_n,    // U19
    input  wire [13:0] adc_dat_a,    // Channel A — I output of RX IQ mixer
    input  wire [13:0] adc_dat_b,    // Channel B — Q output of RX IQ mixer
    output wire [1:0]  adc_clk_o,    // N20 / P20 — 125 MHz clock driven to ADC
    output wire        adc_cdcs_o,   // V18 — LTC2145 clock duty-cycle stabilizer

    // Data outputs (two's complement, two-cycle registered on fclk)
    output reg  [13:0] adc_i,        // Channel A (I)
    output reg  [13:0] adc_q         // Channel B (Q)
);

    // Terminate the DIFF_HSTL_I_18 pair; DRC requires IBUFDS on every diff input.
    wire adc_clk_ibuf;
    (* DONT_TOUCH = "TRUE" *)
    IBUFDS #(.DIFF_TERM("FALSE"), .IOSTANDARD("DIFF_HSTL_I_18"))
        ibufds_adc_clk (.I(adc_clk_p), .IB(adc_clk_n), .O(adc_clk_ibuf));

    // Forward fclk to ADC via ODDR — generates a clean 125 MHz differential clock.
    // SAME_EDGE mode: D1 drives the rising half, D2 the falling half of the output.
    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"), .INIT(1'b0), .SRTYPE("SYNC"))
        oddr_clk_p (.Q(adc_clk_o[0]), .D1(1'b1), .D2(1'b0),
                    .C(fclk), .CE(1'b1), .R(1'b0), .S(1'b0));
    ODDR #(.DDR_CLK_EDGE("SAME_EDGE"), .INIT(1'b0), .SRTYPE("SYNC"))
        oddr_clk_n (.Q(adc_clk_o[1]), .D1(1'b0), .D2(1'b1),
                    .C(fclk), .CE(1'b1), .R(1'b0), .S(1'b0));

    // Enable LTC2145 clock duty-cycle stabilizer (improves timing across temperature).
    assign adc_cdcs_o = 1'b1;

    // Stage 1: IOB capture registers — placed in the IO block (minimal routing delay).
    (* IOB = "TRUE" *) reg [13:0] adc_dat_a_iob;
    (* IOB = "TRUE" *) reg [13:0] adc_dat_b_iob;

    always @(posedge fclk) begin
        adc_dat_a_iob <= adc_dat_a;
        adc_dat_b_iob <= adc_dat_b;
    end

    // Stage 2: fabric register — isolates IOB FFs from downstream combinational logic.
    always @(posedge fclk) begin
        adc_i <= adc_dat_a_iob;
        adc_q <= adc_dat_b_iob;
    end

endmodule
