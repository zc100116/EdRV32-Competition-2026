// File: edrv32_gpu2_geom_lookup.v
// Spec: gpu-v2-spec 2.2 (DRAW_ARRAYS/ELEMENTS, uint16 indices, assembly), 2.5 (64-entry
//       FIFO index cache cleared per DRAW, lookups per primitive in assembled order);
//       design 2026-12-08-gpu2-geom-rewrite section 4.
// Description: Index stream, primitive assembly, index-cache directory and output-slot
//              allocation. Miss m (counted across draws) gets output slot m mod 128 and
//              directory place m mod 64; a miss waits while m - c(oldest queued primitive)
//              >= 60, so no slot a queued primitive references is reused. Primitives
//              queue to post as three slots each.
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_lookup (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Draw start (spec 2.2 DRAW_ARRAYS/DRAW_ELEMENTS); accepted when the unit is idle.
    input wire draw_valid_i,
    output wire draw_ready_o,
    input wire [2:0] draw_kind_i,
    input wire draw_indexed_i,
    input wire [31:0] draw_base_i,
    input wire [31:0] draw_first_i,
    input wire [31:0] draw_count_i,

    // Index beat reads (single-beat AR; R beats in order, always accepted).
    output wire ird_arvalid_o,
    input wire ird_arready_i,
    output wire [31:0] ird_araddr_o,
    input wire ird_rvalid_i,
    input wire [255:0] ird_rdata_i,

    // Misses in miss order to the attribute fetch.
    output wire miss_valid_o,
    input wire miss_ready_i,
    output wire [31:0] miss_index_o,
    output wire [6:0] miss_vslot_o,

    // Primitive queue head (vertex 0 in [6:0]; miss count after it), popped by post when
    // it is retired.
    output wire prim_valid_o,
    input wire prim_pop_i,
    output wire [20:0] prim_vslot_o,
    output wire [7:0] prim_miss_o,

    // Draw in progress or primitives queued.
    output wire busy_o
);
    localparam [2:0] K_POINTS = 3'd0;
    localparam [2:0] K_LINES = 3'd1;
    localparam [2:0] K_LOOP = 3'd2;
    localparam [2:0] K_STRIP_L = 3'd3;
    localparam [2:0] K_TRIS = 3'd4;
    localparam [2:0] K_STRIP_T = 3'd5;
    // A miss may proceed while m - c_head < MISS_WINDOW: a queued primitive references
    // misses >= c - 66 (its first lookup may hit the oldest of 64 places, then two misses),
    // and miss m overwrites the slot of miss m - 128, so any window <= 62 is safe.
    localparam [7:0] MISS_WINDOW = 8'd60;

    integer k;

    // ------------------------------------------------------------------
    // Draw registers.
    // ------------------------------------------------------------------
    reg run_r;
    reg [2:0] kind_r;
    reg indexed_r;
    reg [31:0] count_r;
    reg [31:0] last_pos_r;
    // DRAW_ARRAYS index of the next position (first + pos), kept as its own counter so the
    // index register is loaded from flops through one select, without an adder.
    reg [31:0] arr_r;
    reg [26:0] beat_next_r;
    reg [26:0] beat_last_r;
    wire [31:0] draw_end_w = draw_base_i + {draw_count_i[30:0], 1'b0} - 32'd2;
    wire unused_end_w = ^{draw_end_w[4:0]};

    // ------------------------------------------------------------------
    // Index beats: four in LUTRAM. AR is issued while a place is reserved for its beat.
    // A beat is readable two clocks after its write, and two clocks after the read address
    // moves to it.
    // ------------------------------------------------------------------
    reg [2:0] buf_count_r;
    reg [2:0] buf_avail_r;
    reg buf_seen_r;
    reg buf_settle_r;
    reg [1:0] buf_wr_r;
    reg [1:0] buf_rd_r;
    reg ar_more_r;
    wire ar_go_w = run_r && indexed_r && ar_more_r && (buf_count_r != 3'd4);
    assign ird_arvalid_o = ar_go_w;
    assign ird_araddr_o = {beat_next_r, 5'd0};
    wire ar_fire_w = ar_go_w && ird_arready_i;

    wire [255:0] buf_q_w;
    genvar gw;
    generate
        for (gw = 0; gw < 8; gw = gw + 1) begin : g_buf
            edrv32_ram_gpu2_tile_16x32 u_buf (
                .clk_i(clk_i),
                .wr_en_i(ird_rvalid_i),
                .wr_addr_i({2'b00, buf_wr_r}),
                .wr_data_i(ird_rdata_i[gw*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i({2'b00, buf_rd_r}),
                .rd_data_o(buf_q_w[gw*32 +: 32])
            );
        end
    endgenerate

    // ------------------------------------------------------------------
    // Index stream: position pos_r; value first+pos or the uint16 from the current beat.
    // idx_p0_r marks DRAW_ARRAYS position 0 (see the directory tag below).
    // ------------------------------------------------------------------
    reg [31:0] pos_r;
    reg [3:0] half_r;
    reg idx_valid_r;
    reg [31:0] idx_r;
    reg idx_p0_r;
    wire idx_take_w;
    wire stream_more_w = run_r && (pos_r != count_r);
    wire stream_go_w = stream_more_w && (!idx_valid_r || idx_take_w) &&
        (!indexed_r || (buf_avail_r != 3'd0 && !buf_settle_r));
    wire beat_done_w = stream_go_w && indexed_r &&
        ((half_r == 4'd15) || (pos_r == last_pos_r));
    reg [15:0] half_w;
    always @(*) begin
        half_w = 16'd0;
        for (k = 0; k < 16; k = k + 1) begin
            if (half_r == k[3:0]) half_w = buf_q_w[k*16 +: 16];
        end
    end

    // ------------------------------------------------------------------
    // Assembly window: anchor (position 0) and the last two indices, {p0 flag, index}.
    // seen_r saturates at 2; odd_r is the parity of the position of idx_r.
    // ------------------------------------------------------------------
    reg [32:0] anchor_r;
    reg [32:0] prev1_r;
    reg [32:0] prev2_r;
    reg [1:0] seen_r;
    reg odd_r;
    reg [1:0] tri_phase_r;
    reg loop_tail_r;
    wire [32:0] cur_w = {idx_p0_r, idx_r};

    // Lookup sequencer: up to three lookups per primitive, three clocks each.
    localparam [1:0] L_IDLE = 2'd0;
    localparam [1:0] L_CMP = 2'd1;
    localparam [1:0] L_MERGE = 2'd2;
    localparam [1:0] L_ACT = 2'd3;
    reg [1:0] lstate_r;
    reg [98:0] lidx_r;
    reg [1:0] lnum_r;
    reg [1:0] lcount_r;
    reg [13:0] lslot_r;
    wire prim_space_w;

    // Primitive completed by idx_r (spec 2.2 assembly; lookup order = assembled order).
    reg make_w;
    reg [98:0] mk_idx_w;
    reg [1:0] mk_count_w;
    always @(*) begin
        make_w = 1'b0;
        mk_idx_w = {66'd0, cur_w};
        mk_count_w = 2'd1;
        case (kind_r)
            K_POINTS: make_w = 1'b1;
            K_LINES, K_LOOP, K_STRIP_L: begin
                make_w = (kind_r == K_LINES) ? odd_r : (seen_r != 2'd0);
                mk_idx_w = {33'd0, cur_w, prev1_r};
                mk_count_w = 2'd2;
            end
            K_TRIS: begin
                make_w = tri_phase_r == 2'd2;
                mk_idx_w = {cur_w, prev1_r, prev2_r};
                mk_count_w = 2'd3;
            end
            K_STRIP_T: begin
                // Triangle j = pos-2; odd j swaps its first two vertices.
                make_w = seen_r == 2'd2;
                mk_idx_w = odd_r ? {cur_w, prev2_r, prev1_r} : {cur_w, prev1_r, prev2_r};
                mk_count_w = 2'd3;
            end
            default: begin
                make_w = seen_r == 2'd2;
                mk_idx_w = {cur_w, prev1_r, anchor_r};
                mk_count_w = 2'd3;
            end
        endcase
    end

    assign idx_take_w = idx_valid_r && (lstate_r == L_IDLE) && (!make_w || prim_space_w);
    wire loop_go_w = loop_tail_r && (lstate_r == L_IDLE) && prim_space_w;
    wire seq_start_w = (idx_take_w && make_w) || loop_go_w;

    // ------------------------------------------------------------------
    // Directory: 64 tags {p0 flag, index[15:0]}. ELEMENTS indices are uint16; ARRAYS
    // positions other than 0 are looked up in increasing order, so the cache spans fewer
    // than 2^16 of them, and position 0 (fan anchor, loop close) carries the flag.
    // ------------------------------------------------------------------
    reg [64*17-1:0] dir_tag_r;
    reg [63:0] dir_valid_r;
    reg [63:0] dir_hi_r;
    reg [7:0] miss_count_r;
    wire [16:0] look_w = {lidx_r[32], lidx_r[15:0]};
    reg [63:0] eq_r;
    reg [16:0] look_tag_r;
    reg [31:0] look_index_r;
    always @(posedge clk_i) begin
        if (lstate_r == L_CMP) begin
            look_tag_r <= look_w;
            look_index_r <= lidx_r[31:0];
            for (k = 0; k < 64; k = k + 1) begin
                eq_r[k] <= dir_valid_r[k] && (dir_tag_r[k*17 +: 17] == look_w);
            end
        end
    end
    // Tags are unique, so at most one eq_r bit is set.
    reg [5:0] hit_pos_w;
    always @(*) begin
        hit_pos_w = 6'd0;
        for (k = 0; k < 64; k = k + 1) begin
            if (eq_r[k]) hit_pos_w = hit_pos_w | k[5:0];
        end
    end
    reg hit_r;
    reg [6:0] hit_slot_r;
    always @(posedge clk_i) begin
        if (lstate_r == L_MERGE) begin
            hit_r <= |eq_r;
            hit_slot_r <= {|(eq_r & dir_hi_r), hit_pos_w};
        end
    end

    // Miss window against the queue head (held while the head read settles).
    wire [7:0] head_miss_w;
    wire head_ok_w;
    wire queue_empty_w;
    wire [7:0] window_w = miss_count_r - head_miss_w;
    wire miss_room_w = queue_empty_w || (head_ok_w && (window_w < MISS_WINDOW));
    reg miss_valid_r;
    reg [31:0] miss_index_r;
    reg [6:0] miss_vslot_r;
    wire miss_free_w = !miss_valid_r || miss_ready_i;
    wire act_hit_w = (lstate_r == L_ACT) && hit_r;
    wire act_miss_w = (lstate_r == L_ACT) && !hit_r && miss_room_w && miss_free_w;
    wire act_done_w = act_hit_w || act_miss_w;
    wire [6:0] act_slot_w = hit_r ? hit_slot_r : miss_count_r[6:0];
    wire seq_last_w = act_done_w && (lnum_r == lcount_r);

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            dir_valid_r <= 64'd0;
            miss_count_r <= 8'd0;
            miss_valid_r <= 1'b0;
        end else begin
            if (draw_valid_i && draw_ready_o) begin
                dir_valid_r <= 64'd0;
            end else if (act_miss_w) begin
                dir_valid_r[miss_count_r[5:0]] <= 1'b1;
            end
            if (act_miss_w) miss_count_r <= miss_count_r + 8'd1;
            if (act_miss_w) miss_valid_r <= 1'b1;
            else if (miss_ready_i) miss_valid_r <= 1'b0;
        end
    end
    always @(posedge clk_i) begin
        if (act_miss_w) begin
            for (k = 0; k < 64; k = k + 1) begin
                if (miss_count_r[5:0] == k[5:0]) begin
                    dir_tag_r[k*17 +: 17] <= look_tag_r;
                    dir_hi_r[k] <= miss_count_r[6];
                end
            end
            miss_index_r <= look_index_r;
            miss_vslot_r <= miss_count_r[6:0];
        end
    end
    assign miss_valid_o = miss_valid_r;
    assign miss_index_o = miss_index_r;
    assign miss_vslot_o = miss_vslot_r;

    // ------------------------------------------------------------------
    // Primitive queue: 32 entries {miss count after the primitive, slots} in LUTRAM.
    // The head is readable two clocks after a push into the empty queue or a pop.
    // ------------------------------------------------------------------
    reg [5:0] q_count_r;
    reg [4:0] q_wr_r;
    reg [4:0] q_rd_r;
    reg q_settle_r;
    wire q_push_w = seq_last_w;
    assign prim_space_w = q_count_r != 6'd32;
    assign queue_empty_w = q_count_r == 6'd0;
    reg [20:0] q_slots_w;
    always @(*) begin
        case (lcount_r)
            2'd0: q_slots_w = {14'd0, act_slot_w};
            2'd1: q_slots_w = {7'd0, act_slot_w, lslot_r[13:7]};
            default: q_slots_w = {act_slot_w, lslot_r};
        endcase
    end
    wire [7:0] q_miss_w = miss_count_r + {7'd0, act_miss_w};
    wire [31:0] q_q_w;
    edrv32_ram_gpu2_tile_32x32 u_queue (
        .clk_i(clk_i),
        .wr_en_i(q_push_w),
        .wr_addr_i(q_wr_r),
        .wr_data_i({3'd0, q_miss_w, q_slots_w}),
        .rd_en_i(1'b1),
        .rd_addr_i(q_rd_r),
        .rd_data_o(q_q_w)
    );
    assign head_ok_w = !queue_empty_w && q_settle_r;
    assign head_miss_w = q_q_w[28:21];
    assign prim_valid_o = head_ok_w;
    assign prim_vslot_o = q_q_w[20:0];
    assign prim_miss_o = q_q_w[28:21];
    wire pop_w = prim_pop_i && head_ok_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            q_count_r <= 6'd0;
            q_wr_r <= 5'd0;
            q_rd_r <= 5'd0;
            q_settle_r <= 1'b0;
        end else begin
            q_count_r <= q_count_r + {5'd0, q_push_w} - {5'd0, pop_w};
            if (q_push_w) q_wr_r <= q_wr_r + 5'd1;
            if (pop_w) q_rd_r <= q_rd_r + 5'd1;
            if (pop_w || (q_push_w && queue_empty_w)) q_settle_r <= 1'b0;
            else if (!queue_empty_w) q_settle_r <= 1'b1;
        end
    end
    wire unused_q_w = ^{q_q_w[31:29]};

    // ------------------------------------------------------------------
    // Sequencer.
    // ------------------------------------------------------------------
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            lstate_r <= L_IDLE;
        end else begin
            case (lstate_r)
                L_IDLE: if (seq_start_w) lstate_r <= L_CMP;
                L_CMP: lstate_r <= L_MERGE;
                L_MERGE: lstate_r <= L_ACT;
                default: if (act_done_w) lstate_r <= seq_last_w ? L_IDLE : L_CMP;
            endcase
        end
    end
    // lcount_r holds the number of lookups minus one; slots shift in from the top.
    always @(posedge clk_i) begin
        if (seq_start_w) begin
            lnum_r <= 2'd0;
            if (loop_go_w) begin
                // LINE_LOOP closing segment (count-1, 0).
                lidx_r <= {33'd0, anchor_r, prev1_r};
                lcount_r <= 2'd1;
            end else begin
                lidx_r <= mk_idx_w;
                lcount_r <= mk_count_w - 2'd1;
            end
        end else if (act_done_w) begin
            lnum_r <= lnum_r + 2'd1;
            lidx_r <= {33'd0, lidx_r[98:33]};
            lslot_r <= {act_slot_w, lslot_r[13:7]};
        end
    end

    // ------------------------------------------------------------------
    // Draw control and index stream.
    // ------------------------------------------------------------------
    assign busy_o = run_r || loop_tail_r || idx_valid_r || (lstate_r != L_IDLE) ||
        !queue_empty_w || miss_valid_r;
    assign draw_ready_o = !busy_o;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            run_r <= 1'b0;
            idx_valid_r <= 1'b0;
            loop_tail_r <= 1'b0;
            ar_more_r <= 1'b0;
            buf_count_r <= 3'd0;
            buf_avail_r <= 3'd0;
            buf_seen_r <= 1'b0;
            buf_settle_r <= 1'b0;
            buf_wr_r <= 2'd0;
            buf_rd_r <= 2'd0;
            seen_r <= 2'd0;
            tri_phase_r <= 2'd0;
        end else if (draw_valid_i && draw_ready_o) begin
            run_r <= 1'b1;
            ar_more_r <= draw_indexed_i && (draw_count_i != 32'd0);
            buf_wr_r <= 2'd0;
            buf_rd_r <= 2'd0;
            seen_r <= 2'd0;
            tri_phase_r <= 2'd0;
        end else begin
            if (ar_fire_w && (beat_next_r == beat_last_r)) ar_more_r <= 1'b0;
            buf_count_r <= buf_count_r + {2'd0, ar_fire_w} - {2'd0, beat_done_w};
            buf_seen_r <= ird_rvalid_i;
            buf_avail_r <= buf_avail_r + {2'd0, buf_seen_r} - {2'd0, beat_done_w};
            buf_settle_r <= beat_done_w;
            if (ird_rvalid_i) buf_wr_r <= buf_wr_r + 2'd1;
            if (beat_done_w) buf_rd_r <= buf_rd_r + 2'd1;
            if (stream_go_w) idx_valid_r <= 1'b1;
            else if (idx_take_w) idx_valid_r <= 1'b0;
            if (idx_take_w) begin
                if (seen_r != 2'd2) seen_r <= seen_r + 2'd1;
                tri_phase_r <= (tri_phase_r == 2'd2) ? 2'd0 : tri_phase_r + 2'd1;
            end
            if (run_r && !stream_more_w && !idx_valid_r) begin
                run_r <= 1'b0;
                loop_tail_r <= (kind_r == K_LOOP) && (count_r >= 32'd2);
            end
            if (loop_go_w) loop_tail_r <= 1'b0;
        end
    end

    always @(posedge clk_i) begin
        if (draw_valid_i && draw_ready_o) begin
            kind_r <= draw_kind_i;
            indexed_r <= draw_indexed_i;
            count_r <= draw_count_i;
            last_pos_r <= draw_count_i - 32'd1;
            arr_r <= draw_first_i;
            beat_next_r <= draw_base_i[31:5];
            beat_last_r <= draw_end_w[31:5];
            pos_r <= 32'd0;
            half_r <= draw_base_i[4:1];
        end else begin
            if (ar_fire_w) beat_next_r <= beat_next_r + 27'd1;
            if (stream_go_w) begin
                pos_r <= pos_r + 32'd1;
                half_r <= half_r + 4'd1;
                arr_r <= arr_r + 32'd1;
                idx_r <= indexed_r ? {16'd0, half_w} : arr_r;
                idx_p0_r <= !indexed_r && (pos_r == 32'd0);
                odd_r <= pos_r[0];
            end
            if (idx_take_w) begin
                if (seen_r == 2'd0) anchor_r <= cur_w;
                prev2_r <= prev1_r;
                prev1_r <= cur_w;
            end
        end
    end
endmodule
