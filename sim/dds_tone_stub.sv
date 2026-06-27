// Behavioral stub for Xilinx DDS Compiler v6.0 (module name: dds_tone).
//
// USE ONLY when simulating outside Vivado (xsim standalone, iverilog, Questa
// without Vivado IP libraries). When running simulation from the Vivado GUI,
// the IP's own behavioral model is included automatically — do NOT add this
// file to the sim_1 fileset, as it would cause a duplicate-module error.
//
// Matches the interface and timing of the dds_tone IP instance:
//   - 32-bit phase_inc on s_axis_config_tdata (sampled when tvalid=1)
//   - m_axis_data_tdata[13:0]  = cosine (14-bit signed two's complement)
//   - m_axis_data_tdata[29:16] = sine   (14-bit signed two's complement)
//   - Pipeline latency: exactly 8 clock cycles
//   - Full-scale amplitude: 8191 (2^13 - 1)
//   - No synchronous reset (matches Xilinx DDS which has no arestn)

`timescale 1ns/1ps

module dds_tone (
    input  logic        aclk,
    input  logic        s_axis_config_tvalid,
    input  logic [31:0] s_axis_config_tdata,
    output logic        m_axis_data_tvalid,
    output logic [31:0] m_axis_data_tdata
);

    localparam int  DDS_W = 14;
    localparam real PI    = 3.14159265358979323846;
    localparam real SCALE = (2.0 ** (DDS_W - 1)) - 1.0;  // 8191

    logic [31:0] phase_inc_r = '0;
    logic [31:0] phase_acc   = '0;

    // 8-stage pipeline of accumulated phase values.
    // pipe[0] captures phase_acc BEFORE the update (non-blocking semantics),
    // so the combinational output from pipe[7] has exactly 8 cycles of latency.
    logic [31:0] pipe [0:7];

    always_ff @(posedge aclk) begin
        if (s_axis_config_tvalid)
            phase_inc_r <= s_axis_config_tdata;
        pipe[0]    <= phase_acc;                  // pre-update phase
        phase_acc  <= phase_acc + phase_inc_r;
        for (int i = 1; i < 8; i++)
            pipe[i] <= pipe[i-1];
    end

    // Compute cos/sin combinationally from the 8-cycle-delayed phase.
    // real'({1'b0, pipe[7]}) interprets the 32-bit phase as unsigned (0..2^32-1).
    logic signed [DDS_W-1:0] cos_out, sin_out;

    always_comb begin
        real phase_rad;
        phase_rad = real'({1'b0, pipe[7]}) * (2.0 * PI / 4294967296.0);
        cos_out   = DDS_W'($rtoi($cos(phase_rad) * SCALE));
        sin_out   = DDS_W'($rtoi($sin(phase_rad) * SCALE));
    end

    // TDATA format: bits [13:0] = cosine, bits [29:16] = sine.
    // Bits [15:14] and [31:30] are unused (tied 0), matching Xilinx DDS output.
    assign m_axis_data_tvalid = 1'b1;
    assign m_axis_data_tdata  = {2'b00, sin_out, 2'b00, cos_out};

endmodule
