// File: edrv32_gpu2_geom_fetch.v
// Spec: gpu-v2-spec 2.2 (state words w0-w11: attribute address, stride, component count;
//       missing components (0,0,0,1); only attributes the program loads are fetched);
//       design 2026-12-08-gpu2-geom-rewrite section 4.
// Description: Attribute fetch for index-cache misses. Request side: per used attribute,
//              address = base + index * stride (radix-4, four clocks), compare with the two
//              beats each attribute keeps (one per beat-address parity), read only missing
//              beats. Receive side, in request order: write returned beats into the
//              attribute's beat store, read the components one per clock, write the engine
//              attribute row, then start the vertex. Load slots are allocated in ring order
//              and freed by engine done.
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_fetch (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Draw state, stable during a draw; draw_begin_i invalidates the beat stores.
    input wire draw_begin_i,
    input wire [5:0] used_i,
    input wire [191:0] base_i,
    input wire [47:0] stride_i,
    input wire [11:0] comps_i,

    // Misses from the index lookup.
    input wire miss_valid_i,
    output wire miss_ready_o,
    input wire [31:0] miss_index_i,
    input wire [6:0] miss_vslot_i,

    // Attribute beat reads: len 0 or 1 beat (arlen_o = beats - 1), R in order.
    output wire ard_arvalid_o,
    input wire ard_arready_i,
    output wire [31:0] ard_araddr_o,
    output wire ard_arlen_o,
    input wire ard_rvalid_i,
    output wire ard_rready_o,
    input wire [255:0] ard_rdata_i,

    // Engine attribute rows and vertex start.
    output wire attr_wr_valid_o,
    output wire [5:0] attr_wr_aslot_o,
    output wire [2:0] attr_wr_index_o,
    output wire [127:0] attr_wr_data_o,
    output wire start_valid_o,
    input wire start_ready_i,
    output wire [5:0] start_aslot_o,
    output wire [6:0] start_vslot_o,

    // Load slot release by engine done.
    input wire done_valid_i,
    input wire [5:0] done_aslot_i,

    // No miss or attribute in flight.
    output wire idle_o
);
    integer k;

    // ------------------------------------------------------------------
    // Load slots: ring allocation, busy until engine done.
    // ------------------------------------------------------------------
    reg [63:0] slot_busy_r;
    reg [5:0] slot_next_r;
    reg slot_busy_sel_w;
    always @(*) begin
        slot_busy_sel_w = 1'b0;
        for (k = 0; k < 64; k = k + 1) begin
            if (slot_next_r == k[5:0]) slot_busy_sel_w = slot_busy_r[k];
        end
    end

    // ------------------------------------------------------------------
    // Request side.
    // ------------------------------------------------------------------
    localparam [2:0] Q_IDLE = 3'd0;
    localparam [2:0] Q_LOAD = 3'd1;
    localparam [2:0] Q_MUL = 3'd2;
    localparam [2:0] Q_CHK = 3'd3;
    localparam [2:0] Q_ISSUE = 3'd4;
    reg [2:0] qstate_r;
    reg [31:0] q_index_r;
    reg [6:0] q_vslot_r;
    reg [5:0] q_aslot_r;
    reg [5:0] q_left_r;
    reg [2:0] q_attr_r;
    reg [1:0] q_step_r;
    reg [31:0] q_mul1_r;
    reg [31:0] q_mul3_r;
    reg [31:0] q_index3_r;
    reg [31:0] q_acc_r;
    reg [7:0] q_stride_r;
    reg [1:0] q_comps_r;
    wire fifo_space_w;

    // Lowest remaining used attribute.
    reg [2:0] q_first_w;
    always @(*) begin
        q_first_w = 3'd0;
        for (k = 5; k >= 0; k = k - 1) begin
            if (q_left_r[k]) q_first_w = k[2:0];
        end
    end
    reg [31:0] base_sel_w;
    reg [7:0] stride_sel_w;
    reg [1:0] comps_sel_w;
    always @(*) begin
        base_sel_w = 32'd0;
        stride_sel_w = 8'd0;
        comps_sel_w = 2'd0;
        for (k = 0; k < 6; k = k + 1) begin
            if (q_first_w == k[2:0]) begin
                base_sel_w = base_i[k*32 +: 32];
                stride_sel_w = stride_i[k*8 +: 8];
                comps_sel_w = comps_i[k*2 +: 2];
            end
        end
    end

    wire miss_take_w = (qstate_r == Q_IDLE) && miss_valid_i && !slot_busy_sel_w &&
        fifo_space_w;
    assign miss_ready_o = miss_take_w;

    // Radix-4 product: acc += {0, idx, 2 idx, 3 idx} << 2 step (multiples shift each step).
    // The addend of each step is selected one clock ahead into q_add_r, so the adder
    // reads flops only.
    function [31:0] radix4_term;
        input [1:0] digit_i;
        input [31:0] mul1_i;
        input [31:0] mul3_i;
        begin
            case (digit_i)
                2'd1: radix4_term = mul1_i;
                2'd2: radix4_term = {mul1_i[30:0], 1'b0};
                2'd3: radix4_term = mul3_i;
                default: radix4_term = 32'd0;
            endcase
        end
    endfunction
    reg [31:0] q_add_r;
    // Each step reads the multiples shifted once more and the next stride digit, so the top
    // two multiple bits and the current digit are never read.
    wire unused_mul_w = ^{q_mul1_r[31:30], q_mul3_r[31:30], q_stride_r[1:0]};

    // Beat checks against the attribute's two stored beats (parity = beat address bit 0).
    reg [12*27-1:0] tag_r;
    reg [11:0] tag_valid_r;
    wire [26:0] q_beat_w = q_acc_r[31:5];
    reg [26:0] q_beat_r;
    reg [26:0] q_beat1_r;
    reg [2:0] q_word_r;
    reg q_cross_r;
    reg q_have0_r;
    reg q_have1_r;
    reg [26:0] tag_even_w;
    reg [26:0] tag_odd_w;
    reg [1:0] tag_v_w;
    always @(*) begin
        tag_even_w = 27'd0;
        tag_odd_w = 27'd0;
        tag_v_w = 2'd0;
        for (k = 0; k < 6; k = k + 1) begin
            if (q_attr_r == k[2:0]) begin
                tag_even_w = tag_r[(2*k)*27 +: 27];
                tag_odd_w = tag_r[(2*k+1)*27 +: 27];
                tag_v_w = tag_valid_r[2*k +: 2];
            end
        end
    end
    wire [26:0] q_beat1_w = q_beat_w + 27'd1;
    wire q_cross_w = ({1'b0, q_acc_r[4:2]} + {2'b00, q_comps_r}) >= 4'd8;
    wire [26:0] tag_same_w = q_beat_w[0] ? tag_odd_w : tag_even_w;
    wire [26:0] tag_other_w = q_beat_w[0] ? tag_even_w : tag_odd_w;
    wire valid_same_w = q_beat_w[0] ? tag_v_w[1] : tag_v_w[0];
    wire valid_other_w = q_beat_w[0] ? tag_v_w[0] : tag_v_w[1];

    // Read decision: missing beats of [beat, beat + cross].
    wire need0_w = !q_have0_r;
    wire need1_w = q_cross_r && !q_have1_r;
    wire q_read_w = need0_w || need1_w;
    wire need_even_w = q_beat_r[0] ? need1_w : need0_w;
    wire need_odd_w = q_beat_r[0] ? need0_w : need1_w;
    reg ar_valid_r;
    reg [26:0] ar_beat_r;
    reg ar_len_r;
    wire ar_free_w = !ar_valid_r || ard_arready_i;
    wire q_issue_w = (qstate_r == Q_ISSUE) && fifo_space_w && (!q_read_w || ar_free_w);
    wire q_last_w = (q_left_r & ~(6'd1 << q_attr_r)) == 6'd0;

    // FIFO entry: {start only, last attribute, vslot, aslot, attribute, word, comps,
    //              beats to receive, parity of the first received beat, beat parity}.
    wire [26:0] q_entry_w = {1'b0, q_last_w, q_vslot_r, q_aslot_r, q_attr_r, q_word_r,
        q_comps_r, {need0_w && need1_w, need0_w ^ need1_w},
        need0_w ? q_beat_r[0] : !q_beat_r[0], q_beat_r[0]};
    wire [26:0] q_start_entry_w = {1'b1, 1'b1, miss_vslot_i, slot_next_r, 12'd0};
    wire q_push_w = q_issue_w || (miss_take_w && used_i == 6'd0);

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            qstate_r <= Q_IDLE;
            slot_busy_r <= 64'd0;
            slot_next_r <= 6'd0;
            tag_valid_r <= 12'd0;
            ar_valid_r <= 1'b0;
        end else begin
            if (miss_take_w) slot_next_r <= slot_next_r + 6'd1;
            for (k = 0; k < 64; k = k + 1) begin
                if (miss_take_w && slot_next_r == k[5:0]) slot_busy_r[k] <= 1'b1;
                else if (done_valid_i && done_aslot_i == k[5:0]) slot_busy_r[k] <= 1'b0;
            end
            if (q_issue_w && q_read_w) ar_valid_r <= 1'b1;
            else if (ard_arready_i) ar_valid_r <= 1'b0;
            if (draw_begin_i) begin
                tag_valid_r <= 12'd0;
            end else if (q_issue_w) begin
                for (k = 0; k < 6; k = k + 1) begin
                    if (q_attr_r == k[2:0]) begin
                        if (need_even_w) tag_valid_r[2*k] <= 1'b1;
                        if (need_odd_w) tag_valid_r[2*k+1] <= 1'b1;
                    end
                end
            end
            case (qstate_r)
                Q_IDLE: if (miss_take_w && used_i != 6'd0) qstate_r <= Q_LOAD;
                Q_LOAD: qstate_r <= Q_MUL;
                Q_MUL: if (q_step_r == 2'd3) qstate_r <= Q_CHK;
                Q_CHK: qstate_r <= Q_ISSUE;
                default: if (q_issue_w) qstate_r <= q_last_w ? Q_IDLE : Q_LOAD;
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (miss_take_w) begin
            q_index_r <= miss_index_i;
            q_vslot_r <= miss_vslot_i;
            q_aslot_r <= slot_next_r;
            q_left_r <= used_i;
            q_index3_r <= miss_index_i + {miss_index_i[30:0], 1'b0};
        end
        case (qstate_r)
            Q_LOAD: begin
                q_attr_r <= q_first_w;
                q_acc_r <= base_sel_w;
                q_stride_r <= stride_sel_w;
                q_comps_r <= comps_sel_w;
                q_mul1_r <= q_index_r;
                q_mul3_r <= q_index3_r;
                q_add_r <= radix4_term(stride_sel_w[1:0], q_index_r, q_index3_r);
                q_step_r <= 2'd0;
            end
            Q_MUL: begin
                q_acc_r <= q_acc_r + q_add_r;
                q_stride_r <= {2'b00, q_stride_r[7:2]};
                q_mul1_r <= {q_mul1_r[29:0], 2'b00};
                q_mul3_r <= {q_mul3_r[29:0], 2'b00};
                q_add_r <= radix4_term(q_stride_r[3:2], {q_mul1_r[29:0], 2'b00},
                    {q_mul3_r[29:0], 2'b00});
                q_step_r <= q_step_r + 2'd1;
            end
            Q_CHK: begin
                q_beat_r <= q_beat_w;
                q_beat1_r <= q_beat1_w;
                q_word_r <= q_acc_r[4:2];
                q_cross_r <= q_cross_w;
                q_have0_r <= valid_same_w && (tag_same_w == q_beat_w);
                q_have1_r <= valid_other_w && (tag_other_w == q_beat1_w);
            end
            default: begin
                if (q_issue_w) q_left_r <= q_left_r & ~(6'd1 << q_attr_r);
            end
        endcase
        if (q_issue_w && q_read_w) begin
            ar_beat_r <= need0_w ? q_beat_r : q_beat1_r;
            ar_len_r <= need0_w && need1_w;
        end
        if (q_issue_w) begin
            for (k = 0; k < 6; k = k + 1) begin
                if (q_attr_r == k[2:0]) begin
                    if (need_even_w) tag_r[(2*k)*27 +: 27] <= q_beat_r[0] ? q_beat1_r : q_beat_r;
                    if (need_odd_w) tag_r[(2*k+1)*27 +: 27] <= q_beat_r[0] ? q_beat_r : q_beat1_r;
                end
            end
        end
    end
    assign ard_arvalid_o = ar_valid_r;
    assign ard_araddr_o = {ar_beat_r, 5'd0};
    assign ard_arlen_o = ar_len_r;
    wire unused_q_w = ^{q_beat1_r[0]};

    // ------------------------------------------------------------------
    // Entry FIFO: 16 entries in LUTRAM; head readable two clocks after push-to-empty/pop.
    // ------------------------------------------------------------------
    reg [4:0] f_count_r;
    reg [3:0] f_wr_r;
    reg [3:0] f_rd_r;
    reg f_settle_r;
    wire f_pop_w;
    wire [31:0] f_q_w;
    assign fifo_space_w = f_count_r != 5'd16;
    edrv32_ram_gpu2_tile_16x32 u_fifo (
        .clk_i(clk_i),
        .wr_en_i(q_push_w),
        .wr_addr_i(f_wr_r),
        .wr_data_i({5'd0, (qstate_r == Q_ISSUE) ? q_entry_w : q_start_entry_w}),
        .rd_en_i(1'b1),
        .rd_addr_i(f_rd_r),
        .rd_data_o(f_q_w)
    );
    wire f_head_w = (f_count_r != 5'd0) && f_settle_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            f_count_r <= 5'd0;
            f_wr_r <= 4'd0;
            f_rd_r <= 4'd0;
            f_settle_r <= 1'b0;
        end else begin
            f_count_r <= f_count_r + {4'd0, q_push_w} - {4'd0, f_pop_w};
            if (q_push_w) f_wr_r <= f_wr_r + 4'd1;
            if (f_pop_w) f_rd_r <= f_rd_r + 4'd1;
            if (f_pop_w || (q_push_w && f_count_r == 5'd0)) f_settle_r <= 1'b0;
            else if (f_count_r != 5'd0) f_settle_r <= 1'b1;
        end
    end
    wire unused_f_w = ^{f_q_w[31:27]};

    // ------------------------------------------------------------------
    // Receive side: beats into the beat store, components out one per clock.
    // Beat store: 8 word columns x 16 rows {attribute, beat parity}.
    // ------------------------------------------------------------------
    localparam [2:0] X_IDLE = 3'd0;
    localparam [2:0] X_BEAT = 3'd1;
    localparam [2:0] X_READ = 3'd2;
    localparam [2:0] X_WRITE = 3'd3;
    localparam [2:0] X_START = 3'd4;
    reg [2:0] xstate_r;
    reg x_only_r;
    reg x_last_r;
    reg [6:0] x_vslot_r;
    reg [5:0] x_aslot_r;
    reg [2:0] x_attr_r;
    reg [2:0] x_word_r;
    reg [1:0] x_comps_r;
    reg [1:0] x_beats_r;
    reg x_rx_parity_r;
    reg x_parity_r;
    reg [1:0] x_j_r;
    reg x_issue_r;

    assign ard_rready_o = xstate_r == X_BEAT;
    wire x_beat_w = (xstate_r == X_BEAT) && ard_rvalid_i;
    // Read address and column select of component j: word w + j in beat (w + j) / 8.
    wire [3:0] x_wj_w = {1'b0, x_word_r} + {2'b00, x_j_r};
    reg [3:0] x_rd_row_r;
    reg [2:0] x_col_r;
    reg [2:0] x_col_d_r;
    reg [1:0] x_j_d_r;
    reg [1:0] x_j_dd_r;
    reg x_rd_r;
    reg x_rd_d_r;
    wire [255:0] store_q_w;
    genvar gc;
    generate
        for (gc = 0; gc < 8; gc = gc + 1) begin : g_store
            edrv32_ram_gpu2_tile_16x32 u_store (
                .clk_i(clk_i),
                .wr_en_i(x_beat_w),
                .wr_addr_i({x_attr_r, x_rx_parity_r}),
                .wr_data_i(ard_rdata_i[gc*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i(x_rd_row_r),
                .rd_data_o(store_q_w[gc*32 +: 32])
            );
        end
    endgenerate
    reg [31:0] store_word_w;
    always @(*) begin
        store_word_w = 32'd0;
        for (k = 0; k < 8; k = k + 1) begin
            if (x_col_d_r == k[2:0]) store_word_w = store_q_w[k*32 +: 32];
        end
    end
    // Components (x, y, z, w); components not read stay (0, 0, 0, 1).
    reg [127:0] x_row_r;
    reg attr_valid_r;
    reg start_valid_r;
    assign f_pop_w = (xstate_r == X_IDLE) && f_head_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            xstate_r <= X_IDLE;
            x_rd_r <= 1'b0;
            x_rd_d_r <= 1'b0;
            attr_valid_r <= 1'b0;
            start_valid_r <= 1'b0;
        end else begin
            x_rd_r <= (xstate_r == X_READ) && x_issue_r;
            x_rd_d_r <= x_rd_r;
            attr_valid_r <= 1'b0;
            case (xstate_r)
                X_IDLE: begin
                    if (f_pop_w) begin
                        if (f_q_w[26]) xstate_r <= X_START;
                        else if (f_q_w[3:2] != 2'd0) xstate_r <= X_BEAT;
                        else xstate_r <= X_READ;
                    end
                end
                X_BEAT: if (x_beat_w && x_beats_r == 2'd1) xstate_r <= X_READ;
                X_READ: if (x_rd_d_r && x_j_dd_r == x_comps_r) xstate_r <= X_WRITE;
                X_WRITE: begin
                    attr_valid_r <= 1'b1;
                    xstate_r <= x_last_r ? X_START : X_IDLE;
                end
                default: begin
                    if (start_valid_r && start_ready_i) begin
                        start_valid_r <= 1'b0;
                        xstate_r <= X_IDLE;
                    end else begin
                        start_valid_r <= 1'b1;
                    end
                end
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (f_pop_w) begin
            x_only_r <= f_q_w[26];
            x_last_r <= f_q_w[25];
            x_vslot_r <= f_q_w[24:18];
            x_aslot_r <= f_q_w[17:12];
            x_attr_r <= f_q_w[11:9];
            x_word_r <= f_q_w[8:6];
            x_comps_r <= f_q_w[5:4];
            x_beats_r <= f_q_w[3:2];
            x_rx_parity_r <= f_q_w[1];
            x_parity_r <= f_q_w[0];
            x_j_r <= 2'd0;
            x_issue_r <= 1'b1;
            x_row_r <= {32'h3f800000, 96'd0};
        end
        if (x_beat_w) begin
            x_beats_r <= x_beats_r - 2'd1;
            x_rx_parity_r <= !x_rx_parity_r;
        end
        if ((xstate_r == X_READ) && x_issue_r) begin
            x_rd_row_r <= {x_attr_r, x_parity_r ^ x_wj_w[3]};
            x_col_r <= x_wj_w[2:0];
            x_j_d_r <= x_j_r;
            x_j_r <= x_j_r + 2'd1;
            if (x_j_r == x_comps_r) x_issue_r <= 1'b0;
        end
        x_col_d_r <= x_col_r;
        x_j_dd_r <= x_j_d_r;
        if (x_rd_d_r) begin
            for (k = 0; k < 4; k = k + 1) begin
                if (x_j_dd_r == k[1:0]) x_row_r[k*32 +: 32] <= store_word_w;
            end
        end
    end
    assign attr_wr_valid_o = attr_valid_r;
    assign attr_wr_aslot_o = x_aslot_r;
    assign attr_wr_index_o = x_attr_r;
    assign attr_wr_data_o = x_row_r;
    assign start_valid_o = start_valid_r;
    assign start_aslot_o = x_aslot_r;
    assign start_vslot_o = x_vslot_r;
    wire unused_x_w = x_only_r;

    assign idle_o = (qstate_r == Q_IDLE) && !ar_valid_r && (f_count_r == 5'd0) &&
        (xstate_r == X_IDLE);
endmodule
