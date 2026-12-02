// File: edrv32_cpu3_fetch.v
// Spec: cpu-v3-spec 5.2; design 2026-12-01-cpu3-microarch section 6 and
// 2026-12-02-cpu3-3wide section 2.
// Description: F0 selects the next 16-byte fetch group and addresses the I$, BTB, TAGE and
// indirect-target RAMs. F1 compares the BTB ways and predicts the next address. F2
// handles I$ misses, corrects conditional branches with TAGE, writes one FTQ entry and
// sends the group to align. Redirects arrive registered from the backend, and the FTQ
// supplies the histories and RAS state to restore. Clock domain: clk_sys.
module edrv32_cpu3_fetch (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Registered redirect. The instruction at redir_ftq_i/redir_pos_i (its last halfword)
    // caused it: the flags say how it changes the predictor state. redir_sleep_i stops
    // the fetch until wake_i.
    input wire redir_valid_i,
    input wire [31:1] redir_pc_i,
    input wire redir_sleep_i,
    input wire [4:0] redir_ftq_i,
    input wire [2:0] redir_pos_i,
    input wire redir_cond_i,
    input wire redir_taken_i,
    input wire redir_jalr_i,
    input wire redir_call_i,
    input wire redir_ret_i,
    input wire wake_i,

    // Registered predictor training event of a control transfer in EX, or a false BTB hit
    // found by rename (trn_clear_i).
    input wire trn_valid_i,
    input wire trn_clear_i,
    input wire [4:0] trn_ftq_i,
    input wire [2:0] trn_pos_i,
    input wire trn_cond_i,
    input wire trn_jalr_i,
    input wire trn_call_i,
    input wire trn_ret_i,
    input wire trn_taken_i,
    input wire trn_mispredict_i,
    input wire [31:1] trn_target_i,

    // ALU0 read in RR: group address and the predicted taken position and target.
    input wire [4:0] rr_ftq_i,
    output wire [31:4] rr_pc_o,
    output wire rr_taken_o,
    output wire [2:0] rr_pos_o,
    output wire [31:1] rr_target_o,

    // FTQ entry of the youngest committed instruction; older entries are free.
    input wire [4:0] head_ftq_i,

    // Fetched group to align, with the first and last valid halfword, and the FIFO
    // occupancy in groups.
    output wire grp_valid_o,
    output wire [31:4] grp_pc_o,
    output wire [127:0] grp_data_o,
    output wire [2:0] grp_first_o,
    output wire [2:0] grp_last_o,
    output wire grp_taken_o,
    output wire grp_err_o,
    output wire [4:0] grp_ftq_o,
    input wire [3:0] fb_cnt_i,

    // I$.
    input wire ic_ready_i,
    output wire ic_rd_en_o,
    output wire [31:0] ic_rd_addr_o,
    output wire [31:0] ic_f1_addr_o,
    output wire ic_f1_use_o,
    input wire ic_hit_i,
    input wire [127:0] ic_data_i,
    output wire ic_miss_req_o,
    output wire [31:0] ic_miss_addr_o,
    output wire ic_miss_cacheable_o,
    input wire ic_miss_accept_i,
    input wire ic_miss_done_i,
    input wire ic_miss_err_i,
    input wire [127:0] ic_miss_data_i
);
    /* verilator lint_off UNUSEDPARAM */
    `include "edrv32_soc_map.vh"
    /* verilator lint_on UNUSEDPARAM */
    localparam K_COND = 2'd0;
    localparam K_JUMP = 2'd1;
    localparam K_IND = 2'd2;
    localparam K_RET = 2'd3;

    // ------------------------------------------------------------------
    // State.
    // ------------------------------------------------------------------
    reg [31:1] pc_r;
    reg sleep_r;
    reg f1_valid_r;
    reg [31:1] f1_pc_r;
    reg [9:0] f1_it_idx_r;
    reg f2_valid_r;
    reg [31:1] f2_pc_r;
    reg f2_hit_r;
    reg f2_err_r;
    reg f2_cacheable_r;
    reg f2_miss_r;
    reg [127:0] f2_data_r;
    // F1 prediction from the small BTB, checked in F2 against the main BTB and TAGE.
    reg f2_utaken_r;
    reg f2_ucall_r;
    reg f2_uret_r;
    reg [2:0] f2_upos_r;
    reg [36:0] f2_btb0_r;
    reg [36:0] f2_btb1_r;
    reg [31:1] f2_next_r;
    reg [31:4] f2_seq_r;
    reg [9:0] f2_it_idx_r;
    reg f2_first0_r;
    reg [1:0] f2_btb_hit_r;
    reg [1:0] f2_tok_r;
    reg [2:0] f2_pos0_r;
    reg [2:0] f2_pos1_r;
    reg [31:1] f2_tgt0_r;
    reg [31:1] f2_tgt1_r;
    reg [1:0] f2_call_r;
    reg [1:0] f2_ret_r;
    reg [1:0] f2_jalr_r;
    reg [3:0] f2_tdir_r;
    reg [7:0] f2_tprov_r;
    reg [3:0] f2_talt_r;
    reg [37:0] f2_tinfo_r;
    reg [3:0] f2_ras_ptr_r;
    reg [31:0] f2_ras_top_r;
    reg [95:0] hist_r;
    reg [9:0] path_r;
    reg [3:0] ras_ptr_r;
    // RAS entries: the call group and the halfword after the call (1 to 8); the return
    // target adds the carry when the entry is read, away from the BTB selection.
    reg [31:0] ras_top_r;
    reg [4:0] tail_r;
    reg ftq_ok_r;
    wire [31:1] next_pc_w;
    wire launch_w;
    wire f1_go_w;
    wire f2_push_w;
    wire f2_miss_w;
    wire f2_ovr_w;

    // ------------------------------------------------------------------
    // F1: BTB, indirect-target table and RAS.
    // ------------------------------------------------------------------
    // BTB entry: {valid, tag pc[20:12], pos[2:0], call, kind[1:0], target[31:1]}. A
    // branch belongs to the group of its last halfword, at pos.
    wire [1:0] btb_we_w;
    wire [7:0] btb_wa_w;
    wire [46:0] btb_wd_w;
    wire [46:0] btb0_w;
    wire [46:0] btb1_w;
    wire [31:0] itab_w;
    wire [3:0] tage_base_w;
    wire [1:0] hit_w;
    wire first0_w;
    wire [31:1] tgt0_w;
    wire [31:1] tgt1_w;
    wire [1:0] ub_we_w;
    wire [5:0] ub_wa_w;
    wire [58:0] ub_wd0_w;
    wire [58:0] ub_wd1_w;
    wire [58:0] ub0_w;
    wire [58:0] ub1_w;
    wire [1:0] uhit_w;
    wire [1:0] utaken_w;
    wire ufirst0_w;
    wire [1:0] usel_w;
    wire [31:1] utgt0_w;
    wire [31:1] utgt1_w;
    reg [5:0] ub_ra_r;
    wire [31:4] seq_w;
    wire [31:1] ret_tgt_w;
    wire [31:1] pred_next_w;
    edrv32_ram_cpu3_btb u_btb0 (
        .clk_i(clk_i),
        .wr_en_i(btb_we_w[0]),
        .wr_addr_i(btb_wa_w),
        .wr_data_i(btb_wd_w),
        .rd_en_i(launch_w),
        .rd_addr_i(next_pc_w[11:4]),
        .rd_data_o(btb0_w)
    );
    edrv32_ram_cpu3_btb u_btb1 (
        .clk_i(clk_i),
        .wr_en_i(btb_we_w[1]),
        .wr_addr_i(btb_wa_w),
        .wr_data_i(btb_wd_w),
        .rd_en_i(launch_w),
        .rd_addr_i(next_pc_w[11:4]),
        .rd_data_o(btb1_w)
    );
    // Small BTB, 64 sets x 2 ways in LUTRAM: {valid, tag pc[20:10], pos, call, kind,
    // target}, 49 of 59 bits. F1 predicts from it; the main BTB above is checked in F2
    // and refills both ways of the set when F2 overrides F1.
    always @(posedge clk_i) begin
        if (launch_w)
            ub_ra_r <= next_pc_w[9:4];
    end
    edrv32_ram_cpu2_btb u_ubtb0 (
        .clk_i(clk_i),
        .wr_en_i(ub_we_w[0]),
        .wr_addr_i(ub_wa_w),
        .wr_data_i(ub_wd0_w),
        .rd_addr_i(ub_ra_r),
        .rd_data_o(ub0_w)
    );
    edrv32_ram_cpu2_btb u_ubtb1 (
        .clk_i(clk_i),
        .wr_en_i(ub_we_w[1]),
        .wr_addr_i(ub_wa_w),
        .wr_data_i(ub_wd1_w),
        .rd_addr_i(ub_ra_r),
        .rd_data_o(ub1_w)
    );
    assign hit_w[0] = btb0_w[46:37] == {1'b1, f1_pc_r[20:12]} && btb0_w[36:34] >= f1_pc_r[3:1];
    assign hit_w[1] = btb1_w[46:37] == {1'b1, f1_pc_r[20:12]} && btb1_w[36:34] >= f1_pc_r[3:1];
    assign uhit_w[0] = ub0_w[48:37] == {1'b1, f1_pc_r[20:10]} && ub0_w[36:34] >= f1_pc_r[3:1];
    assign uhit_w[1] = ub1_w[48:37] == {1'b1, f1_pc_r[20:10]} && ub1_w[36:34] >= f1_pc_r[3:1];
    // A conditional branch uses the base direction of the word of its last halfword.
    assign utaken_w[0] = uhit_w[0] && (ub0_w[32:31] != K_COND || tage_base_w[ub0_w[36:35]]);
    assign utaken_w[1] = uhit_w[1] && (ub1_w[32:31] != K_COND || tage_base_w[ub1_w[36:35]]);
    // spec 5.2.2: of two taken branches the first one in the group wins.
    assign first0_w = btb0_w[36:34] <= btb1_w[36:34];
    assign ufirst0_w = ub0_w[36:34] <= ub1_w[36:34];
    assign usel_w[0] = utaken_w[0] && (!utaken_w[1] || ufirst0_w);
    assign usel_w[1] = utaken_w[1] && !(utaken_w[0] && ufirst0_w);
    // spec 5.2.4: an indirect jump without a table entry uses the BTB target.
    function [31:1] target;
        input [32:0] entry_i;
        input [31:0] itab_i;
        input [31:1] ret_i;
        target = entry_i[32:31] == K_RET ? ret_i :
            entry_i[32:31] == K_IND && itab_i[31] ? itab_i[30:0] : entry_i[30:0];
    endfunction
    assign ret_tgt_w = {ras_top_r[31:4] + {27'b0, ras_top_r[3]}, ras_top_r[2:0]};
    assign tgt0_w = target(btb0_w[32:0], itab_w, ret_tgt_w);
    assign tgt1_w = target(btb1_w[32:0], itab_w, ret_tgt_w);
    assign utgt0_w = target(ub0_w[32:0], itab_w, ret_tgt_w);
    assign utgt1_w = target(ub1_w[32:0], itab_w, ret_tgt_w);
    assign seq_w = f1_pc_r[31:4] + 28'd1;
    assign pred_next_w = usel_w[0] ? utgt0_w : usel_w[1] ? utgt1_w : {seq_w, 3'b000};

    // ------------------------------------------------------------------
    // F2: miss, TAGE correction, and the group sent to align.
    // ------------------------------------------------------------------
    wire [1:0] c_dir_w;
    wire [1:0] c_taken_w;
    wire [1:0] c_sel_w;
    wire [31:1] c_next_w;
    wire [2:0] c_last_w;
    assign f2_push_w = f2_valid_r && (f2_hit_r || f2_err_r) && !redir_valid_i;
    // A miss stops F1 and the launch until the group arrives from the I$.
    assign f2_miss_w = f2_valid_r && !f2_hit_r && !f2_err_r;
    assign ic_miss_req_o = f2_miss_w && !f2_miss_r && !redir_valid_i;
    assign ic_miss_addr_o = {f2_pc_r, 1'b0};
    assign ic_miss_cacheable_o = f2_cacheable_r;
    // TAGE gives one direction per word; a branch uses the word of its last halfword.
    assign c_dir_w[0] = f2_tdir_r[f2_pos0_r[2:1]];
    assign c_dir_w[1] = f2_tdir_r[f2_pos1_r[2:1]];
    assign c_taken_w = f2_btb_hit_r & (~f2_tok_r | c_dir_w);
    assign c_sel_w[0] = c_taken_w[0] && (!c_taken_w[1] || f2_first0_r);
    assign c_sel_w[1] = c_taken_w[1] && !(c_taken_w[0] && f2_first0_r);
    assign c_next_w = c_sel_w[0] ? f2_tgt0_r : c_sel_w[1] ? f2_tgt1_r : {f2_seq_r, 3'b000};
    assign c_last_w = c_sel_w[0] ? f2_pos0_r : c_sel_w[1] ? f2_pos1_r : 3'd7;
    // F2 overrides F1 when the next address, call, return or call position differ. The
    // target compares use registers only; c_sel picks one of them.
    wire c_call_w;
    wire c_ret_w;
    wire eq0_w;
    wire eq1_w;
    assign c_call_w = |(c_sel_w & f2_call_r);
    assign c_ret_w = |(c_sel_w & f2_ret_r);
    assign eq0_w = f2_utaken_r && f2_tgt0_r == f2_next_r;
    assign eq1_w = f2_utaken_r && f2_tgt1_r == f2_next_r;
    assign f2_ovr_w = f2_push_w && ((c_sel_w[0] ? !eq0_w : c_sel_w[1] ? !eq1_w : f2_utaken_r) ||
        c_call_w != f2_ucall_r || c_ret_w != f2_uret_r ||
        (c_call_w && c_last_w != f2_upos_r));
    assign grp_valid_o = f2_push_w;
    assign grp_pc_o = f2_pc_r[31:4];
    assign grp_data_o = f2_data_r;
    assign grp_first_o = f2_pc_r[3:1];
    assign grp_last_o = c_last_w;
    assign grp_taken_o = |c_sel_w;
    assign grp_err_o = f2_err_r;
    assign grp_ftq_o = tail_r;

    // ------------------------------------------------------------------
    // F0: next fetch address and launch.
    // ------------------------------------------------------------------
    wire [31:1] other_pc_w;
    wire f1_cacheable_w;
    wire f1_err_w;
    wire unused_device_w;
    // Registered counts leave room for the groups in F1 and F2.
    assign launch_w = ic_ready_i && !sleep_r && !f2_miss_w && !f2_miss_r &&
        fb_cnt_i <= 4'd5 && ftq_ok_r && !(redir_valid_i && redir_sleep_i);
    assign f1_go_w = f1_valid_r && !redir_valid_i && !f2_miss_w && !f2_ovr_w;
    // The prediction is late, so the other sources are merged first.
    assign other_pc_w = redir_valid_i ? redir_pc_i : f2_ovr_w ? c_next_w : pc_r;
    assign next_pc_w = f1_go_w ? pred_next_w : other_pc_w;
    assign ic_rd_en_o = launch_w;
    assign ic_rd_addr_o = {next_pc_w, 1'b0};
    assign ic_f1_addr_o = {f1_pc_r, 1'b0};
    assign ic_f1_use_o = f1_go_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            pc_r <= EDRV32_ROM_BASE[31:1];
            sleep_r <= 1'b0;
            f1_valid_r <= 1'b0;
            f2_valid_r <= 1'b0;
            f2_miss_r <= 1'b0;
        end else begin
            if (redir_valid_i)
                sleep_r <= redir_sleep_i;
            else if (wake_i)
                sleep_r <= 1'b0;
            if (!launch_w)
                pc_r <= f2_miss_w && !redir_valid_i ? f2_next_r : next_pc_w;
            f1_valid_r <= launch_w;
            if (redir_valid_i) begin
                f2_valid_r <= 1'b0;
                f2_miss_r <= 1'b0;
            end else if (f2_miss_w) begin
                f2_miss_r <= f2_miss_r ? !ic_miss_done_i : ic_miss_accept_i;
            end else begin
                f2_valid_r <= f1_go_w;
            end
        end
    end
    always @(posedge clk_i) begin
        if (launch_w) begin
            f1_pc_r <= next_pc_w;
            f1_it_idx_r <= next_pc_w[13:4] ^ path_r;
        end
        if (f2_miss_w) begin
            if (f2_miss_r && ic_miss_done_i) begin
                f2_hit_r <= 1'b1;
                f2_err_r <= ic_miss_err_i;
                f2_data_r <= ic_miss_data_i;
            end
        end else if (f1_go_w) begin
            f2_pc_r <= f1_pc_r;
            f2_hit_r <= ic_hit_i;
            f2_err_r <= f1_err_w;
            f2_cacheable_r <= f1_cacheable_w;
            f2_data_r <= ic_data_i;
            f2_utaken_r <= |usel_w;
            f2_ucall_r <= f1_call_w;
            f2_uret_r <= f1_ret_w;
            f2_upos_r <= f1_pos_w;
            f2_btb0_r <= btb0_w[36:0];
            f2_btb1_r <= btb1_w[36:0];
            f2_next_r <= pred_next_w;
            f2_seq_r <= seq_w;
            f2_it_idx_r <= f1_it_idx_r;
            f2_first0_r <= first0_w;
            f2_btb_hit_r <= hit_w;
            f2_tok_r <= {hit_w[1] && btb1_w[32:31] == K_COND,
                hit_w[0] && btb0_w[32:31] == K_COND};
            f2_pos0_r <= btb0_w[36:34];
            f2_pos1_r <= btb1_w[36:34];
            f2_tgt0_r <= tgt0_w;
            f2_tgt1_r <= tgt1_w;
            f2_call_r <= {btb1_w[33], btb0_w[33]};
            f2_ret_r <= {btb1_w[32:31] == K_RET, btb0_w[32:31] == K_RET};
            f2_jalr_r <= {btb1_w[32], btb0_w[32]};
            f2_tdir_r <= tage_dir_w;
            f2_tprov_r <= tage_prov_w;
            f2_talt_r <= tage_alt_w;
            f2_tinfo_r <= tage_info_w;
            f2_ras_ptr_r <= ras_ptr_r;
            f2_ras_top_r <= ras_top_r;
        end
    end
    edrv32_cache_pma u_pma (
        .addr_i({f1_pc_r, 1'b0}),
        .execute_i(1'b1),
        .store_i(1'b0),
        .cacheable_o(f1_cacheable_w),
        .device_o(unused_device_w),
        .err_o(f1_err_w)
    );

    // ------------------------------------------------------------------
    // FTQ: one write port and one read port per part (spec 5.2.7).
    // ------------------------------------------------------------------
    wire [63:0] exec_wd_w;
    wire [63:0] exec_rd_w;
    wire [95:0] train_wd_w;
    wire [95:0] train_rd_w;
    wire [191:0] rec_wd_w;
    wire [191:0] rec_rd_w;
    wire [31:0] pc_rd_w;
    genvar g;
    assign exec_wd_w = {1'b0, f2_pc_r[31:4], |c_sel_w, c_last_w, c_next_w};
    assign train_wd_w = {22'b0, f2_tinfo_r, f2_tprov_r, f2_tdir_r, f2_talt_r, f2_btb_hit_r,
        f2_tok_r, f2_pos1_r, f2_pos0_r, f2_it_idx_r};
    assign rec_wd_w = {14'b0, f2_pc_r[31:4], hist_r, path_r, f2_ras_ptr_r, f2_ras_top_r,
        f2_tok_r, f2_pos1_r, f2_pos0_r};
    generate
        for (g = 0; g < 2; g = g + 1) begin : g_exec
            edrv32_ram_cpu2_rf u_exec (
                .clk_i(clk_i),
                .wr_en_i(f2_push_w),
                .wr_addr_i(tail_r),
                .wr_data_i(exec_wd_w[g*32 +: 32]),
                .rd_addr_i(rr_ftq_i),
                .rd_data_o(exec_rd_w[g*32 +: 32])
            );
        end
        for (g = 0; g < 3; g = g + 1) begin : g_train
            edrv32_ram_cpu2_rf u_train (
                .clk_i(clk_i),
                .wr_en_i(f2_push_w),
                .wr_addr_i(tail_r),
                .wr_data_i(train_wd_w[g*32 +: 32]),
                .rd_addr_i(trn_ftq_i),
                .rd_data_o(train_rd_w[g*32 +: 32])
            );
        end
        for (g = 0; g < 6; g = g + 1) begin : g_rec
            edrv32_ram_cpu2_rf u_rec (
                .clk_i(clk_i),
                .wr_en_i(f2_push_w),
                .wr_addr_i(tail_r),
                .wr_data_i(rec_wd_w[g*32 +: 32]),
                .rd_addr_i(redir_ftq_i),
                .rd_data_o(rec_rd_w[g*32 +: 32])
            );
        end
    endgenerate
    edrv32_ram_cpu2_rf u_pc (
        .clk_i(clk_i),
        .wr_en_i(f2_push_w),
        .wr_addr_i(tail_r),
        .wr_data_i({4'b0, f2_pc_r[31:4]}),
        .rd_addr_i(trn_ftq_i),
        .rd_data_o(pc_rd_w)
    );
    assign rr_pc_o = exec_rd_w[62:35];
    assign rr_taken_o = exec_rd_w[34];
    assign rr_pos_o = exec_rd_w[33:31];
    assign rr_target_o = exec_rd_w[30:0];
    // A launch needs room for the groups in F1, F2 and F0. Differences are modulo 32.
    wire [4:0] used_w;
    assign used_w = tail_r - head_ftq_i;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            tail_r <= 5'd1;
            ftq_ok_r <= 1'b0;
        end else begin
            if (redir_valid_i)
                tail_r <= redir_ftq_i + 5'd1;
            else if (f2_push_w)
                tail_r <= tail_r + 5'd1;
            ftq_ok_r <= used_w <= 5'd27;
        end
    end

    // ------------------------------------------------------------------
    // Branch history, path history and RAS. A redirect starts again from the state before
    // its group, then adds the older branches of that group and the instruction itself.
    // ------------------------------------------------------------------
    wire [95:0] rec_hist_w;
    wire [9:0] rec_path_w;
    wire [3:0] rec_ptr_w;
    wire [31:0] rec_top_w;
    wire [1:0] rec_tok_w;
    wire [2:0] rec_pos1_w;
    wire [2:0] rec_pos0_w;
    wire [31:4] rec_pc_w;
    wire [1:0] rec_old_w;
    wire rec_self_w;
    wire [1:0] f2_seen_w;
    wire [1:0] tok_cnt_w;
    wire tok_taken_w;
    wire [95:0] hist_base_w;
    wire [95:0] hist_next_w;
    wire hist_en_w;
    wire path_en_w;
    wire [9:0] path_base_w;
    wire [9:0] path_tgt_w;
    assign {rec_pc_w, rec_hist_w, rec_path_w, rec_ptr_w, rec_top_w, rec_tok_w, rec_pos1_w,
        rec_pos0_w} = rec_rd_w[177:0];
    // Branch history: zero, one or two BTB-hit conditional branches, older first; only
    // the last one can be taken.
    assign rec_old_w = {rec_tok_w[1] && rec_pos1_w < redir_pos_i,
        rec_tok_w[0] && rec_pos0_w < redir_pos_i};
    assign rec_self_w = redir_cond_i && ((rec_tok_w[1] && rec_pos1_w == redir_pos_i) ||
        (rec_tok_w[0] && rec_pos0_w == redir_pos_i));
    assign f2_seen_w = {f2_tok_r[1] && f2_pos1_r <= c_last_w,
        f2_tok_r[0] && f2_pos0_r <= c_last_w};
    assign tok_cnt_w = redir_valid_i ?
        {1'b0, rec_old_w[0]} + {1'b0, rec_old_w[1]} + {1'b0, rec_self_w} :
        {1'b0, f2_seen_w[0]} + {1'b0, f2_seen_w[1]};
    assign tok_taken_w = redir_valid_i ? rec_self_w && redir_taken_i : |(c_sel_w & f2_tok_r);
    assign hist_base_w = redir_valid_i ? rec_hist_w : hist_r;
    assign hist_next_w = tok_cnt_w[1] ? {hist_base_w[93:0], 1'b0, tok_taken_w} :
        tok_cnt_w[0] ? {hist_base_w[94:0], tok_taken_w} : hist_base_w;
    assign hist_en_w = redir_valid_i || f2_push_w;
    assign path_en_w = redir_valid_i ? redir_jalr_i : |(c_sel_w & f2_jalr_r);
    assign path_base_w = redir_valid_i ? rec_path_w : path_r;
    assign path_tgt_w = redir_valid_i ? redir_pc_i[10:1] : c_next_w[10:1];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            hist_r <= 96'b0;
            path_r <= 10'b0;
        end else if (hist_en_w) begin
            hist_r <= hist_next_w;
            path_r <= path_en_w ? {path_base_w[6:0], 3'b0} ^ path_tgt_w : path_base_w;
        end
    end

    // RAS: the top is a register and the entries below it are in LUTRAM. A push writes the
    // old top; a pop reads the next one.
    wire ras_push_w;
    wire ras_pop_w;
    wire [3:0] ras_ptr_w;
    wire [31:0] ras_top_w;
    wire [31:0] ras_link_w;
    wire [31:4] link_group_w;
    wire [2:0] link_pos_w;
    wire [31:0] ras_rd_w;
    wire [3:0] ras_below_w;
    wire f1_call_w;
    wire f1_ret_w;
    wire [2:0] f1_pos_w;
    assign f1_call_w = (usel_w[0] && ub0_w[33]) || (usel_w[1] && ub1_w[33]);
    assign f1_ret_w = (usel_w[0] && ub0_w[32:31] == K_RET) ||
        (usel_w[1] && ub1_w[32:31] == K_RET);
    assign f1_pos_w = usel_w[0] ? ub0_w[36:34] : ub1_w[36:34];
    assign ras_push_w = redir_valid_i ? redir_call_i :
        f2_ovr_w ? |(c_sel_w & f2_call_r) : f1_go_w && f1_call_w;
    assign ras_pop_w = redir_valid_i ? redir_ret_i :
        f2_ovr_w ? |(c_sel_w & f2_ret_r) : f1_go_w && f1_ret_w;
    assign ras_ptr_w = redir_valid_i ? rec_ptr_w : f2_ovr_w ? f2_ras_ptr_r : ras_ptr_r;
    assign ras_top_w = redir_valid_i ? rec_top_w : f2_ovr_w ? f2_ras_top_r : ras_top_r;
    // The return address is the halfword after the last one of the call, kept as the call
    // group and position plus one, so no adder follows the BTB selection.
    assign link_pos_w = redir_valid_i ? redir_pos_i : f2_ovr_w ? c_last_w : f1_pos_w;
    assign link_group_w = redir_valid_i ? rec_pc_w : f2_ovr_w ? f2_pc_r[31:4] : f1_pc_r[31:4];
    assign ras_link_w = {link_group_w, {1'b0, link_pos_w} + 4'd1};
    assign ras_below_w = ras_ptr_w - 4'd1;
    // The push into the stack is written a cycle later, away from the BTB selection; a
    // pop in that cycle reads the pending entry instead.
    reg ras_wr_r;
    reg [3:0] ras_wr_ptr_r;
    reg [31:0] ras_wr_data_r;
    wire [31:0] ras_ram_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            ras_wr_r <= 1'b0;
        else
            ras_wr_r <= ras_push_w && !ras_pop_w;
    end
    always @(posedge clk_i) begin
        ras_wr_ptr_r <= ras_ptr_w;
        ras_wr_data_r <= ras_top_w;
    end
    edrv32_ram_cpu2_rf u_ras (
        .clk_i(clk_i),
        .wr_en_i(ras_wr_r),
        .wr_addr_i({1'b0, ras_wr_ptr_r}),
        .wr_data_i(ras_wr_data_r),
        .rd_addr_i({1'b0, ras_below_w}),
        .rd_data_o(ras_ram_w)
    );
    assign ras_rd_w = ras_wr_r && ras_wr_ptr_r == ras_below_w ? ras_wr_data_r : ras_ram_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            ras_ptr_r <= 4'd0;
        else if (ras_push_w && !ras_pop_w)
            ras_ptr_r <= ras_ptr_w + 4'd1;
        else if (ras_pop_w && !ras_push_w)
            ras_ptr_r <= ras_below_w;
        else
            ras_ptr_r <= ras_ptr_w;
    end
    always @(posedge clk_i)
        ras_top_r <= ras_push_w ? ras_link_w : ras_pop_w ? ras_rd_w : ras_top_w;

    // ------------------------------------------------------------------
    // Training.
    // ------------------------------------------------------------------
    wire [37:0] trn_info_w;
    wire [7:0] trn_prov_w;
    wire [3:0] trn_dir_w;
    wire [3:0] trn_alt_w;
    wire [1:0] trn_btb_hit_w;
    wire [1:0] trn_tok_w;
    wire [2:0] trn_pos1_w;
    wire [2:0] trn_pos0_w;
    wire [9:0] trn_it_idx_w;
    wire [1:0] trn_way_w;
    wire trn_write_w;
    wire [1:0] trn_kind_w;
    reg victim_r;
    reg [7:0] init_r;
    assign {trn_info_w, trn_prov_w, trn_dir_w, trn_alt_w, trn_btb_hit_w, trn_tok_w, trn_pos1_w,
        trn_pos0_w, trn_it_idx_w} = train_rd_w[73:0];
    // A taken branch that missed or mispredicted is written to the way that hit, or else
    // to the victim way. A false hit clears its way.
    assign trn_way_w = {trn_btb_hit_w[1] && trn_pos1_w == trn_pos_i,
        trn_btb_hit_w[0] && trn_pos0_w == trn_pos_i};
    assign trn_write_w = trn_valid_i && !trn_clear_i && trn_taken_i &&
        (trn_mispredict_i || trn_way_w == 2'b00);
    assign trn_kind_w = trn_cond_i ? K_COND : trn_ret_i ? K_RET : trn_jalr_i ? K_IND : K_JUMP;
    // Nothing is fetched during the 512 cycles of I$ initialisation, which clear the BTB.
    assign btb_we_w[0] = !ic_ready_i || (trn_valid_i && trn_clear_i && trn_way_w[0]) ||
        (trn_write_w && (trn_way_w[0] || (trn_way_w == 2'b00 && !victim_r)));
    assign btb_we_w[1] = !ic_ready_i || (trn_valid_i && trn_clear_i && trn_way_w[1]) ||
        (trn_write_w && (trn_way_w[1] || (trn_way_w == 2'b00 && victim_r)));
    assign btb_wa_w = ic_ready_i ? pc_rd_w[7:0] : init_r;
    // The small BTB copies both ways of the main BTB set on an F2 override; a way that
    // missed is cleared. I$ initialisation clears it too.
    assign ub_we_w = {2{!ic_ready_i || f2_ovr_w}};
    assign ub_wa_w = ic_ready_i ? f2_pc_r[9:4] : init_r[5:0];
    assign ub_wd0_w = {10'b0, ic_ready_i && f2_btb_hit_r[0], f2_pc_r[20:10], f2_btb0_r};
    assign ub_wd1_w = {10'b0, ic_ready_i && f2_btb_hit_r[1], f2_pc_r[20:10], f2_btb1_r};
    // pc_rd_w holds the group address pc[31:4].
    assign btb_wd_w = {ic_ready_i && !trn_clear_i, pc_rd_w[16:8], trn_pos_i, trn_call_i,
        trn_kind_w, trn_target_i};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            victim_r <= 1'b0;
            init_r <= 8'd0;
        end else begin
            victim_r <= victim_r ^ (trn_write_w && trn_way_w == 2'b00);
            init_r <= init_r + {7'b0, !ic_ready_i};
        end
    end
    edrv32_ram_cpu3_itab u_itab (
        .clk_i(clk_i),
        .wr_en_i(trn_valid_i && trn_jalr_i && !trn_ret_i),
        .wr_addr_i(trn_it_idx_w),
        .wr_data_i({1'b1, trn_target_i}),
        .rd_en_i(launch_w),
        .rd_addr_i(next_pc_w[13:4] ^ path_r),
        .rd_data_o(itab_w)
    );

    wire [3:0] tage_dir_w;
    wire [7:0] tage_prov_w;
    wire [3:0] tage_alt_w;
    wire [37:0] tage_info_w;
    edrv32_cpu3_tage u_tage (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .hist_en_i(hist_en_w),
        .hist_i(hist_next_w),
        .rd_en_i(launch_w),
        .rd_pc_i({next_pc_w, 1'b0}),
        .f1_pc_i({f1_pc_r, 1'b0}),
        .dir_o(tage_dir_w),
        .base_o(tage_base_w),
        .prov_o(tage_prov_w),
        .alt_o(tage_alt_w),
        .info_o(tage_info_w),
        .ev_valid_i(trn_valid_i && trn_cond_i && |(trn_way_w & trn_tok_w)),
        .ev_pc_i({pc_rd_w[27:0], trn_pos_i, 1'b0}),
        .ev_taken_i(trn_taken_i),
        .ev_info_i(trn_info_w),
        .ev_prov_i(trn_prov_w[trn_pos_i[2:1]*2 +: 2]),
        .ev_pred_i(trn_dir_w[trn_pos_i[2:1]]),
        .ev_alt_i(trn_alt_w[trn_pos_i[2:1]])
    );

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{unused_device_w, exec_rd_w[63], rec_rd_w[191:178], pc_rd_w[31:28],
        train_rd_w[95:74], ub0_w[58:49], ub1_w[58:49]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
