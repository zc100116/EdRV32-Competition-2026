// File: edrv32_cpu2_frontend.v
// Spec: cpu-v2-spec 5.4, 5.5; design 2026-11-30-cpu2-rewrite-microarch.
// Description: F0 selects the next 8-byte fetch group and addresses the I$ and gshare
// arrays; F1 compares the I$ tags and predicts with the BTB, gshare and RAS; F2 handles
// misses and writes the group into the IB. The IB is an 8-group FIFO in front of a
// one-instruction head register read by D. Redirects arrive registered from the backend.
// Clock domain: clk_sys.
module edrv32_cpu2_frontend (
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
    input wire [84:0] bpu_bp_i,
    input wire bpu_cond_i,
    input wire bpu_jump_i,
    input wire bpu_jalr_i,
    input wire bpu_call_i,
    input wire bpu_ret_i,
    input wire bpu_taken_i,
    input wire [31:0] bpu_target_i,
    input wire bpu_mispredict_i,

    // IB head register.
    output wire ib_valid_o,
    output wire [31:0] ib_instr_o,
    output wire [31:0] ib_pc_o,
    output wire ib_err_o,
    output wire [84:0] ib_bp_o,
    input wire ib_pop_i,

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
    // {ras_cnt[3:0], ras_ptr[2:0], ras_top[31:0], gidx[11:0], ctr[1:0], btb_hit,
    //  pred_taken, pred_target[31:2]}.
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
    reg [11:0] f1_ghr_r;
    reg f2_valid_r;
    reg [31:0] f2_pc_r;
    reg [1:0] f2_mask_r;
    reg f2_hit_r;
    reg f2_err_r;
    reg f2_cacheable_r;
    reg [63:0] f2_data_r;
    reg [1:0] f2_taken_r;
    reg [29:0] f2_target_r;
    reg [3:0] f2_ctr_r;
    reg [1:0] f2_btb_hit_r;
    reg [11:0] f2_ghr_r;
    reg [38:0] f2_ras_r;
    reg [31:0] f2_next_r;
    reg f2_miss_r;
    reg [11:0] ghr_r;
    wire [58:0] btb_wd_w;
    wire btb_we_w [0:1];
    wire btb_alloc_w;
    wire btb_clear_w;
    wire [1:0] bpu_kind_w;
    wire launch_ok_w;
    wire launch_w;
    wire [31:0] next_pc_w;
    wire f1_cacheable_w;
    wire f1_pma_err_w;
    wire unused_device_w;

    // ------------------------------------------------------------------
    // IB: 8-group FIFO plus head instruction register and pending second word.
    // ------------------------------------------------------------------
    localparam GW = 185;
    reg [GW-1:0] fifo_r [0:7];
    reg [2:0] fifo_rd_r;
    reg [2:0] fifo_wr_r;
    reg [3:0] fifo_cnt_r;
    reg head_valid_r;
    reg [31:0] head_instr_r;
    reg [31:0] head_pc_r;
    reg head_err_r;
    reg [84:0] head_bp_r;
    reg next_valid_r;
    reg [GW-1:0] next_grp_r;
    wire [GW-1:0] f2_grp_w;
    wire [GW-1:0] fifo_out_w;
    wire [149:0] head_next_w;
    wire f2_push_w;
    wire head_free_w;
    wire load_next_w;
    wire load_fifo_w;
    wire load_f2_w;
    wire fifo_wr_w;
    wire fifo_rd_w;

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

    // Group format: {pc[31:3], mask, instr1, instr0, err, taken[1:0], target[31:2],
    //  ctr1, ctr0, btb_hit[1:0], ghr, ras[38:0]}.
    assign f2_grp_w = {f2_pc_r[31:3], f2_mask_r, f2_data_r, f2_err_r, f2_taken_r,
        f2_target_r, f2_ctr_r, f2_btb_hit_r, f2_ghr_r, f2_ras_r};

    /* verilator lint_off UNUSEDSIGNAL */
    function [149:0] word_of;
        // Returns {instr, pc, err, bp} of word w in group g.
        input [GW-1:0] grp;
        input w;
        reg [28:0] g_pc;
        reg [31:0] instr;
        reg [1:0] taken;
        reg [29:0] target;
        reg [3:0] ctr;
        reg [1:0] btb;
        reg [11:0] ghr;
        reg [38:0] ras;
        reg [11:0] gidx;
        begin
            g_pc = grp[184:156];
            instr = w ? grp[153:122] : grp[121:90];
            taken = grp[88:87];
            target = grp[86:57];
            ctr = grp[56:53];
            btb = grp[52:51];
            ghr = grp[50:39];
            ras = grp[38:0];
            gidx = {g_pc[10:0], w} ^ ghr;
            word_of = {instr, g_pc, w, 2'b00, grp[89], ras, gidx,
                (w ? ctr[3:2] : ctr[1:0]), btb[w], taken[w], target};
        end
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */

    assign fifo_out_w = fifo_r[fifo_rd_r];
    assign head_next_w = load_next_w ? word_of(next_grp_r, 1'b1) :
        load_fifo_w ? word_of(fifo_out_w, !fifo_out_w[154]) : word_of(f2_grp_w, !f2_mask_r[0]);
    // Head refills from the pending second word, else the FIFO, else F2 directly.
    assign head_free_w = !head_valid_r || ib_pop_i;
    assign load_next_w = head_free_w && next_valid_r;
    assign load_fifo_w = head_free_w && !next_valid_r && fifo_cnt_r != 4'd0;
    assign load_f2_w = head_free_w && !next_valid_r && fifo_cnt_r == 4'd0 && f2_push_w;
    assign fifo_wr_w = f2_push_w && !load_f2_w;
    assign fifo_rd_w = load_fifo_w;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            fifo_rd_r <= 3'd0;
            fifo_wr_r <= 3'd0;
            fifo_cnt_r <= 4'd0;
            head_valid_r <= 1'b0;
            next_valid_r <= 1'b0;
        end else if (redir_valid_i) begin
            fifo_rd_r <= 3'd0;
            fifo_wr_r <= 3'd0;
            fifo_cnt_r <= 4'd0;
            head_valid_r <= 1'b0;
            next_valid_r <= 1'b0;
        end else begin
            if (fifo_wr_w)
                fifo_wr_r <= fifo_wr_r + 3'd1;
            if (fifo_rd_w)
                fifo_rd_r <= fifo_rd_r + 3'd1;
            fifo_cnt_r <= fifo_cnt_r + {3'b0, fifo_wr_w} - {3'b0, fifo_rd_w};
            if (load_next_w) begin
                head_valid_r <= 1'b1;
                next_valid_r <= 1'b0;
            end else if (load_fifo_w) begin
                head_valid_r <= 1'b1;
                next_valid_r <= fifo_out_w[155:154] == 2'b11;
            end else if (load_f2_w) begin
                head_valid_r <= 1'b1;
                next_valid_r <= f2_mask_r == 2'b11;
            end else if (ib_pop_i) begin
                head_valid_r <= 1'b0;
            end
        end
    end
    always @(posedge clk_i) begin
        if (fifo_wr_w)
            fifo_r[fifo_wr_r] <= f2_grp_w;
        if (load_next_w || load_fifo_w || load_f2_w)
            {head_instr_r, head_pc_r, head_err_r, head_bp_r} <= head_next_w;
        if (load_fifo_w)
            next_grp_r <= fifo_out_w;
        else if (load_f2_w)
            next_grp_r <= f2_grp_w;
    end
    assign ib_valid_o = head_valid_r;
    assign ib_instr_o = head_instr_r;
    assign ib_pc_o = head_pc_r;
    assign ib_err_o = head_err_r;
    assign ib_bp_o = head_bp_r;

    // ------------------------------------------------------------------
    // F1 prediction: BTB (LUTRAM, async), gshare (sync RAM read in F0), RAS (FF).
    // ------------------------------------------------------------------
    reg [63:0] btb_valid_r [0:1];
    wire [58:0] btb_rd_w [0:1];
    wire [1:0] btb_hit_w;
    wire [1:0] ctr_w [0:1];
    wire [1:0] gs_rd_w [0:1];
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
    reg gs_last_valid_r;
    reg [11:0] gs_last_idx_r;
    reg [1:0] gs_last_data_r;
    wire gs_wr_w;
    wire [11:0] gs_wr_idx_w;
    wire [1:0] gs_wr_data_w;
    wire [1:0] bpu_ctr_w;
    wire [11:0] bpu_gidx_w;
    wire f1_kill_w;
    wire f1_go_w;
    assign ras_top_w = ras_r[ras_ptr_r - 3'd1];
    genvar g;
    generate
        for (g = 0; g < 2; g = g + 1) begin : g_bank
            wire [11:0] f1_idx_w;
            edrv32_ram_cpu2_btb u_btb (
                .clk_i(clk_i),
                .wr_en_i(btb_we_w[g]),
                .wr_addr_i(bpu_pc_i[8:3]),
                .wr_data_i(btb_wd_w),
                .rd_addr_i(f1_pc_r[8:3]),
                .rd_data_o(btb_rd_w[g])
            );
            // gshare bank g holds index bit 0 == g; the RAM address is index[11:1].
            edrv32_ram_cpu2_base u_gshare (
                .clk_i(clk_i),
                .wr_en_i(gs_wr_w && gs_wr_idx_w[0] == g),
                .wr_addr_i(gs_wr_idx_w[11:1]),
                .wr_data_i(gs_wr_data_w),
                .rd_en_i(launch_w),
                .rd_addr_i(next_pc_w[13:3] ^ ghr_r[11:1]),
                .rd_data_o(gs_rd_w[g])
            );
            // Word g reads bank g ^ ghr[0]; bypass the write performed at the read edge.
            assign f1_idx_w = {f1_pc_r[13:3], g[0]} ^ f1_ghr_r;
            assign ctr_w[g] = gs_last_valid_r && gs_last_idx_r == f1_idx_w ?
                gs_last_data_r : gs_rd_w[g[0] ^ f1_ghr_r[0]];
            // BTB entry: {pad, tag[11:0], call, kind[1:0], target[31:2]}.
            assign btb_hit_w[g] = btb_valid_r[g][f1_pc_r[8:3]] &&
                btb_rd_w[g][44:33] == f1_pc_r[20:9];
            assign taken_w[g] = btb_hit_w[g] &&
                (btb_rd_w[g][31:30] != K_COND || ctr_w[g][1]);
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
        fifo_cnt_r <= 4'd5;
    assign f1_kill_w = redir_valid_i || f2_miss_w;
    assign f1_go_w = f1_valid_r && !f1_kill_w;
    assign next_pc_w = redir_valid_i ? redir_pc_i : f1_go_w ? pred_next_w : pc_r;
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
            ghr_r <= 12'b0;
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
            if (bpu_valid_i && bpu_cond_i)
                ghr_r <= {ghr_r[10:0], bpu_taken_i};
        end
    end
    always @(posedge clk_i) begin
        if (launch_w) begin
            f1_pc_r <= next_pc_w;
            f1_ghr_r <= ghr_r;
        end
        if (f2_miss_w) begin
            if (ic_miss_done_i && f2_miss_r) begin
                f2_hit_r <= 1'b1;
                f2_err_r <= ic_miss_err_i;
                f2_data_r <= ic_miss_data_i;
            end
        end else if (f1_go_w) begin
            f2_pc_r <= f1_pc_r;
            f2_mask_r <= {!t0_w, !f1_pc_r[2]};
            f2_hit_r <= ic_hit_i;
            f2_err_r <= f1_pma_err_w;
            f2_cacheable_r <= f1_cacheable_w;
            f2_data_r <= ic_data_i;
            f2_taken_r <= {t1_w, t0_w};
            f2_target_r <= pred_next_w[31:2];
            f2_ctr_r <= {ctr_w[1], ctr_w[0]};
            f2_btb_hit_r <= btb_hit_w;
            f2_ghr_r <= f1_ghr_r;
            f2_ras_r <= {ras_cnt_r, ras_ptr_r, ras_top_w};
            f2_next_r <= pred_next_w;
        end
    end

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
    assign btb_we_w[0] = btb_alloc_w && !bpu_pc_i[2];
    assign btb_we_w[1] = btb_alloc_w && bpu_pc_i[2];
    assign btb_wd_w = {14'b0, bpu_pc_i[20:9], bpu_call_i, bpu_kind_w, bpu_target_i[31:2]};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            btb_valid_r[0] <= 64'b0;
            btb_valid_r[1] <= 64'b0;
        end else begin
            if (btb_alloc_w)
                btb_valid_r[bpu_pc_i[2]][bpu_pc_i[8:3]] <= 1'b1;
            if (btb_clear_w)
                btb_valid_r[bpu_pc_i[2]][bpu_pc_i[8:3]] <= 1'b0;
        end
    end

    // gshare: saturating update of the counter read at fetch, written at the event edge.
    assign bpu_ctr_w = bpu_bp_i[33:32];
    assign bpu_gidx_w = bpu_bp_i[45:34];
    assign gs_wr_w = bpu_valid_i && bpu_cond_i;
    assign gs_wr_idx_w = bpu_gidx_w;
    assign gs_wr_data_w = bpu_taken_i ? (bpu_ctr_w == 2'b11 ? 2'b11 : bpu_ctr_w + 2'd1) :
        (bpu_ctr_w == 2'b00 ? 2'b00 : bpu_ctr_w - 2'd1);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            gs_last_valid_r <= 1'b0;
        else
            gs_last_valid_r <= gs_wr_w && launch_w;
    end
    always @(posedge clk_i) begin
        gs_last_idx_r <= gs_wr_idx_w;
        gs_last_data_r <= gs_wr_data_w;
    end

    // RAS: speculative update in F1; recovery from the mispredicted instruction's snapshot.
    wire [3:0] snap_cnt_w;
    wire [2:0] snap_ptr_w;
    wire [31:0] snap_top_w;
    wire ras_fix_w;
    wire f1_call_w;
    wire f1_ret_w;
    wire [31:0] f1_link_w;
    wire tw_w;
    assign snap_cnt_w = bpu_bp_i[84:81];
    assign snap_ptr_w = bpu_bp_i[80:78];
    assign snap_top_w = bpu_bp_i[77:46];
    assign ras_fix_w = bpu_valid_i && bpu_mispredict_i;
    assign tw_w = t1_w;
    assign f1_call_w = (t0_w || t1_w) && btb_rd_w[tw_w][32];
    assign f1_ret_w = (t0_w || t1_w) && btb_rd_w[tw_w][31:30] == K_RET;
    assign f1_link_w = {f1_pc_r[31:3], tw_w, 2'b00} + 32'd4;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            ras_ptr_r <= 3'd0;
            ras_cnt_r <= 4'd0;
        end else if (ras_fix_w) begin
            if (bpu_ret_i && bpu_call_i) begin
                ras_ptr_r <= snap_cnt_w == 4'd0 ? snap_ptr_w + 3'd1 : snap_ptr_w;
                ras_cnt_r <= snap_cnt_w == 4'd0 ? 4'd1 : snap_cnt_w;
            end else if (bpu_ret_i) begin
                ras_ptr_r <= snap_cnt_w == 4'd0 ? snap_ptr_w : snap_ptr_w - 3'd1;
                ras_cnt_r <= snap_cnt_w == 4'd0 ? 4'd0 : snap_cnt_w - 4'd1;
            end else if (bpu_call_i) begin
                ras_ptr_r <= snap_ptr_w + 3'd1;
                ras_cnt_r <= snap_cnt_w == 4'd8 ? 4'd8 : snap_cnt_w + 4'd1;
            end else begin
                ras_ptr_r <= snap_ptr_w;
                ras_cnt_r <= snap_cnt_w;
            end
        end else if (f1_go_w) begin
            if (f1_ret_w && f1_call_w) begin
                ras_ptr_r <= ras_cnt_r == 4'd0 ? ras_ptr_r + 3'd1 : ras_ptr_r;
                ras_cnt_r <= ras_cnt_r == 4'd0 ? 4'd1 : ras_cnt_r;
            end else if (f1_ret_w) begin
                ras_ptr_r <= ras_cnt_r == 4'd0 ? ras_ptr_r : ras_ptr_r - 3'd1;
                ras_cnt_r <= ras_cnt_r == 4'd0 ? 4'd0 : ras_cnt_r - 4'd1;
            end else if (f1_call_w) begin
                ras_ptr_r <= ras_ptr_r + 3'd1;
                ras_cnt_r <= ras_cnt_r == 4'd8 ? 4'd8 : ras_cnt_r + 4'd1;
            end
        end
    end
    // Stack entries: restore the snapshot top, then the instruction's own push.
    always @(posedge clk_i) begin
        if (ras_fix_w) begin
            if (bpu_call_i && bpu_ret_i && snap_cnt_w != 4'd0)
                ras_r[snap_ptr_w - 3'd1] <= bpu_pc_i + 32'd4;
            else begin
                if (snap_cnt_w != 4'd0)
                    ras_r[snap_ptr_w - 3'd1] <= snap_top_w;
                if (bpu_call_i)
                    ras_r[snap_ptr_w] <= bpu_pc_i + 32'd4;
            end
        end else if (f1_go_w && f1_call_w) begin
            if (f1_ret_w && ras_cnt_r != 4'd0)
                ras_r[ras_ptr_r - 3'd1] <= f1_link_w;
            else
                ras_r[ras_ptr_r] <= f1_link_w;
        end
    end

    // ------------------------------------------------------------------
    // Debug.
    // ------------------------------------------------------------------
    wire [4:0] ib_count_w;
    assign ib_count_w = {fifo_cnt_r, 1'b0} + {4'b0, head_valid_r} + {4'b0, next_valid_r};
    assign debug_o = {sleep_r, 1'b0, f2_miss_w,
        ib_count_w > 5'd7 ? 3'd7 : ib_count_w[2:0], f2_valid_r, f1_valid_r};

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{unused_device_w, f2_hit_r, btb_rd_w[0][58:45], btb_rd_w[1][58:45],
        bpu_pc_i[1:0], bpu_target_i[1:0], f1_ghr_r, bpu_bp_i[30:0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
