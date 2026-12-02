// File: edrv32_cpu3_dcache.v
// Spec: cpu-v3-spec 2.2, 5.5.3-5.5.6, 6.1; cpu-v2-spec 5.5, 6.4; design
// 2026-12-01-cpu3-microarch section 7.
// Description: Arrays and miss handling of the non-blocking 32 KiB 2-way D$. The LSU reads
// the arrays and decides hits; this block owns two miss registers, the victim read into
// the writeback buffer, refills, device accesses, maintenance and reset initialization.
// It takes the read port for its own reads; a load that loses it retries. Clock domain:
// clk_sys.
module edrv32_cpu3_dcache (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Load lookup: the address of the load in M1; data, tags and LRU come one cycle
    // later. steal_o: this block uses the read port in this cycle instead. tag_we_o: a
    // tag write happens at this edge; tw_foreign_o: one that is neither the drain's dirty
    // write nor a replacement the LSU asked for.
    input wire [13:3] lk_addr_i,
    output wire steal_o,
    output wire [127:0] lk_data_o,
    output wire [39:0] lk_tag_o,
    output wire lk_lru_o,
    output wire tag_we_o,
    output wire tw_foreign_o,
    input wire lru_en_i,
    input wire [8:0] lru_set_i,
    input wire lru_way_i,

    // Miss allocation. alloc_ok_o: a clean victim can be replaced now; wb_free_o: a dirty
    // one too. The new miss takes the lower free register.
    input wire alloc_i,
    input wire [31:5] alloc_line_i,
    input wire alloc_way_i,
    input wire alloc_dirty_i,
    input wire [17:0] alloc_vtag_i,
    output wire alloc_ok_o,
    output wire wb_free_o,
    output wire [1:0] mr_valid_o,
    output wire [53:0] mr_line_o,
    output wire [1:0] mr_way_o,
    // Line of the last refill with an AXI error, until the next walk.
    input wire walk_i,
    output reg err_valid_o,
    output reg [31:5] err_line_o,

    // Committed-store drain: tag copy read, data write and first-dirty tag write.
    input wire [8:0] dr_rd_set_i,
    output wire [39:0] dr_tag_o,
    input wire dr_wr_i,
    input wire dr_way_i,
    input wire [10:0] dr_idx_i,
    input wire [63:0] dr_data_i,
    input wire [7:0] dr_mask_i,
    input wire dr_dirty_i,
    input wire [17:0] dr_tag_i,

    // Device access at the ROB head; the request holds until dev_done_o.
    input wire dev_req_i,
    input wire dev_store_i,
    input wire [31:0] dev_addr_i,
    input wire [1:0] dev_size_i,
    input wire [31:0] dev_wdata_i,
    output reg dev_done_o,
    output reg dev_err_o,
    output reg [63:0] dev_rdata_o,

    // Maintenance. maint_o: cacheable loads wait; drain_block_o: the drain stops.
    // sq_drained_i: every committed store is written.
    input wire maint_req_valid_i,
    output wire maint_req_ready_o,
    input wire [2:0] maint_cmd_i,
    input wire [31:0] maint_addr_i,
    input wire [31:0] maint_size_i,
    output wire maint_busy_o,
    input wire fencei_req_i,
    output wire fencei_done_o,
    input wire sq_drained_i,
    output wire maint_o,
    output wire drain_block_o,
    output reg wb_err_o,
    output wire [31:0] wb_err_addr_o,
    input wire st_err_i,
    input wire [31:0] st_err_addr_i,
    output reg miss_event_o,

    // AXI64 master, ID 0.
    output wire [3:0] axi_arid_o,
    output wire [31:0] axi_araddr_o,
    output wire [7:0] axi_arlen_o,
    output wire [2:0] axi_arsize_o,
    output wire [1:0] axi_arburst_o,
    output wire axi_arvalid_o,
    input wire axi_arready_i,
    input wire [3:0] axi_rid_i,
    input wire [63:0] axi_rdata_i,
    input wire [1:0] axi_rresp_i,
    input wire axi_rlast_i,
    input wire axi_rvalid_i,
    output wire axi_rready_o,
    output wire [3:0] axi_awid_o,
    output wire [31:0] axi_awaddr_o,
    output wire [7:0] axi_awlen_o,
    output wire [2:0] axi_awsize_o,
    output wire [1:0] axi_awburst_o,
    output wire axi_awvalid_o,
    input wire axi_awready_i,
    output wire [63:0] axi_wdata_o,
    output wire [7:0] axi_wstrb_o,
    output wire axi_wlast_o,
    output wire axi_wvalid_o,
    input wire axi_wready_i,
    input wire [3:0] axi_bid_i,
    input wire [1:0] axi_bresp_i,
    input wire axi_bvalid_i,
    output wire axi_bready_o
);
    localparam S_INIT = 4'd0;
    localparam S_IDLE = 4'd1;
    localparam S_CAP = 4'd2;
    localparam S_INV = 4'd3;
    localparam S_MDRAIN = 4'd4;
    localparam S_MNEXT = 4'd5;
    localparam S_MSET = 4'd6;
    localparam S_MCHK = 4'd7;
    localparam S_MWAY = 4'd8;
    localparam S_MRD = 4'd9;
    localparam S_MWB = 4'd10;
    localparam S_MUPD = 4'd11;
    localparam S_MDONE = 4'd12;
    localparam B_IDLE = 2'd0;
    localparam B_AW = 2'd1;
    localparam B_W = 2'd2;
    localparam B_RESP = 2'd3;
    localparam D_IDLE = 2'd0;
    localparam D_ADDR = 2'd1;
    localparam D_DATA = 2'd2;
    localparam D_RESP = 2'd3;

    reg [3:0] state_r;
    reg [8:0] init_idx_r;
    reg [1:0] wb_state_r;
    reg [1:0] dev_state_r;

    // ------------------------------------------------------------------
    // Miss registers. old_r is the older valid one; refills follow allocation order.
    // ------------------------------------------------------------------
    reg [1:0] mr_valid_r;
    reg [1:0] mr_cap_r;
    reg [1:0] mr_ar_r;
    reg [1:0] mr_fin_r;
    reg [1:0] mr_err_r;
    reg [1:0] mr_way_r;
    reg [31:5] mr_line0_r;
    reg [31:5] mr_line1_r;
    reg old_r;
    reg [1:0] beat_r;
    wire new_w;
    wire ar_mr_w;
    wire ar_go_w;
    wire fill_mr_w;
    wire filling_w;
    wire beat_w;
    wire [1:0] fin_w;
    wire fin_sel_w;
    wire fill_tw_w;
    wire [31:5] ar_line_w;
    wire [31:5] fill_line_w;
    wire [31:5] fin_line_w;
    assign mr_valid_o = mr_valid_r;
    assign mr_line_o = {mr_line1_r, mr_line0_r};
    assign mr_way_o = mr_way_r;
    assign new_w = mr_valid_r[0];
    // The older register asks for its refill first.
    assign ar_mr_w = mr_valid_r[old_r] && !mr_ar_r[old_r] ? old_r : !old_r;
    assign ar_go_w = mr_valid_r[ar_mr_w] && !mr_ar_r[ar_mr_w] && !mr_cap_r[ar_mr_w];
    assign ar_line_w = ar_mr_w ? mr_line1_r : mr_line0_r;
    // R beats belong to the older register still filling.
    assign fill_mr_w = mr_ar_r[old_r] && !mr_fin_r[old_r] ? old_r : !old_r;
    assign filling_w = mr_ar_r[fill_mr_w] && !mr_fin_r[fill_mr_w];
    assign fill_line_w = fill_mr_w ? mr_line1_r : mr_line0_r;
    // spec 5.5.3: a refill beat yields the write port to the drain.
    assign beat_w = filling_w && axi_rvalid_i && !dr_wr_i;
    // A finished refill writes its tag when no allocation takes the port.
    assign fin_w = mr_valid_r & mr_fin_r;
    assign fin_sel_w = fin_w[old_r] ? old_r : !old_r;
    assign fin_line_w = fin_sel_w ? mr_line1_r : mr_line0_r;

    // ------------------------------------------------------------------
    // Engine reads: victim lines before replacement, and maintenance.
    // ------------------------------------------------------------------
    reg [8:0] cap_set_r;
    reg cap_way_r;
    reg cap_mr_r;
    reg [17:0] cap_tag_r;
    reg [2:0] cap_cnt_r;
    reg cap_valid_r;
    reg [1:0] cap_beat_r;
    reg [63:0] line0_r;
    reg [63:0] line1_r;
    reg [63:0] line2_r;
    reg [63:0] line3_r;
    reg [8:0] maint_set_r;
    wire reading_w;
    wire [13:3] rd_addr_w;
    wire [8:0] rd_set_w;
    assign reading_w = ((state_r == S_CAP || state_r == S_MRD) && !cap_cnt_r[2]) ||
        state_r == S_MSET;
    assign steal_o = reading_w;
    assign rd_addr_w = state_r == S_MSET ? {maint_set_r, 2'b0} :
        reading_w ? {cap_set_r, cap_cnt_r[1:0]} : lk_addr_i;
    assign rd_set_w = rd_addr_w[13:5];

    // ------------------------------------------------------------------
    // Arrays: data, tags with a copy for the drain, LRU.
    // ------------------------------------------------------------------
    wire [63:0] data_rd_w [0:1];
    wire [19:0] tag_rd_w [0:1];
    wire [19:0] dtag_rd_w [0:1];
    reg [1:0] data_we_w;
    reg [10:0] data_wa_w;
    reg [63:0] data_wd_w;
    reg [7:0] data_wm_w;
    reg [1:0] tag_we_w;
    reg [8:0] tag_wa_w;
    reg [19:0] tag_wd_w;
    reg lru_we_w;
    reg [8:0] lru_wa_w;
    reg lru_wd_w;
    genvar g;
    generate
        for (g = 0; g < 2; g = g + 1) begin : g_way
            edrv32_ram_cpu2_cache_data64 u_data (
                .clk_i(clk_i),
                .wr_en_i(data_we_w[g]),
                .wr_addr_i(data_wa_w),
                .wr_data_i(data_wd_w),
                .wr_mask_i(data_wm_w),
                .rd_en_i(1'b1),
                .rd_addr_i(rd_addr_w),
                .rd_data_o(data_rd_w[g])
            );
            edrv32_ram_cpu2_cache_dtag u_tag (
                .clk_i(clk_i),
                .wr_en_i(tag_we_w[g]),
                .wr_addr_i(tag_wa_w),
                .wr_data_i(tag_wd_w),
                .rd_en_i(1'b1),
                .rd_addr_i(rd_set_w),
                .rd_data_o(tag_rd_w[g])
            );
            edrv32_ram_cpu2_cache_dtag u_dtag (
                .clk_i(clk_i),
                .wr_en_i(tag_we_w[g]),
                .wr_addr_i(tag_wa_w),
                .wr_data_i(tag_wd_w),
                .rd_en_i(1'b1),
                .rd_addr_i(dr_rd_set_i),
                .rd_data_o(dtag_rd_w[g])
            );
        end
    endgenerate
    edrv32_ram_cpu2_cache_lru u_lru (
        .clk_i(clk_i),
        .wr_en_i(lru_we_w),
        .wr_addr_i(lru_wa_w),
        .wr_data_i(lru_wd_w),
        .rd_en_i(1'b1),
        .rd_addr_i(rd_set_w),
        .rd_data_o(lk_lru_o)
    );
    assign lk_data_o = {data_rd_w[1], data_rd_w[0]};
    assign lk_tag_o = {tag_rd_w[1], tag_rd_w[0]};
    assign dr_tag_o = {dtag_rd_w[1], dtag_rd_w[0]};
    assign tag_we_o = |tag_we_w;
    // A waiting refill tag counts even when a replacement delays it by a cycle.
    assign tw_foreign_o = state_r == S_INIT || state_r == S_MUPD || state_r == S_INV || |fin_w;

    // ------------------------------------------------------------------
    // Maintenance range (cpu-v2-spec 5.5, as W2).
    // ------------------------------------------------------------------
    reg maint_fencei_r;
    reg [2:0] maint_cmd_r;
    reg [26:0] maint_first_r;
    reg [26:0] maint_last_r;
    reg [9:0] maint_count_r;
    reg [1:0] maint_pend_r;
    reg [17:0] maint_tag0_r;
    reg [17:0] maint_tag1_r;
    reg [1:0] maint_dirty_r;
    reg maint_way_r;
    reg [31:0] seg_dirty_r;
    wire maint_full_w;
    wire [31:0] maint_last_byte_w;
    wire [26:0] maint_lines_w;
    wire [1:0] in_range_w;
    wire mw_w;
    wire [17:0] maint_vtag_w;
    assign maint_full_w = maint_cmd_r == 3'd4;
    assign maint_last_byte_w = maint_addr_i + maint_size_i - 32'd1;
    assign maint_lines_w = maint_last_r - maint_first_r;
    assign in_range_w[0] = maint_full_w || ({maint_tag0_r, maint_set_r} >= maint_first_r &&
        {maint_tag0_r, maint_set_r} <= maint_last_r);
    assign in_range_w[1] = maint_full_w || ({maint_tag1_r, maint_set_r} >= maint_first_r &&
        {maint_tag1_r, maint_set_r} <= maint_last_r);
    // Way 1 unless way 0 is still pending.
    assign mw_w = !maint_pend_r[0];
    assign maint_vtag_w = mw_w ? maint_tag1_r : maint_tag0_r;
    assign maint_req_ready_o = state_r == S_IDLE && !fencei_req_i;
    assign maint_busy_o = state_r >= S_MDRAIN;
    assign fencei_done_o = state_r == S_MDONE && maint_fencei_r;
    assign maint_o = state_r == S_INIT || state_r >= S_MDRAIN;
    assign drain_block_o = state_r == S_INIT || state_r > S_MDRAIN || state_r == S_CAP;

    // ------------------------------------------------------------------
    // Engine state machine.
    // ------------------------------------------------------------------
    wire wb_idle_w;
    wire dev_idle_w;
    wire alloc_clean_w;
    wire wb_start_w;
    assign wb_idle_w = wb_state_r == B_IDLE;
    assign dev_idle_w = dev_state_r == D_IDLE;
    // A device access at the ROB head is the oldest; it stops new misses.
    assign alloc_ok_o = state_r == S_IDLE && mr_valid_r != 2'b11 && dev_idle_w && !dev_req_i;
    assign wb_free_o = wb_idle_w;
    assign alloc_clean_w = alloc_i && !alloc_dirty_i;
    // The writeback starts when the last victim beat is read.
    assign wb_start_w = (state_r == S_CAP || state_r == S_MRD) && cap_cnt_r == 3'd3;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_INIT;
            init_idx_r <= 9'd0;
            seg_dirty_r <= 32'b0;
            miss_event_o <= 1'b0;
        end else begin
            miss_event_o <= alloc_i;
            if (dr_wr_i)
                seg_dirty_r[dr_idx_i[10:6]] <= 1'b1;
            case (state_r)
                S_INIT: begin
                    init_idx_r <= init_idx_r + 9'd1;
                    if (init_idx_r == 9'd511)
                        state_r <= S_IDLE;
                end
                S_IDLE: begin
                    if (alloc_i && alloc_dirty_i)
                        state_r <= S_CAP;
                    else if (maint_req_valid_i && maint_req_ready_o) begin
                        maint_fencei_r <= 1'b0;
                        maint_cmd_r <= maint_cmd_i;
                        maint_first_r <= maint_addr_i[31:5];
                        maint_last_r <= maint_last_byte_w[31:5];
                        maint_set_r <= maint_addr_i[13:5];
                        // OP_SIZE=0 finishes at once for range commands.
                        if (maint_cmd_i == 3'd4 || maint_size_i != 32'd0)
                            state_r <= S_MDRAIN;
                    end else if (fencei_req_i) begin
                        maint_fencei_r <= 1'b1;
                        maint_cmd_r <= 3'd4;
                        state_r <= S_MDRAIN;
                    end
                end
                // Four reads of the victim, then it is invalidated.
                S_CAP: if (cap_cnt_r == 3'd4) state_r <= S_INV;
                S_INV: state_r <= S_IDLE;
                // Committed stores, refills, writebacks and device accesses finish first.
                S_MDRAIN: begin
                    maint_count_r <= maint_lines_w >= 27'd511 ? 10'd512 :
                        {1'b0, maint_lines_w[8:0]} + 10'd1;
                    if (sq_drained_i && mr_valid_r == 2'b00 && wb_idle_w && dev_idle_w) begin
                        if (maint_full_w) begin
                            maint_set_r <= 9'd0;
                            maint_count_r <= 10'd512;
                        end
                        state_r <= S_MNEXT;
                    end
                end
                S_MNEXT: begin
                    if (maint_count_r == 10'd0) begin
                        state_r <= S_MDONE;
                    end else if (maint_full_w && maint_set_r[3:0] == 4'd0 &&
                        !seg_dirty_r[maint_set_r[8:4]]) begin
                        maint_set_r <= maint_set_r + 9'd16;
                        maint_count_r <= maint_count_r - 10'd16;
                    end else begin
                        state_r <= S_MSET;
                    end
                end
                S_MSET: state_r <= S_MCHK;
                S_MCHK: begin
                    maint_tag0_r <= tag_rd_w[0][17:0];
                    maint_tag1_r <= tag_rd_w[1][17:0];
                    maint_dirty_r <= {tag_rd_w[1][18], tag_rd_w[0][18]};
                    maint_pend_r <= {tag_rd_w[1][19], tag_rd_w[0][19]};
                    state_r <= S_MWAY;
                end
                S_MWAY: begin
                    maint_way_r <= mw_w;
                    if (maint_pend_r == 2'b00) begin
                        if (maint_full_w && maint_set_r[3:0] == 4'd15)
                            seg_dirty_r[maint_set_r[8:4]] <= 1'b0;
                        maint_set_r <= maint_set_r + 9'd1;
                        maint_count_r <= maint_count_r - 10'd1;
                        state_r <= S_MNEXT;
                    end else if (!in_range_w[mw_w] || (!maint_dirty_r[mw_w] &&
                        (maint_cmd_r == 3'd1 || maint_cmd_r == 3'd4))) begin
                        maint_pend_r[mw_w] <= 1'b0;
                    end else if (maint_dirty_r[mw_w] && maint_cmd_r != 3'd2) begin
                        // The writeback buffer and AW are free once both are idle.
                        if (wb_idle_w && dev_idle_w)
                            state_r <= S_MRD;
                    end else begin
                        state_r <= S_MUPD;
                    end
                end
                S_MRD: if (cap_cnt_r == 3'd4) state_r <= S_MWB;
                // A line is reported clean only after its B response.
                S_MWB: if (wb_idle_w) state_r <= S_MUPD;
                S_MUPD: begin
                    maint_pend_r[maint_way_r] <= 1'b0;
                    state_r <= S_MWAY;
                end
                S_MDONE: state_r <= S_IDLE;
                default: state_r <= S_IDLE;
            endcase
        end
    end
    // Victim read sequence: four reads, captured one cycle later.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            cap_cnt_r <= 3'd0;
            cap_valid_r <= 1'b0;
        end else begin
            cap_valid_r <= reading_w && state_r != S_MSET;
            if (state_r == S_IDLE || state_r == S_MWAY)
                cap_cnt_r <= 3'd0;
            else if (state_r == S_CAP || state_r == S_MRD)
                cap_cnt_r <= cap_cnt_r + {2'b0, !cap_cnt_r[2]};
        end
    end
    always @(posedge clk_i) begin
        cap_beat_r <= cap_cnt_r[1:0];
        if (state_r == S_IDLE && alloc_i) begin
            cap_set_r <= alloc_line_i[13:5];
            cap_way_r <= alloc_way_i;
            cap_tag_r <= alloc_vtag_i;
            cap_mr_r <= new_w;
        end else if (state_r == S_MWAY) begin
            cap_set_r <= maint_set_r;
            cap_way_r <= mw_w;
            cap_tag_r <= maint_vtag_w;
        end
        if (cap_valid_r && cap_beat_r == 2'd0)
            line0_r <= cap_way_r ? data_rd_w[1] : data_rd_w[0];
        if (cap_valid_r && cap_beat_r == 2'd1)
            line1_r <= cap_way_r ? data_rd_w[1] : data_rd_w[0];
        if (cap_valid_r && cap_beat_r == 2'd2)
            line2_r <= cap_way_r ? data_rd_w[1] : data_rd_w[0];
        if (cap_valid_r && cap_beat_r == 2'd3)
            line3_r <= cap_way_r ? data_rd_w[1] : data_rd_w[0];
    end

    // ------------------------------------------------------------------
    // Miss register updates.
    // ------------------------------------------------------------------
    wire fill_last_w;
    assign fill_last_w = beat_w && axi_rlast_i;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            mr_valid_r <= 2'b00;
            old_r <= 1'b0;
            beat_r <= 2'd0;
            err_valid_o <= 1'b0;
        end else begin
            if (alloc_i) begin
                mr_valid_r[new_w] <= 1'b1;
                if (!mr_valid_r[!new_w])
                    old_r <= new_w;
            end
            if (fill_tw_w) begin
                mr_valid_r[fin_sel_w] <= 1'b0;
                old_r <= !fin_sel_w;
            end
            if (beat_w)
                beat_r <= beat_r + 2'd1;
            if (walk_i)
                err_valid_o <= 1'b0;
            else if (fill_tw_w && mr_err_r[fin_sel_w])
                err_valid_o <= 1'b1;
        end
    end
    always @(posedge clk_i) begin
        if (alloc_i) begin
            mr_cap_r[new_w] <= alloc_dirty_i;
            mr_ar_r[new_w] <= 1'b0;
            mr_fin_r[new_w] <= 1'b0;
            mr_err_r[new_w] <= 1'b0;
            mr_way_r[new_w] <= alloc_way_i;
        end
        if (alloc_i && !new_w)
            mr_line0_r <= alloc_line_i;
        if (alloc_i && new_w)
            mr_line1_r <= alloc_line_i;
        if (state_r == S_INV)
            mr_cap_r[cap_mr_r] <= 1'b0;
        if (ar_go_w && axi_arready_i && dev_idle_w)
            mr_ar_r[ar_mr_w] <= 1'b1;
        if (beat_w && axi_rresp_i != 2'b00)
            mr_err_r[fill_mr_w] <= 1'b1;
        if (fill_last_w)
            mr_fin_r[fill_mr_w] <= 1'b1;
        if (fill_tw_w && mr_err_r[fin_sel_w])
            err_line_o <= fin_line_w;
    end

    // ------------------------------------------------------------------
    // Tag, data and LRU write ports. Tag priority: initialization and maintenance,
    // replacement, finished refill, drain dirty bit.
    // ------------------------------------------------------------------
    reg fill_tw_r;
    assign fill_tw_w = fill_tw_r;
    always @(*) begin
        tag_we_w = 2'b00;
        tag_wa_w = dr_idx_i[10:2];
        tag_wd_w = {2'b11, dr_tag_i};
        fill_tw_r = 1'b0;
        if (state_r == S_INIT) begin
            tag_we_w = 2'b11;
            tag_wa_w = init_idx_r;
            tag_wd_w = 20'b0;
        end else if (state_r == S_MUPD) begin
            tag_we_w[maint_way_r] = 1'b1;
            tag_wa_w = maint_set_r;
            // Commands 2 and 3 invalidate; 1 and 4 keep the line clean.
            tag_wd_w = maint_cmd_r == 3'd2 || maint_cmd_r == 3'd3 ? 20'b0 :
                {2'b10, maint_way_r ? maint_tag1_r : maint_tag0_r};
        end else if (alloc_clean_w) begin
            tag_we_w[alloc_way_i] = 1'b1;
            tag_wa_w = alloc_line_i[13:5];
            tag_wd_w = 20'b0;
        end else if (state_r == S_INV) begin
            tag_we_w[cap_way_r] = 1'b1;
            tag_wa_w = cap_set_r;
            tag_wd_w = 20'b0;
        end else if (|fin_w) begin
            fill_tw_r = 1'b1;
            tag_we_w[mr_way_r[fin_sel_w]] = 1'b1;
            tag_wa_w = fin_line_w[13:5];
            tag_wd_w = mr_err_r[fin_sel_w] ? 20'b0 : {2'b10, fin_line_w[31:14]};
        end else if (dr_dirty_i) begin
            tag_we_w[dr_way_i] = 1'b1;
        end
    end
    always @(*) begin
        data_we_w = 2'b00;
        data_wa_w = dr_idx_i;
        data_wd_w = dr_data_i;
        data_wm_w = dr_mask_i;
        if (beat_w) begin
            data_we_w[mr_way_r[fill_mr_w]] = 1'b1;
            data_wa_w = {fill_line_w[13:5], beat_r};
            data_wd_w = axi_rdata_i;
            data_wm_w = 8'hff;
        end else if (dr_wr_i) begin
            data_we_w[dr_way_i] = 1'b1;
        end
    end
    always @(*) begin
        lru_we_w = lru_en_i;
        lru_wa_w = lru_set_i;
        lru_wd_w = lru_way_i;
        if (state_r == S_INIT) begin
            lru_we_w = 1'b1;
            lru_wa_w = init_idx_r;
            lru_wd_w = 1'b0;
        end else if (fill_tw_w) begin
            lru_we_w = !mr_err_r[fin_sel_w];
            lru_wa_w = fin_line_w[13:5];
            lru_wd_w = mr_way_r[fin_sel_w];
        end
    end

    // ------------------------------------------------------------------
    // Writeback of the buffered line. The next dirty replacement, maintenance and device
    // accesses wait for its B response.
    // ------------------------------------------------------------------
    reg [31:5] wb_addr_r;
    reg [1:0] wb_beat_r;
    reg [63:0] wb_data_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            wb_state_r <= B_IDLE;
            wb_err_o <= 1'b0;
        end else begin
            wb_err_o <= (wb_state_r == B_RESP && axi_bvalid_i && axi_bresp_i != 2'b00) ||
                st_err_i;
            case (wb_state_r)
                B_IDLE: if (wb_start_w) wb_state_r <= B_AW;
                B_AW: if (axi_awready_i) wb_state_r <= B_W;
                B_W: if (axi_wready_i && wb_beat_r == 2'd3) wb_state_r <= B_RESP;
                B_RESP: if (axi_bvalid_i) wb_state_r <= B_IDLE;
                default: wb_state_r <= B_IDLE;
            endcase
        end
    end
    reg [31:0] err_addr_r;
    always @(posedge clk_i) begin
        if (wb_start_w) begin
            wb_addr_r <= {cap_tag_r, cap_set_r};
            wb_beat_r <= 2'd0;
        end else if (wb_state_r == B_W && axi_wready_i) begin
            wb_beat_r <= wb_beat_r + 2'd1;
        end
        // The address holds for the error pulse: the next writeback starts cycles later.
        if (st_err_i)
            err_addr_r <= st_err_addr_i;
        else if (wb_state_r == B_RESP)
            err_addr_r <= {wb_addr_r, 5'b0};
    end
    assign wb_err_addr_o = err_addr_r;
    always @(*) begin
        case (wb_beat_r)
            2'd0: wb_data_w = line0_r;
            2'd1: wb_data_w = line1_r;
            2'd2: wb_data_w = line2_r;
            default: wb_data_w = line3_r;
        endcase
    end

    // ------------------------------------------------------------------
    // Device sequencer: one access at the ROB head, after refills and writebacks.
    // ------------------------------------------------------------------
    reg dev_aw_done_r;
    reg dev_w_done_r;
    wire dev_start_w;
    wire [3:0] dev_mask_w;
    wire [31:0] dev_lane_w;
    wire [7:0] dev_strb_w;
    assign dev_start_w = dev_idle_w && dev_req_i && !dev_done_o && mr_valid_r == 2'b00 &&
        wb_idle_w && state_r != S_INIT && state_r != S_CAP && state_r != S_INV &&
        state_r != S_MRD && state_r != S_MWB;
    assign dev_mask_w = (dev_size_i == 2'd0 ? 4'b0001 : dev_size_i == 2'd1 ? 4'b0011 :
        4'b1111) << dev_addr_i[1:0];
    assign dev_lane_w = dev_wdata_i << {dev_addr_i[1:0], 3'b0};
    assign dev_strb_w = dev_addr_i[2] ? {dev_mask_w, 4'b0} : {4'b0, dev_mask_w};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            dev_state_r <= D_IDLE;
            dev_done_o <= 1'b0;
            dev_aw_done_r <= 1'b0;
            dev_w_done_r <= 1'b0;
        end else begin
            dev_done_o <= 1'b0;
            case (dev_state_r)
                D_IDLE: if (dev_start_w) begin
                    dev_aw_done_r <= 1'b0;
                    dev_w_done_r <= 1'b0;
                    dev_state_r <= dev_store_i ? D_ADDR : D_DATA;
                end
                D_ADDR: begin
                    if (axi_awready_i)
                        dev_aw_done_r <= 1'b1;
                    if (axi_wready_i)
                        dev_w_done_r <= 1'b1;
                    if ((dev_aw_done_r || axi_awready_i) && (dev_w_done_r || axi_wready_i))
                        dev_state_r <= D_RESP;
                end
                D_DATA: begin
                    if (axi_arready_i)
                        dev_aw_done_r <= 1'b1;
                    if (axi_rvalid_i) begin
                        dev_done_o <= 1'b1;
                        dev_state_r <= D_IDLE;
                    end
                end
                D_RESP: if (axi_bvalid_i) begin
                    dev_done_o <= 1'b1;
                    dev_state_r <= D_IDLE;
                end
                default: dev_state_r <= D_IDLE;
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (dev_state_r == D_DATA && axi_rvalid_i) begin
            dev_err_o <= axi_rresp_i != 2'b00;
            dev_rdata_o <= axi_rdata_i;
        end else if (dev_state_r == D_RESP && axi_bvalid_i) begin
            dev_err_o <= axi_bresp_i != 2'b00;
        end
    end

    // ------------------------------------------------------------------
    // AXI channels.
    // ------------------------------------------------------------------
    wire dev_ar_w;
    wire dev_aw_w;
    assign dev_ar_w = dev_state_r == D_DATA && !dev_aw_done_r;
    assign dev_aw_w = dev_state_r == D_ADDR;
    assign axi_arid_o = 4'd0;
    assign axi_arburst_o = 2'b01;
    assign axi_arvalid_o = (ar_go_w && dev_idle_w) || dev_ar_w;
    assign axi_araddr_o = dev_ar_w ? dev_addr_i : {ar_line_w, 5'b0};
    assign axi_arlen_o = dev_ar_w ? 8'd0 : 8'd3;
    assign axi_arsize_o = dev_ar_w ? {1'b0, dev_size_i} : 3'd3;
    assign axi_rready_o = (filling_w && !dr_wr_i) || dev_state_r == D_DATA;
    assign axi_awid_o = 4'd0;
    assign axi_awburst_o = 2'b01;
    assign axi_awvalid_o = wb_state_r == B_AW || (dev_aw_w && !dev_aw_done_r);
    assign axi_awaddr_o = dev_aw_w ? dev_addr_i : {wb_addr_r, 5'b0};
    assign axi_awlen_o = dev_aw_w ? 8'd0 : 8'd3;
    assign axi_awsize_o = dev_aw_w ? {1'b0, dev_size_i} : 3'd3;
    assign axi_wvalid_o = wb_state_r == B_W || (dev_aw_w && !dev_w_done_r);
    assign axi_wdata_o = wb_state_r == B_W ? wb_data_w : {dev_lane_w, dev_lane_w};
    assign axi_wstrb_o = wb_state_r == B_W ? 8'hff : dev_strb_w;
    assign axi_wlast_o = wb_state_r == B_W ? wb_beat_r == 2'd3 : 1'b1;
    assign axi_bready_o = wb_state_r == B_RESP || dev_state_r == D_RESP;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{axi_rid_i, axi_bid_i, maint_last_byte_w[4:0], fill_line_w[31:14],
        rd_addr_w[4:3]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
