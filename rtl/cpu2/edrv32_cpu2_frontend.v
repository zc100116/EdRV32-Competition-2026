// File: edrv32_cpu2_frontend.v
// Spec: cpu-v2-spec 5.4, 5.5; design 2026-11-30-cpu2-rewrite-microarch.
// Description: F0 selects the next 8-byte fetch group and addresses the I$ and TAGE
// arrays; F1 compares the I$ tags and predicts with the BTB and RAS; F2 handles misses,
// corrects the direction with TAGE and pushes the group into the IB (edrv32_cpu2_ib or
// edrv32_cpu2_ib2). Redirects arrive registered from the backend.
// Clock domain: clk_sys.
module edrv32_cpu2_frontend #(
    parameter ISSUE_WIDTH = 1
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Registered backend redirect and WFI wake.
    input wire redir_valid_i,
    input wire [31:0] redir_pc_i,
    input wire redir_sleep_i,
    input wire wake_i,

    // Registered predictor training event.
    input wire bpu_valid_i,
    input wire [31:0] bpu_pc_i,
    input wire [113:0] bpu_bp_i,
    input wire bpu_cond_i,
    input wire bpu_jump_i,
    input wire bpu_jalr_i,
    input wire bpu_call_i,
    input wire bpu_ret_i,
    input wire bpu_taken_i,
    input wire [31:0] bpu_target_i,
    input wire bpu_mispredict_i,

    // Fetched group to the IB; FIFO occupancy in groups and total instruction count.
    output wire grp_valid_o,
    output wire [216:0] grp_o,
    input wire [3:0] ib_cnt_i,
    input wire [4:0] ib_level_i,

    // I$.
    input wire ic_ready_i,
    output wire ic_rd_en_o,
    output wire [31:0] ic_rd_addr_o,
    output wire [31:0] ic_f1_addr_o,
    output wire ic_f1_use_o,
    input wire ic_hit_i,
    input wire [63:0] ic_data_i,
    output wire ic_miss_req_o,
    output wire [31:0] ic_miss_addr_o,
    output wire ic_miss_cacheable_o,
    input wire ic_miss_accept_i,
    input wire ic_miss_done_i,
    input wire ic_miss_err_i,
    input wire [63:0] ic_miss_data_i,

    // Debug: {sleep, F2 correction, I$ miss stall, IB count[2:0], F2 valid, F1 valid}.
    output wire [7:0] debug_o
);
    /* verilator lint_off UNUSEDPARAM */
    `include "edrv32_soc_map.vh"
    /* verilator lint_on UNUSEDPARAM */
    // BP bundle per instruction (backend unpacks [30] taken, [29:0] target):
    // {tage_tok, tage_prov[1:0], tage_pred, tage_alt, tage_info[37:0],
    //  ras_cnt[3:0], ras_ptr[2:0], ras_top[31:0], btb_hit, pred_taken, pred_target[31:2]}.
    localparam K_COND = 2'd0;
    localparam K_JUMP = 2'd1;
    localparam K_IND = 2'd2;
    localparam K_RET = 2'd3;

    // ------------------------------------------------------------------
    // State.
    // ------------------------------------------------------------------
    reg [31:0] pc_r;
    reg sleep_r;
    reg f1_valid_r;
    reg [31:0] f1_pc_r;
    reg f2_valid_r;
    reg [31:0] f2_pc_r;
    reg f2_w0_r;
    reg f2_hit_r;
    reg f2_err_r;
    reg f2_cacheable_r;
    reg [63:0] f2_data_r;
    reg [1:0] f2_taken_r;
    reg [29:0] f2_target_r;
    reg [1:0] f2_btb_hit_r;
    reg [38:0] f2_ras_r;
    reg [31:0] f2_next_r;
    reg f2_miss_r;
    reg [1:0] f2_ftaken_r;
    reg [1:0] f2_tok_r;
    reg [1:0] f2_tdir_r;
    reg [3:0] f2_tprov_r;
    reg [1:0] f2_talt_r;
    reg [37:0] f2_tinfo_r;
    reg [29:0] f2_tgt0_r;
    reg [29:0] f2_tgt1_r;
    reg [1:0] f2_call_r;
    reg [1:0] f2_ret_r;
    wire [58:0] btb_wd_w;
    wire [1:0] btb_we_w;
    wire btb_alloc_w;
    wire btb_clear_w;
    wire [1:0] bpu_kind_w;
    wire launch_ok_w;
    wire launch_w;
    wire [31:0] next_pc_w;
    wire f1_cacheable_w;
    wire f1_pma_err_w;
    wire unused_device_w;

    wire f2_push_w;

    // ------------------------------------------------------------------
    // F2: push or miss.
    // ------------------------------------------------------------------
    wire f2_ready_w;
    wire f2_miss_w;
    assign f2_ready_w = f2_hit_r || f2_err_r;
    assign f2_push_w = f2_valid_r && f2_ready_w && !redir_valid_i;
    // A miss stops F1 and the launch until the group arrives from the I$.
    assign f2_miss_w = f2_valid_r && !f2_ready_w;
    assign ic_miss_req_o = f2_valid_r && !f2_ready_w && !f2_miss_r && !redir_valid_i;
    assign ic_miss_addr_o = f2_pc_r;
    assign ic_miss_cacheable_o = f2_cacheable_r;

    // spec 5.4: F2 replaces the fast direction of token words with TAGE; a different
    // group outcome is corrected here with a one-group bubble.
    wire [1:0] c_taken_w;
    wire c_t0_w;
    wire c_t1_w;
    wire [31:0] c_next_w;
    wire f2_ovr_w;
    assign c_taken_w = (f2_tok_r & f2_tdir_r) | (~f2_tok_r & f2_ftaken_r);
    assign c_t0_w = f2_w0_r && c_taken_w[0];
    assign c_t1_w = c_taken_w[1] && !c_t0_w;
    assign c_next_w = c_t0_w ? {f2_tgt0_r, 2'b00} : c_t1_w ? {f2_tgt1_r, 2'b00} :
        {f2_pc_r[31:3] + 29'd1, 3'b000};
    assign f2_ovr_w = f2_push_w && {c_t1_w, c_t0_w} != f2_taken_r;

    // Group format: {pc[31:3], mask, instr1, instr0, err, taken[1:0], target[31:2],
    //  btb_hit[1:0], ras[38:0], tage_info[37:0], tok[1:0], prov[3:0],
    //  tdir[1:0], talt[1:0]}.
    assign grp_valid_o = f2_push_w;
    assign grp_o = {f2_pc_r[31:3], {!c_t0_w, f2_w0_r}, f2_data_r, f2_err_r,
        {c_t1_w, c_t0_w}, c_next_w[31:2], f2_btb_hit_r, f2_ras_r,
        f2_tinfo_r, f2_tok_r, f2_tprov_r, f2_tdir_r, f2_talt_r};

    // ------------------------------------------------------------------
    // F1 prediction: BTB (LUTRAM, async) and RAS (FF).
    // ------------------------------------------------------------------
    reg [5:0] btb_init_r;
    wire [5:0] btb_wa_w;
    wire [58:0] btb_rd_w [0:1];
    wire [1:0] btb_hit_w;
    wire [1:0] tage_base_w;
    wire [1:0] taken_w;
    wire [31:0] tgt_w [0:1];
    wire t0_w;
    wire t1_w;
    wire [31:0] pred_next_w;
    wire [31:0] seq_next_w;
    reg [31:0] ras_r [0:7];
    reg [2:0] ras_ptr_r;
    reg [3:0] ras_cnt_r;
    wire [31:0] ras_top_w;
    wire f1_kill_w;
    wire f1_go_w;
    // The array write lands one cycle after the F1/F2/backend update (card 123 r3
    // path f1_pc -> RAS); the top read bypasses the two pending writes.
    reg ras_wa_v_r;
    reg [2:0] ras_wa_idx_r;
    reg [31:0] ras_wa_data_r;
    reg ras_wb_v_r;
    reg [2:0] ras_wb_idx_r;
    reg [31:0] ras_wb_data_r;
    wire [2:0] ras_top_idx_w;
    assign ras_top_idx_w = ras_ptr_r - 3'd1;
    assign ras_top_w = ras_wb_v_r && ras_wb_idx_r == ras_top_idx_w ? ras_wb_data_r :
        ras_wa_v_r && ras_wa_idx_r == ras_top_idx_w ? ras_wa_data_r : ras_r[ras_top_idx_w];
    genvar g;
    generate
        for (g = 0; g < 2; g = g + 1) begin : g_bank
            edrv32_ram_cpu2_btb u_btb (
                .clk_i(clk_i),
                .wr_en_i(btb_we_w[g]),
                .wr_addr_i(btb_wa_w),
                .wr_data_i(btb_wd_w),
                .rd_addr_i(f1_pc_r[8:3]),
                .rd_data_o(btb_rd_w[g])
            );
            // BTB entry: {pad, valid, tag[11:0], call, kind[1:0], target[31:2]}.
            assign btb_hit_w[g] = btb_rd_w[g][45:33] == {1'b1, f1_pc_r[20:9]};
            // spec 5.4: a BTB hit predicts taken; dual issue follows the TAGE base table
            // for conditional words. TAGE corrects conditional words in F2.
            assign taken_w[g] = btb_hit_w[g] && (ISSUE_WIDTH == 1 ||
                btb_rd_w[g][31:30] != K_COND || tage_base_w[g]);
            assign tgt_w[g] = btb_rd_w[g][31:30] == K_RET ? ras_top_w :
                {btb_rd_w[g][29:0], 2'b00};
        end
    endgenerate
    assign t0_w = !f1_pc_r[2] && taken_w[0];
    assign t1_w = taken_w[1] && !t0_w;
    assign seq_next_w = {f1_pc_r[31:3] + 29'd1, 3'b000};
    assign pred_next_w = t0_w ? tgt_w[0] : t1_w ? tgt_w[1] : seq_next_w;

    // ------------------------------------------------------------------
    // F0: next fetch address and launch.
    // ------------------------------------------------------------------
    // Credit from registered counts: FIFO groups plus groups in F1/F2 stay within 8.
    assign launch_ok_w = ic_ready_i && !sleep_r && !f2_miss_w && !f2_miss_r &&
        ib_cnt_i <= 4'd5;
    assign f1_kill_w = redir_valid_i || f2_miss_w || f2_ovr_w;
    assign f1_go_w = f1_valid_r && !f1_kill_w;
    assign next_pc_w = redir_valid_i ? redir_pc_i : f2_ovr_w ? c_next_w :
        f1_go_w ? pred_next_w : pc_r;
    assign launch_w = launch_ok_w && !(redir_valid_i && redir_sleep_i);
    assign ic_rd_en_o = launch_w;
    assign ic_rd_addr_o = next_pc_w;
    assign ic_f1_addr_o = f1_pc_r;
    assign ic_f1_use_o = f1_go_w;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            pc_r <= EDRV32_ROM_BASE;
            sleep_r <= 1'b0;
            f1_valid_r <= 1'b0;
            f2_valid_r <= 1'b0;
            f2_miss_r <= 1'b0;
        end else begin
            if (redir_valid_i && redir_sleep_i)
                sleep_r <= 1'b1;
            else if (wake_i)
                sleep_r <= 1'b0;
            if (!launch_w)
                pc_r <= f2_miss_w && !redir_valid_i ? f2_next_r : next_pc_w;
            f1_valid_r <= launch_w;
            // F1 -> F2; a missing F2 holds until its group returns.
            if (redir_valid_i) begin
                f2_valid_r <= 1'b0;
                f2_miss_r <= 1'b0;
            end else if (f2_miss_w) begin
                if (ic_miss_accept_i)
                    f2_miss_r <= 1'b1;
                if (ic_miss_done_i && f2_miss_r) begin
                    f2_miss_r <= 1'b0;
                end
            end else begin
                f2_valid_r <= f1_go_w;
            end
        end
    end
    always @(posedge clk_i) begin
        if (launch_w) begin
            f1_pc_r <= next_pc_w;
        end
        if (f2_miss_w) begin
            if (ic_miss_done_i && f2_miss_r) begin
                f2_hit_r <= 1'b1;
                f2_err_r <= ic_miss_err_i;
                f2_data_r <= ic_miss_data_i;
            end
        end else if (f1_go_w) begin
            f2_pc_r <= f1_pc_r;
            f2_w0_r <= !f1_pc_r[2];
            f2_hit_r <= ic_hit_i;
            f2_err_r <= f1_pma_err_w;
            f2_cacheable_r <= f1_cacheable_w;
            f2_data_r <= ic_data_i;
            f2_taken_r <= {t1_w, t0_w};
            f2_target_r <= pred_next_w[31:2];
            f2_btb_hit_r <= btb_hit_w;
            f2_ras_r <= {ras_cnt_r, ras_ptr_r, ras_top_w};
            f2_next_r <= pred_next_w;
            f2_ftaken_r <= taken_w;
            f2_tok_r <= {btb_hit_w[1] && btb_rd_w[1][31:30] == K_COND,
                btb_hit_w[0] && btb_rd_w[0][31:30] == K_COND};
            f2_tdir_r <= tage_dir_w;
            f2_tprov_r <= tage_prov_w;
            f2_talt_r <= tage_alt_w;
            f2_tinfo_r <= tage_info_w;
            f2_tgt0_r <= tgt_w[0][31:2];
            f2_tgt1_r <= tgt_w[1][31:2];
            f2_call_r <= {btb_rd_w[1][32], btb_rd_w[0][32]};
            f2_ret_r <= {btb_rd_w[1][31:30] == K_RET, btb_rd_w[0][31:30] == K_RET};
        end
    end

    // TAGE: F0 read, F1 directions, training on token conditional branches.
    wire [1:0] tage_dir_w;
    wire [3:0] tage_prov_w;
    wire [1:0] tage_alt_w;
    wire [37:0] tage_info_w;
    edrv32_cpu2_tage u_tage (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .rd_en_i(launch_w),
        .rd_pc_i(next_pc_w),
        .f1_pc_i(f1_pc_r),
        .dir_o(tage_dir_w),
        .base_o(tage_base_w),
        .prov_o(tage_prov_w),
        .alt_o(tage_alt_w),
        .info_o(tage_info_w),
        .ev_valid_i(bpu_valid_i && bpu_cond_i && bpu_bp_i[113]),
        .ev_pc_i(bpu_pc_i),
        .ev_taken_i(bpu_taken_i),
        .ev_info_i(bpu_bp_i[108:71]),
        .ev_prov_i(bpu_bp_i[112:111]),
        .ev_pred_i(bpu_bp_i[110]),
        .ev_alt_i(bpu_bp_i[109])
    );

    // Fetch PMA: execute permission and cacheability of the group.
    edrv32_cache_pma u_pma (
        .addr_i(f1_pc_r),
        .execute_i(1'b1),
        .store_i(1'b0),
        .cacheable_o(f1_cacheable_w),
        .device_o(unused_device_w),
        .err_o(f1_pma_err_w)
    );

    // ------------------------------------------------------------------
    // Predictor training.
    // ------------------------------------------------------------------
    assign bpu_kind_w = bpu_cond_i ? K_COND : bpu_ret_i ? K_RET :
        bpu_jalr_i ? K_IND : K_JUMP;
    assign btb_alloc_w = bpu_valid_i && (bpu_cond_i || bpu_jump_i) && bpu_taken_i &&
        (bpu_mispredict_i || !bpu_bp_i[31]);
    assign btb_clear_w = bpu_valid_i && !bpu_cond_i && !bpu_jump_i;
    // The valid bits are in the RAM (PDS card 130). The I$ is not ready for 512 cycles
    // after reset and nothing is fetched then, so each entry is cleared before any use.
    assign btb_we_w[0] = !ic_ready_i || ((btb_alloc_w || btb_clear_w) && !bpu_pc_i[2]);
    assign btb_we_w[1] = !ic_ready_i || ((btb_alloc_w || btb_clear_w) && bpu_pc_i[2]);
    assign btb_wa_w = ic_ready_i ? bpu_pc_i[8:3] : btb_init_r;
    assign btb_wd_w = {13'b0, ic_ready_i && btb_alloc_w, bpu_pc_i[20:9], bpu_call_i,
        bpu_kind_w, bpu_target_i[31:2]};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            btb_init_r <= 6'd0;
        else
            btb_init_r <= btb_init_r + {5'b0, !ic_ready_i};
    end

    // RAS (spec 5.4): F1 speculative update; F2 correction and backend recovery restore
    // a group snapshot {cnt, ptr, top}, write the top back, then pop and/or push.
    wire ras_fix_w;
    wire f1_call_w;
    wire f1_ret_w;
    wire tw_w;
    wire c_tw_w;
    wire rs_any_w;
    wire rs_restore_w;
    wire [3:0] rs_cnt_w;
    wire [2:0] rs_ptr_w;
    wire rs_pop_w;
    wire rs_push_w;
    wire [31:0] rs_val_w;
    assign ras_fix_w = bpu_valid_i && bpu_mispredict_i;
    assign tw_w = t1_w;
    assign f1_call_w = (t0_w || t1_w) && (tw_w ? btb_rd_w[1][32] : btb_rd_w[0][32]);
    assign f1_ret_w = (t0_w || t1_w) &&
        (tw_w ? btb_rd_w[1][31:30] : btb_rd_w[0][31:30]) == K_RET;
    assign c_tw_w = c_t1_w;
    assign rs_any_w = ras_fix_w || f2_ovr_w || f1_go_w;
    assign rs_restore_w = ras_fix_w || f2_ovr_w;
    assign {rs_cnt_w, rs_ptr_w} = ras_fix_w ? bpu_bp_i[70:64] :
        f2_ovr_w ? f2_ras_r[38:32] : {ras_cnt_r, ras_ptr_r};
    assign rs_pop_w = ras_fix_w ? bpu_ret_i :
        f2_ovr_w ? (c_t0_w || c_t1_w) && f2_ret_r[c_tw_w] : f1_ret_w;
    assign rs_push_w = ras_fix_w ? bpu_call_i :
        f2_ovr_w ? (c_t0_w || c_t1_w) && f2_call_r[c_tw_w] : f1_call_w;
    assign rs_val_w = ras_fix_w ? bpu_pc_i + 32'd4 :
        f2_ovr_w ? {f2_pc_r[31:3], c_tw_w, 2'b00} + 32'd4 :
        {f1_pc_r[31:3], tw_w, 2'b00} + 32'd4;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            ras_ptr_r <= 3'd0;
            ras_cnt_r <= 4'd0;
        end else if (rs_any_w) begin
            if (rs_pop_w && rs_push_w) begin
                ras_ptr_r <= rs_cnt_w == 4'd0 ? rs_ptr_w + 3'd1 : rs_ptr_w;
                ras_cnt_r <= rs_cnt_w == 4'd0 ? 4'd1 : rs_cnt_w;
            end else if (rs_pop_w) begin
                ras_ptr_r <= rs_cnt_w == 4'd0 ? rs_ptr_w : rs_ptr_w - 3'd1;
                ras_cnt_r <= rs_cnt_w == 4'd0 ? 4'd0 : rs_cnt_w - 4'd1;
            end else if (rs_push_w) begin
                ras_ptr_r <= rs_ptr_w + 3'd1;
                ras_cnt_r <= rs_cnt_w == 4'd8 ? 4'd8 : rs_cnt_w + 4'd1;
            end else begin
                ras_ptr_r <= rs_ptr_w;
                ras_cnt_r <= rs_cnt_w;
            end
        end
    end
    // Write A restores the snapshot top; write B pushes, or replaces the top for pop+push.
    // B follows A in the array and comes first in the bypass, so it wins on the same
    // entry. Write A data does not wait for the F1 or F2 prediction (PDS card 130).
    wire rs_swap_w;
    assign rs_swap_w = rs_pop_w && rs_push_w && rs_cnt_w != 4'd0;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            ras_wa_v_r <= 1'b0;
            ras_wb_v_r <= 1'b0;
        end else begin
            ras_wa_v_r <= rs_restore_w && rs_cnt_w != 4'd0;
            ras_wb_v_r <= rs_any_w && rs_push_w;
        end
    end
    always @(posedge clk_i) begin
        ras_wa_idx_r <= rs_ptr_w - 3'd1;
        ras_wa_data_r <= ras_fix_w ? bpu_bp_i[63:32] : f2_ras_r[31:0];
        ras_wb_idx_r <= rs_swap_w ? rs_ptr_w - 3'd1 : rs_ptr_w;
        ras_wb_data_r <= rs_val_w;
        if (ras_wa_v_r)
            ras_r[ras_wa_idx_r] <= ras_wa_data_r;
        if (ras_wb_v_r)
            ras_r[ras_wb_idx_r] <= ras_wb_data_r;
    end

    // ------------------------------------------------------------------
    // Debug.
    // ------------------------------------------------------------------
    assign debug_o = {sleep_r, f2_ovr_w, f2_miss_w,
        ib_level_i > 5'd7 ? 3'd7 : ib_level_i[2:0], f2_valid_r, f1_valid_r};

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{unused_device_w, f2_hit_r, btb_rd_w[0][58:46], btb_rd_w[1][58:46],
        bpu_pc_i[1:0], bpu_target_i[1:0], bpu_bp_i[30:0], f2_target_r,
        f2_taken_r[1]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
