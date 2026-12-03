// File: edrv32_cpu2_backend2.v
// Spec: cpu-v2-spec 2.3, 5.1-5.4, 6; design 2026-11-30-cpu2-rewrite-microarch (W2).
// Description: Dual-issue in-order D/E/M/W/WB pipeline. Each stage holds one group of up
// to two instructions that advances as a unit; registers are kept per pipe and one swap
// bit says that pipe 1 holds the older one. Pipe 0 executes every class, pipe 1 the
// ALU, branch, JAL and MUL classes and never faults. W is the only commit point: the
// younger one never retires before the older, and a younger exception traps one cycle
// after the older retires. A group never holds two writers of one register
// (edrv32_cpu2_ib2).
// Clock domain: clk_sys.
module edrv32_cpu2_backend2 #(
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // IB heads by age (valid, static pairing, pop) and by pipe (the rest).
    input wire [1:0] ib_valid_i,
    input wire ib_pair_i,
    output wire [1:0] ib_pop_o,
    input wire ib_swap_i,
    input wire [31:0] ib_old_instr_i,
    input wire [31:0] ib_young_instr_i,
    input wire [31:0] ib_p0_instr_i,
    input wire [31:0] ib_p1_instr_i,
    input wire [31:0] ib_p0_pc_i,
    input wire [31:0] ib_p1_pc_i,
    input wire ib_p0_known_i,
    input wire ib_err_i,
    input wire [4:0] ib_nx_a_rs1_i,
    input wire [4:0] ib_nx_b_rs1_i,
    input wire [1:0] ib_nx_p0_i,
    input wire [1:0] ib_old_fp_i,
    input wire [1:0] ib_young_fp_i,

    // The group's control transfer or predicted-taken instruction.
    input wire [1:0] ib_bx_i,
    input wire [31:0] ib_bx_instr_i,
    input wire [31:0] ib_bx_pc_i,
    input wire [113:0] ib_bx_bp_i,

    // Registered redirect to the frontend.
    output wire redir_valid_o,
    output wire [31:0] redir_pc_o,
    output wire redir_sleep_o,
    output wire irq_wake_o,

    // Registered predictor training event from E.
    output wire bpu_valid_o,
    output wire [31:0] bpu_pc_o,
    output wire [113:0] bpu_bp_o,
    output wire bpu_cond_o,
    output wire bpu_jump_o,
    output wire bpu_jalr_o,
    output wire bpu_call_o,
    output wire bpu_ret_o,
    output wire bpu_taken_o,
    output wire [31:0] bpu_target_o,
    output wire bpu_mispredict_o,

    // D$: D-stage early load query.
    output wire [31:0] dc_d_addr_o,
    output wire [2:0] dc_d_funct3_o,
    output wire dc_d_go_o,
    input wire dc_d_port_ok_i,

    // D$: E-stage access.
    output wire dc_e_port_o,
    output wire dc_e_valid_o,
    output wire [31:0] dc_e_addr_o,
    output wire [2:0] dc_e_funct3_o,
    output wire dc_e_store_o,
    output wire dc_e_fire_o,
    output wire [31:2] dc_e_early_addr_o,
    input wire dc_e_hit_i,
    input wire [31:0] dc_e_data_i,

    // D$: older stores still in M and W for load conflict checks.
    output wire dc_m_store_o,
    output wire [31:0] dc_m_addr_o,
    output wire dc_w_store_o,
    output wire [31:0] dc_w_addr_o,

    // D$: M-stage lookup result of the access that left E.
    input wire dc_m_hit_i,
    input wire dc_m_way_i,
    input wire [31:0] dc_m_data_i,

    // D$: W-stage slow path, store commit and ordering.
    output wire dc_hold_o,
    output wire dc_w_req_o,
    output wire dc_w_cacheable_o,
    output wire [31:0] dc_w_req_addr_o,
    output wire [2:0] dc_w_funct3_o,
    output wire dc_w_req_store_o,
    output wire [31:0] dc_w_wdata_o,
    input wire dc_w_busy_i,
    input wire dc_w_done_i,
    input wire dc_w_err_i,
    input wire dc_w_way_i,
    input wire [31:0] dc_w_rdata_i,
    output wire dc_sq_push_o,
    output wire [31:0] dc_sq_addr_o,
    output wire [31:0] dc_sq_data_o,
    output wire [3:0] dc_sq_mask_o,
    output wire dc_sq_way_o,
    input wire dc_sq_full_i,
    input wire dc_sq_empty_i,
    input wire dc_relookup_i,
    output wire dc_w_pair_o,
    output wire dc_fencei_req_o,
    input wire dc_fencei_done_i,

    // I$ invalidate for FENCE.I.
    output wire ic_inv_req_o,
    input wire ic_inv_done_i,

    // Interrupts and time.
    input wire irq_meip_i,
    input wire irq_msip_i,
    input wire irq_mtip_i,
    input wire [63:0] mtime_i,

    // Event inputs from the caches and frontend.
    input wire ic_miss_event_i,
    input wire dc_miss_event_i,
    input wire [7:0] fe_debug_i,

    // Debug and retirement trace (spec 3.11).
    output wire [63:0] debug_o,
    output wire [1:0] trace_valid_o,
    output wire [63:0] trace_pc_o,
    output wire [63:0] trace_instr_o,
    output wire [9:0] trace_rd_o,
    output wire [127:0] trace_rd_data_o,
    output wire [1:0] trace_rd_late_o,
    output wire [1:0] trace_mem_valid_o,
    output wire [1:0] trace_mem_store_o,
    output wire [63:0] trace_mem_addr_o,
    output wire [127:0] trace_mem_data_o,
    output wire [15:0] trace_mem_mask_o,
    output wire [1:0] trace_csr_valid_o,
    output wire [23:0] trace_csr_addr_o,
    output wire [63:0] trace_csr_data_o,
    output wire trace_late_valid_o,
    output wire [4:0] trace_late_rd_o,
    output wire [31:0] trace_late_data_o,
    output wire trace_fp_valid_o,
    output wire [4:0] trace_fp_rd_o,
    output wire [63:0] trace_fp_data_o,
    output wire trace_trap_o,
    output wire [31:0] trace_cause_o,
    output wire [31:0] trace_trap_pc_o,
    output wire [31:0] trace_tval_o
);
    // E-stage operand source.
    localparam HAS_FPU = FPU_FORMAT != "NONE";
    localparam HAS_D = FPU_FORMAT == "FD";
    localparam F_OP = 2'd0;
    localparam F_M0 = 2'd1;
    localparam F_M1 = 2'd2;
    localparam F_W0 = 2'd3;

    // ------------------------------------------------------------------
    // Pipeline registers. Prefix deN_/emN_/mwN_/wbN_ belongs to pipe N; the plain prefix
    // belongs to the whole group.
    // ------------------------------------------------------------------
    // Redirect state (registered; drives frontend and stage kills next cycle).
    reg redir_valid_r;
    reg redir_all_r;
    reg [31:0] redir_pc_r;
    reg redir_sleep_r;

    // D/E.
    reg de0_valid_r;
    reg de1_valid_r;
    reg de_swap_r;
    reg [31:0] de0_pc_r;
    reg [31:0] de1_pc_r;
    reg [31:0] de0_instr_r;
    reg [31:0] de1_instr_r;
    reg [4:0] de0_rd_r;
    reg [4:0] de1_rd_r;
    reg de0_wen_r;
    reg de1_wen_r;
    reg de0_alu_r;
    reg de0_mul_r;
    reg de1_mul_r;
    reg de0_use_imm_r;
    reg de1_use_imm_r;
    reg [31:0] de0_imm_r;
    reg [31:0] de1_imm_r;
    reg [31:0] de0_op1_r;
    reg [31:0] de0_op2_r;
    reg [31:0] de1_op1_r;
    reg [31:0] de1_op2_r;
    reg [1:0] de0_sel1_r;
    reg [1:0] de0_sel2_r;
    reg [1:0] de1_sel1_r;
    reg [1:0] de1_sel2_r;
    reg [10:0] de0_alu_sel_r;
    reg [10:0] de1_alu_sel_r;
    reg de0_ext_r;
    reg de1_ext_r;
    reg de0_zbb_r;
    reg de0_load_r;
    reg de0_store_r;
    reg de0_div_r;
    reg de0_own_r;
    reg de0_fps_r;
    reg de0_fsw_r;
    reg de0_low_r;
    reg de0_csr_r;
    reg de0_early_r;
    reg [31:0] de0_eaddr_r;
    reg de0_exc_r;
    reg [3:0] de0_cause_r;
    reg [31:0] de0_tval_r;
    reg [3:0] de0_sys_r;
    // The group's control transfer: de_bx_pipe_r is its pipe, de_bx_old_r its age.
    reg de_bx_valid_r;
    reg de_bx_pipe_r;
    reg de_bx_old_r;
    reg de_br_r;
    reg de_jump_r;
    reg de_jalr_r;
    reg de_call_r;
    reg de_ret_r;
    reg [31:0] de_target_r;
    reg de_tgt_ok_r;
    reg [31:0] de_npc_r;
    reg [113:0] de_bp_r;

    // E/M.
    reg em0_valid_r;
    reg em1_valid_r;
    reg em_swap_r;
    reg [31:0] em0_pc_r;
    reg [31:0] em1_pc_r;
    reg [31:0] em0_instr_r;
    reg [31:0] em1_instr_r;
    reg [4:0] em0_rd_r;
    reg [4:0] em1_rd_r;
    reg em0_wen_r;
    reg em1_wen_r;
    reg em0_mul_r;
    reg em1_mul_r;
    reg em0_cf_r;
    reg em1_cf_r;
    reg [31:0] em0_res_r;
    reg [31:0] em1_res_r;
    // Copies of the results for the E-stage ALU forward only (PDS card 123 round 3).
    (* keep = "true", syn_preserve = 1 *) reg [31:0] em0_fwd_r;
    (* keep = "true", syn_preserve = 1 *) reg [31:0] em1_fwd_r;
    reg em0_done_r;
    reg em0_late_r;
    reg [1:0] em0_zbb_sel_r;
    reg em0_mem_r;
    reg em0_load_r;
    reg em0_store_r;
    reg em0_cacheable_r;
    reg em0_own_r;
    reg em0_fps_r;
    reg em0_low_r;
    reg em0_csr_r;
    reg [31:0] em0_addr_r;
    reg [31:0] em0_sdata_r;
    reg [3:0] em0_sys_r;
    reg em0_exc_r;
    reg em0_aexc_r;
    wire em0_exc_w;
    reg [3:0] em_cause_r;
    reg [31:0] em_tval_r;

    // M/W.
    reg mw0_valid_r;
    reg mw1_valid_r;
    reg mw_swap_r;
    reg [31:0] mw0_pc_r;
    reg [31:0] mw1_pc_r;
    reg [31:0] mw0_instr_r;
    reg [31:0] mw1_instr_r;
    reg [4:0] mw0_rd_r;
    reg [4:0] mw1_rd_r;
    reg mw0_wen_r;
    reg mw1_wen_r;
    reg mw0_mull_r;
    reg mw1_mull_r;
    reg mw0_mulh_r;
    reg mw1_mulh_r;
    reg mw0_cf_r;
    reg mw1_cf_r;
    reg [31:0] mw0_res_r;
    reg [31:0] mw1_res_r;
    reg mw0_done_r;
    reg mw0_late_r;
    reg mw0_mem_r;
    reg mw0_store_r;
    reg mw0_cacheable_r;
    reg mw0_way_r;
    reg mw0_own_r;
    reg mw0_csr_r;
    reg [31:0] mw0_addr_r;
    reg [31:0] mw0_sdata_r;
    reg [3:0] mw0_sys_r;
    reg mw0_exc_r;
    reg [3:0] mw_cause_r;
    reg [31:0] mw_tval_r;
    reg mw_started_r;
    reg mw0_low_r;

    // WB.
    reg wb0_valid_r;
    reg wb1_valid_r;
    reg wb_swap_r;
    reg [31:0] wb0_pc_r;
    reg [31:0] wb1_pc_r;
    reg [31:0] wb0_instr_r;
    reg [31:0] wb1_instr_r;
    reg [4:0] wb0_rd_r;
    reg [4:0] wb1_rd_r;
    reg wb0_wen_r;
    reg wb1_wen_r;
    reg wb0_mulh_r;
    reg wb1_mulh_r;
    reg [31:0] wb0_res_r;
    reg [31:0] wb1_res_r;
    reg wb0_own_r;
    reg wb0_mem_r;
    reg wb0_store_r;
    reg [31:0] wb0_addr_r;
    reg [31:0] wb0_sdata_r;
    reg [31:0] wb0_low_r;
    reg wb0_csr_valid_r;
    reg [11:0] wb0_csr_addr_r;
    reg [31:0] wb0_csr_data_r;

    // Interrupt sample, ownership of the late integer write (DIV and FCVT.W) and FENCE.I
    // sequencing.
    reg irq_r;
    reg [31:0] irq_cause_r;
    reg late_owned_r;
    reg [4:0] late_rd_r;
    reg late_uncommitted_r;
    reg late_squash_r;
    reg [1:0] fencei_st_r;

    // Registers are read from the bank that wrote them last.
    reg [31:0] rf_bank_r;
    // spec 5.2: pipe-0 rs1 and its early base select, set a cycle ahead from the IB.
    reg [4:0] d0_rs1_r;
    reg [4:0] d0_epick_r;

    // ------------------------------------------------------------------
    // Flush and effective valids.
    // ------------------------------------------------------------------
    wire flush_any_w;
    wire flush_all_w;
    wire de0_v_w;
    wire de1_v_w;
    wire de_v_w;
    wire em0_v_w;
    wire em1_v_w;
    wire em_v_w;
    wire mw0_v_w;
    wire mw1_v_w;
    wire mw_v_w;
    assign flush_any_w = redir_valid_r;
    assign flush_all_w = redir_valid_r && redir_all_r;
    assign de0_v_w = de0_valid_r && !flush_any_w;
    assign de1_v_w = de1_valid_r && !flush_any_w;
    assign de_v_w = de0_v_w || de1_v_w;
    assign em0_v_w = em0_valid_r && !flush_all_w;
    assign em1_v_w = em1_valid_r && !flush_all_w;
    assign em_v_w = em0_v_w || em1_v_w;
    assign mw0_v_w = mw0_valid_r && !flush_all_w;
    assign mw1_v_w = mw1_valid_r && !flush_all_w;
    assign mw_v_w = mw0_v_w || mw1_v_w;

    // ------------------------------------------------------------------
    // D stage: pipe 0 decode. The IB predecode marks every legal word outside class S, so
    // only class S is checked here; the other classes use the bits that tell legal words
    // apart. An illegal word may match one of them, but it traps at W.
    // ------------------------------------------------------------------
    // ZEXT.H, or SEXT.B/SEXT.H, among the legal OP and OP-IMM words of the ALU.
    /* verilator lint_off UNUSEDSIGNAL */
    function is_ext;
        input [31:0] instr_i;
        input opreg_i;
        input opimm_i;
        is_ext = (opreg_i && instr_i[27]) ||
            (opimm_i && instr_i[14:12] == 3'd1 && instr_i[29]);
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */

    wire [31:0] d0_instr_w;
    wire [6:0] d0_op_w;
    wire [2:0] d0_f3_w;
    wire [4:0] d0_rd_w;
    wire [4:0] d0_rs1_w;
    wire [4:0] d0_rs2_w;
    wire d0_lui_w;
    wire d0_auipc_w;
    wire d0_jal_w;
    wire d0_jalr_w;
    wire d0_load_w;
    wire d0_store_w;
    wire d0_opimm_w;
    wire d0_opreg_w;
    wire d0_mul_w;
    wire d0_div_w;
    wire d0_zba_w;
    wire d0_ext_w;
    wire d0_zbb_w;
    wire d0_next_w;
    wire d0_flw_w;
    wire d0_fsw_w;
    wire d0_double_w;
    wire d0_fps_w;
    wire d0_f2i_w;
    wire d0_fence_w;
    wire d0_fencei_w;
    wire d0_csr_w;
    wire d0_ecall_w;
    wire d0_ebreak_w;
    wire d0_mret_w;
    wire d0_wfi_w;
    wire d0_legal_w;
    wire d0_alu_w;
    wire d0_wen_w;
    wire [31:0] d0_imm_w;
    assign d0_instr_w = ib_p0_instr_i;
    assign d0_op_w = d0_instr_w[6:0];
    assign d0_f3_w = d0_instr_w[14:12];
    assign d0_rd_w = d0_instr_w[11:7];
    assign d0_rs1_w = d0_instr_w[19:15];
    assign d0_rs2_w = d0_instr_w[24:20];
    assign d0_lui_w = d0_op_w == 7'b0110111;
    assign d0_auipc_w = d0_op_w == 7'b0010111;
    assign d0_jal_w = d0_op_w == 7'b1101111;
    assign d0_jalr_w = d0_op_w == 7'b1100111;
    // FLW and FSW share the integer memory path. An FP word with instr[29] set finishes in
    // M and writes the integer RF when instr[31] is set without instr[28].
    assign d0_flw_w = HAS_FPU && d0_op_w == 7'b0000111;
    assign d0_fsw_w = HAS_FPU && d0_op_w == 7'b0100111;
    // FLD and FSD leave E as two words, low word first (spec fpu 5.5).
    assign d0_double_w = HAS_D && (d0_flw_w || d0_fsw_w) && d0_f3_w[0];
    assign d0_fps_w = HAS_FPU && d0_op_w == 7'b1010011 && d0_instr_w[29];
    assign d0_f2i_w = HAS_FPU && d0_op_w == 7'b1010011 && d0_instr_w[31:28] == 4'b1100;
    assign d0_load_w = d0_op_w == 7'b0000011 || d0_flw_w;
    assign d0_store_w = d0_op_w == 7'b0100011 || d0_fsw_w;
    // Zbb words that finish in M: MIN/MAX; CLZ/CTZ/CPOP (SEXT has bit 22 set); REV8 and
    // ORC.B (RORI has bit 27 clear).
    assign d0_zbb_w = (d0_op_w == 7'b0110011 && d0_instr_w[25] && d0_instr_w[27]) ||
        (d0_op_w == 7'b0010011 && d0_instr_w[29] && d0_f3_w[1:0] == 2'd1 &&
        (d0_f3_w[2] ? d0_instr_w[27] : !d0_instr_w[22]));
    assign d0_opimm_w = d0_op_w == 7'b0010011 && !d0_zbb_w;
    assign d0_zba_w = d0_op_w == 7'b0110011 && !d0_instr_w[25] &&
        d0_instr_w[30:29] == 2'b01;
    assign d0_opreg_w = d0_op_w == 7'b0110011 && !d0_instr_w[25] && !d0_zba_w;
    assign d0_ext_w = is_ext(d0_instr_w, d0_opreg_w, d0_opimm_w);
    assign d0_mul_w = d0_op_w == 7'b0110011 && d0_instr_w[25] && !d0_instr_w[27] &&
        !d0_f3_w[2];
    assign d0_div_w = d0_op_w == 7'b0110011 && d0_instr_w[25] && !d0_instr_w[27] &&
        d0_f3_w[2];
    assign d0_fence_w = d0_op_w == 7'b0001111 && d0_f3_w == 3'd0;
    assign d0_fencei_w = d0_op_w == 7'b0001111 && d0_f3_w == 3'd1;
    assign d0_csr_w = d0_op_w == 7'b1110011 && d0_f3_w != 3'd0 && d0_f3_w != 3'd4;
    assign d0_ecall_w = d0_instr_w == 32'h00000073;
    assign d0_ebreak_w = d0_instr_w == 32'h00100073;
    assign d0_mret_w = d0_instr_w == 32'h30200073;
    assign d0_wfi_w = d0_instr_w == 32'h10500073;
    assign d0_legal_w = ib_p0_known_i || d0_fence_w || d0_fencei_w || d0_csr_w ||
        d0_ecall_w || d0_ebreak_w || d0_mret_w || d0_wfi_w;
    assign d0_alu_w = d0_lui_w || d0_auipc_w || d0_jal_w || d0_jalr_w || d0_opimm_w ||
        d0_opreg_w || d0_zba_w;
    assign d0_wen_w = (d0_alu_w || (d0_load_w && !d0_flw_w) || d0_mul_w || d0_csr_w ||
        d0_zbb_w || (d0_fps_w && d0_instr_w[31] && !d0_instr_w[28])) && d0_rd_w != 5'd0;
    // FENCE.I and WFI resume at PC + 4, which they compute in E like AUIPC. Other class S
    // words, except CSR, compute it too and do not use it.
    assign d0_next_w = d0_instr_w[6:2] == 5'b00011 ||
        (d0_instr_w[6:2] == 5'b11100 && !d0_csr_w);
    // An extension shifts by zero (edrv32_cpu2_shift).
    assign d0_imm_w = d0_next_w ? 32'd4 :
        d0_lui_w || d0_auipc_w ? {d0_instr_w[31:12], 12'b0} :
        {{20{d0_instr_w[31]}}, d0_instr_w[31:25],
        d0_store_w ? d0_instr_w[11:7] :
        {d0_instr_w[24:23], d0_instr_w[22:20] & ~{3{d0_ext_w}}}};

    // ------------------------------------------------------------------
    // D stage: pipe 1 decode. The IB predecode admits only legal ALU, control transfer
    // and MUL words.
    // ------------------------------------------------------------------
    wire [31:0] d1_instr_w;
    wire [4:0] d1_rd_w;
    wire [4:0] d1_rs1_w;
    wire [4:0] d1_rs2_w;
    wire d1_lui_w;
    wire d1_auipc_w;
    wire d1_jal_w;
    wire d1_br_w;
    wire d1_opimm_w;
    wire d1_opreg_w;
    wire d1_mul_w;
    wire d1_zba_w;
    wire d1_ext_w;
    wire d1_wen_w;
    wire [31:0] d1_imm_w;
    assign d1_instr_w = ib_p1_instr_i;
    assign d1_rd_w = d1_instr_w[11:7];
    assign d1_rs1_w = d1_instr_w[19:15];
    assign d1_rs2_w = d1_instr_w[24:20];
    assign d1_lui_w = d1_instr_w[6:2] == 5'b01101;
    assign d1_auipc_w = d1_instr_w[6:2] == 5'b00101;
    assign d1_jal_w = d1_instr_w[6:2] == 5'b11011;
    assign d1_br_w = d1_instr_w[6:2] == 5'b11000;
    assign d1_opimm_w = d1_instr_w[6:2] == 5'b00100;
    assign d1_opreg_w = d1_instr_w[6:2] == 5'b01100 && !d1_instr_w[25];
    assign d1_mul_w = d1_instr_w[6:2] == 5'b01100 && d1_instr_w[25];
    assign d1_zba_w = d1_opreg_w && d1_instr_w[30:29] == 2'b01;
    assign d1_ext_w = is_ext(d1_instr_w, d1_opreg_w, d1_opimm_w);
    assign d1_wen_w = !d1_br_w && d1_rd_w != 5'd0;
    assign d1_imm_w = d1_lui_w || d1_auipc_w ? {d1_instr_w[31:12], 12'b0} :
        {{20{d1_instr_w[31]}}, d1_instr_w[31:23],
        d1_instr_w[22:20] & ~{3{d1_ext_w}}};

    // ALU select (edrv32_cpu2_alu): add, sub, shift, slt, sltu, four logic truth table
    // bits for {op1, b}, zba, link. sub_i also inverts b in the logic operations. LUI and
    // AUIPC add the immediate to zero or the PC. pass_i returns op1 for words that finish
    // in M or W; a MUL result ignores the ALU.
    function [10:0] alu_sel;
        input [2:0] funct3_i;
        input sub_i;
        input zba_i;
        input arith_i;
        input upper_i;
        input link_i;
        input ext_i;
        input pass_i;
        reg op;
        reg xor_op;
        reg or_op;
        reg and_op;
        begin
            op = arith_i && !ext_i;
            xor_op = op && funct3_i == 3'd4;
            or_op = op && funct3_i == 3'd6;
            and_op = op && funct3_i == 3'd7;
            alu_sel[0] = upper_i || (op && funct3_i == 3'd0 && !sub_i);
            alu_sel[1] = op && funct3_i == 3'd0 && sub_i;
            alu_sel[2] = (op && funct3_i[1:0] == 2'd1) || ext_i;
            alu_sel[3] = op && funct3_i == 3'd2;
            alu_sel[4] = op && funct3_i == 3'd3;
            alu_sel[5] = sub_i && (xor_op || or_op);
            alu_sel[6] = !sub_i && (xor_op || or_op);
            alu_sel[7] = pass_i || or_op || (sub_i ? and_op : xor_op);
            alu_sel[8] = pass_i || or_op || (sub_i ? xor_op : and_op);
            alu_sel[9] = zba_i;
            alu_sel[10] = link_i;
        end
    endfunction
    wire [10:0] d0_alu_sel_w;
    wire [10:0] d1_alu_sel_w;
    assign d0_alu_sel_w = alu_sel(d0_f3_w, d0_opreg_w && d0_instr_w[30], d0_zba_w,
        d0_opimm_w || d0_opreg_w, d0_lui_w || d0_auipc_w || d0_next_w,
        d0_jal_w || d0_jalr_w, d0_ext_w, d0_csr_w || d0_zbb_w);
    assign d1_alu_sel_w = alu_sel(d1_instr_w[14:12], d1_opreg_w && d1_instr_w[30],
        d1_zba_w, d1_opimm_w || (d1_opreg_w && !d1_zba_w), d1_lui_w || d1_auipc_w,
        d1_jal_w, d1_ext_w, 1'b0);

    // The group's control transfer.
    wire dx_br_w;
    wire dx_jal_w;
    wire dx_jalr_w;
    wire dx_link1_w;
    wire dx_linkd_w;
    wire [31:0] dx_target_w;
    assign dx_br_w = ib_bx_instr_i[6:0] == 7'b1100011 && ib_bx_instr_i[14:13] != 2'b01;
    assign dx_jal_w = ib_bx_instr_i[6:0] == 7'b1101111;
    assign dx_jalr_w = ib_bx_instr_i[6:0] == 7'b1100111 && ib_bx_instr_i[14:12] == 3'd0;
    // RAS hints (RISC-V unprivileged 2.5): x1/x5 are link registers.
    assign dx_link1_w = ib_bx_instr_i[19:15] == 5'd1 || ib_bx_instr_i[19:15] == 5'd5;
    assign dx_linkd_w = ib_bx_instr_i[11:7] == 5'd1 || ib_bx_instr_i[11:7] == 5'd5;
    assign dx_target_w = ib_bx_pc_i + (dx_jal_w ?
        {{12{ib_bx_instr_i[31]}}, ib_bx_instr_i[19:12], ib_bx_instr_i[20],
        ib_bx_instr_i[30:21], 1'b0} :
        {{20{ib_bx_instr_i[31]}}, ib_bx_instr_i[7], ib_bx_instr_i[30:25],
        ib_bx_instr_i[11:8], 1'b0});

    // ------------------------------------------------------------------
    // D stage: RF read (two write banks, four read copies each).
    // ------------------------------------------------------------------
    wire rf0_we_w;
    wire [4:0] rf0_wa_w;
    wire [31:0] rf0_wd_w;
    wire rf1_we_w;
    wire [31:0] rf1_wd_w;
    wire [31:0] rf0_a_w;
    wire [31:0] rf0_b_w;
    wire [31:0] rf0_c_w;
    wire [31:0] rf0_d_w;
    wire [31:0] rf1_a_w;
    wire [31:0] rf1_b_w;
    wire [31:0] rf1_c_w;
    wire [31:0] rf1_d_w;
    edrv32_ram_cpu2_rf u_rf0_a (
        .clk_i(clk_i),
        .wr_en_i(rf0_we_w),
        .wr_addr_i(rf0_wa_w),
        .wr_data_i(rf0_wd_w),
        .rd_addr_i(d0_rs1_r),
        .rd_data_o(rf0_a_w)
    );
    edrv32_ram_cpu2_rf u_rf0_b (
        .clk_i(clk_i),
        .wr_en_i(rf0_we_w),
        .wr_addr_i(rf0_wa_w),
        .wr_data_i(rf0_wd_w),
        .rd_addr_i(d0_rs2_w),
        .rd_data_o(rf0_b_w)
    );
    edrv32_ram_cpu2_rf u_rf0_c (
        .clk_i(clk_i),
        .wr_en_i(rf0_we_w),
        .wr_addr_i(rf0_wa_w),
        .wr_data_i(rf0_wd_w),
        .rd_addr_i(d1_rs1_w),
        .rd_data_o(rf0_c_w)
    );
    edrv32_ram_cpu2_rf u_rf0_d (
        .clk_i(clk_i),
        .wr_en_i(rf0_we_w),
        .wr_addr_i(rf0_wa_w),
        .wr_data_i(rf0_wd_w),
        .rd_addr_i(d1_rs2_w),
        .rd_data_o(rf0_d_w)
    );
    edrv32_ram_cpu2_rf u_rf1_a (
        .clk_i(clk_i),
        .wr_en_i(rf1_we_w),
        .wr_addr_i(wb1_rd_r),
        .wr_data_i(rf1_wd_w),
        .rd_addr_i(d0_rs1_r),
        .rd_data_o(rf1_a_w)
    );
    edrv32_ram_cpu2_rf u_rf1_b (
        .clk_i(clk_i),
        .wr_en_i(rf1_we_w),
        .wr_addr_i(wb1_rd_r),
        .wr_data_i(rf1_wd_w),
        .rd_addr_i(d0_rs2_w),
        .rd_data_o(rf1_b_w)
    );
    edrv32_ram_cpu2_rf u_rf1_c (
        .clk_i(clk_i),
        .wr_en_i(rf1_we_w),
        .wr_addr_i(wb1_rd_r),
        .wr_data_i(rf1_wd_w),
        .rd_addr_i(d1_rs1_w),
        .rd_data_o(rf1_c_w)
    );
    edrv32_ram_cpu2_rf u_rf1_d (
        .clk_i(clk_i),
        .wr_en_i(rf1_we_w),
        .wr_addr_i(wb1_rd_r),
        .wr_data_i(rf1_wd_w),
        .rd_addr_i(d1_rs2_w),
        .rd_data_o(rf1_d_w)
    );

    // ------------------------------------------------------------------
    // D stage: bypass and hazards. D never issues during a flush, so these use the raw
    // stage valids.
    // ------------------------------------------------------------------
    wire div_busy_w;
    wire div_done_w;
    wire [31:0] div_data_w;
    wire cvt_valid_w;
    wire [31:0] cvt_data_w;
    wire late_done_w;
    wire late_owned_w;
    wire [31:0] late_data_w;
    // FPU signals (spec 5.6).
    wire fp_fs_off_w;
    wire [2:0] fp_frm_w;
    wire fp_wait_w;
    wire fp_illegal_w;
    wire [31:0] fp_store_w;
    wire [31:0] fp_result_w;
    wire fp_conflict_w;
    wire [4:0] fp_flags_w;
    wire fp_dirty_w;
    wire [31:0] mul_low_w;
    wire [31:0] mul_result_w;
    wire de0_fwd_ok_w;
    wire em0_res_ok_w;
    wire mw0_res_ok_w;
    assign late_done_w = div_done_w || cvt_valid_w;
    // Without an FPU only DIV writes late, so its own state is enough.
    assign late_owned_w = HAS_FPU ? late_owned_r : div_busy_w;
    assign late_data_w = cvt_valid_w ? cvt_data_w : div_data_w;
    // spec 5.2: E producers that finish in E (ALU/link) or early loads forward from EM.
    assign de0_fwd_ok_w = de0_alu_r || (de0_load_r && de0_early_r);
    assign em0_res_ok_w = em0_done_r && !em0_late_r;
    assign mw0_res_ok_w = mw0_done_r && !mw0_late_r;

    // Register use of a legal instruction. An illegal one may stall on a stray field
    // before it traps. fp_i holds the FP bits of the word.
    /* verilator lint_off UNUSEDSIGNAL */
    function use_rs1;
        input [31:0] instr_i;
        input [1:0] fp_i;
        use_rs1 = instr_i[4:2] != 3'b101 && instr_i[6:2] != 5'b11011 &&
            instr_i[6:2] != 5'b00011 && !(instr_i[6:2] == 5'b11100 && instr_i[14]) &&
            !fp_i[0];
    endfunction
    function use_rs2;
        input [31:0] instr_i;
        use_rs2 = instr_i[5:2] == 4'b1000 || instr_i[6:2] == 5'b01100;
    endfunction
    function late_hazard;
        // Conflict with DIV or FCVT.W. FCVT.W itself waits for the owner in E.
        input [31:0] instr_i;
        input [1:0] fp_i;
        reg is_div;
        reg writes;
        begin
            // MIN/MAX also have bits 25 and 14 set, and bit 27.
            is_div = instr_i[6:2] == 5'b01100 && instr_i[25] && instr_i[14] &&
                !instr_i[27];
            writes = instr_i[11:7] != 5'd0 && instr_i[5:2] != 4'b1000 && !fp_i[1];
            late_hazard = (is_div && (late_owned_w || (de0_valid_r && de0_own_r))) ||
                (writes && ((late_owned_w && late_rd_r == instr_i[11:7]) ||
                (de0_valid_r && de0_own_r && de0_rd_r == instr_i[11:7])));
        end
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */

    // Completed or in-flight writers of a source: {wb1, wb0, mw1, mw0, em1, em0}. The two
    // pipes of a stage never write the same register (edrv32_cpu2_ib2), and rd is not x0.
    function [5:0] src_match;
        input [4:0] rs_i;
        src_match = {wb1_valid_r && wb1_wen_r && wb1_rd_r == rs_i,
            wb0_valid_r && wb0_wen_r && wb0_rd_r == rs_i,
            mw1_valid_r && mw1_wen_r && mw1_rd_r == rs_i,
            mw0_valid_r && mw0_wen_r && mw0_rd_r == rs_i,
            em1_valid_r && em1_wen_r && em1_rd_r == rs_i,
            em0_valid_r && em0_wen_r && em0_rd_r == rs_i};
    endfunction

    function src_stall;
        // The newest writer cannot supply the value in time.
        input [4:0] rs_i;
        input use_i;
        input [3:0] match_i;
        begin
            src_stall = 1'b0;
            if (!use_i || rs_i == 5'd0)
                src_stall = 1'b0;
            else if ((late_owned_w && late_rd_r == rs_i) ||
                (de0_valid_r && de0_own_r && de0_rd_r == rs_i))
                src_stall = 1'b1;
            else if (de0_valid_r && de0_wen_r && de0_rd_r == rs_i)
                src_stall = !de0_fwd_ok_w;
            else if (de1_valid_r && de1_wen_r && de1_rd_r == rs_i)
                src_stall = de1_mul_r;
            else if (match_i[0])
                src_stall = !em0_res_ok_w && !em0_load_r;
            else if (match_i[1])
                src_stall = em1_mul_r;
            else if (match_i[2])
                src_stall = !mw0_res_ok_w;
            else if (match_i[3])
                src_stall = mw1_mulh_r;
        end
    endfunction

    function [2:0] src_fwd;
        // {from M1 next cycle, from M0 next cycle, pending load in M}; zero when the value
        // is available in D. Not used when src_stall holds the instruction (card 127).
        input [4:0] rs_i;
        input use_i;
        input em0_match_i;
        begin
            src_fwd = 3'b000;
            if (!use_i)
                src_fwd = 3'b000;
            else if (de0_valid_r && de0_wen_r && de0_rd_r == rs_i)
                src_fwd = 3'b010;
            else if (de1_valid_r && de1_wen_r && de1_rd_r == rs_i)
                src_fwd = 3'b100;
            else
                src_fwd = {2'b00, em0_match_i && !em0_res_ok_w};
        end
    endfunction

    function [6:0] src_pick;
        // {mulh, mull, completed-value select}. mulh/mull: the newest value is the MULH
        // finishing in WB or the low word of the MUL in W (spec 5.4).
        input [5:0] match_i;
        input bank_i;
        reg in_m;
        reg in_w;
        reg in_wb;
        begin
            in_m = match_i[0] || match_i[1];
            in_w = match_i[2] || match_i[3];
            in_wb = match_i[4] || match_i[5];
            src_pick = {!in_m && !in_w &&
                ((match_i[4] && wb0_mulh_r) || (match_i[5] && wb1_mulh_r)),
                !in_m && ((match_i[2] && mw0_mull_r) || (match_i[3] && mw1_mull_r)),
                !in_m && !in_w, !in_m, in_m ? match_i[1] : match_i[3],
                !in_wb, in_wb ? match_i[5] : bank_i};
        end
    endfunction

    function [31:0] bypass;
        // Newest completed value, except a MUL in W or a MULH in WB (see src_pick): one
        // 8:1 mux whose RF bank bit joins only the last select. x0 is zeroed by the user.
        input [4:0] sel_i;
        input [31:0] bank0_i;
        input [31:0] bank1_i;
        begin
            if (sel_i[4])
                bypass = sel_i[1] ? (sel_i[0] ? bank1_i : bank0_i) :
                    (sel_i[0] ? wb1_res_r : wb0_res_r);
            else
                bypass = sel_i[3] ? (sel_i[2] ? mw1_res_r : mw0_res_r) :
                    (sel_i[2] ? em1_res_r : em0_res_r);
        end
    endfunction

    wire [5:0] d_old_match1_w;
    wire [5:0] d_old_match2_w;
    wire [5:0] d_young_match1_w;
    wire [5:0] d_young_match2_w;
    wire [2:0] d_old_src1_w;
    wire [2:0] d_old_src2_w;
    wire [2:0] d_young_src1_w;
    wire [2:0] d_young_src2_w;
    wire [6:0] d_old_pick1_w;
    wire [6:0] d_old_pick2_w;
    wire [6:0] d_young_pick1_w;
    wire [6:0] d_young_pick2_w;
    wire [2:0] d0_src1_w;
    wire [2:0] d0_src2_w;
    wire [2:0] d1_src1_w;
    wire [2:0] d1_src2_w;
    wire [6:0] d0_pick1_w;
    wire [6:0] d0_pick2_w;
    wire [6:0] d1_pick1_w;
    wire [6:0] d1_pick2_w;
    wire [31:0] d0_base1_w;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [31:0] d0_ebase_w;
    /* verilator lint_on UNUSEDSIGNAL */
    wire [14:0] d0_eaddr_lo_w;
    wire [31:0] d0_base2_w;
    wire [31:0] d1_base1_w;
    wire [31:0] d1_base2_w;
    wire [31:0] d0_op1_w;
    wire [31:0] d0_op2_w;
    wire [31:0] d1_op1_w;
    wire [31:0] d1_op2_w;
    wire d_old_hazard_w;
    wire d_young_hazard_w;
    wire d_fire_w;
    wire d_pair_fire_w;
    wire d0_fire_w;
    wire d1_fire_w;
    wire d_early_ok_w;
    wire d_go_w;
    wire e_move_w;
    wire e_fire_w;
    wire e_accept_w;
    wire m_fire_w;
    wire w_advance_w;
    wire w0_move_w;
    wire w0_fire_w;
    wire w1_fire_w;
    // Hazards and operand selects are found by age, straight from the IB heads; only the
    // few select bits are steered to the pipes afterwards (PDS cards 124, 126 and 127).
    assign d_old_match1_w = src_match(ib_old_instr_i[19:15]);
    assign d_old_match2_w = src_match(ib_old_instr_i[24:20]);
    assign d_young_match1_w = src_match(ib_young_instr_i[19:15]);
    assign d_young_match2_w = src_match(ib_young_instr_i[24:20]);
    assign d_old_src1_w = src_fwd(ib_old_instr_i[19:15], use_rs1(ib_old_instr_i, ib_old_fp_i),
        d_old_match1_w[0]);
    assign d_old_src2_w = src_fwd(ib_old_instr_i[24:20], use_rs2(ib_old_instr_i),
        d_old_match2_w[0]);
    assign d_young_src1_w = src_fwd(ib_young_instr_i[19:15],
        use_rs1(ib_young_instr_i, ib_young_fp_i), d_young_match1_w[0]);
    assign d_young_src2_w = src_fwd(ib_young_instr_i[24:20], use_rs2(ib_young_instr_i),
        d_young_match2_w[0]);
    assign d_old_pick1_w = src_pick(d_old_match1_w, rf_bank_r[ib_old_instr_i[19:15]]);
    assign d_old_pick2_w = src_pick(d_old_match2_w, rf_bank_r[ib_old_instr_i[24:20]]);
    assign d_young_pick1_w = src_pick(d_young_match1_w, rf_bank_r[ib_young_instr_i[19:15]]);
    assign d_young_pick2_w = src_pick(d_young_match2_w, rf_bank_r[ib_young_instr_i[24:20]]);
    assign d0_src1_w = ib_swap_i ? d_young_src1_w : d_old_src1_w;
    assign d0_src2_w = ib_swap_i ? d_young_src2_w : d_old_src2_w;
    assign d1_src1_w = ib_swap_i ? d_old_src1_w : d_young_src1_w;
    assign d1_src2_w = ib_swap_i ? d_old_src2_w : d_young_src2_w;
    assign d0_pick1_w = ib_swap_i ? d_young_pick1_w : d_old_pick1_w;
    assign d0_pick2_w = ib_swap_i ? d_young_pick2_w : d_old_pick2_w;
    assign d1_pick1_w = ib_swap_i ? d_old_pick1_w : d_young_pick1_w;
    assign d1_pick2_w = ib_swap_i ? d_old_pick2_w : d_young_pick2_w;
    assign d0_base1_w = bypass(d0_pick1_w[4:0], rf0_a_w, rf1_a_w);
    assign d0_base2_w = bypass(d0_pick2_w[4:0], rf0_b_w, rf1_b_w);
    assign d1_base1_w = bypass(d1_pick1_w[4:0], rf0_c_w, rf1_c_w);
    assign d1_base2_w = bypass(d1_pick2_w[4:0], rf0_d_w, rf1_d_w);
    assign d0_op1_w = d0_auipc_w || d0_next_w ? ib_p0_pc_i : d0_lui_w || d0_rs1_w == 5'd0 ? 32'b0 :
        d0_pick1_w[5] ? mul_low_w : d0_pick1_w[6] ? mul_result_w : d0_base1_w;
    assign d0_op2_w = d0_rs2_w == 5'd0 ? 32'b0 : d0_pick2_w[5] ? mul_low_w :
        d0_pick2_w[6] ? mul_result_w : d0_base2_w;
    assign d1_op1_w = d1_auipc_w ? ib_p1_pc_i : d1_lui_w || d1_rs1_w == 5'd0 ? 32'b0 :
        d1_pick1_w[5] ? mul_low_w : d1_pick1_w[6] ? mul_result_w : d1_base1_w;
    assign d1_op2_w = d1_rs2_w == 5'd0 ? 32'b0 : d1_pick2_w[5] ? mul_low_w :
        d1_pick2_w[6] ? mul_result_w : d1_base2_w;

    // Source stalls, WAW against a late result, and its single owner.
    assign d_old_hazard_w = late_hazard(ib_old_instr_i, ib_old_fp_i) ||
        src_stall(ib_old_instr_i[19:15], use_rs1(ib_old_instr_i, ib_old_fp_i),
            d_old_match1_w[3:0]) ||
        src_stall(ib_old_instr_i[24:20], use_rs2(ib_old_instr_i), d_old_match2_w[3:0]);
    assign d_young_hazard_w = late_hazard(ib_young_instr_i, ib_young_fp_i) ||
        src_stall(ib_young_instr_i[19:15], use_rs1(ib_young_instr_i, ib_young_fp_i),
            d_young_match1_w[3:0]) ||
        src_stall(ib_young_instr_i[24:20], use_rs2(ib_young_instr_i), d_young_match2_w[3:0]);
    assign e_accept_w = !de_v_w || e_fire_w;
    // A finished late result stops issue until pipe 0 leaves its RF write port free.
    assign d_fire_w = ib_valid_i[0] && !flush_any_w && !late_done_w && !d_old_hazard_w &&
        e_accept_w;
    assign d_pair_fire_w = d_fire_w && ib_pair_i && !d_young_hazard_w;
    assign d0_fire_w = ib_swap_i ? d_pair_fire_w : d_fire_w;
    assign d1_fire_w = ib_swap_i ? d_fire_w : d_pair_fire_w;
    assign ib_pop_o = {d_pair_fire_w, d_fire_w};

    // spec 5.2: early address only from RF/completed values; stores never go early. The
    // MUL final add never feeds the D$ address (PDS card 123 round 1). A stalled source
    // already blocks d0_fire_w. The address adder has no zero for x0, so a load based on
    // x0 goes normally.
    // The address uses the select made a cycle ahead, so a load whose select changed goes
    // normally.
    assign d_early_ok_w = d0_load_w && !d0_double_w && d0_rs1_w != 5'd0 && d0_src1_w == 3'b000 &&
        d0_pick1_w[6:5] == 2'b00 && d0_epick_r == d0_pick1_w[4:0] && !ib_err_i;
    assign d_go_w = d0_fire_w && d_early_ok_w && dc_d_port_ok_i;
    // Only the D$ index bits use the select made ahead; the upper bits come from the D
    // operand, which holds the same value whenever the load goes early.
    assign d0_ebase_w = bypass(d0_epick_r, rf0_a_w, rf1_a_w);
    assign d0_eaddr_lo_w = {1'b0, d0_ebase_w[13:0]} +
        {1'b0, {2{d0_instr_w[31]}}, d0_instr_w[31:20]};
    assign dc_d_addr_o = {d0_base1_w[31:14] + {18{d0_instr_w[31]}} +
        {17'b0, d0_eaddr_lo_w[14]}, d0_eaddr_lo_w[13:0]};

    // spec 5.2: next cycle's select, assuming every stage advances (E to M, M to W, W to
    // WB) and with the bank bits after this cycle's WB writes. The late RF write port is
    // left out; a load based on it then goes normally.
    function [4:0] next_pick;
        // The select bits of src_pick (mulh/mull are not needed for the address).
        input [4:0] rs_i;
        reg [5:0] match;
        reg bank;
        reg in_m;
        reg in_w;
        reg in_wb;
        begin
            match = {mw1_valid_r && mw1_wen_r && mw1_rd_r == rs_i,
                mw0_valid_r && mw0_wen_r && mw0_rd_r == rs_i,
                em1_valid_r && em1_wen_r && em1_rd_r == rs_i,
                em0_valid_r && em0_wen_r && em0_rd_r == rs_i,
                de1_valid_r && de1_wen_r && de1_rd_r == rs_i,
                de0_valid_r && de0_wen_r && de0_rd_r == rs_i};
            bank = (wb1_valid_r && wb1_wen_r && wb1_rd_r == rs_i) ||
                (!(wb0_valid_r && wb0_wen_r && wb0_rd_r == rs_i) && rf_bank_r[rs_i]);
            in_m = match[0] || match[1];
            in_w = match[2] || match[3];
            in_wb = match[4] || match[5];
            next_pick = {!in_m && !in_w, !in_m, in_m ? match[1] : match[3], !in_wb,
                in_wb ? match[5] : bank};
        end
    endfunction
    wire [4:0] nx_pick_old_w;
    wire [4:0] nx_pick_young_w;
    wire [4:0] nx_pick_a_w;
    wire [4:0] nx_pick_b_w;
    assign nx_pick_old_w = next_pick(ib_old_instr_i[19:15]);
    assign nx_pick_young_w = next_pick(ib_young_instr_i[19:15]);
    assign nx_pick_a_w = next_pick(ib_nx_a_rs1_i);
    assign nx_pick_b_w = next_pick(ib_nx_b_rs1_i);
    always @(posedge clk_i) begin
        case (ib_nx_p0_i)
            2'd0: begin
                d0_rs1_r <= ib_old_instr_i[19:15];
                d0_epick_r <= nx_pick_old_w;
            end
            2'd1: begin
                d0_rs1_r <= ib_young_instr_i[19:15];
                d0_epick_r <= nx_pick_young_w;
            end
            2'd2: begin
                d0_rs1_r <= ib_nx_a_rs1_i;
                d0_epick_r <= nx_pick_a_w;
            end
            default: begin
                d0_rs1_r <= ib_nx_b_rs1_i;
                d0_epick_r <= nx_pick_b_w;
            end
        endcase
    end
    assign dc_d_funct3_o = d0_f3_w;
    assign dc_d_go_o = d_go_w;

    // ------------------------------------------------------------------
    // E stage: operands and ALUs.
    // ------------------------------------------------------------------
    function [31:0] forward;
        input [1:0] sel_i;
        input [31:0] op_i;
        input [31:0] m0_i;
        input [31:0] m1_i;
        input [31:0] w0_i;
        begin
            case (sel_i)
                F_M0: forward = m0_i;
                F_M1: forward = m1_i;
                F_W0: forward = w0_i;
                default: forward = op_i;
            endcase
        end
    endfunction
    wire [31:0] e0_op1_w;
    wire [31:0] e0_op2_w;
    wire [31:0] e1_op1_w;
    wire [31:0] e1_op2_w;
    wire [31:0] e0_src1_w;
    wire [31:0] e0_src2_w;
    wire [31:0] e0_sum_w;
    wire [31:0] e1_sum_w;
    wire [31:0] e0_res_w;
    wire [31:0] e1_res_w;
    wire e0_cond_w;
    wire e1_cond_w;
    wire e0_pick_b_w;
    wire e1_pick_b_w;
    wire [1:0] e0_zbb_sel_w;
    // ALU/branch/address operands (and pipe 1 MUL) use emN_fwd_r; pipe 0 MUL, DIV, store
    // data and CSR use the same values from emN_res_r.
    assign e0_op1_w = forward(de0_sel1_r, de0_op1_r, em0_fwd_r, em1_fwd_r, mw0_res_r);
    assign e0_op2_w = forward(de0_sel2_r, de0_op2_r, em0_fwd_r, em1_fwd_r, mw0_res_r);
    assign e1_op1_w = forward(de1_sel1_r, de1_op1_r, em0_fwd_r, em1_fwd_r, mw0_res_r);
    assign e1_op2_w = forward(de1_sel2_r, de1_op2_r, em0_fwd_r, em1_fwd_r, mw0_res_r);
    assign e0_src1_w = forward(de0_sel1_r, de0_op1_r, em0_res_r, em1_res_r, mw0_res_r);
    assign e0_src2_w = forward(de0_sel2_r, de0_op2_r, em0_res_r, em1_res_r, mw0_res_r);
    edrv32_cpu2_alu u_alu0 (
        .op1_i(e0_op1_w),
        .op2_i(e0_op2_w),
        .b_i(de0_use_imm_r ? de0_imm_r : e0_op2_w),
        .link_i(de_npc_r),
        .sel_i(de0_alu_sel_r),
        .ext_i(de0_ext_r),
        .instr_i(de0_instr_r),
        .sum_o(e0_sum_w),
        .result_o(e0_res_w),
        .pick_b_o(e0_pick_b_w),
        .cond_o(e0_cond_w)
    );
    edrv32_cpu2_alu u_alu1 (
        .op1_i(e1_op1_w),
        .op2_i(e1_op2_w),
        .b_i(de1_use_imm_r ? de1_imm_r : e1_op2_w),
        .link_i(de_npc_r),
        .sel_i(de1_alu_sel_r),
        .ext_i(de1_ext_r),
        .instr_i(de1_instr_r),
        .sum_o(e1_sum_w),
        .result_o(e1_res_w),
        .pick_b_o(e1_pick_b_w),
        .cond_o(e1_cond_w)
    );

    // Zbb operations that finish in M (edrv32_cpu2_zbb sel_i): MIN/MAX are OP words; of
    // the OP-IMM words only REV8 has bits 14 and 30 set.
    assign e0_zbb_sel_w = {de0_zbb_r && !de0_instr_r[5], de0_zbb_r && (de0_instr_r[5] ?
        e0_pick_b_w : !(de0_instr_r[14] && de0_instr_r[30]))};

    // ------------------------------------------------------------------
    // E stage: control transfer.
    // ------------------------------------------------------------------
    wire e_taken_w;
    wire [31:0] e_target_w;
    /* verilator lint_off UNUSEDSIGNAL */
    wire [2:0] e_jcarry_w;
    /* verilator lint_on UNUSEDSIGNAL */
    wire [29:0] e_jneed_w;
    wire [28:0] e_jgen_w;
    wire e_tmatch_w;
    wire e_pred_taken_w;
    wire e_cf_w;
    wire e_mispredict_w;
    wire e_tmis_w;
    wire e_kill_w;
    assign e_cf_w = de_br_r || de_jump_r;
    assign e_taken_w = de_br_r ? (de_bx_pipe_r ? e1_cond_w : e0_cond_w) : de_jump_r;
    assign e_target_w = de_jalr_r ? {e0_sum_w[31:1], 1'b0} : de_target_r;
    // a + b == k without the carry chain (PDS card 126): the carry into each bit that k
    // requires must equal the carry out of the bit below. JALR always adds the immediate.
    assign e_jcarry_w = {1'b0, e0_op1_w[1:0]} + {1'b0, de0_imm_r[1:0]};
    assign e_jneed_w = e0_op1_w[31:2] ^ de0_imm_r[31:2] ^ de_bp_r[29:0];
    assign e_jgen_w = (e0_op1_w[30:2] & de0_imm_r[30:2]) |
        ((e0_op1_w[30:2] | de0_imm_r[30:2]) & ~de_bp_r[28:0]);
    assign e_tmatch_w = de_jalr_r ? e_jneed_w == {e_jgen_w, e_jcarry_w[2]} : de_tgt_ok_r;
    assign e_pred_taken_w = de_bp_r[30];
    // A predicted-taken instruction that is not a control transfer has e_taken_w = 0.
    assign e_mispredict_w = de_bx_valid_r &&
        (e_taken_w != e_pred_taken_w || (e_taken_w && !e_tmatch_w));
    assign e_tmis_w = de_bx_valid_r && e_taken_w && e_target_w[1];
    // Only a JALR can reach here with a younger instruction and a misaligned target.
    assign e_kill_w = de_bx_old_r && (e_mispredict_w || e_tmis_w);

    // ------------------------------------------------------------------
    // E stage: pipe 0 memory access.
    // ------------------------------------------------------------------
    wire e_mem_w;
    wire e_high_w;
    wire [31:0] e_addr_w;
    wire e_misaligned_w;
    wire e_cacheable_w;
    wire e_device_w;
    wire e_pma_err_w;
    wire e_csr_illegal_w;
    wire e_wait_w;
    wire e_hold_w;
    // Memory address: early loads computed theirs in D. Only FLD and FSD have funct3 3
    // here; their low word checks the alignment, so the high word only sets bit 2.
    assign e_mem_w = de0_load_r || de0_store_r;
    assign e_high_w = HAS_D && &de0_instr_r[13:12] && !de0_low_r;
    assign e_addr_w = (de0_early_r ? de0_eaddr_r : e0_sum_w) | {29'b0, e_high_w, 2'b0};
    assign e_misaligned_w = (de0_instr_r[13:12] == 2'd1 && e_addr_w[0]) ||
        (de0_instr_r[13:12] == 2'd2 && e_addr_w[1:0] != 2'd0) ||
        (de0_low_r && e_addr_w[2:0] != 3'd0);
    edrv32_cache_pma u_pma (
        .addr_i(e_addr_w),
        .execute_i(1'b0),
        .store_i(de0_store_r),
        .cacheable_o(e_cacheable_w),
        .device_o(e_device_w),
        .err_o(e_pma_err_w)
    );
    // spec 4.1: CSR legality depends only on the instruction, so it is checked here and
    // never joins the W commit path (PDS card 124).
    edrv32_cpu2_csr_check #(
        .FPU_FORMAT(FPU_FORMAT)
    ) u_csr_check (
        .instr_i(de0_instr_r),
        .fs_off_i(fp_fs_off_w),
        .illegal_o(e_csr_illegal_w)
    );
    // E waits for a forwarded load that has not completed: a failed early load in M,
    // or a load in W still on the slow path.
    assign e_wait_w =
        (de0_valid_r && (de0_sel1_r == F_M0 || de0_sel2_r == F_M0) && !em0_done_r) ||
        (de1_valid_r && (de1_sel1_r == F_M0 || de1_sel2_r == F_M0) && !em0_done_r) ||
        (de0_valid_r && (de0_sel1_r == F_W0 || de0_sel2_r == F_W0) && !mw0_done_r) ||
        (de1_valid_r && (de1_sel1_r == F_W0 || de1_sel2_r == F_W0) && !mw0_done_r);
    // spec 5.6: fp_wait_w is a register in the FPU.
    assign e_hold_w = e_wait_w || fp_wait_w || (em_v_w && !m_fire_w);
    // The low word moves to M alone; the group leaves E with the high word. Nothing can
    // hold the high word in E, so it moves to M when the low word moves to W.
    assign e_move_w = de_v_w && !e_hold_w;
    assign e_fire_w = e_move_w && !de0_low_r;

    assign dc_e_port_o = de0_v_w && e_mem_w && !de0_early_r;
    assign dc_e_valid_o = de0_v_w && e_mem_w;
    assign dc_e_addr_o = e_addr_w;
    assign dc_e_funct3_o = de0_instr_r[14:12];
    assign dc_e_store_o = de0_store_r;
    assign dc_e_early_addr_o = de0_eaddr_r[31:2];
    assign dc_e_fire_o = e_move_w && de0_valid_r && e_mem_w;

    // ------------------------------------------------------------------
    // MUL (either pipe) and DIV (pipe 0).
    // ------------------------------------------------------------------
    wire e_mul_pipe_w;
    wire div_start_w;
    wire late_start_w;
    wire late_write_w;
    assign e_mul_pipe_w = de1_valid_r && de1_mul_r;
    edrv32_cpu2_mul u_mul (
        .clk_i(clk_i),
        .e_en_i(e_fire_w && (e_mul_pipe_w || (de0_valid_r && de0_mul_r))),
        .funct3_i(e_mul_pipe_w ? de1_instr_r[13:12] : de0_instr_r[13:12]),
        .src1_i(e_mul_pipe_w ? e1_op1_w : e0_src1_w),
        .src2_i(e_mul_pipe_w ? e1_op2_w : e0_src2_w),
        .m_en_i(m_fire_w && ((em0_valid_r && em0_mul_r) || (em1_valid_r && em1_mul_r))),
        .w_en_i((w0_fire_w && mw0_mulh_r) || (w1_fire_w && mw1_mulh_r)),
        .low_o(mul_low_w),
        .result_o(mul_result_w)
    );
    assign late_start_w = e_fire_w && de0_valid_r && de0_own_r;
    assign div_start_w = e_fire_w && de0_valid_r && de0_div_r;
    edrv32_cpu2_div u_div (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .capture_i(de0_v_w && de0_div_r),
        .start_i(div_start_w),
        .funct3_i(de0_instr_r[14:12]),
        .src1_i(e0_src1_w),
        .src2_i(e0_src2_w),
        .kill_i(late_uncommitted_r && (flush_all_w || late_squash_r)),
        .busy_o(div_busy_w),
        .done_o(div_done_w),
        .data_o(div_data_w),
        .write_i(late_write_w)
    );

    // ------------------------------------------------------------------
    // FPU beside pipe 0 (spec 5.6).
    // ------------------------------------------------------------------
    generate
        if (HAS_FPU) begin : g_fpu
            edrv32_cpu2_fpu #(
                .FPU_FORMAT(FPU_FORMAT)
            ) u_fpu (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .d_instr_i(d0_instr_w),
                .d_fire_i(d0_fire_w),
                .e_valid_i(de0_v_w),
                .e_instr_i(de0_instr_r),
                .e_fire_i(e_move_w),
                .m_valid_i(em0_v_w),
                .m_fire_i(m_fire_w),
                .w_valid_i(mw0_v_w),
                .w_commit_i(w0_fire_w),
                .e_high_i(e_high_w),
                .w_low_i(w0_move_w && mw0_low_r),
                .e_int_i(e0_src1_w),
                .frm_i(fp_frm_w),
                .fs_off_i(fp_fs_off_w),
                .e_wait_o(fp_wait_w),
                .e_illegal_o(fp_illegal_w),
                .e_store_o(fp_store_w),
                .m_data_o(fp_result_w),
                .w_data_i(mw0_res_r),
                .w_conflict_o(fp_conflict_w),
                .late_busy_i(late_owned_w),
                .cvt_valid_o(cvt_valid_w),
                .cvt_data_o(cvt_data_w),
                .cvt_take_i(late_write_w),
                .flags_o(fp_flags_w),
                .dirty_o(fp_dirty_w),
                .trace_fp_valid_o(trace_fp_valid_o),
                .trace_fp_rd_o(trace_fp_rd_o),
                .trace_fp_data_o(trace_fp_data_o)
            );
        end else begin : g_no_fpu
            /* verilator lint_off UNUSEDSIGNAL */
            wire [2:0] unused_frm_w = fp_frm_w;
            /* verilator lint_on UNUSEDSIGNAL */
            assign fp_wait_w = 1'b0;
            assign fp_illegal_w = 1'b0;
            assign fp_store_w = 32'b0;
            assign fp_result_w = 32'b0;
            assign fp_conflict_w = 1'b0;
            assign fp_flags_w = 5'b0;
            assign fp_dirty_w = 1'b0;
            assign cvt_valid_w = 1'b0;
            assign cvt_data_w = 32'b0;
            assign trace_fp_valid_o = 1'b0;
            assign trace_fp_rd_o = 5'b0;
            assign trace_fp_data_o = 64'b0;
        end
    endgenerate

    // ------------------------------------------------------------------
    // M stage: results that E does not finish.
    // ------------------------------------------------------------------
    wire [31:0] m0_res_w;
    edrv32_cpu2_zbb u_zbb (
        .a_i(em0_res_r),
        .b_i(em0_sdata_r),
        .sel_i(em0_zbb_sel_r),
        .count_i(!em0_instr_r[14]),
        .ctz_i(em0_instr_r[20]),
        .cpop_i(em0_instr_r[21]),
        .result_o(m0_res_w)
    );

    // ------------------------------------------------------------------
    // W stage: commit point.
    // ------------------------------------------------------------------
    wire [31:0] csr_rdata_w;
    wire [31:0] trap_target_w;
    wire [31:0] mepc_w;
    wire irq_pending_w;
    wire [31:0] irq_cause_w;
    wire irq_wake_w;
    wire w0_exc_w;
    wire w_exc_w;
    wire [31:0] w_cause_w;
    wire [31:0] w_tval_w;
    wire [31:0] w_trap_pc_w;
    wire w_irq_w;
    wire w_trap_w;
    wire w_fence_w;
    wire w_fencei_w;
    wire w_mret_w;
    wire w_wfi_w;
    wire w_sys_w;
    wire w_ready_w;
    wire w_go_w;
    wire w_slow_w;
    wire dev_in_m_w;
    wire dev_in_w_w;
    wire w_csr_commit_w;
    wire trace_csr_valid_w;
    wire [11:0] trace_csr_addr_w;
    wire [31:0] trace_csr_data_w;
    wire [15:0] hpm_event_w;
    // sys: {wfi, mret, fencei, fence}; system instructions are alone in pipe 0.
    assign w_fence_w = mw0_sys_r[0];
    assign w_fencei_w = mw0_sys_r[1];
    assign w_mret_w = mw0_sys_r[2];
    assign w_wfi_w = mw0_sys_r[3];
    assign em0_exc_w = em0_exc_r || em0_aexc_r;
    assign w0_exc_w = mw0_v_w && mw0_exc_r;
    // Trap only when the faulting instruction is the oldest one left in W.
    assign w_exc_w = w0_exc_w && !(mw_swap_r && mw1_v_w);
    assign w_cause_w = {28'b0, mw_cause_r};
    assign w_tval_w = mw_tval_r;
    assign w_trap_pc_w = mw0_v_w && !(mw_swap_r && mw1_v_w) ? mw0_pc_r : mw1_pc_r;
    // spec 6.2: no interrupt once this group started a bus or FENCE.I action, or while
    // an exception waits for the older instruction to retire.
    assign w_irq_w = mw_v_w && !w0_exc_w && irq_r && !mw_started_r &&
        !dc_w_busy_i && fencei_st_r == 2'd0;
    assign w_trap_w = w_exc_w || w_irq_w;
    // Slow path: memory not completed by the pipeline lookup.
    assign w_slow_w = mw0_mem_r && !mw0_done_r;
    // spec 5.2/5.5: a load younger than a device access in M or W must not finish on its
    // pipeline hit; it takes the W path, which the D$ orders after a maintenance command
    // that the device store has just started. Memory accesses use pipe 0 only.
    assign dev_in_m_w = em0_valid_r && em0_mem_r && !em0_cacheable_r;
    assign dev_in_w_w = mw0_valid_r && mw0_mem_r && !mw0_cacheable_r;
    assign w_ready_w = !mw0_v_w || (!w_slow_w &&
        !(mw0_store_r && mw0_cacheable_r && dc_sq_full_i) && !fp_conflict_w &&
        !(w_fence_w && !dc_sq_empty_i) &&
        !(w_fencei_w && fencei_st_r != 2'd3));
    assign w_go_w = !w_trap_w && w_ready_w;
    // The low word of FLD or FSD leaves W without retiring. It is alone in W.
    assign w0_move_w = mw0_v_w && w_go_w && !w0_exc_w;
    assign w0_fire_w = w0_move_w && !mw0_low_r;
    assign w1_fire_w = mw1_v_w && w_go_w;
    // With a younger exception only the older instruction leaves; the trap follows.
    assign w_advance_w = !mw_v_w || w_trap_w || (w_ready_w && !w0_exc_w);
    assign m_fire_w = em_v_w && w_advance_w;
    // MRET, WFI and CSR words are alone in W and leave in their first cycle: they never
    // wait for memory, so mw_started_r and fencei_st_r are zero. mw0_csr_r excludes an
    // illegal access. The full commit logic stays off the CSR and redirect paths (PDS
    // card 129).
    assign w_sys_w = mw0_v_w && !w_trap_w && (w_mret_w || w_wfi_w ||
        (w_fencei_w && fencei_st_r == 2'd3));
    assign w_csr_commit_w = mw0_v_w && mw0_csr_r && !(irq_r && !dc_w_busy_i);

    assign dc_hold_o = mw_v_w && !w_advance_w;
    assign dc_w_req_o = mw0_v_w && !w_trap_w && w_slow_w;
    assign dc_w_cacheable_o = mw0_cacheable_r;
    assign dc_w_req_addr_o = mw0_addr_r;
    // Each word of FLD or FSD is a word access.
    assign dc_w_funct3_o = {mw0_instr_r[14:13],
        mw0_instr_r[12] && !(HAS_D && mw0_instr_r[13])};
    assign dc_w_req_store_o = mw0_store_r;
    assign dc_w_wdata_o = mw0_sdata_r;
    // Committed cacheable stores enter the D$ store queue at W.
    assign dc_sq_push_o = w0_move_w && mw0_store_r && mw0_cacheable_r;
    assign dc_sq_addr_o = mw0_addr_r;
    assign dc_sq_data_o = mw0_sdata_r << {mw0_addr_r[1:0], 3'b0};
    assign dc_sq_mask_o = (mw0_instr_r[13:12] == 2'd0 ? 4'b0001 :
        mw0_instr_r[13:12] == 2'd1 ? 4'b0011 : 4'b1111) << mw0_addr_r[1:0];
    assign dc_sq_way_o = mw0_way_r;
    assign dc_m_store_o = em0_v_w && em0_store_r;
    assign dc_m_addr_o = em0_addr_r;
    assign dc_w_store_o = mw0_v_w && mw0_store_r;
    assign dc_w_addr_o = mw0_addr_r;
    // No maintenance starts while W holds either word, so a line that accepted the low
    // word is still there for the high word (spec fpu 5.5).
    assign dc_w_pair_o = HAS_D && mw0_v_w && mw0_mem_r && &mw0_instr_r[13:12];
    assign dc_fencei_req_o = mw0_v_w && w_fencei_w && !w_trap_w && fencei_st_r == 2'd0 &&
        dc_sq_empty_i;
    assign ic_inv_req_o = fencei_st_r == 2'd2;

    edrv32_cpu2_csr #(
        .FPU_FORMAT(FPU_FORMAT)
    ) u_csr (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .csr_instr_i(mw0_instr_r),
        .csr_src_i(mw0_res_r),
        .csr_commit_i(w_csr_commit_w),
        .csr_rdata_o(csr_rdata_w),
        .trap_valid_i(w_trap_w),
        .trap_cause_i(w_exc_w ? w_cause_w : irq_cause_r),
        .trap_pc_i(w_trap_pc_w),
        .trap_tval_i(w_exc_w ? w_tval_w : 32'b0),
        .irq_code_i(irq_cause_r[3:0]),
        .trap_target_o(trap_target_w),
        .mret_i(w_sys_w && w_mret_w),
        .mepc_o(mepc_w),
        .irq_meip_i(irq_meip_i),
        .irq_msip_i(irq_msip_i),
        .irq_mtip_i(irq_mtip_i),
        .mtime_i(mtime_i),
        .irq_pending_o(irq_pending_w),
        .irq_cause_o(irq_cause_w),
        .irq_wake_o(irq_wake_w),
        .fp_flags_i(fp_flags_w),
        .fp_dirty_i(fp_dirty_w),
        .frm_o(fp_frm_w),
        .fs_off_o(fp_fs_off_w),
        .retire_count_i({w0_fire_w && w1_fire_w, w0_fire_w ^ w1_fire_w}),
        .branch_count_i({1'b0, (w0_fire_w && mw0_cf_r) || (w1_fire_w && mw1_cf_r)}),
        .hpm_event_i(hpm_event_w),
        .trace_csr_valid_o(trace_csr_valid_w),
        .trace_csr_addr_o(trace_csr_addr_w),
        .trace_csr_data_o(trace_csr_data_w)
    );
    assign irq_wake_o = irq_wake_w;

    // ------------------------------------------------------------------
    // WB stage: one RF write port per pipe; a late result uses port 0 when it is idle.
    // ------------------------------------------------------------------
    wire wb0_write_w;
    assign wb0_write_w = wb0_valid_r && wb0_wen_r;
    // A late result becomes architectural only after its instruction committed at W.
    assign late_write_w = late_done_w && !late_uncommitted_r && !wb0_write_w;
    assign rf0_we_w = wb0_write_w || (late_write_w && late_rd_r != 5'd0);
    assign rf0_wa_w = wb0_write_w ? wb0_rd_r : late_rd_r;
    assign rf0_wd_w = !wb0_write_w ? late_data_w : wb0_mulh_r ? mul_result_w : wb0_res_r;
    assign rf1_we_w = wb1_valid_r && wb1_wen_r;
    assign rf1_wd_w = wb1_mulh_r ? mul_result_w : wb1_res_r;
    // The two ports never write the same register in one cycle (edrv32_cpu2_ib2).
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            rf_bank_r <= 32'b0;
        end else begin
            if (rf0_we_w)
                rf_bank_r[rf0_wa_w] <= 1'b0;
            if (rf1_we_w)
                rf_bank_r[wb1_rd_r] <= 1'b1;
        end
    end

    // ------------------------------------------------------------------
    // Redirect and predictor training.
    // ------------------------------------------------------------------
    // W (trap/MRET/FENCE.I/WFI) has priority over a younger E branch.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            redir_valid_r <= 1'b0;
            redir_all_r <= 1'b0;
            redir_sleep_r <= 1'b0;
        end else begin
            redir_valid_r <= w_trap_w || w_sys_w ||
                (e_fire_w && e_mispredict_w && !e_tmis_w);
            redir_all_r <= w_trap_w || w_sys_w;
            redir_sleep_r <= w_sys_w && w_wfi_w;
        end
    end
    always @(posedge clk_i) begin
        if (w_trap_w)
            redir_pc_r <= trap_target_w;
        else if (mw0_v_w && w_mret_w)
            redir_pc_r <= mepc_w;
        else if (w_sys_w)
            redir_pc_r <= mw0_res_r;
        else
            redir_pc_r <= e_taken_w ? e_target_w : de_npc_r;
    end
    assign redir_valid_o = redir_valid_r;
    assign redir_pc_o = redir_pc_r;
    assign redir_sleep_o = redir_sleep_r;

    reg bpu_valid_r;
    reg [31:0] bpu_pc_r;
    reg [113:0] bpu_bp_r;
    reg bpu_cond_r;
    reg bpu_jump_r;
    reg bpu_jalr_r;
    reg bpu_call_r;
    reg bpu_ret_r;
    reg bpu_taken_r;
    reg [31:0] bpu_target_r;
    reg bpu_mispredict_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            bpu_valid_r <= 1'b0;
        else
            bpu_valid_r <= e_fire_w && de_bx_valid_r && !e_tmis_w && !w_trap_w && !w_sys_w;
    end
    always @(posedge clk_i) begin
        bpu_pc_r <= de_bx_pipe_r ? de1_pc_r : de0_pc_r;
        bpu_bp_r <= de_bp_r;
        bpu_cond_r <= de_br_r;
        bpu_jump_r <= de_jump_r;
        bpu_jalr_r <= de_jalr_r;
        bpu_call_r <= de_call_r;
        bpu_ret_r <= de_ret_r;
        bpu_taken_r <= e_taken_w;
        bpu_target_r <= e_target_w;
        bpu_mispredict_r <= e_mispredict_w;
    end
    assign bpu_valid_o = bpu_valid_r;
    assign bpu_pc_o = bpu_pc_r;
    assign bpu_bp_o = bpu_bp_r;
    assign bpu_cond_o = bpu_cond_r;
    assign bpu_jump_o = bpu_jump_r;
    assign bpu_jalr_o = bpu_jalr_r;
    assign bpu_call_o = bpu_call_r;
    assign bpu_ret_o = bpu_ret_r;
    assign bpu_taken_o = bpu_taken_r;
    assign bpu_target_o = bpu_target_r;
    assign bpu_mispredict_o = bpu_mispredict_r;

    // ------------------------------------------------------------------
    // D/E.
    // ------------------------------------------------------------------
    function [1:0] first_sel;
        // A producer in E always moves to M with this edge; an unfinished load in M
        // reaches W only if M advances now.
        input [2:0] state_i;
        input m_fire_i;
        first_sel = state_i[2] ? F_M1 : state_i[1] ? F_M0 :
            state_i[0] ? (m_fire_i ? F_W0 : F_M0) : F_OP;
    endfunction
    function [1:0] hold_sel;
        // While E holds, the source follows its producer. Values leaving M1 and W0 are
        // captured into the operand register.
        input [1:0] sel_i;
        input m_fire_i;
        input w0_fire_i;
        begin
            hold_sel = sel_i;
            if (sel_i == F_M0 && m_fire_i)
                hold_sel = F_W0;
            else if ((sel_i == F_M1 && m_fire_i) || (sel_i == F_W0 && w0_fire_i))
                hold_sel = F_OP;
        end
    endfunction
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            de0_valid_r <= 1'b0;
            de1_valid_r <= 1'b0;
            de0_sel1_r <= F_OP;
            de0_sel2_r <= F_OP;
            de1_sel1_r <= F_OP;
            de1_sel2_r <= F_OP;
        end else if (d_fire_w) begin
            de0_valid_r <= d0_fire_w;
            de1_valid_r <= d1_fire_w;
            de0_sel1_r <= first_sel(d0_src1_w, m_fire_w);
            de0_sel2_r <= first_sel(d0_src2_w, m_fire_w);
            de1_sel1_r <= first_sel(d1_src1_w, m_fire_w);
            de1_sel2_r <= first_sel(d1_src2_w, m_fire_w);
        end else if (e_fire_w || flush_any_w) begin
            de0_valid_r <= 1'b0;
            de1_valid_r <= 1'b0;
        end else begin
            de0_sel1_r <= hold_sel(de0_sel1_r, m_fire_w, w0_fire_w);
            de0_sel2_r <= hold_sel(de0_sel2_r, m_fire_w, w0_fire_w);
            de1_sel1_r <= hold_sel(de1_sel1_r, m_fire_w, w0_fire_w);
            de1_sel2_r <= hold_sel(de1_sel2_r, m_fire_w, w0_fire_w);
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            de0_low_r <= 1'b0;
        else if (d_fire_w)
            de0_low_r <= d0_double_w && d0_fire_w;
        else if (e_move_w)
            de0_low_r <= 1'b0;
    end
    always @(posedge clk_i) begin
        if (d_fire_w) begin
            de0_op1_r <= d0_op1_w;
            de0_op2_r <= d0_op2_w;
            de1_op1_r <= d1_op1_w;
            de1_op2_r <= d1_op2_w;
        end else begin
            // Harmless when E leaves: the registers are then reloaded or invalid.
            if (de0_sel1_r == F_M1 || (de0_sel1_r == F_W0 && w0_fire_w))
                de0_op1_r <= de0_sel1_r[0] ? mw0_res_r : em1_res_r;
            if (de0_sel2_r == F_M1 || (de0_sel2_r == F_W0 && w0_fire_w))
                de0_op2_r <= de0_sel2_r[0] ? mw0_res_r : em1_res_r;
            if (de1_sel1_r == F_M1 || (de1_sel1_r == F_W0 && w0_fire_w))
                de1_op1_r <= de1_sel1_r[0] ? mw0_res_r : em1_res_r;
            if (de1_sel2_r == F_M1 || (de1_sel2_r == F_W0 && w0_fire_w))
                de1_op2_r <= de1_sel2_r[0] ? mw0_res_r : em1_res_r;
        end
    end
    always @(posedge clk_i) begin
        if (d_fire_w) begin
            de_swap_r <= ib_swap_i;
            de0_pc_r <= ib_p0_pc_i;
            de1_pc_r <= ib_p1_pc_i;
            de0_instr_r <= d0_instr_w;
            de1_instr_r <= d1_instr_w;
            de0_rd_r <= d0_rd_w;
            de1_rd_r <= d1_rd_w;
            de0_wen_r <= d0_wen_w;
            de1_wen_r <= d1_wen_w;
            de0_alu_r <= d0_alu_w;
            de0_mul_r <= d0_mul_w;
            de1_mul_r <= d1_mul_w;
            de0_use_imm_r <= d0_opimm_w || d0_load_w || d0_store_w || d0_jalr_w ||
                d0_lui_w || d0_auipc_w || d0_next_w;
            de1_use_imm_r <= d1_opimm_w || d1_lui_w || d1_auipc_w;
            de0_imm_r <= d0_imm_w;
            de1_imm_r <= d1_imm_w;
            de0_alu_sel_r <= d0_alu_sel_w;
            de1_alu_sel_r <= d1_alu_sel_w;
            de0_ext_r <= d0_ext_w;
            de1_ext_r <= d1_ext_w;
            de0_zbb_r <= d0_zbb_w;
            de0_load_r <= d0_load_w;
            de0_store_r <= d0_store_w;
            de0_div_r <= d0_div_w;
            de0_own_r <= d0_div_w || d0_f2i_w;
            de0_fps_r <= d0_fps_w;
            de0_fsw_r <= d0_fsw_w;
            de0_csr_r <= d0_csr_w;
            de0_early_r <= d_go_w;
            de0_eaddr_r <= dc_d_addr_o;
            de0_sys_r <= {d0_wfi_w, d0_mret_w, d0_fencei_w, d0_fence_w};
            // Exception priority within one instruction: fetch fault, illegal, ECALL/EBREAK.
            de0_exc_r <= ib_err_i || !d0_legal_w || d0_ecall_w || d0_ebreak_w;
            de0_cause_r <= ib_err_i ? 4'd1 : !d0_legal_w ? 4'd2 : d0_ecall_w ? 4'd11 : 4'd3;
            de0_tval_r <= ib_err_i ? ib_p0_pc_i : !d0_legal_w ? d0_instr_w :
                d0_ebreak_w ? ib_p0_pc_i : 32'b0;
            de_bx_valid_r <= ib_bx_i[0] || (ib_bx_i[1] && d_pair_fire_w);
            de_bx_pipe_r <= ib_bx_i[0] ? ib_swap_i : !ib_swap_i;
            de_bx_old_r <= ib_bx_i[0];
            de_br_r <= dx_br_w;
            de_jump_r <= dx_jal_w || dx_jalr_w;
            de_jalr_r <= dx_jalr_w;
            de_call_r <= (dx_jal_w || dx_jalr_w) && dx_linkd_w;
            de_ret_r <= dx_jalr_w && dx_link1_w &&
                (!dx_linkd_w || ib_bx_instr_i[11:7] != ib_bx_instr_i[19:15]);
            de_target_r <= dx_target_w;
            de_tgt_ok_r <= dx_target_w[31:2] == ib_bx_bp_i[29:0];
            de_npc_r <= ib_bx_pc_i + 32'd4;
            de_bp_r <= ib_bx_bp_i;
        end
    end

    // ------------------------------------------------------------------
    // E/M.
    // ------------------------------------------------------------------
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            em0_valid_r <= 1'b0;
            em1_valid_r <= 1'b0;
        end else if (e_move_w) begin
            em0_valid_r <= de0_valid_r && !(e_kill_w && de_swap_r);
            em1_valid_r <= de1_valid_r && !de0_low_r && !(e_kill_w && !de_swap_r);
        end else if (m_fire_w || flush_all_w) begin
            em0_valid_r <= 1'b0;
            em1_valid_r <= 1'b0;
        end
    end
    always @(posedge clk_i) begin
        if (e_move_w) begin
            em0_low_r <= de0_low_r;
            em_swap_r <= de_swap_r;
            em0_pc_r <= de0_pc_r;
            em1_pc_r <= de1_pc_r;
            em0_instr_r <= de0_instr_r;
            em1_instr_r <= de1_instr_r;
            em0_rd_r <= de0_rd_r;
            em1_rd_r <= de1_rd_r;
            em0_wen_r <= de0_wen_r;
            em1_wen_r <= de1_wen_r;
            em0_mul_r <= de0_mul_r;
            em1_mul_r <= de1_mul_r;
            em0_cf_r <= de_bx_valid_r && !de_bx_pipe_r && e_cf_w;
            em1_cf_r <= de_bx_valid_r && de_bx_pipe_r && e_cf_w;
            em0_res_r <= de0_early_r ? dc_e_data_i : e0_res_w;
            em0_fwd_r <= de0_early_r ? dc_e_data_i : e0_res_w;
            em1_res_r <= e1_res_w;
            em1_fwd_r <= e1_res_w;
            em0_done_r <= !e_mem_w ||
                (de0_early_r && dc_e_hit_i && !dev_in_m_w && !dev_in_w_w);
            em0_late_r <= de0_mul_r || de0_csr_r || de0_zbb_r || de0_fps_r;
            em0_fps_r <= de0_fps_r;
            em0_zbb_sel_r <= e0_zbb_sel_w;
            em0_mem_r <= e_mem_w;
            em0_load_r <= de0_load_r;
            em0_store_r <= de0_store_r;
            em0_cacheable_r <= e_cacheable_w;
            em0_own_r <= de0_own_r;
            em0_csr_r <= de0_csr_r;
            em0_addr_r <= e_addr_w;
            em0_sdata_r <= de0_fsw_r ? fp_store_w : e0_src2_w;
            em0_sys_r <= de0_sys_r;
            // Address faults have their own register, so the PMA check after the address
            // adder does not also pass the OR of the other causes (PDS card 137).
            em0_exc_r <= de0_exc_r || (de0_csr_r && e_csr_illegal_w) || fp_illegal_w ||
                e_tmis_w;
            em0_aexc_r <= e_mem_w && (e_misaligned_w || e_pma_err_w);
            // Read only with em0_exc_r set, so the selects need no E result.
            if (de0_exc_r) begin
                em_cause_r <= de0_cause_r;
                em_tval_r <= de0_tval_r;
            end else if (de_bx_valid_r && !de_bx_pipe_r && e_cf_w) begin
                em_cause_r <= 4'd0;
                em_tval_r <= e_target_w;
            end else if (de0_csr_r || fp_illegal_w) begin
                em_cause_r <= 4'd2;
                em_tval_r <= de0_instr_r;
            end else begin
                em_cause_r <= {2'b01, de0_store_r, !e_misaligned_w};
                em_tval_r <= e_addr_w;
            end
        end
    end

    // ------------------------------------------------------------------
    // M/W.
    // ------------------------------------------------------------------
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            mw0_valid_r <= 1'b0;
            mw1_valid_r <= 1'b0;
            mw_started_r <= 1'b0;
        end else begin
            if (m_fire_w) begin
                mw0_valid_r <= em0_valid_r;
                mw1_valid_r <= em1_valid_r;
            end else if (w_advance_w || flush_all_w) begin
                mw0_valid_r <= 1'b0;
                mw1_valid_r <= 1'b0;
            end else begin
                if (w0_fire_w)
                    mw0_valid_r <= 1'b0;
                if (w1_fire_w)
                    mw1_valid_r <= 1'b0;
            end
            // After a low word, the high word enters W already started.
            if (w_advance_w || flush_all_w)
                mw_started_r <= w0_move_w && mw0_low_r;
            else if (dc_w_busy_i)
                mw_started_r <= 1'b1;
        end
    end
    always @(posedge clk_i) begin
        if (m_fire_w) begin
            mw0_low_r <= em0_low_r;
            mw_swap_r <= em_swap_r;
            mw0_pc_r <= em0_pc_r;
            mw1_pc_r <= em1_pc_r;
            mw0_instr_r <= em0_instr_r;
            mw1_instr_r <= em1_instr_r;
            mw0_rd_r <= em0_rd_r;
            mw1_rd_r <= em1_rd_r;
            mw0_wen_r <= em0_wen_r;
            mw1_wen_r <= em1_wen_r;
            // funct3: 0 MUL, 1-3 MULH*.
            mw0_mull_r <= em0_mul_r && em0_instr_r[13:12] == 2'd0;
            mw1_mull_r <= em1_mul_r && em1_instr_r[13:12] == 2'd0;
            mw0_mulh_r <= em0_mul_r && em0_instr_r[13:12] != 2'd0;
            mw1_mulh_r <= em1_mul_r && em1_instr_r[13:12] != 2'd0;
            mw0_cf_r <= em0_cf_r;
            mw1_cf_r <= em1_cf_r;
            mw1_res_r <= em1_res_r;
            mw0_late_r <= em0_csr_r || (em0_mul_r && em0_instr_r[13:12] != 2'd0);
            mw0_mem_r <= em0_mem_r;
            mw0_store_r <= em0_store_r;
            mw0_cacheable_r <= em0_cacheable_r;
            mw0_own_r <= em0_own_r;
            mw0_csr_r <= em0_csr_r && !em0_exc_w;
            mw0_addr_r <= em0_addr_r;
            mw0_sdata_r <= em0_sdata_r;
            mw0_sys_r <= em0_sys_r;
            mw0_exc_r <= em0_exc_w;
            mw_cause_r <= em_cause_r;
            mw_tval_r <= em_tval_r;
            mw0_way_r <= dc_m_way_i;
            if (em0_mem_r && !em0_done_r) begin
                // spec 5.2: an access not done in E completes in M only on a clean hit.
                mw0_res_r <= dc_m_data_i;
                mw0_done_r <= em0_cacheable_r && dc_m_hit_i && !(em0_load_r && dev_in_w_w);
            end else begin
                mw0_res_r <= em0_fps_r ? fp_result_w : m0_res_w;
                mw0_done_r <= em0_done_r;
            end
            if (em0_exc_w)
                mw0_done_r <= 1'b1;
        end else if (mw0_valid_r) begin
            if (dc_w_done_i) begin
                mw0_done_r <= 1'b1;
                mw0_res_r <= dc_w_rdata_i;
                mw0_way_r <= dc_w_way_i;
                if (dc_w_err_i) begin
                    mw0_exc_r <= 1'b1;
                    mw_cause_r <= mw0_store_r ? 4'd7 : 4'd5;
                    mw_tval_r <= mw0_addr_r;
                end
            end else if (dc_relookup_i && mw0_store_r && mw0_cacheable_r && !mw0_exc_r) begin
                // Maintenance or a refill may have moved the line; look it up again.
                mw0_done_r <= 1'b0;
            end
        end
    end

    // FENCE.I (spec 5.5): 0 request D$ clean-all, 1 cleaning, 2 I$ invalidate, 3 commit.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            fencei_st_r <= 2'd0;
        end else if (w_advance_w || flush_all_w) begin
            fencei_st_r <= 2'd0;
        end else begin
            case (fencei_st_r)
                2'd0: if (dc_fencei_req_o) fencei_st_r <= 2'd1;
                2'd1: if (dc_fencei_done_i) fencei_st_r <= 2'd2;
                2'd2: if (ic_inv_done_i) fencei_st_r <= 2'd3;
                default: fencei_st_r <= fencei_st_r;
            endcase
        end
    end

    // DIV or FCVT.W owns its rd from E until the late write. One started on the wrong path
    // behind its group's mispredicted branch is killed one cycle later.
    wire late_kill_w;
    assign late_kill_w = late_uncommitted_r && (flush_all_w || late_squash_r);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            late_owned_r <= 1'b0;
            late_uncommitted_r <= 1'b0;
            late_squash_r <= 1'b0;
        end else begin
            late_squash_r <= late_start_w && e_kill_w && de_swap_r;
            if (late_start_w)
                late_owned_r <= 1'b1;
            else if (late_kill_w || late_write_w)
                late_owned_r <= 1'b0;
            if (late_start_w)
                late_uncommitted_r <= 1'b1;
            else if (flush_all_w || late_squash_r || (w0_fire_w && mw0_own_r))
                late_uncommitted_r <= 1'b0;
        end
    end
    always @(posedge clk_i) begin
        if (late_start_w)
            late_rd_r <= de0_rd_r;
    end

    // Interrupts are sampled into registers before the W decision.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            irq_r <= 1'b0;
            irq_cause_r <= 32'b0;
        end else begin
            irq_r <= irq_pending_w;
            irq_cause_r <= irq_cause_w;
        end
    end

    // ------------------------------------------------------------------
    // WB.
    // ------------------------------------------------------------------
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            wb0_valid_r <= 1'b0;
            wb1_valid_r <= 1'b0;
        end else begin
            wb0_valid_r <= w0_fire_w;
            wb1_valid_r <= w1_fire_w;
        end
    end
    always @(posedge clk_i) begin
        wb_swap_r <= mw_swap_r;
        if (w0_fire_w) begin
            wb0_pc_r <= mw0_pc_r;
            wb0_instr_r <= mw0_instr_r;
            wb0_rd_r <= mw0_rd_r;
            wb0_wen_r <= mw0_wen_r;
            wb0_mulh_r <= mw0_mulh_r;
            wb0_res_r <= mw0_mull_r ? mul_low_w : mw0_csr_r ? csr_rdata_w : mw0_res_r;
            wb0_own_r <= mw0_own_r;
            wb0_mem_r <= mw0_mem_r;
            wb0_store_r <= mw0_store_r;
            wb0_addr_r <= mw0_addr_r;
            wb0_sdata_r <= mw0_store_r ? mw0_sdata_r : mw0_res_r;
            wb0_csr_valid_r <= trace_csr_valid_w;
            wb0_csr_addr_r <= trace_csr_addr_w;
            wb0_csr_data_r <= trace_csr_data_w;
        end
        // Trace only.
        if (w0_move_w && mw0_low_r)
            wb0_low_r <= mw0_store_r ? mw0_sdata_r : mw0_res_r;
        if (w1_fire_w) begin
            wb1_pc_r <= mw1_pc_r;
            wb1_instr_r <= mw1_instr_r;
            wb1_rd_r <= mw1_rd_r;
            wb1_wen_r <= mw1_wen_r;
            wb1_mulh_r <= mw1_mulh_r;
            wb1_res_r <= mw1_mull_r ? mul_low_w : mw1_res_r;
        end
    end

    // ------------------------------------------------------------------
    // HPM events (spec 4.1): codes 4, 9, 11, 12, 13, 14, 16; other codes count nothing.
    // Code 4 counts branch_count_i.
    // ------------------------------------------------------------------
    wire data_wait_w;
    wire dev_wait_w;
    wire ib_empty_w;
    // Event 9: the older instruction waits in D for a load, MUL or CSR result (DIV waits
    // are not counted).
    assign data_wait_w = ib_valid_i[0] && !flush_any_w && d_old_hazard_w && !late_owned_w;
    assign dev_wait_w = mw0_v_w && w_slow_w && !mw0_cacheable_r;
    assign ib_empty_w = !ib_valid_i[0] && !flush_any_w && e_accept_w;
    assign hpm_event_w = {
        redir_valid_r && !redir_all_r,
        1'b0,
        dc_miss_event_i,
        ic_miss_event_i,
        ib_empty_w,
        dev_wait_w,
        1'b0,
        data_wait_w,
        4'b0,
        (w0_fire_w && mw0_cf_r) || (w1_fire_w && mw1_cf_r),
        3'b0
    };
    assign debug_o[1:0] = fe_debug_i[1:0];
    assign debug_o[4:2] = fe_debug_i[4:2];
    assign debug_o[6:5] = ib_valid_i;
    assign debug_o[8:7] = {de1_v_w, de0_v_w};
    assign debug_o[10:9] = {em1_v_w, em0_v_w};
    assign debug_o[12:11] = {wb1_valid_r, wb0_valid_r};
    assign debug_o[13] = ib_valid_i[0] && !d_fire_w;
    assign debug_o[14] = mw0_v_w && w_slow_w;
    assign debug_o[15] = fe_debug_i[5];
    assign debug_o[16] = redir_valid_r && !redir_all_r;
    assign debug_o[17] = fe_debug_i[6];
    assign debug_o[18] = w_trap_w;
    assign debug_o[20:19] = {wb0_valid_r && wb1_valid_r, wb0_valid_r ^ wb1_valid_r};
    assign debug_o[23:21] = 3'b0;
    assign debug_o[24] = data_wait_w;
    assign debug_o[25] = div_busy_w;
    assign debug_o[26] = dev_wait_w;
    assign debug_o[27] = ic_miss_event_i;
    assign debug_o[28] = dc_miss_event_i;
    assign debug_o[29] = fe_debug_i[7];
    assign debug_o[31:30] = 2'b0;
    assign debug_o[63:32] = wb0_valid_r && !(wb_swap_r && wb1_valid_r) ? wb0_pc_r : wb1_pc_r;

    // ------------------------------------------------------------------
    // Trace (spec 3.11, internal wires): retirement in WB by age, traps at W.
    // ------------------------------------------------------------------
    wire t_double_w;
    wire t_both_w;
    wire t_first1_w;
    wire [4:0] t0_rd_w;
    wire [4:0] t1_rd_w;
    wire [31:0] t0_data_w;
    wire [31:0] t1_data_w;
    wire t0_slot_w;
    wire [1:0] t0_mask_w;
    assign t_both_w = wb0_valid_r && wb1_valid_r;
    assign t_first1_w = !wb0_valid_r || (wb1_valid_r && wb_swap_r);
    assign t0_slot_w = t_both_w && wb_swap_r;
    assign t0_mask_w = {t0_slot_w, !t0_slot_w} & {2{wb0_valid_r}};
    assign t0_rd_w = wb0_wen_r || wb0_own_r ? wb0_instr_r[11:7] : 5'd0;
    assign t1_rd_w = wb1_wen_r ? wb1_rd_r : 5'd0;
    assign t0_data_w = wb0_wen_r ? rf0_wd_w : 32'b0;
    assign t1_data_w = wb1_wen_r ? rf1_wd_w : 32'b0;
    assign trace_valid_o = {t_both_w, wb0_valid_r || wb1_valid_r};
    assign trace_pc_o = t_first1_w ? {wb0_pc_r, wb1_pc_r} : {wb1_pc_r, wb0_pc_r};
    assign trace_instr_o = t_first1_w ? {wb0_instr_r, wb1_instr_r} :
        {wb1_instr_r, wb0_instr_r};
    assign trace_rd_o = t_first1_w ? {t0_rd_w, t1_rd_w} : {t1_rd_w, t0_rd_w};
    assign trace_rd_data_o = t_first1_w ? {32'b0, t0_data_w, 32'b0, t1_data_w} :
        {32'b0, t1_data_w, 32'b0, t0_data_w};
    assign trace_rd_late_o = t0_mask_w & {2{wb0_own_r && wb0_instr_r[11:7] != 5'd0}};
    assign trace_mem_valid_o = t0_mask_w & {2{wb0_mem_r}};
    assign trace_mem_store_o = t0_mask_w & {2{wb0_store_r}};
    // FLD and FSD retire with the high word but record the whole access.
    assign t_double_w = HAS_D && &wb0_instr_r[13:12];
    assign trace_mem_addr_o = {2{wb0_addr_r & ~{29'b0, t_double_w, 2'b0}}};
    assign trace_mem_data_o = {2{t_double_w ? {wb0_sdata_r, wb0_low_r} :
        {32'b0, wb0_sdata_r}}};
    assign trace_mem_mask_o = {2{t_double_w ? 8'hff :
        {4'b0, (wb0_instr_r[13:12] == 2'd0 ? 4'b0001 :
        wb0_instr_r[13:12] == 2'd1 ? 4'b0011 : 4'b1111) << wb0_addr_r[1:0]}}};
    assign trace_csr_valid_o = t0_mask_w & {2{wb0_csr_valid_r}};
    assign trace_csr_addr_o = {2{wb0_csr_addr_r}};
    assign trace_csr_data_o = {2{wb0_csr_data_r}};
    assign trace_late_valid_o = late_write_w && late_rd_r != 5'd0;
    assign trace_late_rd_o = late_rd_r;
    assign trace_late_data_o = late_data_w;
    assign trace_trap_o = w_trap_w;
    assign trace_cause_o = w_exc_w ? w_cause_w : irq_cause_r;
    assign trace_trap_pc_o = w_trap_pc_w;
    assign trace_tval_o = w_exc_w ? w_tval_w : 32'b0;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{e_device_w, e1_sum_w, e1_pick_b_w, de_bp_r[113:31], ib_bx_instr_i,
        ib_bx_bp_i};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
