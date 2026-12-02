// File: edrv32_cpu3_rob.v
// Spec: cpu-v3-spec 5.3.6, 5.6.1, 5.6.4; design 2026-12-01-cpu3-microarch section 5 and
// 2026-12-02-cpu3-3wide section 5.
// Description: Reorder buffer contents, completion bits, commit of three instructions per
// cycle, the oldest pending recovery, and the walk that restores the map for it. The
// ROB numbers come from rename. Clock domain: clk_sys.
module edrv32_cpu3_rob (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // DP slots, written when dp_fire_i is set; the valid slots have consecutive ROB
    // numbers. unit: 0-2 ALU0-ALU2, 3 memory. The expected completion values go with the
    // instructions to the queues.
    input wire dp_fire_i,
    input wire [2:0] dp_valid_i,
    input wire [2:0] dp_wr_i,
    input wire [14:0] dp_rd_i,
    input wire [23:0] dp_old_i,
    input wire [5:0] dp_unit_i,
    input wire [2:0] dp_store_i,
    input wire [2:0] dp_long_i,
    input wire [2:0] dp_illegal_i,
    input wire [20:0] dp_rob_i,
    input wire [14:0] dp_ftq_i,
    input wire [8:0] dp_pos_i,
    output wire [2:0] dp_exp_o,

    // Completions: ALU0, ALU1, ALU2, load and store. Cancelled instructions never
    // complete.
    input wire [4:0] done_valid_i,
    input wire [29:0] done_rob_i,
    input wire [4:0] done_exp_i,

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
    // walk_o is set, and DP must send its slots to the ROB in the first cycle. grp: the
    // register group of the walked instruction. walk_o holds one register copy per user
    // (PDS card 148: one flop had fanout 213): [0] fetch redirect select, [1] rename,
    // [2] issue queues, [3] execute, [4] LSU and D$.
    output wire [4:0] walk_o,
    output wire [1:0] walk_cnt_o,
    output wire walk0_wr_o,
    output wire [4:0] walk0_rd_o,
    output wire [7:0] walk0_old_o,
    output wire [1:0] walk0_grp_o,
    output wire walk1_wr_o,
    output wire [4:0] walk1_rd_o,
    output wire [7:0] walk1_old_o,
    output wire [1:0] walk1_grp_o,

    // End of the walk. kind: 0 fault, 1 refetch the illegal instruction alone, 2 go to
    // the JAL target in tval. The instruction is at ftq/pos and has long set when it is
    // 32 bits wide; call: it writes x1 or x5. These hold during the walk.
    output wire rec_valid_o,
    output wire [1:0] rec_kind_o,
    output wire [3:0] rec_cause_o,
    output wire [31:0] rec_tval_o,
    output reg [4:0] rec_ftq_o,
    output reg [2:0] rec_pos_o,
    output reg rec_long_o,
    output reg rec_call_o,

    // Commit. The head moves at once; the rest is registered. free_valid_o[k] and
    // free_o[k*8 +: 8]: the old register of the k-th committed instruction.
    output wire [6:0] rob_head_o,
    output reg [1:0] cm_cnt_o,
    output reg [2:0] free_valid_o,
    output reg [23:0] free_o,
    output reg [4:0] head_ftq_o,
    output reg [4:0] sq_commit_o,

    // Occupancy for debug_o.
    output wire [6:0] rob_cnt_o
);
    localparam K_FAULT = 2'd0;
    localparam K_ALONE = 2'd1;
    localparam K_JAL = 2'd2;
    // Entry: {code[2:0], expected, wr, rd[4:0], old[7:0], ftq[4:0], pos[2:0], long, 3'b0}.
    // The code is the completing unit: 0-2 ALU, 3 load, 4 store; for 0-3 it is also the
    // register group.
    localparam EW = 30;
    localparam C_STORE = 3'd4;

    reg [6:0] head_r;
    reg [6:0] tail_r;
    reg [5:0] last0_r;
    reg [5:0] last1_r;
    wire [6:0] tail_next_w;
    reg walk_r;
    (* keep = "true", syn_preserve = 1 *) reg [4:0] walk_cp_r;
    reg first_r;

    // ------------------------------------------------------------------
    // Entries and completion bits. ROB number bits [1:0] pick one of four banks of 16
    // entries, so the three DP slots, the three head entries and the two walk entries
    // are each in different banks. Every unit has one bit per entry that it flips to the
    // expected value on completion, so no entry needs to be cleared.
    // ------------------------------------------------------------------
    wire [8:0] code_w;
    wire [6:0] head1_w;
    wire [6:0] head2_w;
    wire [4*EW-1:0] bank_w;
    wire [3:0] bank_exp_w;
    wire [3:0] done_w;
    genvar g;
    genvar u;
    assign head1_w = head_r + 7'd1;
    assign head2_w = head_r + 7'd2;
    generate
        for (g = 0; g < 3; g = g + 1) begin : g_code
            assign code_w[g*3 +: 3] = dp_store_i[g] ? C_STORE : {1'b0, dp_unit_i[g*2 +: 2]};
            assign dp_exp_o[g] = bank_exp_w[dp_rob_i[g*7 +: 2]];
        end
        for (g = 0; g < 4; g = g + 1) begin : g_bank
            wire [2:0] hit_w;
            wire we_w;
            wire [3:0] wr_addr_w;
            wire [3:0] rd_addr_w;
            wire [2:0] wr_code_w;
            wire [4:0] dp_bits_w;
            wire [4:0] cm_bits_w;
            wire [EW-1:0] wr_w;
            wire [1:0] sel_w;
            assign hit_w[0] = dp_valid_i[0] && dp_rob_i[1:0] == g;
            assign hit_w[1] = dp_valid_i[1] && dp_rob_i[8:7] == g;
            assign hit_w[2] = dp_valid_i[2] && dp_rob_i[15:14] == g;
            assign we_w = dp_fire_i && |hit_w;
            // Slot 0 or 1; slot 2 when neither.
            assign sel_w = {!hit_w[0] && hit_w[1], hit_w[0]};
            assign wr_addr_w = sel_w[0] ? dp_rob_i[5:2] : sel_w[1] ? dp_rob_i[12:9] :
                dp_rob_i[19:16];
            assign wr_code_w = sel_w[0] ? code_w[2:0] : sel_w[1] ? code_w[5:3] :
                code_w[8:6];
            assign bank_exp_w[g] = !dp_bits_w[wr_code_w];
            assign wr_w = sel_w[0] ?
                {code_w[2:0], bank_exp_w[g], dp_wr_i[0], dp_rd_i[4:0], dp_old_i[7:0],
                dp_ftq_i[4:0], dp_pos_i[2:0], dp_long_i[0], 3'b0} : sel_w[1] ?
                {code_w[5:3], bank_exp_w[g], dp_wr_i[1], dp_rd_i[9:5], dp_old_i[15:8],
                dp_ftq_i[9:5], dp_pos_i[5:3], dp_long_i[1], 3'b0} :
                {code_w[8:6], bank_exp_w[g], dp_wr_i[2], dp_rd_i[14:10], dp_old_i[23:16],
                dp_ftq_i[14:10], dp_pos_i[8:6], dp_long_i[2], 3'b0};
            // The bank holds one of the three head entries, or of the two last ones.
            assign rd_addr_w = walk_r ? (last0_r[1:0] == g ? last0_r[5:2] : last1_r[5:2]) :
                head_r[1:0] == g ? head_r[5:2] : head1_w[1:0] == g ? head1_w[5:2] :
                head2_w[5:2];
            for (u = 0; u < 5; u = u + 1) begin : g_ram
                edrv32_ram_cpu3_word6 u_entry (
                    .clk_i(clk_i),
                    .wr_en_i(we_w),
                    .wr_addr_i({1'b0, wr_addr_w}),
                    .wr_data_i(wr_w[u*6 +: 6]),
                    .rd_addr_i({1'b0, rd_addr_w}),
                    .rd_data_o(bank_w[g*EW+u*6 +: 6])
                );
            end
            for (u = 0; u < 5; u = u + 1) begin : g_done
                wire [5:0] rob_w;
                wire done_we_w;
                assign rob_w = done_rob_i[u*6 +: 6];
                assign done_we_w = done_valid_i[u] && rob_w[1:0] == g;
                edrv32_ram_cpu3_flag u_dp (
                    .clk_i(clk_i),
                    .wr_en_i(done_we_w),
                    .wr_addr_i({1'b0, rob_w[5:2]}),
                    .wr_data_i(done_exp_i[u]),
                    .rd_addr_i({1'b0, wr_addr_w}),
                    .rd_data_o(dp_bits_w[u])
                );
                edrv32_ram_cpu3_flag u_cm (
                    .clk_i(clk_i),
                    .wr_en_i(done_we_w),
                    .wr_addr_i({1'b0, rob_w[5:2]}),
                    .wr_data_i(done_exp_i[u]),
                    .rd_addr_i({1'b0, rd_addr_w}),
                    .rd_data_o(cm_bits_w[u])
                );
            end
            assign done_w[g] = cm_bits_w[bank_w[g*EW+27 +: 3]] == bank_w[g*EW+26];
        end
    endgenerate

    // Entries in age order: the head (or the last instruction during a walk) first.
    function [EW-1:0] entry;
        input [1:0] bank_i;
        input [4*EW-1:0] banks_i;
        case (bank_i)
            2'd0: entry = banks_i[0 +: EW];
            2'd1: entry = banks_i[EW +: EW];
            2'd2: entry = banks_i[2*EW +: EW];
            default: entry = banks_i[3*EW +: EW];
        endcase
    endfunction
    wire [1:0] e0_bank_w;
    wire [1:0] e1_bank_w;
    wire [EW-1:0] e0_w;
    wire [EW-1:0] e1_w;
    wire [EW-1:0] e2_w;
    assign e0_bank_w = walk_r ? last0_r[1:0] : head_r[1:0];
    assign e1_bank_w = walk_r ? last1_r[1:0] : head1_w[1:0];
    assign e0_w = entry(e0_bank_w, bank_w);
    assign e1_w = entry(e1_bank_w, bank_w);
    assign e2_w = entry(head2_w[1:0], bank_w);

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
    wire [2:0] dp_bad_w;
    wire [6:0] dp_bad_rob_w;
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
    assign dp_bad_w = dp_valid_i & dp_illegal_i;
    assign dp_bad_rob_w = dp_bad_w[0] ? dp_rob_i[6:0] : dp_bad_w[1] ? dp_rob_i[13:7] :
        dp_rob_i[20:14];
    assign dp_win_w = dp_fire_i && !redir_valid_i && !rec_live_w && !jal_valid_i &&
        !flt_live_w && |dp_bad_w;

    always @(posedge clk_i) begin
        if (!walk_r) begin
            if (jal_win_w || flt_win_w || dp_win_w)
                rec_rob_r <= flt_win_w ? flt_rob_i : jal_win_w ? jal_rob_i : dp_bad_rob_w;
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
    wire hit2_w;
    wire some_w;
    wire done0_w;
    wire done1_w;
    wire done2_w;
    wire cm0_w;
    wire cm1_w;
    wire cm2_w;
    wire start_w;
    wire end_w;
    assign hit0_w = rec_r && rec_rob_r == head_r;
    assign hit1_w = rec_r && rec_rob_r == head1_w;
    assign hit2_w = rec_r && rec_rob_r == head2_w;
    assign some_w = head_r != tail_r && !walk_r;
    assign done0_w = done_w[head_r[1:0]];
    assign done1_w = done_w[head1_w[1:0]];
    assign done2_w = done_w[head2_w[1:0]];
    assign cm0_w = some_w && done0_w && (!hit0_w || rec_kind_r == K_JAL);
    assign cm1_w = cm0_w && head1_w != tail_r && done1_w && !hit0_w && !hit1_w;
    assign cm2_w = cm1_w && head2_w != tail_r && done2_w && !hit2_w;
    // Number of instructions committed in this cycle.
    wire [1:0] cm_n_w;
    assign cm_n_w = {cm1_w, (cm0_w && !cm1_w) || cm2_w};
    assign start_w = some_w && hit0_w && (rec_kind_r != K_JAL || done0_w);
    assign rob_head_o = head_r;
    assign rob_cnt_o = tail_r - head_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            head_r <= 7'd0;
            cm_cnt_o <= 2'd0;
            free_valid_o <= 3'b000;
            head_ftq_o <= 5'd0;
            sq_commit_o <= 5'd0;
        end else begin
            head_r <= head_r + {5'b0, cm_n_w};
            cm_cnt_o <= cm_n_w;
            free_valid_o <= {cm2_w && e2_w[25], cm1_w && e1_w[25], cm0_w && e0_w[25]};
            if (cm0_w)
                head_ftq_o <= cm2_w ? e2_w[11:7] : cm1_w ? e1_w[11:7] : e0_w[11:7];
            sq_commit_o <= sq_commit_o + {4'b0, cm0_w && e0_w[29:27] == C_STORE} +
                {4'b0, cm1_w && e1_w[29:27] == C_STORE} +
                {4'b0, cm2_w && e2_w[29:27] == C_STORE};
        end
    end
    always @(posedge clk_i) begin
        free_o <= {e2_w[19:12], e1_w[19:12], e0_w[19:12]};
        if (!walk_r) begin
            rec_ftq_o <= e0_w[11:7];
            rec_pos_o <= e0_w[6:4];
            rec_long_o <= e0_w[3];
            rec_call_o <= e0_w[25] && (e0_w[24:20] == 5'd1 || e0_w[24:20] == 5'd5);
        end
    end

    // ------------------------------------------------------------------
    // Recovery walk, two entries per cycle. The first cycle only lets DP write its
    // instructions.
    // ------------------------------------------------------------------
    wire walk_some_w;
    assign walk_some_w = walk_r && !first_r && head_r != tail_r;
    assign end_w = walk_r && !first_r && head_r == tail_r;
    assign walk_o = walk_cp_r;
    assign walk_cnt_o = {walk_some_w && head1_w != tail_r,
        walk_some_w && head1_w == tail_r};
    assign walk0_wr_o = walk_some_w && e0_w[25];
    assign walk0_rd_o = e0_w[24:20];
    assign walk0_old_o = e0_w[19:12];
    assign walk0_grp_o = e0_w[28:27];
    assign walk1_wr_o = walk_cnt_o[1] && e1_w[25];
    assign walk1_rd_o = e1_w[24:20];
    assign walk1_old_o = e1_w[19:12];
    assign walk1_grp_o = e1_w[28:27];
    assign rec_valid_o = end_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            tail_r <= 7'd0;
            walk_r <= 1'b0;
            walk_cp_r <= 5'b00000;
            first_r <= 1'b0;
            rec_r <= 1'b0;
        end else begin
            walk_r <= walk_r ? !end_w : start_w;
            walk_cp_r <= {5{walk_r ? !end_w : start_w}};
            first_r <= start_w;
            rec_r <= walk_r ? !end_w && rec_r :
                rec_live_w || jal_win_w || flt_win_w || dp_win_w;
            tail_r <= tail_next_w;
        end
    end
    // The youngest valid DP slot ends the group: slots are filled in order.
    assign tail_next_w = dp_fire_i && |dp_valid_i && !redir_valid_i ?
        (dp_valid_i[2] ? dp_rob_i[20:14] : dp_valid_i[1] ? dp_rob_i[13:7] :
        dp_rob_i[6:0]) + 7'd1 :
        redir_valid_i ? redir_rob_i + 7'd1 : tail_r - {5'b0, walk_cnt_o};
    always @(posedge clk_i) begin
        last0_r <= tail_next_w[5:0] - 6'd1;
        last1_r <= tail_next_w[5:0] - 6'd2;
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{e0_w[29], e0_w[2:0], e1_w[29], e1_w[26], e1_w[6:0], e2_w[29:26],
        e2_w[24:20], e2_w[6:0], e0_w[26], rec_redir_w[5:0], flt_redir_w[5:0],
        jal_rec_w[5:0], flt_rec_w[5:0], flt_jal_w[5:0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
