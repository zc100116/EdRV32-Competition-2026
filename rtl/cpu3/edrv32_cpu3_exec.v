// File: edrv32_cpu3_exec.v
// Spec: cpu-v3-spec 5.1, 5.2.6, 5.3.6, 5.4.1-5.4.5; design 2026-12-01-cpu3-microarch
// sections 3 and 4, 2026-12-02-cpu3-3wide section 6.
// Description: RR, EX and WB of ALU0, ALU1 and ALU2. RR reads the register file and picks
// bypassed values; ALU0 also reads the FTQ for its PC. ALU2 runs single-cycle
// instructions only. EX finds mispredicts and wrong JAL
// targets, registered for the next cycle. ALU1 runs MUL and slow Zbb in three cycles and
// the long operations (MULH, DIV, CSR) through one result register that waits for a
// write slot. Clock domain: clk_sys.
module edrv32_cpu3_exec (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // RR registers of the issue queue (payloads in edrv32_cpu3_iq). Bit 2 of a mark: the
    // load is in confirm now; bit 1: in M2.
    input wire rr0_valid_i,
    input wire [89:0] rr0_data_i,
    input wire [2:1] rr0_mark_i,
    input wire rr1_valid_i,
    input wire [71:0] rr1_data_i,
    input wire [2:1] rr1_mark_i,
    input wire rr2_valid_i,
    input wire [71:0] rr2_data_i,
    input wire [2:1] rr2_mark_i,
    input wire fail_i,

    // The ROB walk cancels everything.
    input wire walk_i,

    // Results not yet in the register file: {ALU2, ALU1, ALU0} in EX and WB from the
    // issue queue, and the loads in M2 (data from the cache) and WB.
    input wire [2:0] ex_valid_i,
    input wire [14:0] ex_pd_i,
    input wire [2:0] wb_valid_i,
    input wire [14:0] wb_pd_i,
    input wire lm2_valid_i,
    input wire [5:0] lm2_tag_i,
    input wire [31:0] lm2_data_i,
    input wire lwb_valid_i,
    input wire [5:0] lwb_tag_i,
    input wire [31:0] lwb_data_i,

    // Register file reads {ALU2 src2, src1, ALU1 src2, src1, ALU0 src2, src1}.
    output wire [47:0] prf_reg_o,
    input wire [191:0] prf_data_i,

    // FTQ read of ALU0 in RR: group address, predicted taken position and target.
    output wire [4:0] ftq_o,
    input wire [31:4] ftq_pc_i,
    input wire ftq_taken_i,
    input wire [2:0] ftq_pos_i,
    input wire [31:1] ftq_target_i,

    // Instruction of a recovery, read through the same FTQ port during the walk.
    input wire [4:0] rec_ftq_i,
    input wire [2:0] rec_pos_i,
    input wire rec_long_i,
    output wire [31:1] rec_pc_o,

    // EX results for the memory address bypass, and the WB results that the issue
    // queue's WB registers write.
    output wire [31:0] ex0_res_o,
    output wire [31:0] ex1_res_o,
    output wire [31:0] ex2_res_o,
    output reg [31:0] wb0_data_o,
    output reg [31:0] wb1_data_o,
    output reg [31:0] wb2_data_o,

    // Completions for the ROB.
    output reg done0_valid_o,
    output reg [5:0] done0_rob_o,
    output reg done0_exp_o,
    output reg done1_valid_o,
    output reg [5:0] done1_rob_o,
    output reg done1_exp_o,
    output reg done2_valid_o,
    output reg [5:0] done2_rob_o,
    output reg done2_exp_o,

    // Mispredict of a conditional branch or JALR, registered.
    output reg br_valid_o,
    output reg [31:1] br_pc_o,
    output reg [6:0] br_rob_o,
    output reg [4:0] br_ck_o,

    // Predictor training of every control transfer, registered; it also describes the
    // instruction of br_valid_o.
    output reg trn_valid_o,
    output reg [4:0] trn_ftq_o,
    output reg [2:0] trn_pos_o,
    output reg trn_cond_o,
    output reg trn_jalr_o,
    output reg trn_call_o,
    output reg trn_ret_o,
    output reg trn_taken_o,
    output reg trn_mispredict_o,
    output reg [31:1] trn_target_o,

    // Checkpoint of a branch or JALR that left EX.
    output reg ck_done_o,
    output reg [3:0] ck_done_id_o,

    // A JAL whose predicted target is wrong.
    output reg jal_valid_o,
    output reg [6:0] jal_rob_o,
    output reg [31:1] jal_target_o,

    // Long operations: one is active, its result waits, the write slot is given.
    output wire long_busy_o,
    output wire long_done_o,
    input wire long_go_i,

    // CSR instruction in EX of ALU1; the CSR file writes at this edge.
    output wire csr_valid_o,
    output wire [31:0] csr_instr_o,
    output wire [31:0] csr_src_o,
    input wire [31:0] csr_rdata_i
);
    // The first ROB number is younger than the second.
    function younger;
        input [6:0] rob_i;
        input [6:0] ref_i;
        younger = (rob_i[6] ^ ref_i[6]) ^ (rob_i[5:0] > ref_i[5:0]);
    endfunction

    wire [31:0] ex0_res_w;
    wire [31:0] ex1_res_w;
    wire [31:0] ex2_res_w;
    assign ex0_res_o = ex0_res_w;
    assign ex1_res_o = ex1_res_w;
    assign ex2_res_o = ex2_res_w;
    // Outputs of reused modules that v3 does not need.
    wire [106:0] spare_w;

    // ------------------------------------------------------------------
    // Operands. EX and WB results are matched by register; the rest is in the file.
    // ------------------------------------------------------------------

    // Operands {ALU2 b, a, ALU1 b, a, ALU0 b, a}.
    wire [191:0] opnd_w;
    wire [31:0] rr0_a_w;
    wire [31:0] rr0_b_w;
    wire [31:0] rr1_a_w;
    wire [31:0] rr1_b_w;
    wire [31:0] rr2_a_w;
    wire [31:0] rr2_b_w;
    wire [47:0] src_ps_w;
    wire [5:0] src_v_w;
    assign src_ps_w = {rr2_data_i[47:32], rr1_data_i[47:32], rr0_data_i[47:32]};
    assign src_v_w = {rr2_data_i[49:48], rr1_data_i[49:48], rr0_data_i[49:48]};
    assign prf_reg_o = src_ps_w;
    genvar g;
    generate
        for (g = 0; g < 6; g = g + 1) begin : g_opnd
            edrv32_cpu3_bypass u_bypass (
                .ps_i(src_ps_w[g*8 +: 8]),
                .v_i(src_v_w[g]),
                .rf_i(prf_data_i[g*32 +: 32]),
                .ex_valid_i(ex_valid_i),
                .ex_pd_i(ex_pd_i),
                .wb_valid_i(wb_valid_i),
                .wb_pd_i(wb_pd_i),
                .lm2_valid_i(lm2_valid_i),
                .lm2_tag_i(lm2_tag_i),
                .lwb_valid_i(lwb_valid_i),
                .lwb_tag_i(lwb_tag_i),
                .ex_i({ex2_res_w, ex1_res_w, ex0_res_w}),
                .m2_i(lm2_data_i),
                .wb_i({wb2_data_o, wb1_data_o, wb0_data_o}),
                .lwb_i(lwb_data_i),
                .data_o(opnd_w[g*32 +: 32])
            );
        end
    endgenerate
    assign {rr2_b_w, rr2_a_w, rr1_b_w, rr1_a_w, rr0_b_w, rr0_a_w} = opnd_w;

    // ------------------------------------------------------------------
    // ALU0 RR: the PC from the FTQ. An instruction that ends at halfword 0 and is 32 bits
    // wide starts in the previous group; one that ends at halfword 7 continues in the
    // next. One adder serves both.
    // ------------------------------------------------------------------
    wire [31:0] i0_w;
    wire [3:0] class0_w;
    wire [2:0] pos_w;
    wire long_w;
    wire back_w;
    wire [31:4] grp_adj_w;
    wire [31:1] pc_w;
    wire [31:1] next_w;
    wire pred_here_w;
    wire [10:0] sel0_w;
    wire ext0_w;
    wire use_imm0_w;
    wire [31:0] imm0_w;
    wire [31:0] off_w;
    assign i0_w = rr0_data_i[31:0];
    assign class0_w = rr0_data_i[85:82];
    assign ftq_o = walk_i ? rec_ftq_i : rr0_data_i[81:77];
    assign pos_w = walk_i ? rec_pos_i : rr0_data_i[76:74];
    assign long_w = walk_i ? rec_long_i : class0_w[0];
    assign back_w = long_w && pos_w == 3'd0;
    assign grp_adj_w = back_w ? ftq_pc_i - 28'd1 : ftq_pc_i + {27'b0, pos_w == 3'd7};
    assign pc_w = back_w ? {grp_adj_w, 3'd7} : {ftq_pc_i, pos_w - {2'b0, long_w}};
    assign next_w = pos_w == 3'd7 ? {grp_adj_w, 3'd0} : {ftq_pc_i, pos_w + 3'd1};
    assign pred_here_w = ftq_taken_i && ftq_pos_i == pos_w;
    // Target offset: B for a branch, J for JAL, I for JALR (added to rs1).
    assign off_w = class0_w[1] ? {{20{i0_w[31]}}, i0_w[7], i0_w[30:25], i0_w[11:8], 1'b0} :
        class0_w[2] ? {{12{i0_w[31]}}, i0_w[19:12], i0_w[20], i0_w[30:21], 1'b0} :
        {{20{i0_w[31]}}, i0_w[31:20]};
    edrv32_cpu3_alu_dec u_dec0 (
        .instr_i(i0_w),
        .sel_o(sel0_w),
        .ext_o(ext0_w),
        .use_imm_o(use_imm0_w),
        .imm_o(imm0_w),
        .zbb_o(spare_w[0]),
        .zbb_sel_o(spare_w[2:1])
    );

    // ------------------------------------------------------------------
    // ALU0 EX.
    // ------------------------------------------------------------------
    reg ex0_valid_r;
    reg ex0_mark_r;
    reg [6:0] ex0_rob_r;
    reg ex0_exp_r;
    reg [4:0] ex0_ck_r;
    reg [3:1] ex0_class_r;
    reg [31:0] ex0_instr_r;
    reg [31:0] ex0_a_r;
    reg [31:0] ex0_b_r;
    reg [31:0] ex0_imm_r;
    reg [10:0] ex0_sel_r;
    reg ex0_ext_r;
    reg ex0_use_imm_r;
    reg [31:1] ex0_pc_r;
    reg [31:1] ex0_next_r;
    reg [31:0] ex0_base_r;
    reg [31:0] ex0_off_r;
    reg ex0_pred_r;
    reg [31:1] ex0_pred_tgt_r;
    reg [4:0] ex0_ftq_r;
    reg [2:0] ex0_pos_r;
    wire kill_br_w;
    wire rr0_ok_w;
    wire ex0_ok_w;
    wire [31:0] tgt_w;
    wire cond_w;
    wire taken_w;
    wire wrong_w;
    wire rd_link_w;
    wire rs1_link_w;
    assign kill_br_w = br_valid_o;
    assign rr0_ok_w = rr0_valid_i && !(fail_i && rr0_mark_i[2]) && !walk_i &&
        !(kill_br_w && younger(rr0_data_i[65:59], br_rob_o));
    assign ex0_ok_w = ex0_valid_r && !(fail_i && ex0_mark_r) && !walk_i &&
        !(kill_br_w && younger(ex0_rob_r, br_rob_o));
    edrv32_cpu2_alu u_alu0 (
        .op1_i(ex0_a_r),
        .op2_i(ex0_b_r),
        .b_i(ex0_use_imm_r ? ex0_imm_r : ex0_b_r),
        .link_i({ex0_next_r, 1'b0}),
        .sel_i(ex0_sel_r),
        .ext_i(ex0_ext_r),
        .instr_i(ex0_instr_r),
        .sum_o(spare_w[34:3]),
        .result_o(ex0_res_w),
        .pick_b_o(spare_w[35]),
        .cond_o(cond_w)
    );
    assign tgt_w = ex0_base_r + ex0_off_r;
    assign taken_w = !ex0_class_r[1] || cond_w;
    assign wrong_w = taken_w != ex0_pred_r || (taken_w && tgt_w[31:1] != ex0_pred_tgt_r);
    assign rd_link_w = ex0_instr_r[11:7] == 5'd1 || ex0_instr_r[11:7] == 5'd5;
    assign rs1_link_w = ex0_instr_r[19:15] == 5'd1 || ex0_instr_r[19:15] == 5'd5;
    assign rec_pc_o = ex0_pc_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            ex0_valid_r <= 1'b0;
            br_valid_o <= 1'b0;
            trn_valid_o <= 1'b0;
            ck_done_o <= 1'b0;
            jal_valid_o <= 1'b0;
            done0_valid_o <= 1'b0;
        end else begin
            ex0_valid_r <= rr0_ok_w;
            // A conditional branch or JALR; a JAL has no checkpoint.
            br_valid_o <= ex0_ok_w && (ex0_class_r[1] || ex0_class_r[3]) && wrong_w;
            trn_valid_o <= ex0_ok_w && |ex0_class_r;
            ck_done_o <= ex0_ok_w && (ex0_class_r[1] || ex0_class_r[3]);
            // spec 5.3.6: only a JAL predicted taken here can have a wrong target.
            jal_valid_o <= ex0_ok_w && ex0_class_r[2] && ex0_pred_r && wrong_w;
            done0_valid_o <= ex0_ok_w;
        end
    end
    always @(posedge clk_i) begin
        ex0_mark_r <= rr0_mark_i[1];
        ex0_rob_r <= rr0_data_i[65:59];
        ex0_exp_r <= rr0_data_i[66];
        ex0_ck_r <= rr0_data_i[73:69];
        ex0_class_r <= class0_w[3:1];
        ex0_instr_r <= i0_w;
        ex0_a_r <= i0_w[6:0] == 7'b0010111 ? {pc_w, 1'b0} : rr0_a_w;
        ex0_b_r <= rr0_b_w;
        ex0_imm_r <= imm0_w;
        ex0_sel_r <= sel0_w;
        ex0_ext_r <= ext0_w;
        ex0_use_imm_r <= use_imm0_w;
        ex0_pc_r <= pc_w;
        ex0_next_r <= next_w;
        ex0_base_r <= class0_w[3] ? rr0_a_w : {pc_w, 1'b0};
        ex0_off_r <= off_w;
        ex0_pred_r <= pred_here_w;
        ex0_pred_tgt_r <= ftq_target_i;
        ex0_ftq_r <= ftq_o;
        ex0_pos_r <= pos_w;

        br_pc_o <= taken_w ? tgt_w[31:1] : ex0_next_r;
        br_rob_o <= ex0_rob_r;
        br_ck_o <= ex0_ck_r;
        trn_ftq_o <= ex0_ftq_r;
        trn_pos_o <= ex0_pos_r;
        trn_cond_o <= ex0_class_r[1];
        trn_jalr_o <= ex0_class_r[3];
        trn_call_o <= !ex0_class_r[1] && rd_link_w;
        trn_ret_o <= ex0_class_r[3] && rs1_link_w && !rd_link_w;
        trn_taken_o <= taken_w;
        trn_mispredict_o <= wrong_w;
        trn_target_o <= tgt_w[31:1];
        ck_done_id_o <= ex0_ck_r[3:0];
        jal_rob_o <= ex0_rob_r;
        jal_target_o <= tgt_w[31:1];

        wb0_data_o <= ex0_res_w;
        done0_rob_o <= ex0_rob_r[5:0];
        done0_exp_o <= ex0_exp_r;
    end

    // ------------------------------------------------------------------
    // ALU1 RR and EX.
    // ------------------------------------------------------------------
    wire [31:0] i1_w;
    wire [10:0] sel1_w;
    wire ext1_w;
    wire use_imm1_w;
    wire [31:0] imm1_w;
    wire zbb1_w;
    wire [1:0] zbb_sel1_w;
    reg ex1_valid_r;
    reg ex1_mark_r;
    reg ex1_three_r;
    reg ex1_long_r;
    reg ex1_zbb_r;
    reg [1:0] ex1_zbb_sel_r;
    reg [6:0] ex1_rob_r;
    reg ex1_exp_r;
    reg [31:0] ex1_instr_r;
    reg [31:0] ex1_a_r;
    reg [31:0] ex1_b_r;
    reg [31:0] ex1_imm_r;
    reg [10:0] ex1_sel_r;
    reg ex1_ext_r;
    reg ex1_use_imm_r;
    wire rr1_ok_w;
    wire ex1_ok_w;
    wire [31:0] alu1_w;
    wire pick_b_w;
    assign i1_w = rr1_data_i[31:0];
    assign rr1_ok_w = rr1_valid_i && !(fail_i && rr1_mark_i[2]) && !walk_i &&
        !(kill_br_w && younger(rr1_data_i[65:59], br_rob_o));
    assign ex1_ok_w = ex1_valid_r && !(fail_i && ex1_mark_r) && !walk_i &&
        !(kill_br_w && younger(ex1_rob_r, br_rob_o));
    edrv32_cpu3_alu_dec u_dec1 (
        .instr_i(i1_w),
        .sel_o(sel1_w),
        .ext_o(ext1_w),
        .use_imm_o(use_imm1_w),
        .imm_o(imm1_w),
        .zbb_o(zbb1_w),
        .zbb_sel_o(zbb_sel1_w)
    );
    edrv32_cpu2_alu u_alu1 (
        .op1_i(ex1_a_r),
        .op2_i(ex1_b_r),
        .b_i(ex1_use_imm_r ? ex1_imm_r : ex1_b_r),
        .link_i(32'b0),
        .sel_i(ex1_sel_r),
        .ext_i(ex1_ext_r),
        .instr_i(ex1_instr_r),
        .sum_o(spare_w[67:36]),
        .result_o(alu1_w),
        .pick_b_o(pick_b_w),
        .cond_o(spare_w[68])
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            ex1_valid_r <= 1'b0;
        else
            ex1_valid_r <= rr1_ok_w;
    end
    always @(posedge clk_i) begin
        ex1_mark_r <= rr1_mark_i[1];
        ex1_three_r <= rr1_data_i[67];
        ex1_long_r <= rr1_data_i[68];
        ex1_zbb_r <= zbb1_w;
        ex1_zbb_sel_r <= zbb_sel1_w;
        ex1_rob_r <= rr1_data_i[65:59];
        ex1_exp_r <= rr1_data_i[66];
        ex1_instr_r <= i1_w;
        ex1_a_r <= rr1_a_w;
        ex1_b_r <= rr1_b_w;
        ex1_imm_r <= imm1_w;
        ex1_sel_r <= sel1_w;
        ex1_ext_r <= ext1_w;
        ex1_use_imm_r <= use_imm1_w;
    end

    // ------------------------------------------------------------------
    // Three-cycle operations: MUL low word and slow Zbb. EX captures, M computes, and the
    // result is in the ALU1 EX slot two cycles after EX.
    // ------------------------------------------------------------------
    reg m3_valid_r;
    reg m3_zbb_r;
    reg [6:0] m3_rob_r;
    reg m3_exp_r;
    reg [31:0] zm_a_r;
    reg [31:0] zm_b_r;
    reg [1:0] zm_sel_r;
    reg [2:0] zm_bits_r;
    reg w3_valid_r;
    reg w3_zbb_r;
    reg [6:0] w3_rob_r;
    reg w3_exp_r;
    reg [31:0] zbb_res_r;
    wire [31:0] zbb_w;
    wire [31:0] mul_low_w;
    wire [31:0] mul_high_w;
    wire three_go_w;
    wire m3_ok_w;
    wire w3_ok_w;
    assign three_go_w = ex1_ok_w && ex1_three_r;
    assign m3_ok_w = m3_valid_r && !walk_i && !(kill_br_w && younger(m3_rob_r, br_rob_o));
    assign w3_ok_w = w3_valid_r && !walk_i && !(kill_br_w && younger(w3_rob_r, br_rob_o));
    edrv32_cpu2_mul u_mul (
        .clk_i(clk_i),
        .e_en_i(ex1_valid_r && (ex1_three_r || ex1_long_r) && !ex1_zbb_r),
        .funct3_i(ex1_instr_r[13:12]),
        .src1_i(ex1_a_r),
        .src2_i(ex1_b_r),
        .m_en_i(1'b1),
        .w_en_i(1'b1),
        .low_o(mul_low_w),
        .result_o(mul_high_w)
    );
    edrv32_cpu2_zbb u_zbb (
        .a_i(zm_a_r),
        .b_i(zm_b_r),
        .sel_i(zm_sel_r),
        .count_i(zm_bits_r[0]),
        .ctz_i(zm_bits_r[1]),
        .cpop_i(zm_bits_r[2]),
        .result_o(zbb_w)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            m3_valid_r <= 1'b0;
            w3_valid_r <= 1'b0;
        end else begin
            m3_valid_r <= three_go_w;
            w3_valid_r <= m3_ok_w;
        end
    end
    always @(posedge clk_i) begin
        m3_zbb_r <= ex1_zbb_r;
        m3_rob_r <= ex1_rob_r;
        m3_exp_r <= ex1_exp_r;
        zm_a_r <= ex1_a_r;
        zm_b_r <= ex1_b_r;
        zm_sel_r <= {ex1_zbb_sel_r[1], ex1_zbb_sel_r[1] ? ex1_zbb_sel_r[0] : pick_b_w};
        zm_bits_r <= {ex1_instr_r[21], ex1_instr_r[20], !ex1_instr_r[14]};
        w3_zbb_r <= m3_zbb_r;
        w3_rob_r <= m3_rob_r;
        w3_exp_r <= m3_exp_r;
        zbb_res_r <= zbb_w;
    end

    // ------------------------------------------------------------------
    // Long operations. MULH leaves the multiplier three cycles after EX; DIV and CSR start
    // in EX. The result waits in one register until long_go_i; it is in the EX slot two
    // cycles later.
    // ------------------------------------------------------------------
    localparam L_IDLE = 2'd0;
    localparam L_RUN = 2'd1;
    localparam L_DONE = 2'd2;
    localparam L_SLOT = 2'd3;
    reg [1:0] long_state_r;
    reg [2:0] mulh_r;
    reg is_div_r;
    reg [6:0] long_rob_r;
    reg long_exp_r;
    reg [31:0] long_res_r;
    reg [1:0] slot_r;
    wire long_start_w;
    wire long_kill_w;
    wire div_done_w;
    wire [31:0] div_data_w;
    wire csr_w;
    assign csr_w = ex1_instr_r[6:0] == 7'b1110011;
    assign long_start_w = ex1_ok_w && ex1_long_r;
    assign long_kill_w = walk_i || (kill_br_w && younger(long_rob_r, br_rob_o));
    assign csr_valid_o = long_start_w && csr_w;
    assign csr_instr_o = ex1_instr_r;
    assign csr_src_o = ex1_a_r;
    // A long instruction in EX starts in this cycle.
    assign long_busy_o = long_state_r != L_IDLE || (ex1_valid_r && ex1_long_r);
    assign long_done_o = long_state_r == L_DONE;
    edrv32_cpu2_div u_div (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .capture_i(ex1_valid_r && ex1_long_r && ex1_instr_r[14] && !csr_w),
        .start_i(long_start_w && ex1_instr_r[14] && !csr_w),
        .funct3_i(ex1_instr_r[14:12]),
        .src1_i(ex1_a_r),
        .src2_i(ex1_b_r),
        .kill_i(long_kill_w && long_state_r != L_IDLE),
        .busy_o(spare_w[69]),
        .done_o(div_done_w),
        .data_o(div_data_w),
        .write_i(div_done_w && long_state_r == L_RUN)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            long_state_r <= L_IDLE;
            mulh_r <= 3'b000;
            slot_r <= 2'b00;
        end else begin
            mulh_r <= {mulh_r[1:0], long_start_w && !csr_w && !ex1_instr_r[14]} &
                {3{!long_kill_w}};
            slot_r <= {slot_r[0], long_go_i} & {2{!long_kill_w}};
            case (long_state_r)
                L_IDLE: if (long_start_w) long_state_r <= csr_w ? L_DONE : L_RUN;
                L_RUN: if (long_kill_w) long_state_r <= L_IDLE;
                    else if (div_done_w || mulh_r[2]) long_state_r <= L_DONE;
                L_DONE: if (long_kill_w) long_state_r <= L_IDLE;
                    else if (long_go_i) long_state_r <= L_SLOT;
                L_SLOT: if (long_kill_w || slot_r[1]) long_state_r <= L_IDLE;
                default: long_state_r <= L_IDLE;
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (long_start_w) begin
            long_rob_r <= ex1_rob_r;
            long_exp_r <= ex1_exp_r;
            is_div_r <= ex1_instr_r[14];
        end
        if (long_start_w && csr_w)
            long_res_r <= csr_rdata_i;
        else if (long_state_r == L_RUN)
            long_res_r <= is_div_r ? div_data_w : mul_high_w;
    end

    // ------------------------------------------------------------------
    // ALU1 EX slot and WB. The issue queue keeps single-cycle instructions out of a slot
    // that a three-cycle or long result uses.
    // ------------------------------------------------------------------
    wire long_slot_w;
    assign long_slot_w = long_state_r == L_SLOT && slot_r[1];
    assign ex1_res_w = w3_valid_r ? (w3_zbb_r ? zbb_res_r : mul_low_w) :
        long_slot_w ? long_res_r : alu1_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            done1_valid_o <= 1'b0;
        else
            done1_valid_o <= w3_ok_w || (long_slot_w && !long_kill_w) ||
                (ex1_ok_w && !ex1_three_r && !ex1_long_r);
    end
    always @(posedge clk_i) begin
        wb1_data_o <= ex1_res_w;
        done1_rob_o <= w3_valid_r ? w3_rob_r[5:0] : long_slot_w ? long_rob_r[5:0] :
            ex1_rob_r[5:0];
        done1_exp_o <= w3_valid_r ? w3_exp_r : long_slot_w ? long_exp_r : ex1_exp_r;
    end

    // ------------------------------------------------------------------
    // ALU2 RR, EX and WB: single-cycle instructions only.
    // ------------------------------------------------------------------
    wire [31:0] i2_w;
    wire [10:0] sel2_w;
    wire ext2_w;
    wire use_imm2_w;
    wire [31:0] imm2_w;
    reg ex2_valid_r;
    reg ex2_mark_r;
    reg [6:0] ex2_rob_r;
    reg ex2_exp_r;
    reg [31:0] ex2_instr_r;
    reg [31:0] ex2_a_r;
    reg [31:0] ex2_b_r;
    reg [31:0] ex2_imm_r;
    reg [10:0] ex2_sel_r;
    reg ex2_ext_r;
    reg ex2_use_imm_r;
    wire rr2_ok_w;
    wire ex2_ok_w;
    assign i2_w = rr2_data_i[31:0];
    assign rr2_ok_w = rr2_valid_i && !(fail_i && rr2_mark_i[2]) && !walk_i &&
        !(kill_br_w && younger(rr2_data_i[65:59], br_rob_o));
    assign ex2_ok_w = ex2_valid_r && !(fail_i && ex2_mark_r) && !walk_i &&
        !(kill_br_w && younger(ex2_rob_r, br_rob_o));
    edrv32_cpu3_alu_dec u_dec2 (
        .instr_i(i2_w),
        .sel_o(sel2_w),
        .ext_o(ext2_w),
        .use_imm_o(use_imm2_w),
        .imm_o(imm2_w),
        .zbb_o(spare_w[70]),
        .zbb_sel_o(spare_w[72:71])
    );
    edrv32_cpu2_alu u_alu2 (
        .op1_i(ex2_a_r),
        .op2_i(ex2_b_r),
        .b_i(ex2_use_imm_r ? ex2_imm_r : ex2_b_r),
        .link_i(32'b0),
        .sel_i(ex2_sel_r),
        .ext_i(ex2_ext_r),
        .instr_i(ex2_instr_r),
        .sum_o(spare_w[104:73]),
        .result_o(ex2_res_w),
        .pick_b_o(spare_w[105]),
        .cond_o(spare_w[106])
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            ex2_valid_r <= 1'b0;
            done2_valid_o <= 1'b0;
        end else begin
            ex2_valid_r <= rr2_ok_w;
            done2_valid_o <= ex2_ok_w;
        end
    end
    always @(posedge clk_i) begin
        ex2_mark_r <= rr2_mark_i[1];
        ex2_rob_r <= rr2_data_i[65:59];
        ex2_exp_r <= rr2_data_i[66];
        ex2_instr_r <= i2_w;
        ex2_a_r <= rr2_a_w;
        ex2_b_r <= rr2_b_w;
        ex2_imm_r <= imm2_w;
        ex2_sel_r <= sel2_w;
        ex2_ext_r <= ext2_w;
        ex2_use_imm_r <= use_imm2_w;
        wb2_data_o <= ex2_res_w;
        done2_rob_o <= ex2_rob_r[5:0];
        done2_exp_o <= ex2_exp_r;
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{rr0_data_i[89:86], rr0_data_i[68:67], rr0_data_i[58:50],
        class0_w[0], rr1_data_i[71:69], rr1_data_i[58:50], rr2_data_i[71:66],
        rr2_data_i[58:50], ex0_rob_r[6], ex1_rob_r[6], ex2_rob_r[6], ex0_ck_r[4], spare_w,
        tgt_w[0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
