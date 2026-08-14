// Demodulator with AXI4-Lite register interface.
//
// Instantiates 16-channel DDC (demod_core) and exposes its control and
// results through AXI4-Lite registers.
//
// Register map (byte addresses, 32-bit words):
//   0x000–0x03C : phase_inc[0..15]   NCO tuning words, f = phase_inc·f_clk/2^32
//   0x040       : tone_en[15:0]      enable mask (reset to 0 = all silent)
//   0x044       : acc_len[19:0]      samples per integration window (reset to 1000)
//   0x048       : stream_en[0]       AXI-Stream gate (reset to 0 = DMA idle)
//   0x04C       : n_pkt[15:0]        packets per DMA transfer (reset to 1); TLAST fires
//                                    only on the last flit of the n_pkt-th packet so the
//                                    DMA receives exactly n_pkt × 128 bytes before Idle.
//   0x080–0x0BC : i_result[0..15]   accumulated I per tone (RO, 32-bit signed)
//   0x0C0–0x0FC : q_result[0..15]   accumulated Q per tone (RO, 32-bit signed)
//
// Word address wa = addr[9:2] (8 bits):
//   wa = 0x00–0x0F  → phase_inc[wa[3:0]]
//   wa = 0x10       → tone_en
//   wa = 0x11       → acc_len
//   wa = 0x12       → stream_en (bit 0; write 1 to enable DMA stream)
//   wa = 0x13       → n_pkt    (16 bits; must match n_packets passed to dma.arm())
//   wa = 0x20–0x2F  → i_result[wa[3:0]]  (read-only)
//   wa = 0x30–0x3F  → q_result[wa[3:0]]  (read-only)

