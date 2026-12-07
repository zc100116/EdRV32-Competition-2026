// File: edrv32_gpu2_tile_tex_tags.v
// Spec: gpu-v2-spec 2.8 (texture cache: misses never change results; TEX_INVALIDATE);
//       design/2026-12-02-gpu2-rewrite-microarch 5.4 (in-order miss handling).
// Description: Tag stage T1 of the in-order texture cache. Four direct-mapped tag banks
//              (line classes), 256 sets each in distributed RAM. A miss rewrites the tag at once and
//              queues the fill; the data stage applies fills in pass order, so a replaced
//              line is always read by earlier passes before its new data lands.
//              Also aggregates taps per tag bank / data bank and splits conflicting pairs.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_tex_tags (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop all work in flight (unit interfaces 4.4).
    input wire flush_i,

    // A5 pass from the address pipeline.
    input wire a5_valid_i,
    input wire [12:0] a5_info_i,
    input wire [7:0] a5_fx_i,
    input wire [7:0] a5_fy_i,
    input wire [187:0] a5_taps_i,
    input wire a5_conflict_i,
    // Decode fields of the A5 pass unit: {base_format[2:0], swap, format[2:0]}.
    input wire [6:0] a5_decode_i,
    // Address-pipeline advance (A1..A5 and the front).
    output wire advance_o,
    output wire t1_valid_o,

    // Pass FIFO push toward the data stage.
    output wire pass_valid_o,
    input wire pass_ready_i,
    output wire [106:0] pass_data_o,

    // Fill beats consumed by the data stage (one per clock at most).
    input wire beat_pop_i,

    // Whole-cache invalidate request (pipeline empty) and sweep in progress.
    input wire invalidate_i,
    output wire sweep_busy_o,
    // Work held in this stage (stop drain).
    output wire busy_o,

    // Texture read port (gpu-v2 unit interfaces 4.5): INCR, 32 B beats.
    output wire ttex_arvalid_o,
    input wire ttex_arready_i,
    output wire [31:0] ttex_araddr_o,
    output wire [3:0] ttex_arlen_o,

    // Line fills started this clock (PERF5).
    output wire [2:0] perf_miss_o
);
    // Fill buffer holds 64 beats; a pass reserves at most 4 lines x 2 beats.
    localparam [6:0] BEATS_MARGIN = 7'd56;

    // ------------------------------------------------------------------
    // Pair split and per-bank aggregation (combinational from A5).
    // ------------------------------------------------------------------
    reg split_r;
    wire [46:0] tap0_w;
    wire [46:0] tap1_w;
    assign tap0_w = a5_taps_i[46:0];
    assign tap1_w = a5_taps_i[93:47];

    // Split first half keeps lane 0; second half moves lane 1 into tap 0.
    wire splitting_w;
    assign splitting_w = a5_conflict_i;
    // Only tap 0's fields and the active bits change; inactive tap fields are ignored.
    wire [187:0] taps_w;
    assign taps_w = {!splitting_w && a5_taps_i[187], a5_taps_i[186:141],
        !splitting_w && a5_taps_i[140], a5_taps_i[139:94],
            !splitting_w && a5_taps_i[93], a5_taps_i[92:47],
                (splitting_w && split_r) ? tap1_w : tap0_w};
    wire [1:0] lane_role_w;
    assign lane_role_w = !splitting_w ? a5_info_i[12:11] : split_r ? 2'd2 : 2'd1;

    reg [3:0] need_w;
    reg [31:0] set_w;
    reg [119:0] tag_w;
    reg [7:0] tbsel_w;
    reg [15:0] idx_w;
    reg [7:0] tapdb_w;
    integer b;
    integer k;
    reg [46:0] tap_k;
    always @(*) begin
        need_w = 4'd0;
        set_w = 32'd0;
        tag_w = 120'd0;
        tbsel_w = 8'd0;
        idx_w = 16'd0;
        tapdb_w = 8'd0;
        // Highest tap first so that tap 0 wins; equal tags share one line by construction.
        for (k = 3; k >= 0; k = k - 1) begin
            tap_k = taps_w[k*47 +: 47];
            tapdb_w[k*2 +: 2] = tap_k[5:4];
            for (b = 0; b < 4; b = b + 1) begin
                if (tap_k[46] && tap_k[45:44] == b[1:0]) begin
                    need_w[b] = 1'b1;
                    set_w[b*8 +: 8] = tap_k[43:36];
                    tag_w[b*30 +: 30] = tap_k[35:6];
                end
                if (tap_k[46] && tap_k[5:4] == b[1:0]) begin
                    tbsel_w[b*2 +: 2] = tap_k[45:44];
                    idx_w[b*4 +: 4] = tap_k[3:0];
                end
            end
        end
    end

    // ------------------------------------------------------------------
    // T1 control. Stall conditions come only from registers.
    // ------------------------------------------------------------------
    reg t1_valid_r;
    reg sweep_r;
    // Set counter; count 256 is a tail clock without a write so the last registered tag
    // write lands before the first lookup after the sweep.
    reg [8:0] sweep_cnt_r;
    reg [6:0] reserved_r;
    // reserved_r <= BEATS_MARGIN, computed from the next count so the stall sees one flop.
    reg reserved_ok_r;
    wire t1_go_w;
    wire t1_free_w;
    wire t1_load_w;
    wire t1_leave_w;

    assign t1_go_w = pass_ready_i && reserved_ok_r;
    assign t1_free_w = !t1_valid_r || t1_go_w;
    assign t1_load_w = t1_free_w && a5_valid_i;
    assign t1_leave_w = t1_valid_r && t1_go_w;
    assign advance_o = t1_free_w && !sweep_r && !(a5_valid_i && splitting_w && !split_r);
    assign t1_valid_o = t1_valid_r;
    assign sweep_busy_o = sweep_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            t1_valid_r <= 1'b0;
            split_r <= 1'b0;
        end else if (flush_i) begin
            t1_valid_r <= 1'b0;
            split_r <= 1'b0;
        end else begin
            if (t1_free_w) begin
                t1_valid_r <= a5_valid_i && !sweep_r;
            end
            if (t1_load_w && splitting_w && !sweep_r) begin
                split_r <= !split_r;
            end
        end
    end

    // Reset and TEX_INVALIDATE clear all valid bits, one set of every bank per clock.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            sweep_r <= 1'b1;
            sweep_cnt_r <= 9'd0;
        end else if (flush_i) begin
            // Fills may have been dropped: invalidate the whole cache.
            sweep_r <= 1'b1;
            sweep_cnt_r <= 9'd0;
        end else if (sweep_r) begin
            if (sweep_cnt_r[8]) begin
                sweep_r <= 1'b0;
                sweep_cnt_r <= 9'd0;
            end else begin
                sweep_cnt_r <= sweep_cnt_r + 9'd1;
            end
        end else if (invalidate_i) begin
            sweep_r <= 1'b1;
        end
    end

    // T1 payload.
    reg [3:0] t1_need_r;
    reg [31:0] t1_set_r;
    reg [119:0] t1_tag_r;
    reg [7:0] t1_tbsel_r;
    reg [15:0] t1_idx_r;
    reg [7:0] t1_tapdb_r;
    reg [7:0] t1_fx_r;
    reg [7:0] t1_fy_r;
    reg [12:0] t1_info_r;
    reg [6:0] t1_decode_r;

    always @(posedge clk_i) begin
        if (t1_load_w) begin
            t1_need_r <= need_w;
            t1_set_r <= set_w;
            t1_tag_r <= tag_w;
            t1_tbsel_r <= tbsel_w;
            t1_idx_r <= idx_w;
            t1_tapdb_r <= tapdb_w;
            t1_fx_r <= a5_fx_i;
            t1_fy_r <= a5_fy_i;
            t1_info_r <= {lane_role_w, a5_info_i[10:0]};
            t1_decode_r <= a5_decode_i;
        end
    end

    // ------------------------------------------------------------------
    // Tag banks: {valid, linear, bytes[1:0], line[26:0]}. Writes are registered and land
    // one clock after the pass leaves; the last two miss writes of each bank are forwarded
    // to the lookups whose reads are issued before those writes land.
    // ------------------------------------------------------------------
    wire [127:0] tag_q_w;
    reg [3:0] fwd_valid_r;
    reg [31:0] fwd_set_r;
    reg [119:0] fwd_tag_r;
    reg [3:0] fwd2_valid_r;
    reg [31:0] fwd2_set_r;
    reg [119:0] fwd2_tag_r;
    wire [3:0] miss_w;
    genvar g;
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_bank
            wire [30:0] stored_w;
            wire forward_w;
            wire forward2_w;
            wire hit_w;
            wire unused_q_w;
            reg wr_en_r;
            reg [7:0] wr_set_r;
            reg [30:0] wr_data_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    wr_en_r <= 1'b0;
                end else begin
                    wr_en_r <= (sweep_r && !sweep_cnt_r[8]) || (t1_leave_w && miss_w[g]);
                end
            end
            always @(posedge clk_i) begin
                wr_set_r <= sweep_r ? sweep_cnt_r[7:0] : t1_set_r[g*8 +: 8];
                wr_data_r <= {!sweep_r, t1_tag_r[g*30 +: 30]};
            end
            edrv32_gpu2_tile_tex_tagram u_tag (
                .clk_i(clk_i),
                .wr_en_i(wr_en_r),
                .wr_addr_i(wr_set_r),
                .wr_data_i({1'b0, wr_data_r}),
                .rd_en_i(t1_load_w),
                .rd_addr_i(set_w[g*8 +: 8]),
                .rd_data_o(tag_q_w[g*32 +: 32])
            );
            assign stored_w = tag_q_w[g*32 +: 31];
            assign unused_q_w = tag_q_w[g*32+31];
            // Both compares run in parallel; the forward select comes from registers only.
            assign forward_w = fwd_valid_r[g] && fwd_set_r[g*8 +: 8] == t1_set_r[g*8 +: 8];
            assign forward2_w = fwd2_valid_r[g] && fwd2_set_r[g*8 +: 8] == t1_set_r[g*8 +: 8];
            assign hit_w = forward_w ? fwd_tag_r[g*30 +: 30] == t1_tag_r[g*30 +: 30] :
                forward2_w ? fwd2_tag_r[g*30 +: 30] == t1_tag_r[g*30 +: 30] :
                (stored_w[30] && stored_w[29:0] == t1_tag_r[g*30 +: 30]);
            assign miss_w[g] = t1_need_r[g] && !hit_w;
        end
    endgenerate

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            fwd_valid_r <= 4'd0;
            fwd2_valid_r <= 4'd0;
        end else if (sweep_r) begin
            fwd_valid_r <= 4'd0;
            fwd2_valid_r <= 4'd0;
        end else if (t1_leave_w) begin
            fwd_valid_r <= fwd_valid_r | miss_w;
            fwd2_valid_r <= fwd2_valid_r | (fwd_valid_r & miss_w);
        end
    end

    integer f;
    always @(posedge clk_i) begin
        if (t1_leave_w) begin
            for (f = 0; f < 4; f = f + 1) begin
                if (miss_w[f]) begin
                    fwd_set_r[f*8 +: 8] <= t1_set_r[f*8 +: 8];
                    fwd_tag_r[f*30 +: 30] <= t1_tag_r[f*30 +: 30];
                    fwd2_set_r[f*8 +: 8] <= fwd_set_r[f*8 +: 8];
                    fwd2_tag_r[f*30 +: 30] <= fwd_tag_r[f*30 +: 30];
                end
            end
        end
    end

    // Fill layout of this pass (all lines share the unit's layout).
    wire t1_linear_w;
    reg [1:0] t1_bytes_w;
    integer n;
    always @(*) begin
        t1_bytes_w = 2'd0;
        for (n = 0; n < 4; n = n + 1) begin
            if (t1_need_r[n]) begin
                t1_bytes_w = t1_tag_r[n*30+27 +: 2];
            end
        end
    end
    reg t1_linear_r;
    integer nl;
    always @(*) begin
        t1_linear_r = 1'b0;
        for (nl = 0; nl < 4; nl = nl + 1) begin
            if (t1_need_r[nl]) begin
                t1_linear_r = t1_tag_r[nl*30+29];
            end
        end
    end
    assign t1_linear_w = t1_linear_r;

    assign pass_valid_o = t1_leave_w;
    assign pass_data_o = {t1_decode_r, t1_info_r, t1_fy_r, t1_fx_r, t1_tapdb_r, t1_idx_r,
        t1_tbsel_r, t1_bytes_w, t1_linear_w, t1_set_r, miss_w};

    // Beat reservation: each blocked line 2 beats, linear segment 1 beat.
    wire [2:0] miss_count_w;
    assign miss_count_w = {2'b0, miss_w[0]} + {2'b0, miss_w[1]} + {2'b0, miss_w[2]} +
        {2'b0, miss_w[3]};
    wire [3:0] reserve_w;
    assign reserve_w = t1_leave_w ? (t1_linear_w ? {1'b0, miss_count_w} :
        {miss_count_w, 1'b0}) : 4'd0;
    wire [6:0] reserved_next_w;
    assign reserved_next_w = reserved_r + {3'b0, reserve_w} - {6'b0, beat_pop_i};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            reserved_r <= 7'd0;
            reserved_ok_r <= 1'b1;
        end else if (flush_i) begin
            reserved_r <= 7'd0;
            reserved_ok_r <= 1'b1;
        end else begin
            reserved_r <= reserved_next_w;
            reserved_ok_r <= reserved_next_w <= BEATS_MARGIN;
        end
    end
    assign perf_miss_o = t1_leave_w ? miss_count_w : 3'd0;

    // ------------------------------------------------------------------
    // Miss FIFO (one entry per missing pass, distributed RAM) and the registered AR issuer.
    // ------------------------------------------------------------------
    wire miss_push_w;
    assign miss_push_w = t1_leave_w && miss_w != 4'd0;
    wire [112:0] miss_in_w;
    assign miss_in_w = {miss_w, t1_linear_w,
                        t1_tag_r[90 +: 27], t1_tag_r[60 +: 27], t1_tag_r[30 +: 27],
                        t1_tag_r[0 +: 27]};
    // The push is registered before the FIFO RAM write port. The FIFO never refuses it:
    // every entry in the register or the FIFO still owns at least one reserved beat that
    // has not returned, and reserved_r <= BEATS_MARGIN + 8 = 64 = DEPTH, so the FIFO
    // ready is not part of the T1 stall.
    reg miss_push_r;
    reg [112:0] miss_in_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            miss_push_r <= 1'b0;
        end else begin
            miss_push_r <= miss_push_w && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        miss_in_r <= miss_in_w;
    end
    wire unused_miss_ready_w;
    wire miss_valid_w;
    wire miss_pop_w;
    wire [112:0] miss_head_w;
    wire miss_wr_en_w;
    wire [5:0] miss_wr_addr_w;
    wire [112:0] miss_wr_data_w;
    wire miss_rd_en_w;
    wire [5:0] miss_rd_addr_w;
    wire [127:0] miss_rd_data_w;
    edrv32_sync_fifo_ram #(
        .WIDTH(113),
        .DEPTH(64)
    ) u_miss (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(miss_push_r),
        .ready_o(unused_miss_ready_w),
        .data_i(miss_in_r),
        .valid_o(miss_valid_w),
        .ready_i(miss_pop_w),
        .data_o(miss_head_w),
        .wr_en_o(miss_wr_en_w),
        .wr_addr_o(miss_wr_addr_w),
        .wr_data_o(miss_wr_data_w),
        .rd_en_o(miss_rd_en_w),
        .rd_addr_o(miss_rd_addr_w),
        .rd_data_i(miss_rd_data_w[112:0])
    );
    wire [14:0] unused_miss_rd_w;
    assign unused_miss_rd_w = miss_rd_data_w[127:113];
    edrv32_gpu2_tile_lram64x128 u_miss_ram (
        .clk_i(clk_i),
        .wr_en_i(miss_wr_en_w),
        .wr_addr_i(miss_wr_addr_w),
        .wr_data_i({15'b0, miss_wr_data_w}),
        .rd_en_i(miss_rd_en_w),
        .rd_addr_i(miss_rd_addr_w),
        .rd_data_o(miss_rd_data_w)
    );

    reg [3:0] issued_r;
    wire [3:0] left_w;
    assign left_w = miss_head_w[112:109] & ~issued_r;
    wire [3:0] pick_w;
    assign pick_w = left_w & (~left_w + 4'd1);
    reg [26:0] pick_line_w;
    integer p;
    always @(*) begin
        pick_line_w = 27'd0;
        for (p = 0; p < 4; p = p + 1) begin
            if (pick_w[p]) begin
                pick_line_w = miss_head_w[p*27 +: 27];
            end
        end
    end

    reg ar_valid_r;
    reg [31:0] ar_addr_r;
    reg ar_linear_r;
    wire ar_load_w;
    assign ar_load_w = miss_valid_w && (!ar_valid_r || ttex_arready_i) && !flush_i;
    assign miss_pop_w = (ar_load_w && left_w == pick_w) || (flush_i && miss_valid_w);

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            ar_valid_r <= 1'b0;
            issued_r <= 4'd0;
        end else if (flush_i) begin
            ar_valid_r <= 1'b0;
            issued_r <= 4'd0;
        end else begin
            if (ar_load_w) begin
                ar_valid_r <= 1'b1;
            end else if (ttex_arready_i) begin
                ar_valid_r <= 1'b0;
            end
            if (ar_load_w) begin
                issued_r <= miss_pop_w ? 4'd0 : (issued_r | pick_w);
            end
        end
    end

    always @(posedge clk_i) begin
        if (ar_load_w) begin
            ar_addr_r <= {pick_line_w, 5'b0};
            ar_linear_r <= miss_head_w[108];
        end
    end

    assign ttex_arvalid_o = ar_valid_r && !flush_i;
    assign busy_o = t1_valid_r || miss_push_r || miss_valid_w || ar_valid_r;
    assign ttex_araddr_o = ar_addr_r;
    assign ttex_arlen_o = ar_linear_r ? 4'd0 : 4'd1;
endmodule
