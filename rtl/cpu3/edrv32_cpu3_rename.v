// File: edrv32_cpu3_rename.v
// Spec: cpu-v3-spec 5.2.5, 5.2.6, 5.3.2-5.3.6, 5.4.6; design 2026-12-01-cpu3-microarch
// sections 5, 6 and 8, and 2026-12-02-cpu3-3wide section 4.
// Description: RN stage and the RN to DP registers. Decodes and renames up to three
// instructions, binds them to an ALU, and allocates ROB, store queue and checkpoint
// entries. Finds wrong predictions that need no execution. Owns the map table, the free
// lists, the checkpoints and the ROB and store queue tails. Clock domain: clk_sys.
module edrv32_cpu3_rename (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Instructions from align, described there. Slot k uses bit k of the valid and
    // class fields k*4 +: 4: {jalr, jal, branch, 32-bit}. serial, taken, bad, err and the
    // PC belong to slot A only.
    input wire [2:0] s_valid_i,
    input wire [95:0] s_instr_i,
    input wire [14:0] s_ftq_i,
    input wire [8:0] s_pos_i,
    input wire [11:0] s_class_i,
    input wire [31:1] a_pc_i,
    input wire a_serial_i,
    input wire a_taken_i,
    input wire a_bad_i,
    input wire a_err_i,
    output wire [2:0] s_take_o,

    // Serial control. hold_i: an interrupt waits. ser_valid_o: slot A must be handled
    // alone and the ROB is empty; ser_illegal_o is its decode, one cycle later.
    // ser_go_i renames slot A, ser_drop_i removes it. solo_set_i comes with the
    // refetch of an illegal instruction.
    input wire hold_i,
    output wire ser_valid_o,
    output wire ser_illegal_o,
    input wire ser_go_i,
    input wire ser_drop_i,
    input wire solo_set_i,

    // Prediction fix, held until fix_take_i: a false BTB hit (fix_bad_o) is cleared and
    // refetched; otherwise a JAL without a taken prediction.
    output wire fix_valid_o,
    output wire fix_bad_o,
    output wire fix_call_o,
    output wire [31:1] fix_pc_o,
    output wire [4:0] fix_ftq_o,
    output wire [2:0] fix_pos_o,
    input wire fix_take_i,

    // Registered mispredict: restore the checkpoint of the branch and drop everything
    // younger. ck_done_i: a branch or JALR left EX and no longer needs its checkpoint.
    input wire redir_valid_i,
    input wire [6:0] redir_rob_i,
    input wire [4:0] redir_ck_i,
    input wire ck_done_i,
    input wire [3:0] ck_done_id_i,

    // ROB walk, youngest instruction first. walk_i stays high for the whole recovery.
    // walk0_wr_i and walk1_wr_i: the instruction has a destination; grp: its group.
    input wire walk_i,
    input wire [1:0] walk_cnt_i,
    input wire walk0_wr_i,
    input wire [4:0] walk0_rd_i,
    input wire [7:0] walk0_old_i,
    input wire [1:0] walk0_grp_i,
    input wire walk1_wr_i,
    input wire [4:0] walk1_rd_i,
    input wire [7:0] walk1_old_i,
    input wire [1:0] walk1_grp_i,

    // Commit: registers to free, ROB head, store queue commit pointer and head.
    input wire [2:0] free_valid_i,
    input wire [23:0] free_i,
    input wire [6:0] rob_head_i,
    input wire [4:0] sq_commit_i,
    input wire [4:0] sq_head_i,
    // Store queue tail; it moves back on a cancel, which ends the cancelled entries.
    output wire [4:0] sq_tail_o,

    // After reset, marks load register init_reg_o as not busy (all 64 are covered).
    output wire init_o,
    output wire [5:0] init_reg_o,

    // Unissued entries of ALU0, ALU1 and ALU2 in the integer queue, saturated at 7.
    input wire [8:0] iq_wait_i,

    // DP registers; all slots leave together when dp_ready_i is set. Per slot k: valid,
    // expanded instr, wr, rd, pd and old (previous register of rd) used when wr is set,
    // sources ps used when their ps_v bit is set. ps*_o already take the new register of
    // an older slot of the group; ps*_map_o are the map table values and dep_o tells
    // which sources come from an older slot. unit: 0-2 ALU0-ALU2, 3 memory.
    // class: {jalr, jal, branch, 32-bit}.
    input wire dp_ready_i,
    output reg [2:0] dp_valid_o,
    output reg [95:0] dp_instr_o,
    output reg [2:0] dp_wr_o,
    output reg [14:0] dp_rd_o,
    output reg [23:0] dp_pd_o,
    output wire [23:0] dp_old_o,
    output wire [23:0] dp_ps1_o,
    output wire [23:0] dp_ps2_o,
    output wire [23:0] dp_ps1_map_o,
    output wire [23:0] dp_ps2_map_o,
    output reg [5:0] dp_ps_v_o,
    output wire [5:0] dp_dep_o,
    output reg [5:0] dp_unit_o,
    output reg [2:0] dp_store_o,
    output reg [2:0] dp_three_o,
    output reg [2:0] dp_long_o,
    output reg [2:0] dp_illegal_o,
    output reg [11:0] dp_class_o,
    output reg [20:0] dp_rob_o,
    output reg [14:0] dp_sq_o,
    output reg [14:0] dp_ftq_o,
    output reg [8:0] dp_pos_o,
    // Checkpoint of the only branch or JALR in DP.
    output reg [4:0] dp_ck_o
);
    // Physical register {group[1:0], index[5:0]}: groups 0-2 are ALU0-ALU2 with 32
    // registers (index[5] = 0), group 3 holds the 64 load registers. After reset x1-x31
    // are load registers 33-63; the init counter puts the other 129 in the free lists
    // (counts 0-95 for the ALU groups, then 128-160 for load registers 0-32).
    localparam INIT_END = 8'd161;
    localparam [1:0] G_LOAD = 2'd3;

    // ------------------------------------------------------------------
    // Decode.
    // ------------------------------------------------------------------
    wire [95:0] exp_w;
    wire [14:0] rd_w;
    wire [14:0] rs1_w;
    wire [14:0] rs2_w;
    wire [2:0] rd_v_w;
    wire [2:0] rs1_v_w;
    wire [2:0] rs2_v_w;
    wire [2:0] load_w;
    wire [2:0] store_w;
    wire [2:0] alu0_w;
    wire [2:0] alu1_w;
    wire [2:0] three_w;
    wire [2:0] long_w;
    wire [2:0] illegal_w;
    genvar g;
    genvar k;
    generate
        for (k = 0; k < 3; k = k + 1) begin : g_dec
            edrv32_cpu3_decode u_dec (
                .instr_i(s_instr_i[k*32 +: 32]),
                .class_i(s_class_i[k*4 +: 4]),
                .instr_o(exp_w[k*32 +: 32]),
                .rd_o(rd_w[k*5 +: 5]),
                .rs1_o(rs1_w[k*5 +: 5]),
                .rs2_o(rs2_w[k*5 +: 5]),
                .rd_v_o(rd_v_w[k]),
                .rs1_v_o(rs1_v_w[k]),
                .rs2_v_o(rs2_v_w[k]),
                .load_o(load_w[k]),
                .store_o(store_w[k]),
                .alu0_o(alu0_w[k]),
                .alu1_o(alu1_w[k]),
                .three_o(three_w[k]),
                .long_o(long_w[k]),
                .illegal_o(illegal_w[k])
            );
        end
    endgenerate

    // Classes from the predecode and the opcode, ready before the decode. A load or store
    // opcode is exact for every legal encoding (RV32 and RV32C).
    wire [2:0] ck_w;
    wire [2:0] jump_w;
    wire [2:0] mem_op_w;
    generate
        for (k = 0; k < 3; k = k + 1) begin : g_cls
            wire [31:0] i_w;
            assign i_w = s_instr_i[k*32 +: 32];
            /* verilator lint_off UNUSEDSIGNAL */
            wire unused_i_w = ^{i_w[31:15], i_w[12:7], i_w[5], i_w[1]};
            /* verilator lint_on UNUSEDSIGNAL */
            assign ck_w[k] = s_class_i[k*4+1] || s_class_i[k*4+3];
            assign jump_w[k] = s_class_i[k*4+1 +: 3] != 3'd0;
            assign mem_op_w[k] = s_class_i[k*4] ? !i_w[6] && i_w[4:2] == 3'd0 :
                !i_w[0] && i_w[14:13] == 2'b10;
        end
    endgenerate

    // ------------------------------------------------------------------
    // Accept. Space is checked without the decode: a slot needs a free register in
    // every group, and three ROB and three store queue entries must be free.
    // ------------------------------------------------------------------
    reg [6:0] rob_tail_r;
    reg [4:0] sq_tail_r;
    assign sq_tail_o = sq_tail_r;
    reg [4:0] ck_head_r;
    reg [4:0] ck_tail_r;
    wire [15:0] ck_done_w;
    reg solo_r;
    reg block_r;
    reg room_r;
    reg illegal_r;
    reg fix_add_r;
    reg fix_valid_r;
    wire [6:0] rob_cnt_w;
    wire [4:0] sq_cnt_w;
    wire rob_empty_w;
    wire ck_full_w;
    wire [2:0] free_ok_w;
    wire fix_busy_w;
    wire space_w;
    wire a_bad_w;
    wire a_ser_w;
    wire a_jal_fix_w;
    wire a_go_w;
    wire b_go_w;
    wire c_go_w;
    wire [2:0] go_w;
    wire bad_fix_w;
    wire fix_start_w;
    assign rob_cnt_w = rob_tail_r - rob_head_i;
    assign sq_cnt_w = sq_tail_r - sq_head_i;
    assign rob_empty_w = rob_tail_r == rob_head_i;
    assign ck_full_w = ck_tail_r == {!ck_head_r[4], ck_head_r[3:0]};
    assign fix_busy_w = fix_add_r || fix_valid_r;
    // ROB and store queue room, registered: one cycle adds at most three entries, so the
    // counts of the previous cycle leave room for this cycle's three.
    assign space_w = room_r && free_ok_w[0] && !block_r &&
        !fix_busy_w && !walk_i && dp_ready_i;

    // spec 5.2.5: the predicted position is not the end of a control transfer.
    assign a_bad_w = !a_err_i && (a_bad_i || (a_taken_i && s_class_i[3:1] == 3'd0));
    // spec 5.4.6, 5.6.3: wait for an empty ROB.
    assign a_ser_w = a_err_i || a_serial_i || solo_r || hold_i;
    assign a_jal_fix_w = s_class_i[2] && !a_taken_i;
    // The slot chain leaves out space_w, which is ANDed last: dp_ready_i (from the issue
    // queue) and walk_i arrive late, and every slot needs space anyway.
    wire a_take_w;
    wire b_take_w;
    wire c_take_w;
    assign a_take_w = s_valid_i[0] && !a_bad_w && (!a_ser_w || ser_go_i) &&
        !(ck_w[0] && ck_full_w);
    // A later slot alone is the first instruction, so one free register per group is
    // enough. spec 5.3.4: at most two memory instructions, one checkpoint.
    assign b_take_w = s_valid_i[1] && !(ck_w[1] && ck_full_w) &&
        (!s_valid_i[0] || (a_take_w && free_ok_w[1] && !a_ser_w && !a_jal_fix_w &&
        !(ck_w[0] && ck_w[1])));
    assign c_take_w = s_valid_i[2] && !(ck_w[2] && ck_full_w) &&
        (!s_valid_i[1] || (b_take_w && (!s_valid_i[0] ? free_ok_w[1] :
        free_ok_w[2] && !(mem_op_w[0] && mem_op_w[1] && mem_op_w[2]) &&
        !(ck_w[2] && ck_w[0])) && !(ck_w[2] && ck_w[1])));
    assign a_go_w = a_take_w && space_w;
    assign b_go_w = b_take_w && space_w;
    assign c_go_w = c_take_w && space_w;
    assign go_w = {c_go_w, b_go_w, a_go_w};
    assign s_take_o = {c_go_w, b_go_w, a_go_w || ser_drop_i};
    assign ser_valid_o = s_valid_i[0] && a_ser_w && !a_bad_w && rob_empty_w &&
        !fix_busy_w && !walk_i;
    assign ser_illegal_o = illegal_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            solo_r <= 1'b0;
            block_r <= 1'b0;
            room_r <= 1'b1;
        end else begin
            room_r <= rob_cnt_w <= 7'd58 && sq_cnt_w <= 5'd10;
            solo_r <= solo_set_i || (solo_r && !s_take_o[0] && !fix_start_w &&
                !redir_valid_i);
            block_r <= (a_go_w && a_ser_w) || (block_r && !rob_empty_w);
        end
    end
    always @(posedge clk_i) begin
        illegal_r <= illegal_w[0];
    end

    // ------------------------------------------------------------------
    // Prediction fix: the target is added in the DP cycle, and the fix can redirect
    // fetch in the cycle after that. The branch position is the one to clear.
    // ------------------------------------------------------------------
    reg fix_bad_r;
    reg fix_call_r;
    reg [31:1] fix_pc_r;
    reg [20:1] fix_imm_r;
    reg [4:0] fix_ftq_r;
    reg [2:0] fix_pos_r;
    assign bad_fix_w = s_valid_i[0] && a_bad_w && !fix_busy_w && !walk_i;
    assign fix_start_w = bad_fix_w || (a_go_w && a_jal_fix_w);
    assign fix_valid_o = fix_valid_r;
    assign fix_bad_o = fix_bad_r;
    assign fix_call_o = fix_call_r;
    assign fix_pc_o = fix_pc_r;
    assign fix_ftq_o = fix_ftq_r;
    assign fix_pos_o = fix_pos_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            fix_add_r <= 1'b0;
            fix_valid_r <= 1'b0;
        end else if (redir_valid_i || walk_i) begin
            fix_add_r <= 1'b0;
            fix_valid_r <= 1'b0;
        end else begin
            fix_add_r <= fix_start_w;
            fix_valid_r <= fix_add_r || (fix_valid_r && !fix_take_i);
        end
    end
    always @(posedge clk_i) begin
        if (!fix_busy_w) begin
            fix_bad_r <= a_bad_w;
            fix_call_r <= !a_bad_w && (rd_w[4:0] == 5'd1 || rd_w[4:0] == 5'd5);
            fix_imm_r <= a_bad_w ? 20'd0 :
                {exp_w[31], exp_w[19:12], exp_w[20], exp_w[30:21]};
            fix_ftq_r <= s_ftq_i[4:0];
            fix_pos_r <= s_pos_i[2:0];
        end
        if (!fix_valid_r)
            fix_pc_r <= fix_add_r ? fix_pc_r + {{11{fix_imm_r[20]}}, fix_imm_r} : a_pc_i;
    end

    // ------------------------------------------------------------------
    // ALU binding (spec 5.3.4). The ALUs are ranked by waiting instructions, from the
    // queue and DP, one cycle ahead. Flexible slots of a group take the ALUs in rank
    // order; an older slot counts as flexible from its opcode alone (not memory, not a
    // control transfer), so a wrong guess only changes the balance. When registers run
    // low, flexible slots take the ALU group with the most free registers.
    // ------------------------------------------------------------------
    wire [20:0] free_cnt_w;
    reg [5:0] rank_r;
    reg [1:0] turn_r;
    reg low_r;
    reg [1:0] most_r;
    wire [11:0] wait_w;
    wire [5:0] rank_w;
    wire [1:0] most_w;
    wire [2:0] flex_w;
    wire [5:0] pick_w;
    wire [5:0] unit_w;
    wire [2:0] alu1_use_w;
    // Waiting instructions per ALU, with DP.
    generate
        for (g = 0; g < 3; g = g + 1) begin : g_wait
            assign wait_w[g*4 +: 4] = {1'b0, iq_wait_i[g*3 +: 3]} +
                {3'b0, dp_valid_o[0] && dp_unit_o[1:0] == g} +
                {3'b0, dp_valid_o[1] && dp_unit_o[3:2] == g} +
                {3'b0, dp_valid_o[2] && dp_unit_o[5:4] == g};
        end
    endgenerate
    // Rank {third, second, first}; ties rotate with turn_r.
    function [5:0] rank3;
        input [11:0] n_i;
        input [1:0] turn_i;
        reg [1:0] a;
        reg [1:0] b;
        reg [1:0] c;
        reg [1:0] t;
        begin
            a = turn_i;
            b = turn_i == 2'd2 ? 2'd0 : turn_i + 2'd1;
            c = turn_i == 2'd0 ? 2'd2 : turn_i - 2'd1;
            if (n_i[b*4 +: 4] < n_i[a*4 +: 4]) begin
                t = a;
                a = b;
                b = t;
            end
            if (n_i[c*4 +: 4] < n_i[b*4 +: 4]) begin
                t = b;
                b = c;
                c = t;
            end
            if (n_i[b*4 +: 4] < n_i[a*4 +: 4]) begin
                t = a;
                a = b;
                b = t;
            end
            rank3 = {c, b, a};
        end
    endfunction
    assign rank_w = rank3(wait_w, turn_r);
    assign most_w = free_cnt_w[13:7] >= free_cnt_w[6:0] ?
        (free_cnt_w[20:14] > free_cnt_w[13:7] ? 2'd2 : 2'd1) :
        (free_cnt_w[20:14] > free_cnt_w[6:0] ? 2'd2 : 2'd0);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rank_r <= 6'b100100;
            turn_r <= 2'd0;
            low_r <= 1'b0;
            most_r <= 2'd0;
        end else begin
            rank_r <= rank_w;
            turn_r <= |go_w ? (turn_r == 2'd2 ? 2'd0 : turn_r + 2'd1) : turn_r;
            low_r <= (free_cnt_w[6:0] < 7'd4 || free_cnt_w[13:7] < 7'd4 ||
                free_cnt_w[20:14] < 7'd4) && !(free_cnt_w[6:0] == free_cnt_w[13:7] &&
                free_cnt_w[13:7] == free_cnt_w[20:14]);
            most_r <= most_w;
        end
    end
    generate
        for (k = 0; k < 3; k = k + 1) begin : g_flex
            assign flex_w[k] = !jump_w[k] && !mem_op_w[k];
        end
    endgenerate
    assign pick_w[1:0] = rank_r[1:0];
    assign pick_w[3:2] = flex_w[0] ? rank_r[3:2] : rank_r[1:0];
    assign pick_w[5:4] = flex_w[0] && flex_w[1] ? rank_r[5:4] :
        flex_w[0] || flex_w[1] ? rank_r[3:2] : rank_r[1:0];
    generate
        for (k = 0; k < 3; k = k + 1) begin : g_unit
            wire [1:0] flex_unit_w;
            assign flex_unit_w = low_r ? most_r : pick_w[k*2 +: 2];
            assign alu1_use_w[k] = alu1_w[k];
            assign unit_w[k*2 +: 2] = load_w[k] || store_w[k] ? 2'd3 : alu0_w[k] ? 2'd0 :
                alu1_w[k] ? 2'd1 : flex_unit_w;
        end
    endgenerate

    // ------------------------------------------------------------------
    // Free lists, one per group: a ring in four LUTRAM banks, so three entries can be
    // read and three written per cycle. ALU rings have 32 entries, the load ring 64.
    // Restoring the head returns the registers that cancelled instructions took. The init
    // counter fills the lists during the I$ initialisation, before any instruction can
    // commit.
    // ------------------------------------------------------------------
    reg [7:0] init_r;
    wire init_w;
    wire [2:0] wr_w;
    wire [23:0] ret_w;
    wire [2:0] ret_v_w;
    wire [11:0] alloc_w;
    wire [27:0] ck_free_w;
    wire [27:0] rest_free_w;
    // Per group: the first three free indexes, and the number of free registers.
    wire [71:0] free_idx_w;
    wire [27:0] cnt_all_w;
    wire [3:0] has1_w;
    wire [3:0] has2_w;
    wire [3:0] has3_w;
    assign init_w = init_r != INIT_END;
    assign init_o = init_w;
    assign init_reg_o = init_r[5:0];
    assign wr_w = s_valid_i & rd_v_w;
    // Return port 0 also takes the init registers: ALU0-ALU2 0-31, then load 0-32.
    assign ret_v_w = {free_valid_i[2:1], init_w || free_valid_i[0]};
    assign ret_w = {free_i[23:8], !init_w ? free_i[7:0] :
        init_r[7] ? {G_LOAD, init_r[5:0]} : {init_r[6:5], 1'b0, init_r[4:0]}};
    assign free_cnt_w = cnt_all_w[20:0];
    assign free_ok_w = {&has3_w, &has2_w, &has1_w};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            init_r <= 8'd0;
        else if (init_w)
            init_r <= init_r == 8'd95 ? 8'd128 : init_r + 8'd1;
    end
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_free
            // Ring address bits: 3 for 32 entries, 4 for 64; pointers add a wrap bit.
            localparam AW = g == 3 ? 4 : 3;
            reg [AW+2:0] head_r;
            reg [AW+2:0] tail_r;
            wire [2:0] ret_hit_w;
            wire [1:0] ret_n_w;
            wire [AW+2:0] cnt_w;
            wire [23:0] bank_w;
            wire [1:0] a_n_w;
            wire [1:0] ab_n_w;
            wire [1:0] abc_n_w;
            wire [1:0] ck_n_w;
            wire walk0_w;
            wire walk1_w;
            for (k = 0; k < 3; k = k + 1) begin : g_ret
                assign ret_hit_w[k] = ret_v_w[k] && ret_w[k*8+6 +: 2] == g;
            end
            assign ret_n_w = {1'b0, ret_hit_w[0]} + {1'b0, ret_hit_w[1]} +
                {1'b0, ret_hit_w[2]};
            // Bank k takes the return whose ring position (tail plus the number of older
            // returns of this group) falls in it; it is read at head plus its offset.
            for (k = 0; k < 4; k = k + 1) begin : g_bank
                wire [1:0] woff_w;
                wire [1:0] roff_w;
                wire [2:0] at_w;
                wire [AW+2:0] wpos_w;
                wire [AW+2:0] rpos_w;
                assign woff_w = k[1:0] - tail_r[1:0];
                assign roff_w = k[1:0] - head_r[1:0];
                assign at_w[0] = ret_hit_w[0] && woff_w == 2'd0;
                assign at_w[1] = ret_hit_w[1] && woff_w == {1'b0, ret_hit_w[0]};
                assign at_w[2] = ret_hit_w[2] &&
                    woff_w == {1'b0, ret_hit_w[0]} + {1'b0, ret_hit_w[1]};
                assign wpos_w = tail_r + {{AW+1{1'b0}}, woff_w};
                assign rpos_w = head_r + {{AW+1{1'b0}}, roff_w};
                edrv32_ram_cpu3_word6 u_ring (
                    .clk_i(clk_i),
                    .wr_en_i(|at_w),
                    .wr_addr_i({{5-AW{1'b0}}, wpos_w[AW+1:2]}),
                    .wr_data_i(at_w[0] ? ret_w[5:0] : at_w[1] ? ret_w[13:8] : ret_w[21:16]),
                    .rd_addr_i({{5-AW{1'b0}}, rpos_w[AW+1:2]}),
                    .rd_data_o(bank_w[k*6 +: 6])
                );
                /* verilator lint_off UNUSEDSIGNAL */
                wire unused_pos_w = ^{wpos_w[AW+2], wpos_w[1:0], rpos_w[AW+2], rpos_w[1:0]};
                /* verilator lint_on UNUSEDSIGNAL */
            end
            for (k = 0; k < 3; k = k + 1) begin : g_first
                wire [1:0] b_w;
                assign b_w = head_r[1:0] + k[1:0];
                assign free_idx_w[g*18 + k*6 +: 6] = bank_w[b_w*6 +: 6];
            end
            assign cnt_w = tail_r - head_r;
            assign cnt_all_w[g*7 +: 7] = {{4-AW{1'b0}}, cnt_w};
            assign has1_w[g] = cnt_w != {AW+3{1'b0}};
            assign has2_w[g] = cnt_w[AW+2:1] != {AW+2{1'b0}};
            assign has3_w[g] = cnt_w > {{AW{1'b0}}, 3'd2};
            for (k = 0; k < 3; k = k + 1) begin : g_alloc
                assign alloc_w[g*3+k] = wr_w[k] && unit_w[k*2 +: 2] == g;
            end
            assign a_n_w = {1'b0, alloc_w[g*3]};
            assign ab_n_w = a_n_w + {1'b0, alloc_w[g*3+1]};
            assign abc_n_w = ab_n_w + {1'b0, alloc_w[g*3+2]};
            // Head after the slot that takes the checkpoint (spec 5.3.5).
            assign ck_n_w = ck_w[0] ? a_n_w : ck_w[1] ? ab_n_w : abc_n_w;
            assign ck_free_w[g*7 +: 7] = {{4-AW{1'b0}},
                head_r + {{AW+1{1'b0}}, ck_n_w}};
            assign walk0_w = walk0_wr_i && walk0_grp_i == g;
            assign walk1_w = walk1_wr_i && walk1_grp_i == g;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    head_r <= {AW+3{1'b0}};
                    tail_r <= {AW+3{1'b0}};
                end else begin
                    tail_r <= tail_r + {{AW+1{1'b0}}, ret_n_w};
                    if (walk_i)
                        head_r <= head_r - {{AW+2{1'b0}}, walk0_w} -
                            {{AW+2{1'b0}}, walk1_w};
                    else if (redir_valid_i)
                        head_r <= rest_free_w[g*7 +: AW+3];
                    else
                        head_r <= head_r + {{AW+2{1'b0}}, go_w[0] && alloc_w[g*3]} +
                            {{AW+2{1'b0}}, go_w[1] && alloc_w[g*3+1]} +
                            {{AW+2{1'b0}}, go_w[2] && alloc_w[g*3+2]};
                end
            end
        end
    endgenerate

    // New registers. A slot takes the free register after those of older slots of its
    // group.
    wire [23:0] pd_w;
    generate
        for (k = 0; k < 3; k = k + 1) begin : g_pd
            wire [1:0] u_w;
            wire [1:0] n_w;
            wire [17:0] grp_w;
            wire [5:0] idx_w;
            assign u_w = unit_w[k*2 +: 2];
            assign n_w = k == 0 ? 2'd0 : k == 1 ? {1'b0, alloc_w[u_w*3]} :
                {1'b0, alloc_w[u_w*3]} + {1'b0, alloc_w[u_w*3+1]};
            assign grp_w = free_idx_w[u_w*18 +: 18];
            assign idx_w = grp_w[n_w*6 +: 6];
            assign pd_w[k*8 +: 8] = u_w == G_LOAD ? {G_LOAD, idx_w} : {u_w, 1'b0, idx_w[4:0]};
        end
    endgenerate

    // ------------------------------------------------------------------
    // Checkpoints. An entry holds the map before this cycle and the writes of slots A
    // and B, so it gives the state after the branch: the write of B counts only when the
    // branch is in C, and a branch in B or C writes no register. The free entry at the
    // tail is written every cycle.
    // ------------------------------------------------------------------
    localparam CKW = 320;
    wire [255:0] map_w;
    wire [CKW-1:0] ck_wr_w;
    wire [CKW-1:0] ck_rd_w;
    wire [4:0] sq_after_w;
    wire rest_a_wr_w;
    wire [4:0] rest_a_rd_w;
    wire [7:0] rest_a_pd_w;
    wire rest_b_wr_w;
    wire [4:0] rest_b_rd_w;
    wire [7:0] rest_b_pd_w;
    wire [4:0] rest_sq_w;
    wire [247:0] rest_map_w;
    wire ck_alloc_w;
    wire [10:0] unused_ck_w;
    assign sq_after_w = sq_tail_r + {4'b0, s_valid_i[0] && store_w[0]} +
        {4'b0, !ck_w[0] && s_valid_i[1] && store_w[1]} +
        {4'b0, !ck_w[0] && !ck_w[1] && s_valid_i[2] && store_w[2]};
    assign ck_wr_w = {11'd0, wr_w[0], rd_w[4:0], pd_w[7:0],
        wr_w[1] && !ck_w[0] && !ck_w[1], rd_w[9:5], pd_w[15:8],
        sq_after_w, ck_free_w, map_w[255:8]};
    assign {unused_ck_w, rest_a_wr_w, rest_a_rd_w, rest_a_pd_w, rest_b_wr_w, rest_b_rd_w,
        rest_b_pd_w, rest_sq_w, rest_free_w, rest_map_w} = ck_rd_w;
    assign ck_alloc_w = |(go_w & ck_w);
    generate
        for (g = 0; g < 10; g = g + 1) begin : g_ck
            edrv32_ram_cpu2_rf u_ck (
                .clk_i(clk_i),
                .wr_en_i(!ck_full_w),
                .wr_addr_i({1'b0, ck_tail_r[3:0]}),
                .wr_data_i(ck_wr_w[g*32 +: 32]),
                .rd_addr_i({1'b0, redir_ck_i[3:0]}),
                .rd_data_o(ck_rd_w[g*32 +: 32])
            );
        end
        for (g = 0; g < 16; g = g + 1) begin : g_done
            reg done_r;
            assign ck_done_w[g] = done_r;
            always @(posedge clk_i) begin
                if (ck_alloc_w && ck_tail_r[3:0] == g)
                    done_r <= 1'b0;
                else if (ck_done_i && ck_done_id_i == g)
                    done_r <= 1'b1;
            end
        end
    endgenerate
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            ck_head_r <= 5'd0;
            ck_tail_r <= 5'd0;
        end else begin
            // A finished branch frees its entry once all older entries are free.
            if (!walk_i && ck_head_r != ck_tail_r && ck_done_w[ck_head_r[3:0]])
                ck_head_r <= ck_head_r + 5'd1;
            if (walk_i)
                ck_tail_r <= ck_head_r;
            else if (redir_valid_i)
                ck_tail_r <= redir_ck_i;
            else
                ck_tail_r <= ck_tail_r + {4'b0, ck_alloc_w};
        end
    end

    // ------------------------------------------------------------------
    // Map table. Port k writes slot k; for the same register a younger port wins. During
    // a walk ports 0 and 1 write the younger and the older walked instruction; on a
    // mispredict ports 0 and 1 write the saved writes of slots A and B.
    // ------------------------------------------------------------------
    wire [2:0] w_en_w;
    wire [14:0] w_rd_w;
    wire [23:0] w_pd_w;
    wire [23:0] ps1_w;
    wire [23:0] ps2_w;
    wire [23:0] old_w;
    assign w_en_w[0] = walk_i ? walk0_wr_i : redir_valid_i ? rest_a_wr_w : go_w[0] && wr_w[0];
    assign w_en_w[1] = walk_i ? walk1_wr_i : redir_valid_i ? rest_b_wr_w : go_w[1] && wr_w[1];
    assign w_en_w[2] = !walk_i && !redir_valid_i && go_w[2] && wr_w[2];
    assign w_rd_w = {rd_w[14:10], walk_i ? walk1_rd_i : redir_valid_i ? rest_b_rd_w :
        rd_w[9:5], walk_i ? walk0_rd_i : redir_valid_i ? rest_a_rd_w : rd_w[4:0]};
    assign w_pd_w = {pd_w[23:16], walk_i ? walk1_old_i : redir_valid_i ? rest_b_pd_w :
        pd_w[15:8], walk_i ? walk0_old_i : redir_valid_i ? rest_a_pd_w : pd_w[7:0]};
    assign map_w[7:0] = 8'd0;
    generate
        for (g = 1; g < 32; g = g + 1) begin : g_map
            reg [7:0] map_r;
            wire [2:0] hit_w;
            assign hit_w[0] = w_en_w[0] && w_rd_w[4:0] == g;
            assign hit_w[1] = w_en_w[1] && w_rd_w[9:5] == g;
            assign hit_w[2] = w_en_w[2] && w_rd_w[14:10] == g;
            assign map_w[g*8 +: 8] = map_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    map_r <= {G_LOAD, 6'd32 + g[5:0]};
                else if (redir_valid_i || |hit_w)
                    map_r <= hit_w[2] ? w_pd_w[23:16] : hit_w[1] ? w_pd_w[15:8] :
                        redir_valid_i && !hit_w[0] ? rest_map_w[g*8-8 +: 8] :
                        w_pd_w[7:0];
            end
        end
        for (g = 0; g < 8; g = g + 1) begin : g_read
            wire [31:0] plane_w;
            genvar r;
            for (r = 0; r < 32; r = r + 1) begin : g_plane
                assign plane_w[r] = map_w[r*8+g];
            end
            for (k = 0; k < 3; k = k + 1) begin : g_slot
                assign ps1_w[k*8+g] = plane_w[rs1_w[k*5 +: 5]];
                assign ps2_w[k*8+g] = plane_w[rs2_w[k*5 +: 5]];
                assign old_w[k*8+g] = plane_w[rd_w[k*5 +: 5]];
            end
        end
    endgenerate

    // ------------------------------------------------------------------
    // ROB and store queue tails.
    // ------------------------------------------------------------------
    wire [20:0] rob_w;
    wire [14:0] sq_w;
    wire [6:0] rob_b_w;
    wire [4:0] sq_b_w;
    assign rob_b_w = rob_tail_r + {6'b0, s_valid_i[0]};
    assign sq_b_w = sq_tail_r + {4'b0, s_valid_i[0] && store_w[0]};
    assign rob_w = {rob_b_w + {6'b0, s_valid_i[1]}, rob_b_w, rob_tail_r};
    assign sq_w = {sq_b_w + {4'b0, s_valid_i[1] && store_w[1]}, sq_b_w, sq_tail_r};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rob_tail_r <= 7'd0;
            sq_tail_r <= 5'd0;
        end else if (walk_i) begin
            rob_tail_r <= rob_tail_r - {5'b0, walk_cnt_i};
            sq_tail_r <= sq_commit_i;
        end else if (redir_valid_i) begin
            rob_tail_r <= redir_rob_i + 7'd1;
            sq_tail_r <= rest_sq_w;
        end else begin
            rob_tail_r <= rob_tail_r + {6'b0, go_w[0]} + {6'b0, go_w[1]} + {6'b0, go_w[2]};
            sq_tail_r <= sq_tail_r + {4'b0, go_w[0] && store_w[0]} +
                {4'b0, go_w[1] && store_w[1]} + {4'b0, go_w[2] && store_w[2]};
        end
    end

    // ------------------------------------------------------------------
    // RN to DP registers. A later slot takes the new register of an older slot of the
    // group in DP; dep: {src2, src1} of B from A, of C from A or B.
    // ------------------------------------------------------------------
    reg [23:0] old_r;
    reg [23:0] ps1_r;
    reg [23:0] ps2_r;
    // Per later slot and field (old, src1, src2): 0 map, 1 slot A, 2 slot B.
    reg [5:0] b_sel_r;
    reg [5:0] c_sel_r;
    function [1:0] src_sel;
        input [4:0] reg_i;
        input use_i;
        input a_wr_i;
        input [4:0] a_rd_i;
        input b_wr_i;
        input [4:0] b_rd_i;
        src_sel = !use_i ? 2'd0 : b_wr_i && b_rd_i == reg_i ? 2'd2 :
            a_wr_i && a_rd_i == reg_i ? 2'd1 : 2'd0;
    endfunction
    function [7:0] pick_reg;
        input [1:0] sel_i;
        input [7:0] map_i;
        input [7:0] a_i;
        input [7:0] b_i;
        pick_reg = sel_i == 2'd2 ? b_i : sel_i == 2'd1 ? a_i : map_i;
    endfunction
    assign dp_old_o = {pick_reg(c_sel_r[1:0], old_r[23:16], dp_pd_o[7:0], dp_pd_o[15:8]),
        pick_reg(b_sel_r[1:0], old_r[15:8], dp_pd_o[7:0], dp_pd_o[15:8]), old_r[7:0]};
    assign dp_ps1_o = {pick_reg(c_sel_r[3:2], ps1_r[23:16], dp_pd_o[7:0], dp_pd_o[15:8]),
        pick_reg(b_sel_r[3:2], ps1_r[15:8], dp_pd_o[7:0], dp_pd_o[15:8]), ps1_r[7:0]};
    assign dp_ps2_o = {pick_reg(c_sel_r[5:4], ps2_r[23:16], dp_pd_o[7:0], dp_pd_o[15:8]),
        pick_reg(b_sel_r[5:4], ps2_r[15:8], dp_pd_o[7:0], dp_pd_o[15:8]), ps2_r[7:0]};
    assign dp_ps1_map_o = ps1_r;
    assign dp_ps2_map_o = ps2_r;
    assign dp_dep_o = {c_sel_r[5:4] != 2'd0, c_sel_r[3:2] != 2'd0,
        b_sel_r[5:4] != 2'd0, b_sel_r[3:2] != 2'd0, 2'b00};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            dp_valid_o <= 3'b000;
        else if (redir_valid_i)
            dp_valid_o <= 3'b000;
        else if (dp_ready_i)
            dp_valid_o <= go_w;
    end
    always @(posedge clk_i) begin
        if (dp_ready_i) begin
            dp_instr_o <= exp_w;
            dp_wr_o <= wr_w;
            dp_rd_o <= rd_w;
            dp_pd_o <= pd_w;
            old_r <= old_w;
            ps1_r <= ps1_w;
            ps2_r <= ps2_w;
            b_sel_r <= {
                src_sel(rs2_w[9:5], rs2_v_w[1], wr_w[0], rd_w[4:0], 1'b0, 5'd0),
                src_sel(rs1_w[9:5], rs1_v_w[1], wr_w[0], rd_w[4:0], 1'b0, 5'd0),
                src_sel(rd_w[9:5], 1'b1, wr_w[0], rd_w[4:0], 1'b0, 5'd0)};
            c_sel_r <= {
                src_sel(rs2_w[14:10], rs2_v_w[2], wr_w[0], rd_w[4:0], wr_w[1], rd_w[9:5]),
                src_sel(rs1_w[14:10], rs1_v_w[2], wr_w[0], rd_w[4:0], wr_w[1], rd_w[9:5]),
                src_sel(rd_w[14:10], 1'b1, wr_w[0], rd_w[4:0], wr_w[1], rd_w[9:5])};
            dp_ps_v_o <= {rs2_v_w[2], rs1_v_w[2], rs2_v_w[1], rs1_v_w[1], rs2_v_w[0],
                rs1_v_w[0]};
            dp_unit_o <= unit_w;
            dp_store_o <= store_w;
            dp_three_o <= three_w;
            dp_long_o <= long_w;
            dp_illegal_o <= illegal_w;
            dp_class_o <= s_class_i;
            dp_rob_o <= rob_w;
            dp_sq_o <= sq_w;
            dp_ftq_o <= s_ftq_i;
            dp_pos_o <= s_pos_i;
            dp_ck_o <= ck_tail_r;
        end
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{unused_ck_w, alu1_use_w, cnt_all_w[27:21], load_w, flex_w[2],
        rest_free_w[20], rest_free_w[13], rest_free_w[6]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