module demod_axi #(
    parameter int N_TONES = 16,
    parameter int ADC_W   = 14
) (
    input  logic        s_axi_aclk,
    input  logic        s_axi_aresetn,

    // Write address channel
    input  logic [9:0]  s_axi_awaddr,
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
    input  logic [9:0]  s_axi_araddr,
    input  logic [2:0]  s_axi_arprot,
    input  logic        s_axi_arvalid,
    output logic        s_axi_arready,

    // Read data channel
    output logic [31:0] s_axi_rdata,
    output logic [1:0]  s_axi_rresp,
    output logic        s_axi_rvalid,
    input  logic        s_axi_rready,

    // ADC inputs (two's complement, from adc_intf)
    input  logic signed [ADC_W-1:0] adc_i,
    input  logic signed [ADC_W-1:0] adc_q,

    // AXI Stream master — one 128-byte packet per accumulation window.
    // Packet layout (32 flits × 32 bits):
    //   flits  0..15 : I_result[0..15]   (signed int32)
    //   flits 16..31 : Q_result[0..15]   (signed int32, TLAST on flit 31)
    output logic        m_axis_tvalid,
    input  logic        m_axis_tready,
    output logic [31:0] m_axis_tdata,
    output logic [3:0]  m_axis_tkeep,   // always 4'hF — all bytes valid in every flit
    output logic        m_axis_tlast
);

    // ----- Control registers --------------------------------------------
    logic [31:0]        phase_inc [N_TONES];
    logic [N_TONES-1:0] tone_en;
    logic [19:0]        acc_len;
    logic               stream_en;
    logic [15:0]        n_pkt;    // packets per DMA transfer; TLAST on last flit of n_pkt-th packet

    // ----- Result wires from demod_core ---------------------------------
    logic signed [31:0] i_result [N_TONES];
    logic signed [31:0] q_result [N_TONES];
    logic               result_valid;

    // ----- Write path state ---------------------------------------------
    logic [7:0]  aw_wa;    // word address: s_axi_awaddr[9:2]
    logic [31:0] w_data_lat;
    logic [3:0]  w_strb_lat;
    logic        aw_done;
    logic        w_done;

    wire do_write = aw_done & w_done;

    // Write address channel
    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            s_axi_awready <= 1'b1;
            aw_wa         <= '0;
            aw_done       <= 1'b0;
        end else if (s_axi_awvalid && s_axi_awready) begin
            aw_wa         <= s_axi_awaddr[9:2];
            aw_done       <= 1'b1;
            s_axi_awready <= 1'b0;
        end else if (do_write) begin
            aw_done       <= 1'b0;
            s_axi_awready <= 1'b1;
        end
    end

    // Write data channel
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

    // Register write + write response
    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            s_axi_bvalid <= 1'b0;
            s_axi_bresp  <= 2'b00;
            for (int i = 0; i < N_TONES; i++) phase_inc[i] <= '0;
            tone_en   <= '0;
            acc_len   <= 20'd1000;   // default: 8 µs integration at 125 MHz
            stream_en <= 1'b0;       // DMA stream disabled until software arms the DMA
            n_pkt     <= 16'd1;      // default: single packet per DMA transfer
        end else begin
            if (do_write) begin
                casez (aw_wa)
                    8'b0000_????: begin
                        // 0x000–0x03C: phase_inc[0..15]
                        for (int b = 0; b < 4; b++)
                            if (w_strb_lat[b])
                                phase_inc[aw_wa[3:0]][8*b +: 8] <= w_data_lat[8*b +: 8];
                    end
                    8'b0001_0000: begin
                        // 0x040: tone_en (16 bits, byte-strobed)
                        if (w_strb_lat[0]) tone_en[ 7:0] <= w_data_lat[ 7:0];
                        if (w_strb_lat[1]) tone_en[15:8] <= w_data_lat[15:8];
                    end
                    8'b0001_0001: begin
                        // 0x044: acc_len (20 bits, byte-strobed)
                        if (w_strb_lat[0]) acc_len[ 7: 0] <= w_data_lat[ 7: 0];
                        if (w_strb_lat[1]) acc_len[15: 8] <= w_data_lat[15: 8];
                        if (w_strb_lat[2]) acc_len[19:16] <= w_data_lat[19:16];
                    end
                    8'b0001_0010: begin
                        // 0x048: stream_en (bit 0) — gate for AXI-Stream output
                        if (w_strb_lat[0]) stream_en <= w_data_lat[0];
                    end
                    8'b0001_0011: begin
                        // 0x04C: n_pkt — packets per DMA transfer (1..65535)
                        if (w_strb_lat[0]) n_pkt[ 7:0] <= w_data_lat[ 7:0];
                        if (w_strb_lat[1]) n_pkt[15:8] <= w_data_lat[15:8];
                    end
                    default: ;   // result registers are read-only; ignore writes
                endcase
                s_axi_bvalid <= 1'b1;
                s_axi_bresp  <= 2'b00;
            end
            if (s_axi_bvalid && s_axi_bready)
                s_axi_bvalid <= 1'b0;
        end
    end

    // ----- Read path ----------------------------------------------------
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
                casez (s_axi_araddr[9:2])
                    8'b0000_????: s_axi_rdata <= phase_inc[s_axi_araddr[5:2]];
                    8'b0001_0000: s_axi_rdata <= {16'h0000, tone_en};
                    8'b0001_0001: s_axi_rdata <= {12'h000,  acc_len};
                    8'b0001_0010: s_axi_rdata <= {31'h0,    stream_en};
                    8'b0001_0011: s_axi_rdata <= {16'h0000, n_pkt};
                    8'b0010_????: s_axi_rdata <= i_result[s_axi_araddr[5:2]];
                    8'b0011_????: s_axi_rdata <= q_result[s_axi_araddr[5:2]];
                    default:      s_axi_rdata <= '0;
                endcase
            end
            if (s_axi_rvalid && s_axi_rready) begin
                s_axi_rvalid  <= 1'b0;
                s_axi_arready <= 1'b1;
            end
        end
    end

    // ----- AXI Stream serializer ----------------------------------------
    // Converts the parallel result_valid + i_result[] + q_result[] interface
    // into a 32-flit AXI Stream packet for the AXI DMA.
    //
    // Counter layout: tx_cnt[4]=0 → I channel, tx_cnt[4]=1 → Q channel.
    //                 tx_cnt[3:0] = tone index (0..15).
    //
    // When result_valid fires all 16 I and Q values are latched into i_snap /
    // q_snap.  The serializer then reads exclusively from these local copies.
    // This prevents two classes of corruption:
    //   1. If TREADY=0 for longer than acc_len cycles, demod_core updates
    //      i_result/q_result for the next window mid-serialization; without
    //      snapshots the remaining flits would carry data from the wrong window.
    //   2. Reading i_result/q_result through the cross-module MUX+array-index
    //      combinatorial path exceeded the 8 ns budget at elevated FPGA
    //      temperature, causing the entire I or Q block to latch as zero.
    //      The snapshot hop is a plain FF→FF path that comfortably meets timing.

    logic [4:0]  tx_cnt;
    logic [4:0]  tx_next;
    logic        tx_busy;
    logic        snap_ready;    // flag: snapshots are fresh and ready to send
    logic [15:0] pkt_cnt;   // counts completed packets within the current DMA transfer

    logic signed [31:0] i_snap [N_TONES];
    logic signed [31:0] q_snap [N_TONES];

    assign tx_next = tx_cnt + 1'b1;

    always_ff @(posedge s_axi_aclk or negedge s_axi_aresetn) begin
        if (!s_axi_aresetn) begin
            tx_busy       <= 1'b0;
            tx_cnt        <= '0;
            pkt_cnt       <= '0;
            snap_ready    <= 1'b0;
            m_axis_tvalid <= 1'b0;
            m_axis_tdata  <= '0;
            m_axis_tlast  <= 1'b0;
            for (int k = 0; k < N_TONES; k++) begin
                i_snap[k] <= '0;
                q_snap[k] <= '0;
            end
        end else if (!stream_en) begin
            // Abort any in-flight packet when stream gate closes so the next
            // DMA arm always sees a clean serializer (tx_busy=0, TVALID=0).
            tx_busy       <= 1'b0;
            tx_cnt        <= '0;
            pkt_cnt       <= '0;
            snap_ready    <= 1'b0;
            m_axis_tvalid <= 1'b0;
            m_axis_tlast  <= 1'b0;
        end else if (!tx_busy) begin
            // stream_en=1 guaranteed here; no need to re-check it.
            if (result_valid) begin
                // Snapshot all tones atomically so the serializer is
                // decoupled from demod_core's live wires for the rest
                // of the packet. This includes tone 0 to avoid the timing
                // budget issues on the cross-module MUX+array-index path.
                for (int k = 0; k < N_TONES; k++) begin
                    i_snap[k] <= 32'(i_result[k]);
                    q_snap[k] <= 32'(q_result[k]);
                end
                tx_busy       <= 1'b1;
                tx_cnt        <= '0;
                snap_ready    <= 1'b0;
                m_axis_tvalid <= 1'b1;
                // Placeholder; will be updated on next cycle when TREADY and
                // snapshots have been latched.
                m_axis_tdata  <= '0;
                m_axis_tlast  <= 1'b0;
            end
        end else if (m_axis_tready) begin
            // On the first cycle after result_valid, send i_snap[0] from the
            // freshly-captured snapshot instead of reading the combinatorial
            // i_result path (which has timing issues).  This adds one flit of
            // latency but ensures all 32 flits come from the stable snapshot.
            if (!snap_ready) begin
                snap_ready   <= 1'b1;
                // First flit from snapshot (now valid after result_valid latched it)
                m_axis_tdata <= 32'(i_snap[0]);
            end else if (tx_cnt == 5'd31) begin
                // Last flit of this packet accepted.
                // Always release the bus and wait for the next result_valid.
                // TLAST was already on the wire for the n_pkt-th packet;
                // pkt_cnt wraps to 0 so the next group starts clean.
                // In simple-DMA mode the DMA goes Idle after TLAST and drives
                // TREADY=0, stalling this serializer until stream_en=0.
                // In scatter-gather mode the DMA loads the next descriptor
                // immediately, so streaming continues uninterrupted.
                tx_busy       <= 1'b0;
                m_axis_tvalid <= 1'b0;
                m_axis_tlast  <= 1'b0;
                pkt_cnt       <= (pkt_cnt == n_pkt - 1) ? '0 : pkt_cnt + 1'b1;
            end else begin
                tx_cnt       <= tx_next;
                m_axis_tdata <= tx_next[4] ? q_snap[tx_next[3:0]]
                                           : i_snap[tx_next[3:0]];
                // Assert TLAST only on the last flit of the last requested packet.
                m_axis_tlast <= (tx_next == 5'd31) && (pkt_cnt == n_pkt - 1);
            end
        end
    end

    assign m_axis_tkeep = 4'hF;

    // ----- Demodulator core ---------------------------------------------
    demod_core #(
        .N_TONES (N_TONES),
        .ADC_W   (ADC_W)
    ) u_demod (
        .clk          (s_axi_aclk),
        .rst_n        (s_axi_aresetn),
        .adc_i        (adc_i),
        .adc_q        (adc_q),
        .phase_inc    (phase_inc),
        .tone_en      (tone_en),
        .acc_len      (acc_len),
        .i_result     (i_result),
        .q_result     (q_result),
        .result_valid (result_valid)
    );

endmodule
