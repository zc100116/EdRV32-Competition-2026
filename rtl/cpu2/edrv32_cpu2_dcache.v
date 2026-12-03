// File: edrv32_cpu2_dcache.v
// Spec: cpu-v2-spec 3.9, 5.2, 5.5, 6.4; cache-spec 2.3, 4, 5.3, 5.4, 6;
// design 2026-11-30-cpu2-rewrite-microarch.
// Description: 32 KiB 2-way write-back D$. One read port is shared by the W slow path,
// E normal loads and D early loads with registered priority; one lookup block serves
// all of them. With dual issue, stores look up a second tag copy instead. Committed stores drain from a 4-entry queue straight into the array.
// Misses, device accesses and maintenance run only from W or APB; a dirty line is
// written back in the background while the refill runs. Clock domain: clk_sys.
module edrv32_cpu2_dcache #(
    parameter ISSUE_WIDTH = 1
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // D-stage early load query.
    input wire [31:0] d_addr_i,
    input wire [2:0] d_funct3_i,
    input wire d_go_i,
    output wire d_port_ok_o,

    // E-stage access and older stores in M/W.
    input wire e_port_i,
    input wire e_valid_i,
    input wire [31:0] e_addr_i,
    input wire [2:0] e_funct3_i,
    input wire e_store_i,
    input wire e_fire_i,
    // Registered address of an early load in E.
    input wire [31:2] e_early_addr_i,
    output wire e_hit_o,
    output wire [31:0] e_data_o,
    input wire m_store_i,
    input wire [31:0] m_addr_i,
    input wire w_store_i,
    input wire [31:0] w_addr_i,

    // M-stage lookup result.
    output wire m_hit_o,
    output wire m_way_o,
    output wire [31:0] m_data_o,

    // W slow path, store queue and ordering.
    input wire hold_i,
    input wire wreq_valid_i,
    input wire wreq_cacheable_i,
    input wire [31:0] wreq_addr_i,
    input wire [2:0] wreq_funct3_i,
    input wire wreq_store_i,
    input wire [31:0] wreq_wdata_i,
    output wire wreq_busy_o,
    output wire wreq_done_o,
    output wire wreq_err_o,
    output wire wreq_way_o,
    output wire [31:0] wreq_rdata_o,
    input wire sq_push_i,
    input wire [31:0] sq_addr_i,
    input wire [31:0] sq_data_i,
    input wire [3:0] sq_mask_i,
    input wire sq_way_i,
    output wire sq_full_o,
    output wire sq_empty_o,
    output wire relookup_o,
    // W holds a word of FLD or FSD; no maintenance request is accepted.
    input wire w_pair_i,
    input wire fencei_req_i,
    output wire fencei_done_o,

    // Maintenance from cache_ctrl.
    input wire maint_req_valid_i,
    output wire maint_req_ready_o,
    input wire [2:0] maint_cmd_i,
    input wire [31:0] maint_addr_i,
    input wire [31:0] maint_size_i,
    output wire maint_busy_o,
    output wire wb_err_o,
    output wire [31:0] wb_err_addr_o,

    // Events.
    output wire miss_event_o,

    // AXI64 master.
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
    localparam S_INIT = 5'd0;
    localparam S_IDLE = 5'd1;
    localparam S_WSQ = 5'd2;
    localparam S_LOOK = 5'd3;
    localparam S_CHECK = 5'd4;
    localparam S_WBRD = 5'd5;
    localparam S_REPLAY = 5'd6;
    localparam S_FAR = 5'd7;
    localparam S_FR = 5'd8;
    localparam S_FTAG = 5'd9;
    localparam S_MDRAIN = 5'd10;
    localparam S_MSET = 5'd11;
    localparam S_MCHK = 5'd12;
    localparam S_MWAY = 5'd13;
    localparam S_MWB = 5'd14;
    localparam S_MUPD = 5'd15;
    localparam S_MNEXT = 5'd16;
    localparam S_MDONE = 5'd17;
    // Background writeback of the line held in line_r.
    localparam B_IDLE = 2'd0;
    localparam B_AW = 2'd1;
    localparam B_W = 2'd2;
    localparam B_RESP = 2'd3;

    reg [4:0] state_r;
    reg [8:0] init_idx_r;

    // ------------------------------------------------------------------
    // Arrays.
    // ------------------------------------------------------------------
    wire rd_fsm_w;
    wire rd_en_w;
    wire [13:0] rd_addr_w;
    reg [13:0] fsm_rd_addr_r;
    reg [2:0] m_funct3_r;
    wire e_rd_w;
    wire [63:0] data_rd_w [0:1];
    wire [18:0] tag_rd_w [0:1];
    wire [1:0] dirty_rd_w;
    wire lru_rd_w;
    reg [1:0] data_we_w;
    reg [10:0] data_wa_w;
    reg [63:0] data_wd_w;
    reg [7:0] data_wm_w;
    reg [1:0] tag_we_w;
    reg [8:0] tag_wa_w;
    reg [18:0] tag_wd_w;
    reg [1:0] dirty_we_w;
    reg dirty_wd_w;
    reg lru_we_w;
    reg [8:0] lru_wa_w;
    reg lru_wd_w;
    // FSM states that own the read port (registered decode).
    assign rd_fsm_w = state_r == S_LOOK || state_r == S_WBRD || state_r == S_MSET ||
        state_r == S_REPLAY;
    assign rd_en_w = !hold_i || rd_fsm_w;
    assign rd_addr_w = rd_fsm_w ? fsm_rd_addr_r :
        e_rd_w ? e_addr_i[13:0] : d_addr_i[13:0];
    assign d_port_ok_o = !rd_fsm_w && !e_rd_w;
    genvar g;
    generate
        for (g = 0; g < 2; g = g + 1) begin : g_way
            edrv32_ram_cpu2_cache_data64 u_data (
                .clk_i(clk_i),
                .wr_en_i(data_we_w[g]),
                .wr_addr_i(data_wa_w),
                .wr_data_i(data_wd_w),
                .wr_mask_i(data_wm_w),
                .rd_en_i(rd_en_w),
                .rd_addr_i(rd_addr_w[13:3]),
                .rd_data_o(data_rd_w[g])
            );
            edrv32_ram_cpu2_cache_tag u_tag (
                .clk_i(clk_i),
                .wr_en_i(tag_we_w[g]),
                .wr_addr_i(tag_wa_w),
                .wr_data_i(tag_wd_w),
                .rd_en_i(rd_en_w),
                .rd_addr_i(rd_addr_w[13:5]),
                .rd_data_o(tag_rd_w[g])
            );
        end
    endgenerate
    // Dirty bits are apart from the tags, so a store drain never writes a tag that another
    // lookup reads on the same edge. Only the FSM reads them, when nothing writes them. A
    // refill clears the bit, so S_INIT does not write it.
    edrv32_ram_cpu2_cache_dirty u_dirty (
        .clk_i(clk_i),
        .wr_en_i(dirty_we_w != 2'b00),
        .wr_addr_i(tag_wa_w),
        .wr_data_i(dirty_wd_w),
        .wr_mask_i(dirty_we_w),
        .rd_en_i(rd_fsm_w),
        .rd_addr_i(fsm_rd_addr_r[13:5]),
        .rd_data_o(dirty_rd_w)
    );
    edrv32_ram_cpu2_cache_lru u_lru (
        .clk_i(clk_i),
        .wr_en_i(lru_we_w),
        .wr_addr_i(lru_wa_w),
        .wr_data_i(lru_wd_w),
        .rd_en_i(rd_en_w),
        .rd_addr_i(rd_addr_w[13:5]),
        .rd_data_o(lru_rd_w)
    );

    // ------------------------------------------------------------------
    // Lookup block: compares the outputs of the last read with its address. The tag bits
    // come from the register that holds that access now, so no address high bits are
    // stored again and the D-stage adder stops at the index.
    // ------------------------------------------------------------------
    reg [13:0] lk_addr_r;
    reg lk_req_r;
    reg lk_m_r;
    wire [17:0] lk_tag_w;
    reg [2:0] lk_f3_r;
    reg e_fresh_r;
    reg m_fresh_r;
    // This cycle's lookup is the M access's own read (spec 5.5: only it updates the LRU).
    reg m_look_r;
    reg m_conflict_r;
    reg replay_ok_r;
    reg maint_active_r;
    wire tag_change_w;
    wire [1:0] lk_way_hit_w;
    wire [1:0] st_way_hit_w;
    wire st_sel_w;
    wire e_shared_w;
    wire lk_hit_w;
    wire [31:0] lk_data_w;
    wire [31:0] lk_way_data_w [0:1];
    /* verilator lint_off UNUSEDSIGNAL */
    function [31:0] load_align;
        input [63:0] line_i;
        input [2:0] off_i;
        input [2:0] f3_i;
        reg [31:0] word;
        reg [31:0] shifted;
        begin
            word = off_i[2] ? line_i[63:32] : line_i[31:0];
            shifted = word >> {off_i[1:0], 3'b0};
            case (f3_i)
                3'd0: load_align = {{24{shifted[7]}}, shifted[7:0]};
                3'd1: load_align = {{16{shifted[15]}}, shifted[15:0]};
                3'd4: load_align = {24'b0, shifted[7:0]};
                3'd5: load_align = {16'b0, shifted[15:0]};
                default: load_align = word;
            endcase
        end
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */
    // S_CHECK looks up the W request, an E read or replay serves the access in M, and a
    // D read serves the early load in E.
    assign lk_tag_w = lk_req_r ? req_addr_r[31:14] :
        lk_m_r ? m_addr_i[31:14] : e_early_addr_i[31:14];
    assign lk_way_hit_w[0] = tag_rd_w[0][18] && tag_rd_w[0][17:0] == lk_tag_w;
    assign lk_way_hit_w[1] = tag_rd_w[1][18] && tag_rd_w[1][17:0] == lk_tag_w;
    assign lk_hit_w = |lk_way_hit_w && !maint_active_r;
    // Store lookup in M. Dual issue keeps a tag copy for it, read with the address of the
    // access that moves to M, so stores leave the shared port to early loads. For single
    // issue the copy gains only 0.1%, and stores use the shared port.
    generate
        if (ISSUE_WIDTH == 2) begin : g_store_tag
            wire [8:0] st_rd_addr_w;
            assign st_rd_addr_w = rd_fsm_w ? fsm_rd_addr_r[13:5] : e_addr_i[13:5];
            for (g = 0; g < 2; g = g + 1) begin : g_st_way
                wire [18:0] st_tag_w;
                edrv32_ram_cpu2_cache_tag u_st_tag (
                    .clk_i(clk_i),
                    .wr_en_i(tag_we_w[g]),
                    .wr_addr_i(tag_wa_w),
                    .wr_data_i(tag_wd_w),
                    .rd_en_i(rd_en_w),
                    .rd_addr_i(st_rd_addr_w),
                    .rd_data_o(st_tag_w)
                );
                assign st_way_hit_w[g] = st_tag_w[18] && st_tag_w[17:0] == m_addr_i[31:14];
            end
            assign st_sel_w = m_fresh_r && m_store_i;
            assign e_shared_w = !e_store_i;
        end else begin : g_shared_tag
            assign st_way_hit_w = lk_way_hit_w;
            assign st_sel_w = 1'b0;
            assign e_shared_w = 1'b1;
        end
    endgenerate
    // Both ways align in parallel with the tag compare; the hit picks one.
    assign lk_way_data_w[0] = load_align(data_rd_w[0], lk_addr_r[2:0], lk_f3_r);
    assign lk_way_data_w[1] = load_align(data_rd_w[1], lk_addr_r[2:0], lk_f3_r);
    assign lk_data_w = lk_way_hit_w[1] ? lk_way_data_w[1] : lk_way_data_w[0];
    always @(posedge clk_i) begin
        if (rd_en_w) begin
            lk_addr_r <= rd_addr_w;
            lk_req_r <= state_r == S_LOOK;
            lk_m_r <= rd_fsm_w || e_rd_w;
            lk_f3_r <= state_r == S_REPLAY ? m_funct3_r : rd_fsm_w ? wreq_funct3_i :
                e_rd_w ? e_funct3_i : d_funct3_i;
        end
        if (e_fire_i)
            m_funct3_r <= e_funct3_i;
    end

    // ------------------------------------------------------------------
    // Store queue: committed stores, drained into the array in order.
    // ------------------------------------------------------------------
    reg [3:0] sq_valid_r;
    reg [31:2] sq_addr_r [0:3];
    reg [31:0] sq_data_r [0:3];
    reg [3:0] sq_mask_r [0:3];
    reg sq_way_r [0:3];
    reg [1:0] sq_head_r;
    reg [1:0] sq_tail_r;
    reg [2:0] sq_count_r;
    reg last_drain_valid_r;
    reg [31:3] last_drain_addr_r;
    reg [31:0] seg_dirty_r;
    wire sq_drain_w;
    wire sq_drained_w;
    wire [31:2] sq_head_addr_w;
    wire sq_head_way_w;
    reg e_conflict_w;
    reg m_conflict_w;
    integer q;
    assign sq_head_addr_w = sq_addr_r[sq_head_r];
    assign sq_head_way_w = sq_way_r[sq_head_r];
    assign sq_drain_w = sq_count_r != 3'd0 && (state_r == S_IDLE || state_r == S_WSQ ||
        state_r == S_MDRAIN);
    // Maintenance blocks new commits until it finishes (spec 5.5). The flag is
    // sq_count_r == 4 || maint_active_r || state_r == S_MDRAIN, registered from the next
    // values, so the W commit decision starts at a register (PDS card 137).
    reg sq_full_r;
    wire [2:0] sq_count_next_w;
    wire maint_enter_w;
    assign sq_full_o = sq_full_r;
    assign sq_empty_o = sq_count_r == 3'd0;
    assign sq_drained_w = sq_empty_o || (sq_count_r == 3'd1 && sq_drain_w);
    assign sq_count_next_w = sq_count_r + {2'b0, sq_push_i} - {2'b0, sq_drain_w};
    // spec 5.2: same-word older stores make the load take the W slow path. Both checks
    // use registered addresses, never the E adder (PDS card 128). A store that drained on
    // the last edge wrote the row that the array read ending on that edge used: the D read
    // of an early load in its first E cycle, or the E read of a load in its first M cycle.
    // The data of the whole 64-bit row is then undefined.
    always @(*) begin
        e_conflict_w = (m_store_i && m_addr_i[31:2] == e_early_addr_i[31:2]) ||
            (w_store_i && w_addr_i[31:2] == e_early_addr_i[31:2]) ||
            (last_drain_valid_r && last_drain_addr_r == e_early_addr_i[31:3]);
        m_conflict_w = (w_store_i && w_addr_i[31:2] == m_addr_i[31:2]) ||
            (last_drain_valid_r && last_drain_addr_r == m_addr_i[31:3]);
        for (q = 0; q < 4; q = q + 1) begin
            if (sq_valid_r[q] && sq_addr_r[q] == e_early_addr_i[31:2])
                e_conflict_w = 1'b1;
            if (sq_valid_r[q] && sq_addr_r[q] == m_addr_i[31:2])
                m_conflict_w = 1'b1;
        end
    end
    // E reads the arrays for a normal access, and again for an early load that lost its D
    // result or may have missed a store draining on that edge. The drain check uses only
    // registered low address bits; e_hit_o still compares the whole address.
    assign e_rd_w = e_shared_w && (e_port_i || (e_valid_i && (!e_fresh_r ||
        (last_drain_valid_r && last_drain_addr_r[7:3] == e_early_addr_i[7:3]))));
    // spec 5.5: cacheable hits wait from the maintenance request until it finishes;
    // maint_active_r covers the scan, the other two terms the cycles before it.
    assign e_hit_o = e_fresh_r && lk_hit_w && !e_conflict_w && !maint_req_valid_i &&
        state_r != S_MDRAIN;
    assign e_data_o = lk_data_w;
    assign m_hit_o = m_fresh_r && !maint_active_r && !maint_req_valid_i &&
        state_r != S_MDRAIN && (m_store_i ? |st_way_hit_w :
        |lk_way_hit_w && !m_conflict_w && !m_conflict_r);
    assign m_way_o = st_way_hit_w[1];
    assign m_data_o = lk_data_w;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            e_fresh_r <= 1'b0;
            m_fresh_r <= 1'b0;
            m_look_r <= 1'b0;
            m_conflict_r <= 1'b0;
        end else begin
            // spec 5.2: the D-stage result is good only in the first E cycle. All older
            // stores are still visible to e_conflict_w then, and an early load that stays in
            // E reads again. While W holds the arrays the D read does not happen.
            e_fresh_r <= d_go_i && !hold_i;
            // A W slow-path request takes the read port, so the lookup for M is lost; the
            // S_REPLAY read restores it before M moves to W.
            if (e_fire_i)
                m_fresh_r <= (e_store_i || e_rd_w) && !rd_fsm_w && !hold_i && !tag_change_w;
            else if (state_r == S_REPLAY)
                m_fresh_r <= replay_ok_r;
            else if (rd_fsm_w || tag_change_w)
                m_fresh_r <= 1'b0;
            // m_fresh_r stays set while later array reads serve other words, so the LRU
            // takes the M lookup only in the cycle after its read.
            m_look_r <= e_fire_i ? e_rd_w && !rd_fsm_w && !hold_i && !tag_change_w :
                state_r == S_REPLAY && replay_ok_r;
            // A conflicting store may drain while the load waits in M; its data is not
            // in the lookup, so the conflict stays.
            m_conflict_r <= !e_fire_i && (m_conflict_r || m_conflict_w);
        end
    end
    // The replay address is captured in S_CHECK; it is stale if M changes on that edge.
    always @(posedge clk_i) begin
        if (state_r == S_CHECK)
            replay_ok_r <= !e_fire_i;
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            sq_valid_r <= 4'b0;
            sq_head_r <= 2'd0;
            sq_tail_r <= 2'd0;
            sq_count_r <= 3'd0;
            sq_full_r <= 1'b0;
            last_drain_valid_r <= 1'b0;
        end else begin
            if (sq_push_i) begin
                sq_valid_r[sq_tail_r] <= 1'b1;
                sq_tail_r <= sq_tail_r + 2'd1;
            end
            if (sq_drain_w) begin
                sq_valid_r[sq_head_r] <= 1'b0;
                sq_head_r <= sq_head_r + 2'd1;
            end
            sq_count_r <= sq_count_next_w;
            sq_full_r <= sq_count_next_w == 3'd4 || state_r == S_MDRAIN ||
                (maint_active_r && state_r != S_MDONE) || maint_enter_w;
            last_drain_valid_r <= sq_drain_w;
        end
    end
    always @(posedge clk_i) begin
        if (sq_push_i) begin
            sq_addr_r[sq_tail_r] <= sq_addr_i[31:2];
            sq_data_r[sq_tail_r] <= sq_data_i;
            sq_mask_r[sq_tail_r] <= sq_mask_i;
            sq_way_r[sq_tail_r] <= sq_way_i;
        end
        last_drain_addr_r <= sq_head_addr_w[31:3];
    end

    // ------------------------------------------------------------------
    // Slow-path / refill / maintenance FSM.
    // ------------------------------------------------------------------
    reg [31:0] req_addr_r;
    reg req_store_r;
    reg req_active_r;
    reg done_r;
    reg err_r;
    reg way_r;
    reg [31:0] rdata_r;
    reg victim_r;
    reg [17:0] victim_tag_r;
    reg [2:0] beat_r;
    reg [255:0] line_r;
    reg fill_err_r;
    reg wb_maint_r;
    reg [1:0] wb_state_r;
    reg [1:0] wb_beat_r;
    reg [31:5] wb_addr_r;
    wire wb_start_w;
    wire wb_idle_w;
    reg wb_err_r;
    reg miss_event_r;
    reg relookup_r;
    reg fencei_done_r;
    reg maint_fencei_r;
    // The backend pulses fencei_req_i once; hold it until S_IDLE takes it, since the
    // D$ may still be finishing a fill or writeback in that cycle.
    reg fencei_pend_r;
    wire fencei_w;
    reg [2:0] maint_cmd_r;
    reg [26:0] maint_first_r;
    reg [26:0] maint_last_r;
    reg [9:0] maint_count_r;
    reg [8:0] maint_set_r;
    reg [1:0] maint_pend_r;
    reg [17:0] maint_tag_r [0:1];
    reg [1:0] maint_dirty_r;
    reg maint_way_r;
    reg lru_upd_r;
    reg [8:0] lru_upd_idx_r;
    reg lru_upd_way_r;
    wire [8:0] req_set_w;
    wire victim_w;
    wire [26:0] maint_end_w;
    wire [26:0] maint_lines_w;
    wire [31:0] maint_last_byte_w;
    wire [26:0] way_line_w [0:1];
    wire [1:0] in_range_w;
    wire maint_full_w;
    // Device sequencer state shares the AXI channels.
    reg [1:0] dev_state_r;
    reg dev_done_r;
    reg dev_err_r;
    reg [31:0] dev_rdata_r;
    wire dev_start_w;

    assign wb_start_w = state_r == S_WBRD && beat_r == 3'd3;
    assign wb_idle_w = wb_state_r == B_IDLE;
    assign req_set_w = req_addr_r[13:5];
    assign victim_w = !tag_rd_w[0][18] ? 1'b0 : !tag_rd_w[1][18] ? 1'b1 : !lru_rd_w;
    wire [18:0] victim_tag_w;
    assign victim_tag_w = victim_w ? tag_rd_w[1] : tag_rd_w[0];
    // Maintenance victim: way 1 unless way 0 is still pending.
    wire [17:0] maint_vtag_w;
    assign maint_vtag_w = maint_pend_r[0] ? maint_tag_r[0] : maint_tag_r[1];
    assign maint_full_w = maint_cmd_r == 3'd4;
    // Range covers line addresses [first, last]; scan visits min(count, 512) sets.
    assign maint_last_byte_w = maint_addr_i + maint_size_i - 32'd1;
    assign maint_end_w = maint_last_byte_w[31:5];
    assign maint_lines_w = maint_last_r - maint_first_r;
    assign way_line_w[0] = {maint_tag_r[0], maint_set_r};
    assign way_line_w[1] = {maint_tag_r[1], maint_set_r};
    assign in_range_w[0] = maint_full_w ||
        (way_line_w[0] >= maint_first_r && way_line_w[0] <= maint_last_r);
    assign in_range_w[1] = maint_full_w ||
        (way_line_w[1] >= maint_first_r && way_line_w[1] <= maint_last_r);
    assign tag_change_w = state_r == S_FTAG || state_r == S_MUPD || state_r == S_MDRAIN;
    assign relookup_o = relookup_r;
    assign fencei_w = fencei_req_i || fencei_pend_r;
    // spec 5.5: a maintenance command goes ahead of a waiting cacheable W request (which is
    // always younger than the device store that started it); device accesses go first.
    assign maint_req_ready_o = state_r == S_IDLE && !(wreq_valid_i && !wreq_cacheable_i) &&
        !fencei_w && !w_pair_i;
    // S_IDLE moves to S_MDRAIN on an accepted command that is not an empty range, or on
    // FENCE.I (the ready signal already excludes FENCE.I).
    assign maint_enter_w = state_r == S_IDLE && ((maint_req_valid_i && maint_req_ready_o &&
        !(maint_cmd_i != 3'd4 && maint_size_i == 32'd0)) || fencei_w);
    assign maint_busy_o = maint_active_r || state_r == S_MDRAIN;
    assign fencei_done_o = fencei_done_r;
    assign wb_err_o = wb_err_r;
    // The address holds for the error pulse: the next writeback starts cycles later.
    assign wb_err_addr_o = {wb_addr_r, 5'b0};
    assign miss_event_o = miss_event_r;
    assign wreq_busy_o = req_active_r || dev_state_r != 2'd0;
    assign wreq_done_o = done_r || dev_done_r;
    assign wreq_err_o = done_r ? err_r : dev_err_r;
    assign wreq_way_o = way_r;
    assign wreq_rdata_o = done_r ? rdata_r : dev_rdata_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_INIT;
            init_idx_r <= 9'd0;
            req_active_r <= 1'b0;
            done_r <= 1'b0;
            maint_active_r <= 1'b0;
            miss_event_r <= 1'b0;
            relookup_r <= 1'b0;
            fencei_done_r <= 1'b0;
            fencei_pend_r <= 1'b0;
            seg_dirty_r <= 32'b0;
        end else begin
            done_r <= 1'b0;
            miss_event_r <= 1'b0;
            relookup_r <= 1'b0;
            fencei_done_r <= 1'b0;
            if (sq_drain_w)
                seg_dirty_r[sq_head_addr_w[13:9]] <= 1'b1;
            if (fencei_req_i && state_r != S_IDLE)
                fencei_pend_r <= 1'b1;
            case (state_r)
                S_INIT: begin
                    init_idx_r <= init_idx_r + 9'd1;
                    if (init_idx_r == 9'd511)
                        state_r <= S_IDLE;
                end
                S_IDLE: begin
                    if (maint_req_valid_i && maint_req_ready_o) begin
                        maint_fencei_r <= 1'b0;
                        maint_cmd_r <= maint_cmd_i;
                        maint_first_r <= maint_addr_i[31:5];
                        maint_last_r <= maint_end_w;
                        maint_set_r <= maint_addr_i[13:5];
                        // spec 5.5: OP_SIZE=0 finishes immediately for range commands.
                        if (maint_cmd_i != 3'd4 && maint_size_i == 32'd0)
                            state_r <= S_IDLE;
                        else
                            state_r <= S_MDRAIN;
                    end else if (fencei_w) begin
                        fencei_pend_r <= 1'b0;
                        maint_fencei_r <= 1'b1;
                        maint_cmd_r <= 3'd4;
                        state_r <= S_MDRAIN;
                    end else if (wreq_valid_i && wreq_cacheable_i && !done_r) begin
                        req_active_r <= 1'b1;
                        req_addr_r <= wreq_addr_i;
                        req_store_r <= wreq_store_i;
                        fsm_rd_addr_r <= wreq_addr_i[13:0];
                        state_r <= S_WSQ;
                    end
                end
                S_WSQ: begin
                    if (sq_drained_w)
                        state_r <= S_LOOK;
                end
                S_LOOK: state_r <= S_CHECK;
                S_CHECK: begin
                    // Used only after a miss; loaded without waiting for the hit result.
                    victim_r <= victim_w;
                    victim_tag_r <= victim_tag_w[17:0];
                    if (lk_hit_w) begin
                        done_r <= 1'b1;
                        err_r <= 1'b0;
                        way_r <= lk_way_hit_w[1];
                        rdata_r <= lk_data_w;
                        req_active_r <= 1'b0;
                        fsm_rd_addr_r <= m_addr_i[13:0];
                        state_r <= S_REPLAY;
                    end else if (wb_idle_w) begin
                        miss_event_r <= 1'b1;
                        wb_maint_r <= 1'b0;
                        beat_r <= 3'd0;
                        fsm_rd_addr_r <= {req_set_w, 5'b0};
                        state_r <= victim_tag_w[18] && dirty_rd_w[victim_w] ?
                            S_WBRD : S_FAR;
                    end
                end
                // done_r cycle: W still holds the pipeline, so the read port is free.
                S_REPLAY: state_r <= S_IDLE;
                // Four array reads fill line_r, then its writeback starts. A refill goes on
                // at once: it only writes the arrays and its line differs from the victim.
                S_WBRD: begin
                    beat_r <= beat_r + 3'd1;
                    fsm_rd_addr_r <= fsm_rd_addr_r + 14'd8;
                    if (beat_r == 3'd3)
                        state_r <= wb_maint_r ? S_MWB : S_FAR;
                end
                // Refill: one burst into the victim way, then retry the lookup.
                S_FAR: if (axi_arready_i) begin
                    beat_r <= 3'd0;
                    fill_err_r <= 1'b0;
                    state_r <= S_FR;
                end
                S_FR: if (axi_rvalid_i) begin
                    beat_r <= beat_r + 3'd1;
                    if (axi_rresp_i != 2'b00)
                        fill_err_r <= 1'b1;
                    if (axi_rlast_i)
                        state_r <= S_FTAG;
                end
                S_FTAG: begin
                    relookup_r <= 1'b1;
                    if (fill_err_r) begin
                        done_r <= 1'b1;
                        err_r <= 1'b1;
                        req_active_r <= 1'b0;
                        state_r <= S_IDLE;
                    end else begin
                        fsm_rd_addr_r <= req_addr_r[13:0];
                        state_r <= S_LOOK;
                    end
                end
                // Maintenance: drain, then visit sets; full clean skips clean segments.
                S_MDRAIN: begin
                    maint_active_r <= 1'b1;
                    // From the registered range (PDS card 130); a full clean overrides it.
                    maint_count_r <= maint_lines_w >= 27'd511 ? 10'd512 :
                        {1'b0, maint_lines_w[8:0]} + 10'd1;
                    if (wb_idle_w && sq_drained_w) begin
                        relookup_r <= 1'b1;
                        if (maint_cmd_r == 3'd4) begin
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
                        fsm_rd_addr_r <= {maint_set_r, 5'b0};
                        state_r <= S_MSET;
                    end
                end
                S_MSET: state_r <= S_MCHK;
                S_MCHK: begin
                    maint_tag_r[0] <= tag_rd_w[0][17:0];
                    maint_tag_r[1] <= tag_rd_w[1][17:0];
                    maint_dirty_r <= dirty_rd_w;
                    maint_pend_r <= {tag_rd_w[1][18], tag_rd_w[0][18]};
                    state_r <= S_MWAY;
                end
                S_MWAY: begin
                    if (maint_pend_r == 2'b00) begin
                        if (maint_full_w && maint_set_r[3:0] == 4'd15)
                            seg_dirty_r[maint_set_r[8:4]] <= 1'b0;
                        maint_set_r <= maint_set_r + 9'd1;
                        maint_count_r <= maint_count_r - 10'd1;
                        state_r <= S_MNEXT;
                    end else begin
                        maint_way_r <= !maint_pend_r[0];
                        if (!in_range_w[!maint_pend_r[0]] ||
                            (!maint_dirty_r[!maint_pend_r[0]] &&
                            (maint_cmd_r == 3'd1 || maint_cmd_r == 3'd4))) begin
                            maint_pend_r[!maint_pend_r[0]] <= 1'b0;
                        end else if (maint_dirty_r[!maint_pend_r[0]] && maint_cmd_r != 3'd2) begin
                            victim_tag_r <= maint_vtag_w;
                            victim_r <= !maint_pend_r[0];
                            req_addr_r <= {maint_vtag_w, maint_set_r, 5'b0};
                            fsm_rd_addr_r <= {maint_set_r, 5'b0};
                            wb_maint_r <= 1'b1;
                            beat_r <= 3'd0;
                            state_r <= S_WBRD;
                        end else begin
                            state_r <= S_MUPD;
                        end
                    end
                end
                // Maintenance reports a line clean only after its B response.
                S_MWB: if (wb_idle_w)
                    state_r <= S_MUPD;
                S_MUPD: begin
                    maint_pend_r[maint_way_r] <= 1'b0;
                    state_r <= S_MWAY;
                end
                S_MDONE: begin
                    maint_active_r <= 1'b0;
                    fencei_done_r <= maint_fencei_r;
                    state_r <= S_IDLE;
                end
                default: state_r <= S_IDLE;
            endcase
        end
    end

    // Background writeback. A new miss, maintenance and device accesses wait until the B
    // response, so the line is in memory before anything can depend on it.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            wb_state_r <= B_IDLE;
            wb_err_r <= 1'b0;
        end else begin
            wb_err_r <= wb_state_r == B_RESP && axi_bvalid_i && axi_bresp_i != 2'b00;
            case (wb_state_r)
                B_IDLE: if (wb_start_w)
                    wb_state_r <= B_AW;
                B_AW: if (axi_awready_i && dev_state_r == 2'd0)
                    wb_state_r <= B_W;
                B_W: if (axi_wready_i && wb_beat_r == 2'd3)
                    wb_state_r <= B_RESP;
                B_RESP: if (axi_bvalid_i)
                    wb_state_r <= B_IDLE;
                default: wb_state_r <= B_IDLE;
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (wb_start_w) begin
            wb_addr_r <= {victim_tag_r, req_set_w};
            wb_beat_r <= 2'd0;
        end else if (wb_state_r == B_W && axi_wready_i) begin
            wb_beat_r <= wb_beat_r + 2'd1;
        end
    end

    // Writeback line capture: array data arrives one cycle after each read.
    reg wb_cap_r;
    reg [1:0] wb_cap_beat_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            wb_cap_r <= 1'b0;
        else
            wb_cap_r <= state_r == S_WBRD;
    end
    always @(posedge clk_i) begin
        wb_cap_beat_r <= beat_r[1:0];
        if (wb_cap_r)
            line_r[wb_cap_beat_r*64 +: 64] <= victim_r ? data_rd_w[1] : data_rd_w[0];
    end

    // LRU: the most recently used way per set; victim is the other way. A store in M
    // takes the single update over an early load that hits in the same cycle.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            lru_upd_r <= 1'b0;
        else
            lru_upd_r <= st_sel_w ? |st_way_hit_w :
                lk_hit_w && (e_fresh_r || m_look_r || state_r == S_CHECK);
    end
    always @(posedge clk_i) begin
        lru_upd_idx_r <= st_sel_w ? m_addr_i[13:5] : lk_addr_r[13:5];
        lru_upd_way_r <= st_sel_w ? st_way_hit_w[1] : lk_way_hit_w[1];
    end

    // Array write port selection; FSM writes never overlap queue drains.
    always @(*) begin
        data_we_w[0] = 1'b0;
        data_we_w[1] = 1'b0;
        data_wa_w = {sq_head_addr_w[13:3]};
        data_wd_w = {sq_data_r[sq_head_r], sq_data_r[sq_head_r]};
        data_wm_w = sq_head_addr_w[2] ? {sq_mask_r[sq_head_r], 4'b0} :
            {4'b0, sq_mask_r[sq_head_r]};
        tag_we_w[0] = 1'b0;
        tag_we_w[1] = 1'b0;
        tag_wa_w = sq_head_addr_w[13:5];
        tag_wd_w = 19'b0;
        dirty_we_w = 2'b00;
        dirty_wd_w = 1'b0;
        lru_we_w = lru_upd_r;
        lru_wa_w = lru_upd_idx_r;
        lru_wd_w = lru_upd_way_r;
        if (state_r == S_INIT) begin
            tag_we_w[0] = 1'b1;
            tag_we_w[1] = 1'b1;
            tag_wa_w = init_idx_r;
            lru_we_w = 1'b1;
            lru_wa_w = init_idx_r;
            lru_wd_w = 1'b0;
        end else if (state_r == S_FR) begin
            data_we_w[victim_r] = axi_rvalid_i;
            data_wa_w = {req_set_w, beat_r[1:0]};
            data_wd_w = axi_rdata_i;
            data_wm_w = 8'hff;
        end else if (state_r == S_FTAG) begin
            tag_we_w[victim_r] = 1'b1;
            tag_wa_w = req_set_w;
            tag_wd_w = fill_err_r ? 19'b0 : {1'b1, req_addr_r[31:14]};
            dirty_we_w[victim_r] = 1'b1;
            lru_we_w = !fill_err_r;
            lru_wa_w = req_set_w;
            lru_wd_w = victim_r;
        end else if (state_r == S_MUPD) begin
            // cmd 1 clean and 4 full clean keep the line; 2/3 invalidate it.
            tag_we_w[maint_way_r] = maint_cmd_r == 3'd2 || maint_cmd_r == 3'd3;
            tag_wa_w = maint_set_r;
            dirty_we_w[maint_way_r] = 1'b1;
        end else if (sq_drain_w) begin
            data_we_w[sq_head_way_w] = 1'b1;
            dirty_we_w[sq_head_way_w] = 1'b1;
            dirty_wd_w = 1'b1;
        end
    end

    // ------------------------------------------------------------------
    // Device sequencer: one committed non-cacheable access from W at a time.
    // ------------------------------------------------------------------
    localparam D_IDLE = 2'd0;
    localparam D_ADDR = 2'd1;
    localparam D_DATA = 2'd2;
    localparam D_RESP = 2'd3;
    reg dev_aw_done_r;
    reg dev_w_done_r;
    wire [31:0] dev_lane_w;
    wire [7:0] dev_strb_w;
    wire [3:0] dev_mask_w;
    wire [31:0] dev_align_w;
    assign dev_align_w = load_align(axi_rdata_i, wreq_addr_i[2:0], wreq_funct3_i);
    assign dev_start_w = state_r != S_INIT && dev_state_r == D_IDLE && wreq_valid_i &&
        !wreq_cacheable_i && !dev_done_r && wb_idle_w;
    assign dev_mask_w = (wreq_funct3_i[1:0] == 2'd0 ? 4'b0001 :
        wreq_funct3_i[1:0] == 2'd1 ? 4'b0011 : 4'b1111) << wreq_addr_i[1:0];
    assign dev_lane_w = wreq_wdata_i << {wreq_addr_i[1:0], 3'b0};
    assign dev_strb_w = wreq_addr_i[2] ? {dev_mask_w, 4'b0} : {4'b0, dev_mask_w};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            dev_state_r <= D_IDLE;
            dev_done_r <= 1'b0;
            dev_aw_done_r <= 1'b0;
            dev_w_done_r <= 1'b0;
        end else begin
            dev_done_r <= 1'b0;
            case (dev_state_r)
                D_IDLE: if (dev_start_w) begin
                    dev_aw_done_r <= 1'b0;
                    dev_w_done_r <= 1'b0;
                    dev_state_r <= wreq_store_i ? D_ADDR : D_DATA;
                end
                // Store: AW and W handshake independently, then B.
                D_ADDR: begin
                    if (axi_awready_i)
                        dev_aw_done_r <= 1'b1;
                    if (axi_wready_i)
                        dev_w_done_r <= 1'b1;
                    if ((dev_aw_done_r || axi_awready_i) && (dev_w_done_r || axi_wready_i))
                        dev_state_r <= D_RESP;
                end
                // Load: AR, then one R beat.
                D_DATA: begin
                    if (axi_arready_i)
                        dev_aw_done_r <= 1'b1;
                    if (axi_rvalid_i) begin
                        dev_done_r <= 1'b1;
                        dev_err_r <= axi_rresp_i != 2'b00;
                        dev_rdata_r <= dev_align_w;
                        dev_state_r <= D_IDLE;
                    end
                end
                D_RESP: if (axi_bvalid_i) begin
                    dev_done_r <= 1'b1;
                    dev_err_r <= axi_bresp_i != 2'b00;
                    dev_rdata_r <= 32'b0;
                    dev_state_r <= D_IDLE;
                end
                default: dev_state_r <= D_IDLE;
            endcase
        end
    end

    // ------------------------------------------------------------------
    // AXI channel drive.
    // ------------------------------------------------------------------
    wire dev_ar_w;
    wire dev_aw_w;
    assign dev_ar_w = dev_state_r == D_DATA && !dev_aw_done_r;
    assign dev_aw_w = dev_state_r == D_ADDR;
    assign axi_arid_o = 4'd0;
    assign axi_arburst_o = 2'b01;
    assign axi_arvalid_o = state_r == S_FAR || dev_ar_w;
    assign axi_araddr_o = state_r == S_FAR ? {req_addr_r[31:5], 5'b0} : wreq_addr_i;
    assign axi_arlen_o = state_r == S_FAR ? 8'd3 : 8'd0;
    assign axi_arsize_o = state_r == S_FAR ? 3'd3 : {1'b0, wreq_funct3_i[1:0]};
    assign axi_rready_o = state_r == S_FR || dev_state_r == D_DATA;
    assign axi_awid_o = 4'd0;
    assign axi_awburst_o = 2'b01;
    assign axi_awvalid_o = (wb_state_r == B_AW && dev_state_r == D_IDLE) ||
        (dev_aw_w && !dev_aw_done_r);
    // A writeback waits in B_AW for the device sequencer, so a device store owns AW.
    assign axi_awaddr_o = dev_aw_w ? wreq_addr_i : {wb_addr_r, 5'b0};
    assign axi_awlen_o = dev_aw_w ? 8'd0 : 8'd3;
    assign axi_awsize_o = dev_aw_w ? {1'b0, wreq_funct3_i[1:0]} : 3'd3;
    assign axi_wvalid_o = wb_state_r == B_W || (dev_aw_w && !dev_w_done_r);
    assign axi_wdata_o = wb_state_r == B_W ? line_r[wb_beat_r*64 +: 64] :
        {dev_lane_w, dev_lane_w};
    assign axi_wstrb_o = wb_state_r == B_W ? 8'hff : dev_strb_w;
    assign axi_wlast_o = wb_state_r == B_W ? wb_beat_r == 2'd3 : 1'b1;
    assign axi_bready_o = wb_state_r == B_RESP || dev_state_r == D_RESP;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{axi_rid_i, axi_bid_i, req_store_r, d_addr_i[31:14], e_addr_i[31:14],
        e_early_addr_i[13:8],
        m_addr_i[1:0], w_addr_i[1:0], sq_addr_i[1:0], maint_size_i, way_line_w[0],
        maint_end_w, e_funct3_i, lk_addr_r[4:3], maint_last_byte_w[4:0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
