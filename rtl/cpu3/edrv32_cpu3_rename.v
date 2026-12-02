// File: edrv32_cpu3_rename.v
// Spec: cpu-v3-spec 5.2.5, 5.2.6, 5.3.2-5.3.6, 5.4.6; design 2026-12-01-cpu3-microarch
// sections 5, 6 and 8.
// Description: RN stage and the RN to DP registers. Decodes and renames up to two
// instructions, binds them to an ALU, and allocates ROB, store queue and checkpoint
// entries. Finds wrong predictions that need no execution. Owns the map table, the free
// lists, the checkpoints and the ROB and store queue tails. Clock domain: clk_sys.
module edrv32_cpu3_rename (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Instructions from align, described there. class: {jalr, jal, branch, 32-bit};
    // serial is the separate serial class.
    input wire a_valid_i,
    input wire [31:0] a_instr_i,
    input wire [31:1] a_pc_i,
    input wire [4:0] a_ftq_i,
    input wire [1:0] a_pos_i,
    input wire [3:0] a_class_i,
    input wire a_serial_i,
    input wire a_taken_i,
    input wire a_bad_i,
    input wire a_err_i,
    input wire b_valid_i,
    input wire [31:0] b_instr_i,
    input wire [4:0] b_ftq_i,
    input wire [1:0] b_pos_i,
    input wire [3:0] b_class_i,
    output wire a_take_o,
    output wire b_take_o,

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
    output wire [1:0] fix_pos_o,
    input wire fix_take_i,

    // Registered mispredict: restore the checkpoint of the branch and drop everything
    // younger. ck_done_i: a branch or JALR left EX and no longer needs its checkpoint.
    input wire redir_valid_i,
    input wire [6:0] redir_rob_i,
    input wire [4:0] redir_ck_i,
    input wire ck_done_i,
    input wire [3:0] ck_done_id_i,

    // ROB walk, youngest instruction first. walk_i stays high for the whole recovery.
    // walk0_wr_i and walk1_wr_i: the instruction has a destination.
    input wire walk_i,
    input wire [1:0] walk_cnt_i,
    input wire walk0_wr_i,
    input wire [4:0] walk0_rd_i,
    input wire [6:0] walk0_old_i,
    input wire [1:0] walk0_grp_i,
    input wire walk1_wr_i,
    input wire [4:0] walk1_rd_i,
    input wire [6:0] walk1_old_i,
    input wire [1:0] walk1_grp_i,

    // Commit: registers to free, ROB head, store queue commit pointer and head.
    input wire free0_valid_i,
    input wire [6:0] free0_i,
    input wire free1_valid_i,
    input wire [6:0] free1_i,
    input wire [6:0] rob_head_i,
    input wire [4:0] sq_commit_i,
    input wire [4:0] sq_head_i,
    // Store queue tail; it moves back on a cancel, which ends the cancelled entries.
    output wire [4:0] sq_tail_o,

    // After reset, marks load register init_reg_o as not busy (all 64 are covered).
    output wire init_o,
    output wire [5:0] init_reg_o,

    // Unissued ALU0 entries minus ALU1 entries, saturated; DP is not included.
    input wire signed [2:0] iq_diff_i,

    // DP registers; both slots leave together when dp_ready_i is set. unit: 0 ALU0,
    // 1 ALU1, 2 memory. class: {jalr, jal, branch, 32-bit}. rd, pd and old (previous
    // register of rd) are used when wr is set, and source ps when its ps_v is set. dep: the
    // source of slot B is the result of slot A.
    input wire dp_ready_i,
    output reg dp_a_valid_o,
    output reg [31:0] dp_a_instr_o,
    output reg dp_a_wr_o,
    output reg [4:0] dp_a_rd_o,
    output reg [6:0] dp_a_pd_o,
    output reg [6:0] dp_a_old_o,
    output reg [6:0] dp_a_ps1_o,
    output reg [6:0] dp_a_ps2_o,
    output reg [1:0] dp_a_ps_v_o,
    output reg [1:0] dp_a_unit_o,
    output reg dp_a_store_o,
    output reg dp_a_three_o,
    output reg dp_a_long_o,
    output reg dp_a_illegal_o,
    output reg [3:0] dp_a_class_o,
    output reg [6:0] dp_a_rob_o,
    output reg [4:0] dp_a_sq_o,
    output reg [4:0] dp_a_ftq_o,
    output reg [1:0] dp_a_pos_o,
    output reg dp_b_valid_o,
    output reg [31:0] dp_b_instr_o,
    output reg dp_b_wr_o,
    output reg [4:0] dp_b_rd_o,
    output reg [6:0] dp_b_pd_o,
    output wire [6:0] dp_b_old_o,
    output wire [6:0] dp_b_ps1_o,
    output wire [6:0] dp_b_ps2_o,
    // The sources as read from the map table, before taking the register of slot A.
    output wire [6:0] dp_b_ps1_map_o,
    output wire [6:0] dp_b_ps2_map_o,
    output reg [1:0] dp_b_ps_v_o,
    output reg [1:0] dp_b_dep_o,
    output reg [1:0] dp_b_unit_o,
    output reg dp_b_store_o,
    output reg dp_b_three_o,
    output reg dp_b_long_o,
    output reg dp_b_illegal_o,
    output reg [3:0] dp_b_class_o,
    output reg [6:0] dp_b_rob_o,
    output reg [4:0] dp_b_sq_o,
    output reg [4:0] dp_b_ftq_o,
    output reg [1:0] dp_b_pos_o,
    // Checkpoint of the only branch or JALR in DP.
    output reg [4:0] dp_ck_o
);
    // Physical registers: 0-31 ALU0, 32-63 ALU1, 64-127 load. Bits [6:5] give the group.
    // After reset x1-x31 are in 97-127 and the first 97 registers enter the free lists.
    localparam INIT_END = 7'd97;

    // ------------------------------------------------------------------
    // Decode.
    // ------------------------------------------------------------------
    wire [31:0] a_exp_w;
    wire [4:0] a_rd_w;
    wire [4:0] a_rs1_w;
    wire [4:0] a_rs2_w;
    wire a_rd_v_w;
    wire a_rs1_v_w;
    wire a_rs2_v_w;
    wire a_load_w;
    wire a_store_w;
    wire a_alu0_w;
    wire a_alu1_w;
    wire a_three_w;
    wire a_long_w;
    wire a_illegal_w;
    wire [31:0] b_exp_w;
    wire [4:0] b_rd_w;
    wire [4:0] b_rs1_w;
    wire [4:0] b_rs2_w;
    wire b_rd_v_w;
    wire b_rs1_v_w;
    wire b_rs2_v_w;
    wire b_load_w;
    wire b_store_w;
    wire b_alu0_w;
    wire b_alu1_w;
    wire b_three_w;
    wire b_long_w;
    wire b_illegal_w;
    edrv32_cpu3_decode u_dec_a (
        .instr_i(a_instr_i),
        .class_i(a_class_i),
        .instr_o(a_exp_w),
        .rd_o(a_rd_w),
        .rs1_o(a_rs1_w),
        .rs2_o(a_rs2_w),
        .rd_v_o(a_rd_v_w),
        .rs1_v_o(a_rs1_v_w),
        .rs2_v_o(a_rs2_v_w),
        .load_o(a_load_w),
        .store_o(a_store_w),
        .alu0_o(a_alu0_w),
        .alu1_o(a_alu1_w),
        .three_o(a_three_w),
        .long_o(a_long_w),
        .illegal_o(a_illegal_w)
    );
    edrv32_cpu3_decode u_dec_b (
        .instr_i(b_instr_i),
        .class_i(b_class_i),
        .instr_o(b_exp_w),
        .rd_o(b_rd_w),
        .rs1_o(b_rs1_w),
        .rs2_o(b_rs2_w),
        .rd_v_o(b_rd_v_w),
        .rs1_v_o(b_rs1_v_w),
        .rs2_v_o(b_rs2_v_w),
        .load_o(b_load_w),
        .store_o(b_store_w),
        .alu0_o(b_alu0_w),
        .alu1_o(b_alu1_w),
        .three_o(b_three_w),
        .long_o(b_long_w),
        .illegal_o(b_illegal_w)
    );

    // ------------------------------------------------------------------
    // Accept. Space is checked without the decode: a slot needs a free register in
    // every group, and two ROB and two store queue entries must be free.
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
    wire free1_ok_w;
    wire free2_ok_w;
    wire fix_busy_w;
    wire space_w;
    wire a_ck_w;
    wire b_ck_w;
    wire a_bad_w;
    wire a_ser_w;
    wire a_jal_fix_w;
    wire a_go_w;
    wire b_go_w;
    wire bad_fix_w;
    wire fix_start_w;
    assign rob_cnt_w = rob_tail_r - rob_head_i;
    assign sq_cnt_w = sq_tail_r - sq_head_i;
    assign rob_empty_w = rob_tail_r == rob_head_i;
    assign ck_full_w = ck_tail_r == {!ck_head_r[4], ck_head_r[3:0]};
    assign fix_busy_w = fix_add_r || fix_valid_r;
    // ROB and store queue room, registered: one cycle adds at most two entries, so the
    // counts of the previous cycle leave room for this cycle's two.
    assign space_w = room_r && free1_ok_w && !block_r &&
        !fix_busy_w && !walk_i && dp_ready_i;

    assign a_ck_w = a_class_i[1] || a_class_i[3];
    assign b_ck_w = b_class_i[1] || b_class_i[3];
    // spec 5.2.5: the predicted position is not the end of a control transfer.
    assign a_bad_w = !a_err_i && (a_bad_i || (a_taken_i && a_class_i[3:1] == 3'd0));
    // spec 5.4.6, 5.6.3: wait for an empty ROB.
    assign a_ser_w = a_err_i || a_serial_i || solo_r || hold_i;
    assign a_jal_fix_w = a_class_i[2] && !a_taken_i;
    assign a_go_w = a_valid_i && space_w && !a_bad_w && (!a_ser_w || ser_go_i) &&
        !(a_ck_w && ck_full_w);
    // Slot B alone is the first instruction, so one free register per group is enough.
    assign b_go_w = b_valid_i && space_w && !(b_ck_w && ck_full_w) && (!a_valid_i ||
        (a_go_w && free2_ok_w && !a_ser_w && !a_jal_fix_w && !(a_ck_w && b_ck_w)));
    assign a_take_o = a_go_w || ser_drop_i;
    assign b_take_o = b_go_w;
    assign ser_valid_o = a_valid_i && a_ser_w && !a_bad_w && rob_empty_w && !fix_busy_w &&
        !walk_i;
    assign ser_illegal_o = illegal_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            solo_r <= 1'b0;
            block_r <= 1'b0;
            room_r <= 1'b1;
        end else begin
            room_r <= rob_cnt_w <= 7'd60 && sq_cnt_w <= 5'd12;
            solo_r <= solo_set_i || (solo_r && !a_take_o && !fix_start_w && !redir_valid_i);
            block_r <= (a_go_w && a_ser_w) || (block_r && !rob_empty_w);
        end
    end
    always @(posedge clk_i) begin
        illegal_r <= a_illegal_w;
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
    reg [1:0] fix_pos_r;
    assign bad_fix_w = a_valid_i && a_bad_w && !fix_busy_w && !walk_i;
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
            fix_call_r <= !a_bad_w && (a_rd_w == 5'd1 || a_rd_w == 5'd5);
            fix_imm_r <= a_bad_w ? 20'd0 :
                {a_exp_w[31], a_exp_w[19:12], a_exp_w[20], a_exp_w[30:21]};
            fix_ftq_r <= a_ftq_i;
            fix_pos_r <= a_pos_i;
        end
        if (!fix_valid_r)
            fix_pc_r <= fix_add_r ? fix_pc_r + {{11{fix_imm_r[20]}}, fix_imm_r} : a_pc_i;
    end

    // ------------------------------------------------------------------
    // ALU binding (spec 5.3.4). diff: waiting ALU0 minus ALU1 instructions, with DP.
    // ------------------------------------------------------------------
    reg turn_r;
    wire [6:0] free_cnt0_w;
    wire [6:0] free_cnt1_w;
    wire free_low_w;
    wire signed [3:0] diff_w;
    wire a_jump_w;
    wire a_maybe_mem_w;
    wire a_flex1_w;
    wire a_mem_w;
    wire b_mem_w;
    wire a_use1_w;
    wire b_use1_w;
    reg b_flex1_w;
    wire [1:0] a_unit_w;
    wire [1:0] b_unit_w;
    assign diff_w = {iq_diff_i[2], iq_diff_i} +
        {3'b0, dp_a_valid_o && dp_a_unit_o == 2'd0} +
        {3'b0, dp_b_valid_o && dp_b_unit_o == 2'd0} -
        {3'b0, dp_a_valid_o && dp_a_unit_o == 2'd1} -
        {3'b0, dp_b_valid_o && dp_b_unit_o == 2'd1};
    assign free_low_w = (free_cnt0_w < 7'd4 || free_cnt1_w < 7'd4) &&
        free_cnt0_w != free_cnt1_w;
    assign a_mem_w = a_load_w || a_store_w;
    assign b_mem_w = b_load_w || b_store_w;
    assign a_flex1_w = free_low_w ? free_cnt1_w > free_cnt0_w :
        diff_w > 4'sd0 || (diff_w == 4'sd0 && turn_r);
    // Slot B counts slot A from the opcode only: no effect for memory, ALU0 for a
    // control transfer, otherwise the ALU that a flexible instruction would get. A
    // wrong guess (MUL, DIV, slow Zbb, AUIPC, illegal) only changes the balance.
    assign a_jump_w = a_class_i[3:1] != 3'd0;
    assign a_maybe_mem_w = a_class_i[0] ?
        !a_instr_i[6] && a_instr_i[4:2] == 3'd0 :
        !a_instr_i[0] && a_instr_i[14:13] == 2'b10;
    always @(*) begin
        b_flex1_w = diff_w > 4'sd0 || (diff_w == 4'sd0 && !turn_r);
        if (a_valid_i && !a_maybe_mem_w) begin
            if (!a_jump_w && a_flex1_w)
                b_flex1_w = diff_w > 4'sd1 || (diff_w == 4'sd1 && !turn_r);
            else
                b_flex1_w = diff_w > -4'sd1 || (diff_w == -4'sd1 && !turn_r);
        end
        if (free_low_w)
            b_flex1_w = free_cnt1_w > free_cnt0_w;
    end
    assign a_use1_w = a_alu1_w || (!a_alu0_w && a_flex1_w);
    assign b_use1_w = b_alu1_w || (!b_alu0_w && b_flex1_w);
    assign a_unit_w = a_mem_w ? 2'd2 : {1'b0, a_use1_w};
    assign b_unit_w = b_mem_w ? 2'd2 : {1'b0, b_use1_w};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            turn_r <= 1'b0;
        else
            turn_r <= turn_r ^ (a_go_w || b_go_w);
    end

    // ------------------------------------------------------------------
    // Free lists. Each is a 64-entry ring in an even and an odd bank, so two entries can
    // be read or written per cycle. Restoring the head returns the registers that
    // cancelled instructions took. The init counter fills the lists during the I$
    // initialisation, before any instruction can commit.
    // ------------------------------------------------------------------
    reg [6:0] init_r;
    wire init_w;
    wire a_wr_w;
    wire b_wr_w;
    wire ret0_w;
    wire [6:0] ret0_reg_w;
    wire [2:0] a_alloc_w;
    wire [2:0] b_alloc_w;
    wire [20:0] ck_free_w;
    wire [20:0] free_cnt_w;
    wire [17:0] free_first_w;
    wire [17:0] free_second_w;
    wire [2:0] free_one_w;
    wire [2:0] free_two_w;
    wire [20:0] rest_free_w;
    genvar g;
    assign init_w = init_r != INIT_END;
    assign init_o = init_w;
    assign init_reg_o = init_r[5:0];
    assign ret0_w = init_w || free0_valid_i;
    assign ret0_reg_w = init_w ? init_r : free0_i;
    assign a_wr_w = a_valid_i && a_rd_v_w;
    assign b_wr_w = b_rd_v_w;
    assign free_cnt0_w = free_cnt_w[6:0];
    assign free_cnt1_w = free_cnt_w[13:7];
    assign free1_ok_w = &free_one_w;
    assign free2_ok_w = &free_two_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            init_r <= 7'd0;
        else if (init_w)
            init_r <= init_r + 7'd1;
    end
    generate
        for (g = 0; g < 3; g = g + 1) begin : g_free
            reg [6:0] head_r;
            reg [6:0] tail_r;
            wire ret0_hit_w;
            wire ret1_hit_w;
            wire walk0_w;
            wire walk1_w;
            wire [5:0] ret_first_w;
            wire [5:0] even_w;
            wire [5:0] odd_w;
            assign a_alloc_w[g] = a_wr_w && a_unit_w == g;
            assign b_alloc_w[g] = b_wr_w && b_unit_w == g;
            assign walk0_w = walk0_wr_i && walk0_grp_i == g;
            assign walk1_w = walk1_wr_i && walk1_grp_i == g;
            assign ret0_hit_w = ret0_w &&
                (g == 2 ? ret0_reg_w[6] : ret0_reg_w[6:5] == g);
            assign ret1_hit_w = free1_valid_i && (g == 2 ? free1_i[6] : free1_i[6:5] == g);
            assign ret_first_w = ret0_hit_w ? ret0_reg_w[5:0] : free1_i[5:0];
            edrv32_ram_cpu3_word6 u_even (
                .clk_i(clk_i),
                .wr_en_i(tail_r[0] ? ret0_hit_w && ret1_hit_w : ret0_hit_w || ret1_hit_w),
                .wr_addr_i(tail_r[5:1] + {4'b0, tail_r[0]}),
                .wr_data_i(tail_r[0] ? free1_i[5:0] : ret_first_w),
                .rd_addr_i(head_r[5:1] + {4'b0, head_r[0]}),
                .rd_data_o(even_w)
            );
            edrv32_ram_cpu3_word6 u_odd (
                .clk_i(clk_i),
                .wr_en_i(tail_r[0] ? ret0_hit_w || ret1_hit_w : ret0_hit_w && ret1_hit_w),
                .wr_addr_i(tail_r[5:1]),
                .wr_data_i(tail_r[0] ? ret_first_w : free1_i[5:0]),
                .rd_addr_i(head_r[5:1]),
                .rd_data_o(odd_w)
            );
            assign free_first_w[g*6 +: 6] = head_r[0] ? odd_w : even_w;
            assign free_second_w[g*6 +: 6] = head_r[0] ? even_w : odd_w;
            assign ck_free_w[g*7 +: 7] = head_r + {6'b0, a_alloc_w[g]};
            assign free_cnt_w[g*7 +: 7] = tail_r - head_r;
            assign free_one_w[g] = free_cnt_w[g*7 +: 7] != 7'd0;
            assign free_two_w[g] = free_cnt_w[g*7+1 +: 6] != 6'd0;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    head_r <= 7'd0;
                    tail_r <= 7'd0;
                end else begin
                    tail_r <= tail_r + {6'b0, ret0_hit_w} + {6'b0, ret1_hit_w};
                    if (walk_i)
                        head_r <= head_r - {6'b0, walk0_w} - {6'b0, walk1_w};
                    else if (redir_valid_i)
                        head_r <= rest_free_w[g*7 +: 7];
                    else
                        head_r <= head_r + {6'b0, a_go_w && a_alloc_w[g]} +
                            {6'b0, b_go_w && b_alloc_w[g]};
                end
            end
        end
    endgenerate

    // New registers. Slot B takes the second one of a group that slot A also uses.
    wire [6:0] a_pd_w;
    wire [6:0] b_pd_w;
    wire [17:0] b_free_w;
    generate
        for (g = 0; g < 3; g = g + 1) begin : g_b_free
            assign b_free_w[g*6 +: 6] = a_alloc_w[g] ? free_second_w[g*6 +: 6] :
                free_first_w[g*6 +: 6];
        end
    endgenerate
    assign a_pd_w = a_mem_w ? {1'b1, free_first_w[17:12]} : a_use1_w ?
        {2'b01, free_first_w[10:6]} : {2'b00, free_first_w[4:0]};
    assign b_pd_w = b_mem_w ? {1'b1, b_free_w[17:12]} : b_use1_w ?
        {2'b01, b_free_w[10:6]} : {2'b00, b_free_w[4:0]};

    // ------------------------------------------------------------------
    // Checkpoints. An entry holds the map before this cycle and the write of slot A, so
    // it gives the state after slot A without another map. That is always the state
    // after the branch: a branch in slot B writes no register. The free entry at the
    // tail is written every cycle.
    // ------------------------------------------------------------------
    localparam CKW = 256;
    wire [223:0] map_w;
    wire [CKW-1:0] ck_wr_w;
    wire [CKW-1:0] ck_rd_w;
    wire [4:0] sq_after_a_w;
    wire rest_wr_w;
    wire [4:0] rest_sq_w;
    wire [4:0] rest_rd_w;
    wire [6:0] rest_pd_w;
    wire [216:0] rest_map_w;
    wire ck_alloc_w;
    assign sq_after_a_w = sq_tail_r + {4'b0, a_valid_i && a_store_w};
    assign ck_wr_w = {a_wr_w, sq_after_a_w, ck_free_w, a_rd_w, a_pd_w, map_w[223:7]};
    assign {rest_wr_w, rest_sq_w, rest_free_w, rest_rd_w, rest_pd_w, rest_map_w} =
        ck_rd_w;
    assign ck_alloc_w = (a_go_w && a_ck_w) || (b_go_w && b_ck_w);
    generate
        for (g = 0; g < 8; g = g + 1) begin : g_ck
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
    // Map table. Port A writes slot A or the younger walked instruction. Port B has
    // priority and writes slot B, the older walked instruction, or the saved write of a
    // checkpoint.
    // ------------------------------------------------------------------
    wire wa_en_w;
    wire wb_en_w;
    wire [4:0] wa_rd_w;
    wire [4:0] wb_rd_w;
    wire [6:0] wa_pd_w;
    wire [6:0] wb_pd_w;
    wire [6:0] a_ps1_w;
    wire [6:0] a_ps2_w;
    wire [6:0] a_old_w;
    wire [6:0] b_ps1_w;
    wire [6:0] b_ps2_w;
    wire [6:0] b_old_w;
    assign wa_en_w = walk_i ? walk0_wr_i : a_go_w && a_wr_w;
    assign wa_rd_w = walk_i ? walk0_rd_i : a_rd_w;
    assign wa_pd_w = walk_i ? walk0_old_i : a_pd_w;
    assign wb_en_w = walk_i ? walk1_wr_i : redir_valid_i ? rest_wr_w :
        b_go_w && b_wr_w;
    assign wb_rd_w = walk_i ? walk1_rd_i : redir_valid_i ? rest_rd_w : b_rd_w;
    assign wb_pd_w = walk_i ? walk1_old_i : redir_valid_i ? rest_pd_w : b_pd_w;
    assign map_w[6:0] = 7'd0;
    generate
        for (g = 1; g < 32; g = g + 1) begin : g_map
            reg [6:0] map_r;
            wire wa_hit_w;
            wire wb_hit_w;
            assign wa_hit_w = wa_en_w && wa_rd_w == g;
            assign wb_hit_w = wb_en_w && wb_rd_w == g;
            assign map_w[g*7 +: 7] = map_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    map_r <= 7'd96 + g;
                else if (redir_valid_i || wa_hit_w || wb_hit_w)
                    map_r <= wb_hit_w ? wb_pd_w :
                        redir_valid_i ? rest_map_w[g*7-7 +: 7] : wa_pd_w;
            end
        end
        for (g = 0; g < 7; g = g + 1) begin : g_read
            wire [31:0] plane_w;
            genvar r;
            for (r = 0; r < 32; r = r + 1) begin : g_plane
                assign plane_w[r] = map_w[r*7+g];
            end
            assign a_ps1_w[g] = plane_w[a_rs1_w];
            assign a_ps2_w[g] = plane_w[a_rs2_w];
            assign a_old_w[g] = plane_w[a_rd_w];
            assign b_ps1_w[g] = plane_w[b_rs1_w];
            assign b_ps2_w[g] = plane_w[b_rs2_w];
            assign b_old_w[g] = plane_w[b_rd_w];
        end
    endgenerate

    // ------------------------------------------------------------------
    // ROB and store queue tails.
    // ------------------------------------------------------------------
    wire [6:0] b_rob_w;
    assign b_rob_w = rob_tail_r + {6'b0, a_valid_i};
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
            rob_tail_r <= rob_tail_r + {6'b0, a_go_w} + {6'b0, b_go_w};
            sq_tail_r <= sq_tail_r + {4'b0, a_go_w && a_store_w} +
                {4'b0, b_go_w && b_store_w};
        end
    end

    // ------------------------------------------------------------------
    // RN to DP registers. Slot B takes the new register of slot A in DP.
    // ------------------------------------------------------------------
    reg [6:0] b_old_r;
    reg [6:0] b_ps1_r;
    reg [6:0] b_ps2_r;
    reg b_old_dep_r;
    assign dp_b_old_o = b_old_dep_r ? dp_a_pd_o : b_old_r;
    assign dp_b_ps1_o = dp_b_dep_o[0] ? dp_a_pd_o : b_ps1_r;
    assign dp_b_ps2_o = dp_b_dep_o[1] ? dp_a_pd_o : b_ps2_r;
    assign dp_b_ps1_map_o = b_ps1_r;
    assign dp_b_ps2_map_o = b_ps2_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            dp_a_valid_o <= 1'b0;
            dp_b_valid_o <= 1'b0;
        end else if (redir_valid_i) begin
            dp_a_valid_o <= 1'b0;
            dp_b_valid_o <= 1'b0;
        end else if (dp_ready_i) begin
            dp_a_valid_o <= a_go_w;
            dp_b_valid_o <= b_go_w;
        end
    end
    always @(posedge clk_i) begin
        if (dp_ready_i) begin
            dp_a_instr_o <= a_exp_w;
            dp_a_wr_o <= a_wr_w;
            dp_a_rd_o <= a_rd_w;
            dp_a_pd_o <= a_pd_w;
            dp_a_old_o <= a_old_w;
            dp_a_ps1_o <= a_ps1_w;
            dp_a_ps2_o <= a_ps2_w;
            dp_a_ps_v_o <= {a_rs2_v_w, a_rs1_v_w};
            dp_a_unit_o <= a_unit_w;
            dp_a_store_o <= a_store_w;
            dp_a_three_o <= a_three_w;
            dp_a_long_o <= a_long_w;
            dp_a_illegal_o <= a_illegal_w;
            dp_a_class_o <= a_class_i;
            dp_a_rob_o <= rob_tail_r;
            dp_a_sq_o <= sq_tail_r;
            dp_a_ftq_o <= a_ftq_i;
            dp_a_pos_o <= a_pos_i;
            dp_b_instr_o <= b_exp_w;
            dp_b_wr_o <= b_wr_w;
            dp_b_rd_o <= b_rd_w;
            dp_b_pd_o <= b_pd_w;
            b_old_r <= b_old_w;
            b_ps1_r <= b_ps1_w;
            b_ps2_r <= b_ps2_w;
            b_old_dep_r <= a_wr_w && a_rd_w == b_rd_w;
            dp_b_ps_v_o <= {b_rs2_v_w, b_rs1_v_w};
            dp_b_dep_o <= {a_wr_w && a_rd_w == b_rs2_w && b_rs2_v_w,
                a_wr_w && a_rd_w == b_rs1_w && b_rs1_v_w};
            dp_b_unit_o <= b_unit_w;
            dp_b_store_o <= b_store_w;
            dp_b_three_o <= b_three_w;
            dp_b_long_o <= b_long_w;
            dp_b_illegal_o <= b_illegal_w;
            dp_b_class_o <= b_class_i;
            dp_b_rob_o <= b_rob_w;
            dp_b_sq_o <= sq_after_a_w;
            dp_b_ftq_o <= b_ftq_i;
            dp_b_pos_o <= b_pos_i;
            dp_ck_o <= ck_tail_r;
        end
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{b_free_w[11], b_free_w[5]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
