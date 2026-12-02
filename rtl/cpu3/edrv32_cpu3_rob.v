// File: edrv32_cpu3_rob.v
// Spec: cpu-v3-spec 5.3.6, 5.6.1, 5.6.4; design 2026-12-01-cpu3-microarch section 5.
// Description: Reorder buffer contents, completion bits, commit of two instructions per
// cycle, the oldest pending recovery, and the walk that restores the map for it. The
// ROB numbers come from rename. Clock domain: clk_sys.
module edrv32_cpu3_rob (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // DP slots, written when dp_fire_i is set. unit: 0 ALU0, 1 ALU1, 2 memory. The
    // expected completion values go with the instructions to the queues.
    input wire dp_fire_i,
    input wire dp_a_valid_i,
    input wire dp_a_wr_i,
    input wire [4:0] dp_a_rd_i,
    input wire [6:0] dp_a_old_i,
    input wire [1:0] dp_a_unit_i,
    input wire dp_a_store_i,
    input wire dp_a_long_i,
    input wire dp_a_illegal_i,
    input wire [6:0] dp_a_rob_i,
    input wire [4:0] dp_a_ftq_i,
    input wire [1:0] dp_a_pos_i,
    input wire dp_b_valid_i,
    input wire dp_b_wr_i,
    input wire [4:0] dp_b_rd_i,
    input wire [6:0] dp_b_old_i,
    input wire [1:0] dp_b_unit_i,
    input wire dp_b_store_i,
    input wire dp_b_long_i,
    input wire dp_b_illegal_i,
    input wire [6:0] dp_b_rob_i,
    input wire [4:0] dp_b_ftq_i,
    input wire [1:0] dp_b_pos_i,
    output wire dp_a_exp_o,
    output wire dp_b_exp_o,

    // Completions: ALU0, ALU1, load and store. Cancelled instructions never complete.
    input wire [3:0] done_valid_i,
    input wire [5:0] done0_rob_i,
    input wire [5:0] done1_rob_i,
    input wire [5:0] done2_rob_i,
    input wire [5:0] done3_rob_i,
    input wire [3:0] done_exp_i,
    // A load in confirm that completes, from registers only: at the head nothing older
    // can redirect, so it commits in the same cycle (store: done_valid_i[3]).
    input wire done2_head_i,

    // Registered mispredict.
    input wire redir_valid_i,
    input wire [6:0] redir_rob_i,

    // Recovery requests: a JAL with a wrong predicted target, registered after EX, and
    // a load or store fault, which never completes.
    input wire jal_valid_i,
    input wire [6:0] jal_rob_i,
    input wire [31:1] jal_target_i,
    input wire flt_valid_i,
    input wire [6:0] flt_rob_i,
    input wire [3:0] flt_cause_i,
    input wire [31:0] flt_addr_i,

    // Walk for rename, youngest first. All queues and pipelines are cancelled while
    // walk_o is set, and DP must send its slots to the ROB in the first cycle.
    output wire walk_o,
    output wire [1:0] walk_cnt_o,
    output wire walk0_wr_o,
    output wire [4:0] walk0_rd_o,
    output wire [6:0] walk0_old_o,
    output wire [1:0] walk0_grp_o,
    output wire walk1_wr_o,
    output wire [4:0] walk1_rd_o,
    output wire [6:0] walk1_old_o,
    output wire [1:0] walk1_grp_o,

    // End of the walk. kind: 0 fault, 1 refetch the illegal instruction alone, 2 go to
    // the JAL target in tval. The instruction is at ftq/pos and has long set when it is
    // 32 bits wide; call: it writes x1 or x5. These hold during the walk.
    output wire rec_valid_o,
    output wire [1:0] rec_kind_o,
    output wire [3:0] rec_cause_o,
    output wire [31:0] rec_tval_o,
    output reg [4:0] rec_ftq_o,
    output reg [1:0] rec_pos_o,
    output reg rec_long_o,
    output reg rec_call_o,

    // Commit. The head moves at once; the rest is registered.
    output wire [6:0] rob_head_o,
    output reg [1:0] cm_cnt_o,
    output reg free0_valid_o,
    output reg [6:0] free0_o,
    output reg free1_valid_o,
    output reg [6:0] free1_o,
    output reg [4:0] head_ftq_o,
    output reg [4:0] sq_commit_o,

    // Occupancy for debug_o.
    output wire [6:0] rob_cnt_o
);
    localparam K_FAULT = 2'd0;
    localparam K_ALONE = 2'd1;
    localparam K_JAL = 2'd2;
    // Entry: {unit code, expected, wr, rd, old, ftq, pos, long}. The unit code is 3 for a
    // store; otherwise it is also the register group.
    localparam EW = 24;

    reg [6:0] head_r;
    reg [6:0] tail_r;
    reg [5:0] last0_r;
    reg [5:1] last1_r;
    wire [6:0] tail_next_w;
    reg walk_r;
    reg first_r;

    // ------------------------------------------------------------------
    // Entries and completion bits. Even and odd ROB numbers are in separate banks. Every
    // unit has one bit per entry that it flips to the expected value on completion, so
    // no entry needs to be cleared.
    // ------------------------------------------------------------------
    wire [1:0] a_code_w;
    wire [1:0] b_code_w;
    wire [1:0] bank_a_w;
    wire [1:0] bank_we_w;
    wire [1:0] bank_exp_w;
    wire [6:0] head1_w;
    wire [5:0] last0_w;
    wire [5:1] last1_w;
    wire [2*EW-1:0] entry_w;
    wire [1:0] done_w;
    genvar g;
    genvar u;
    assign a_code_w = dp_a_store_i ? 2'd3 : dp_a_unit_i;
    assign b_code_w = dp_b_store_i ? 2'd3 : dp_b_unit_i;
    assign head1_w = head_r + 7'd1;
    // Walk read addresses, kept as registers: tail - 1, and the bank address of tail - 2.
    assign last0_w = last0_r;
    assign last1_w = last1_r;
    assign dp_a_exp_o = bank_exp_w[dp_a_rob_i[0]];
    assign dp_b_exp_o = bank_exp_w[dp_b_rob_i[0]];
    generate
        for (g = 0; g < 2; g = g + 1) begin : g_bank
            wire [4:0] wr_addr_w;
            wire [4:0] rd_addr_w;
            wire [1:0] wr_code_w;
            wire [3:0] dp_bits_w;
            wire [3:0] cm_bits_w;
            wire [EW-1:0] wr_w;
            assign bank_a_w[g] = dp_a_valid_i && dp_a_rob_i[0] == g;
            assign bank_we_w[g] = dp_fire_i &&
                (bank_a_w[g] || (dp_b_valid_i && dp_b_rob_i[0] == g));
            assign wr_addr_w = bank_a_w[g] ? dp_a_rob_i[5:1] : dp_b_rob_i[5:1];
            assign wr_code_w = bank_a_w[g] ? a_code_w : b_code_w;
            assign bank_exp_w[g] = !dp_bits_w[wr_code_w];
            assign wr_w = {wr_code_w, bank_exp_w[g], bank_a_w[g] ?
                {dp_a_wr_i, dp_a_rd_i, dp_a_old_i, dp_a_ftq_i, dp_a_pos_i, dp_a_long_i} :
                {dp_b_wr_i, dp_b_rd_i, dp_b_old_i, dp_b_ftq_i, dp_b_pos_i, dp_b_long_i}};
            // The bank holds one of the two head entries, or of the two last ones.
            assign rd_addr_w = walk_r ? (last0_w[0] == g ? last0_w[5:1] : last1_w) :
                head_r[0] == g ? head_r[5:1] : head1_w[5:1];
            for (u = 0; u < 4; u = u + 1) begin : g_ram
                edrv32_ram_cpu3_word6 u_entry (
                    .clk_i(clk_i),
                    .wr_en_i(bank_we_w[g]),
                    .wr_addr_i(wr_addr_w),
                    .wr_data_i(wr_w[u*6 +: 6]),
                    .rd_addr_i(rd_addr_w),
                    .rd_data_o(entry_w[g*EW+u*6 +: 6])
                );
            end
            for (u = 0; u < 4; u = u + 1) begin : g_done
                wire [5:0] rob_w;
                wire we_w;
                assign rob_w = u == 0 ? done0_rob_i : u == 1 ? done1_rob_i :
                    u == 2 ? done2_rob_i : done3_rob_i;
                assign we_w = done_valid_i[u] && rob_w[0] == g;
                edrv32_ram_cpu3_flag u_dp (
                    .clk_i(clk_i),
                    .wr_en_i(we_w),
                    .wr_addr_i(rob_w[5:1]),
                    .wr_data_i(done_exp_i[u]),
                    .rd_addr_i(wr_addr_w),
                    .rd_data_o(dp_bits_w[u])
                );
                edrv32_ram_cpu3_flag u_cm (
                    .clk_i(clk_i),
                    .wr_en_i(we_w),
                    .wr_addr_i(rob_w[5:1]),
                    .wr_data_i(done_exp_i[u]),
                    .rd_addr_i(rd_addr_w),
                    .rd_data_o(cm_bits_w[u])
                );
            end
            assign done_w[g] = cm_bits_w[entry_w[g*EW+EW-2 +: 2]] == entry_w[g*EW+EW-3];
        end
    endgenerate

    // The first entry is the head, or the last instruction during a walk.
    wire swap_w;
    wire [EW-1:0] e0_w;
    wire [EW-1:0] e1_w;
    assign swap_w = walk_r ? last0_w[0] : head_r[0];
    assign e0_w = swap_w ? entry_w[EW +: EW] : entry_w[0 +: EW];
    assign e1_w = swap_w ? entry_w[0 +: EW] : entry_w[EW +: EW];

    // ------------------------------------------------------------------
    // Oldest pending recovery. An instruction in DP is younger than everything that can
    // report a fault, so it is recorded only when nothing else is pending.
    // ------------------------------------------------------------------
    reg rec_r;
    reg [6:0] rec_rob_r;
    reg [1:0] rec_kind_r;
    reg [3:0] rec_cause_r;
    reg [31:0] rec_tval_r;
    wire [6:0] rec_redir_w;
    wire [6:0] flt_redir_w;
    wire [6:0] jal_rec_w;
    wire [6:0] flt_rec_w;
    wire [6:0] flt_jal_w;
    wire rec_live_w;
    wire flt_live_w;
    wire jal_win_w;
    wire flt_win_w;
    wire dp_win_w;
    // Bit 6 of a difference is set when the first number is older.
    assign rec_redir_w = redir_rob_i - rec_rob_r;
    assign flt_redir_w = redir_rob_i - flt_rob_i;
    assign jal_rec_w = jal_rob_i - rec_rob_r;
    assign flt_rec_w = flt_rob_i - rec_rob_r;
    assign flt_jal_w = flt_rob_i - jal_rob_i;
    assign rec_live_w = rec_r && !(redir_valid_i && rec_redir_w[6]);
    assign flt_live_w = flt_valid_i && !(redir_valid_i && flt_redir_w[6]);
    // ALU0 runs both, so a JAL is never reported together with a mispredict.
    assign jal_win_w = jal_valid_i && !(rec_live_w && !jal_rec_w[6]) &&
        !(flt_live_w && flt_jal_w[6]);
    assign flt_win_w = flt_live_w && !(rec_live_w && !flt_rec_w[6]) &&
        !(jal_valid_i && !flt_jal_w[6]);
    assign dp_win_w = dp_fire_i && !redir_valid_i && !rec_live_w && !jal_valid_i &&
        !flt_live_w && ((dp_a_valid_i && dp_a_illegal_i) || (dp_b_valid_i && dp_b_illegal_i));

    always @(posedge clk_i) begin
        if (!walk_r) begin
            if (jal_win_w || flt_win_w || dp_win_w)
                rec_rob_r <= flt_win_w ? flt_rob_i : jal_win_w ? jal_rob_i :
                    dp_a_valid_i && dp_a_illegal_i ? dp_a_rob_i : dp_b_rob_i;
            if (jal_win_w || flt_win_w || dp_win_w)
                rec_kind_r <= flt_win_w ? K_FAULT : jal_win_w ? K_JAL : K_ALONE;
            if (jal_win_w || flt_win_w)
                rec_tval_r <= flt_win_w ? flt_addr_i : {jal_target_i, 1'b0};
            if (flt_win_w)
                rec_cause_r <= flt_cause_i;
        end
    end
    assign rec_kind_o = rec_kind_r;
    assign rec_cause_o = rec_cause_r;
    assign rec_tval_o = rec_tval_r;

    // ------------------------------------------------------------------
    // Commit. The instruction of a recovery stops the commit; a JAL commits alone first.
    // ------------------------------------------------------------------
    wire hit0_w;
    wire hit1_w;
    wire some_w;
    wire done0_w;
    wire done1_w;
    wire cm0_w;
    wire cm1_w;
    wire start_w;
    wire end_w;
    assign hit0_w = rec_r && rec_rob_r == head_r;
    assign hit1_w = rec_r && rec_rob_r == head1_w;
    assign some_w = head_r != tail_r && !walk_r;
    // A load or store completing in this cycle commits without waiting for its bit.
    wire byp0_w;
    wire byp1_w;
    assign byp0_w = (done2_head_i && done2_rob_i == head_r[5:0]) ||
        (done_valid_i[3] && done3_rob_i == head_r[5:0]);
    assign byp1_w = (done2_head_i && done2_rob_i == head1_w[5:0]) ||
        (done_valid_i[3] && done3_rob_i == head1_w[5:0]);
    assign done0_w = (head_r[0] ? done_w[1] : done_w[0]) || byp0_w;
    assign done1_w = (head_r[0] ? done_w[0] : done_w[1]) || byp1_w;
    assign cm0_w = some_w && done0_w && (!hit0_w || rec_kind_r == K_JAL);
    assign cm1_w = cm0_w && head1_w != tail_r && done1_w && !hit0_w && !hit1_w;
    assign start_w = some_w && hit0_w && (rec_kind_r != K_JAL || done0_w);
    assign rob_head_o = head_r;
    assign rob_cnt_o = tail_r - head_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            head_r <= 7'd0;
            cm_cnt_o <= 2'd0;
            free0_valid_o <= 1'b0;
            free1_valid_o <= 1'b0;
            head_ftq_o <= 5'd0;
            sq_commit_o <= 5'd0;
        end else begin
            head_r <= cm1_w ? head_r + 7'd2 : cm0_w ? head1_w : head_r;
            cm_cnt_o <= {cm1_w, cm0_w && !cm1_w};
            free0_valid_o <= cm0_w && e0_w[20];
            free1_valid_o <= cm1_w && e1_w[20];
            if (cm0_w)
                head_ftq_o <= cm1_w ? e1_w[7:3] : e0_w[7:3];
            sq_commit_o <= sq_commit_o + {4'b0, cm0_w && e0_w[23:22] == 2'd3} +
                {4'b0, cm1_w && e1_w[23:22] == 2'd3};
        end
    end
    always @(posedge clk_i) begin
        free0_o <= e0_w[14:8];
        free1_o <= e1_w[14:8];
        if (!walk_r) begin
            rec_ftq_o <= e0_w[7:3];
            rec_pos_o <= e0_w[2:1];
            rec_long_o <= e0_w[0];
            rec_call_o <= e0_w[20] && (e0_w[19:15] == 5'd1 || e0_w[19:15] == 5'd5);
        end
    end

    // ------------------------------------------------------------------
    // Recovery walk. The first cycle only lets DP write its instructions.
    // ------------------------------------------------------------------
    wire walk_some_w;
    assign walk_some_w = walk_r && !first_r && head_r != tail_r;
    assign end_w = walk_r && !first_r && head_r == tail_r;
    assign walk_o = walk_r;
    assign walk_cnt_o = {walk_some_w && head1_w != tail_r,
        walk_some_w && head1_w == tail_r};
    assign walk0_wr_o = walk_some_w && e0_w[20];
    assign walk0_rd_o = e0_w[19:15];
    assign walk0_old_o = e0_w[14:8];
    assign walk0_grp_o = e0_w[23:22];
    assign walk1_wr_o = walk_cnt_o[1] && e1_w[20];
    assign walk1_rd_o = e1_w[19:15];
    assign walk1_old_o = e1_w[14:8];
    assign walk1_grp_o = e1_w[23:22];
    assign rec_valid_o = end_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            tail_r <= 7'd0;
            walk_r <= 1'b0;
            first_r <= 1'b0;
            rec_r <= 1'b0;
        end else begin
            walk_r <= walk_r ? !end_w : start_w;
            first_r <= start_w;
            rec_r <= walk_r ? !end_w && rec_r :
                rec_live_w || jal_win_w || flt_win_w || dp_win_w;
            tail_r <= tail_next_w;
        end
    end
    assign tail_next_w = dp_fire_i && (dp_a_valid_i || dp_b_valid_i) && !redir_valid_i ?
        (dp_b_valid_i ? dp_b_rob_i : dp_a_rob_i) + 7'd1 :
        redir_valid_i ? redir_rob_i + 7'd1 : tail_r - {5'b0, walk_cnt_o};
    wire [5:0] last1_next_w;
    assign last1_next_w = tail_next_w[5:0] - 6'd2;
    always @(posedge clk_i) begin
        last0_r <= tail_next_w[5:0] - 6'd1;
        last1_r <= last1_next_w[5:1];
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{last1_next_w[0], e0_w[21], e1_w[21], e1_w[2:0], rec_redir_w[5:0],
        flt_redir_w[5:0], jal_rec_w[5:0], flt_rec_w[5:0], flt_jal_w[5:0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
