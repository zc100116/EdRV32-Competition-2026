// File: edrv32_cpu2_backend.v
// Spec: cpu-v2-spec 2.3, 5.1-5.4, 5.6, 6; design 2026-11-30-cpu2-rewrite-microarch.
// Description: Single-issue in-order D/E/M/W/WB pipeline. W is the only commit point;
// traps, MRET, FENCE.I and WFI redirect from registers. RF writes happen in WB, where
// the multiplier finishes; the divider writes through the same port when it is idle.
// Clock domain: clk_sys.
module edrv32_cpu2_backend #(
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // IB head register; D consumes it with ib_pop_o.
    input wire ib_valid_i,
    input wire [31:0] ib_instr_i,
    input wire [31:0] ib_pc_i,
    input wire ib_err_i,
    input wire [113:0] ib_bp_i,
    output wire ib_pop_o,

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
    output wire trace_valid_o,
    output wire [31:0] trace_pc_o,
    output wire [31:0] trace_instr_o,
    output wire [4:0] trace_rd_o,
    output wire [31:0] trace_rd_data_o,
    output wire trace_rd_late_o,
    output wire trace_mem_valid_o,
    output wire trace_mem_store_o,
    output wire [31:0] trace_mem_addr_o,
    output wire [63:0] trace_mem_data_o,
    output wire [7:0] trace_mem_mask_o,
    output wire trace_csr_valid_o,
    output wire [11:0] trace_csr_addr_o,
    output wire [31:0] trace_csr_data_o,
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
    localparam HAS_FPU = FPU_FORMAT != "NONE";
    localparam HAS_D = FPU_FORMAT == "FD";

    // ------------------------------------------------------------------
    // Pipeline registers.
    // ------------------------------------------------------------------
    // Redirect state (registered; drives frontend and stage kills next cycle).
    reg redir_valid_r;
    reg redir_all_r;
    reg [31:0] redir_pc_r;
    reg redir_sleep_r;

    // D/E register.
    reg de_valid_r;
    reg [31:0] de_pc_r;
    reg [31:0] de_instr_r;
    reg [4:0] de_rd_r;
    reg de_wen_r;
    reg de_alu_r;
    reg de_br_r;
    reg de_jal_r;
    reg de_jalr_r;
    reg de_load_r;
    reg de_store_r;
    reg de_mul_r;
    reg de_div_r;
    reg de_own_r;
    reg de_fps_r;
    reg de_fsw_r;
    reg de_low_r;
    reg de_csr_r;
    reg de_call_r;
    reg de_ret_r;
    reg de_use_imm_r;
    reg [31:0] de_imm_r;
    reg [31:0] de_pcx_r;
    reg [31:0] de_target_r;
    reg de_tgt_ok_r;
    reg [31:0] de_op1_r;
    reg [31:0] de_op2_r;
    reg de_sel_m1_r;
    reg de_sel_w1_r;
    reg de_sel_m2_r;
    reg de_sel_w2_r;
    reg de_early_r;
    reg [31:0] de_eaddr_r;
    reg [10:0] de_alu_sel_r;
    reg de_ext_r;
    reg de_zbb_r;
    reg de_exc_r;
    reg [3:0] de_cause_r;
    reg [31:0] de_tval_r;
    reg [113:0] de_bp_r;
    reg [3:0] de_sys_r;

    // E/M register.
    reg em_valid_r;
    reg [31:0] em_pc_r;
    reg [31:0] em_instr_r;
    reg [4:0] em_rd_r;
    reg em_wen_r;
    reg em_done_r;
    reg em_late_r;
    reg [1:0] em_zbb_sel_r;
    reg em_mem_r;
    reg em_load_r;
    reg em_store_r;
    reg em_cacheable_r;
    reg em_mul_r;
    reg em_own_r;
    reg em_fps_r;
    reg em_low_r;
    reg em_csr_r;
    reg em_cf_r;
    reg [31:0] em_res_r;
    // Copy of em_res_r for the E-stage ALU forward only (card 123 r3: the shared
    // register's fanout spread the ALU loop; 83% of that path was routing).
    (* keep = "true", syn_preserve = 1 *) reg [31:0] em_fwd_r;
    reg [31:0] em_addr_r;
    reg [31:0] em_sdata_r;
    reg em_exc_r;
    reg [3:0] em_cause_r;
    reg [31:0] em_tval_r;
    reg [3:0] em_sys_r;

    // M/W register.
    reg mw_valid_r;
    reg [31:0] mw_pc_r;
    reg [31:0] mw_instr_r;
    reg [4:0] mw_rd_r;
    reg mw_wen_r;
    reg mw_done_r;
    reg mw_late_r;
    reg mw_mem_r;
    reg mw_load_r;
    reg mw_store_r;
    reg mw_cacheable_r;
    reg mw_way_r;
    reg mw_mul_r;
    reg mw_own_r;
    reg mw_csr_r;
    reg mw_cf_r;
    reg [31:0] mw_res_r;
    reg [31:0] mw_addr_r;
    reg [31:0] mw_sdata_r;
    reg mw_exc_r;
    reg [3:0] mw_cause_r;
    reg [31:0] mw_tval_r;
    reg [3:0] mw_sys_r;
    reg mw_started_r;
    reg mw_low_r;

    // WB register.
    reg wb_valid_r;
    reg [31:0] wb_pc_r;
    reg [31:0] wb_instr_r;
    reg [4:0] wb_rd_r;
    reg wb_wen_r;
    reg wb_mul_r;
    reg wb_own_r;
    reg [31:0] wb_res_r;
    reg wb_mem_r;
    reg wb_store_r;
    reg [31:0] wb_addr_r;
    reg [31:0] wb_sdata_r;
    reg [31:0] wb_low_r;
    reg wb_csr_valid_r;
    reg [11:0] wb_csr_addr_r;
    reg [31:0] wb_csr_data_r;

    // Interrupt sample, DIV ownership and FENCE.I sequencing.
    reg irq_r;
    reg [31:0] irq_cause_r;
    reg late_owned_r;
    reg [4:0] late_rd_r;
    reg late_uncommitted_r;
    reg [1:0] fencei_st_r;

    // ------------------------------------------------------------------
    // Flush and effective valids.
    // ------------------------------------------------------------------
    wire flush_any_w;
    wire flush_all_w;
    wire de_v_w;
    wire em_v_w;
    wire mw_v_w;
    assign flush_any_w = redir_valid_r;
    assign flush_all_w = redir_valid_r && redir_all_r;
    assign de_v_w = de_valid_r && !flush_any_w;
    assign em_v_w = em_valid_r && !flush_all_w;
    assign mw_v_w = mw_valid_r && !flush_all_w;

    // ------------------------------------------------------------------
    // D stage: decode.
    // ------------------------------------------------------------------
    wire [31:0] d_instr_w;
    wire [6:0] d_op_w;
    wire [2:0] d_f3_w;
    wire [6:0] d_f7_w;
    wire [4:0] d_rd_w;
    wire [4:0] d_rs1_w;
    wire [4:0] d_rs2_w;
    wire d_lui_w;
    wire d_auipc_w;
    wire d_jal_w;
    wire d_jalr_w;
    wire d_br_w;
    wire d_load_w;
    wire d_store_w;
    wire d_opimm_w;
    wire d_opreg_w;
    wire d_mul_w;
    wire d_div_w;
    wire d_zba_w;
    wire d_ext_w;
    wire d_zbb_w;
    wire d_inv_w;
    wire d_op_alu_w;
    wire d_fence_w;
    wire d_fencei_w;
    wire d_csr_w;
    wire d_fp_w;
    wire d_fp_no_rs1_w;
    wire d_fp_no_rd_w;
    wire d_flw_w;
    wire d_fsw_w;
    wire d_double_w;
    wire d_fps_w;
    wire d_f2i_w;
    wire d_ecall_w;
    wire d_ebreak_w;
    wire d_mret_w;
    wire d_wfi_w;
    wire d_legal_w;
    wire d_use1_w;
    wire d_use2_w;
    wire d_wen_w;
    wire d_alu_w;
    wire d_link1_w;
    wire d_linkd_w;
    wire d_call_w;
    wire d_ret_w;
    reg [31:0] d_imm_w;
    wire [31:0] d_pcimm_w;
    wire [31:0] d_pc4_w;
    wire [10:0] d_alu_sel_w;
    assign d_instr_w = ib_instr_i;
    assign d_op_w = d_instr_w[6:0];
    assign d_f3_w = d_instr_w[14:12];
    assign d_f7_w = d_instr_w[31:25];
    assign d_rd_w = d_instr_w[11:7];
    assign d_rs1_w = d_instr_w[19:15];
    assign d_rs2_w = d_instr_w[24:20];
    assign d_lui_w = d_op_w == 7'b0110111;
    assign d_auipc_w = d_op_w == 7'b0010111;
    assign d_jal_w = d_op_w == 7'b1101111;
    assign d_jalr_w = d_op_w == 7'b1100111 && d_f3_w == 3'd0;
    assign d_br_w = d_op_w == 7'b1100011 && d_f3_w[2:1] != 2'b01;
    // FLW and FSW share the integer memory path. An FP word with instr[29] set finishes in
    // M; FCVT.W returns late, like DIV.
    assign d_flw_w = d_fp_w && d_op_w == 7'b0000111;
    assign d_fsw_w = d_fp_w && d_op_w == 7'b0100111;
    // FLD and FSD leave E as two words, low word first (spec fpu 5.5).
    assign d_double_w = HAS_D && (d_flw_w || d_fsw_w) && d_f3_w[0];
    assign d_fps_w = d_fp_w && d_op_w == 7'b1010011 && d_instr_w[29];
    assign d_f2i_w = d_fp_w && d_op_w == 7'b1010011 && d_instr_w[31:28] == 4'b1100;
    assign d_load_w = (d_op_w == 7'b0000011 &&
        (d_f3_w == 3'd0 || d_f3_w == 3'd1 || d_f3_w == 3'd2 || d_f3_w == 3'd4 ||
        d_f3_w == 3'd5)) || d_flw_w;
    assign d_store_w = (d_op_w == 7'b0100011 && (d_f3_w == 3'd0 || d_f3_w == 3'd1 ||
        d_f3_w == 3'd2)) || d_fsw_w;
    assign d_opimm_w = d_op_w == 7'b0010011 &&
        (d_f3_w == 3'd1 ? (d_f7_w == 7'd0 || (d_f7_w == 7'h30 && d_rs2_w[4:1] == 4'b0010)) :
        d_f3_w == 3'd5 ? (d_f7_w == 7'd0 || d_f7_w == 7'h20 || d_f7_w == 7'h30) : 1'b1);
    assign d_opreg_w = d_op_w == 7'b0110011 && (d_f7_w == 7'd0 ||
        (d_f7_w == 7'h20 && (d_f3_w == 3'd0 || d_f3_w[2])) ||
        (d_f7_w == 7'h30 && d_f3_w[1:0] == 2'd1) ||
        (d_f7_w == 7'h04 && d_f3_w == 3'd4 && d_rs2_w == 5'd0));
    // ZEXT.H, or SEXT.B/SEXT.H.
    assign d_ext_w = (d_opreg_w && d_instr_w[27]) ||
        (d_opimm_w && d_f3_w == 3'd1 && d_instr_w[29]);
    // Zbb words that finish in M: MIN/MAX, CLZ/CTZ/CPOP, REV8 and ORC.B.
    assign d_zbb_w = (d_op_w == 7'b0110011 && d_f7_w == 7'h05 && d_f3_w[2]) ||
        (d_op_w == 7'b0010011 && ((d_f3_w == 3'd1 && d_f7_w == 7'h30 && d_rs2_w < 5'd3) ||
        (d_f3_w == 3'd5 && ((d_f7_w == 7'h34 && d_rs2_w == 5'd24) ||
        (d_f7_w == 7'h14 && d_rs2_w == 5'd7)))));
    assign d_mul_w = d_op_w == 7'b0110011 && d_f7_w == 7'd1 && !d_f3_w[2];
    assign d_div_w = d_op_w == 7'b0110011 && d_f7_w == 7'd1 && d_f3_w[2];
    assign d_zba_w = d_op_w == 7'b0110011 && d_f7_w == 7'h10 &&
        (d_f3_w == 3'd2 || d_f3_w == 3'd4 || d_f3_w == 3'd6);
    assign d_fence_w = d_op_w == 7'b0001111 && d_f3_w == 3'd0;
    assign d_fencei_w = d_op_w == 7'b0001111 && d_f3_w == 3'd1;
    assign d_csr_w = d_op_w == 7'b1110011 && d_f3_w != 3'd0 && d_f3_w != 3'd4;
    assign d_ecall_w = d_instr_w == 32'h00000073;
    assign d_ebreak_w = d_instr_w == 32'h00100073;
    assign d_mret_w = d_instr_w == 32'h30200073;
    assign d_wfi_w = d_instr_w == 32'h10500073;
    assign d_legal_w = d_lui_w || d_auipc_w || d_jal_w || d_jalr_w || d_br_w || d_load_w ||
        d_store_w || d_opimm_w || d_opreg_w || d_mul_w || d_div_w || d_zba_w ||
        d_zbb_w || d_fence_w || d_fencei_w || d_csr_w || d_ecall_w || d_ebreak_w || d_mret_w ||
        d_wfi_w || d_fp_w;
    // Integer sources by major opcode: an illegal word may wait for a source it does not
    // read, which keeps its full decode out of the hazard path. Loads and stores with their
    // FP forms; OP and OP-IMM; branches and JALR; CSR words with a register; FCVT.fmt.W and
    // FMV.W.X.
    assign d_use1_w = (!d_op_w[6] && d_op_w[4:3] == 2'b00) ||
        (!d_op_w[6] && d_op_w[4:2] == 3'b100) || d_op_w[6:3] == 4'b1100 ||
        (d_op_w[6:2] == 5'b11100 && !d_f3_w[2]) ||
        (HAS_FPU && d_op_w[6:2] == 5'b10100 && d_instr_w[31] && d_instr_w[28]);
    // Branches, integer stores and OP.
    assign d_use2_w = d_op_w[6:2] == 5'b11000 || d_op_w[6:2] == 5'b01000 ||
        d_op_w[6:2] == 5'b01100;
    assign d_alu_w = d_lui_w || d_auipc_w || d_jal_w || d_jalr_w || d_opimm_w ||
        d_opreg_w || d_zba_w;
    assign d_wen_w = (d_alu_w || (d_load_w && !d_flw_w) || d_mul_w || d_csr_w || d_zbb_w ||
        (d_fps_w && !d_fp_no_rd_w)) && d_rd_w != 5'd0;
    // RAS hints (RISC-V unprivileged 2.5): x1/x5 are link registers.
    assign d_link1_w = d_rs1_w == 5'd1 || d_rs1_w == 5'd5;
    assign d_linkd_w = d_rd_w == 5'd1 || d_rd_w == 5'd5;
    assign d_call_w = (d_jal_w || d_jalr_w) && d_linkd_w;
    assign d_ret_w = d_jalr_w && d_link1_w && (!d_linkd_w || d_rd_w != d_rs1_w);
    always @(*) begin
        if (d_lui_w || d_auipc_w)
            d_imm_w = {d_instr_w[31:12], 12'b0};
        else if (d_jal_w)
            d_imm_w = {{11{d_instr_w[31]}}, d_instr_w[31], d_instr_w[19:12], d_instr_w[20],
                d_instr_w[30:21], 1'b0};
        else if (d_br_w)
            d_imm_w = {{19{d_instr_w[31]}}, d_instr_w[31], d_instr_w[7], d_instr_w[30:25],
                d_instr_w[11:8], 1'b0};
        else if (d_store_w)
            d_imm_w = {{20{d_instr_w[31]}}, d_instr_w[31:25], d_instr_w[11:7]};
        else
            d_imm_w = {{20{d_instr_w[31]}}, d_instr_w[31:23],
                d_instr_w[22:20] & ~{3{d_ext_w}}};
    end
    assign d_pcimm_w = ib_pc_i + d_imm_w;
    assign d_pc4_w = ib_pc_i + 32'd4;
    // ALU select (edrv32_cpu2_alu): add, sub, shift, slt, sltu, four logic truth table
    // bits for {op1, b}, zba, pcx. An extension shifts by zero (edrv32_cpu2_shift). CSR
    // words and the Zbb words that finish in M pass op1. FENCE.I and WFI resume at PC + 4.
    assign d_op_alu_w = (d_opimm_w || d_opreg_w) && !d_ext_w;
    assign d_inv_w = d_opreg_w && d_f7_w[5];
    assign d_alu_sel_w[0] = d_op_alu_w && d_f3_w == 3'd0 && !d_inv_w;
    assign d_alu_sel_w[1] = d_op_alu_w && d_f3_w == 3'd0 && d_inv_w;
    assign d_alu_sel_w[2] = (d_op_alu_w && d_f3_w[1:0] == 2'd1) || d_ext_w;
    assign d_alu_sel_w[3] = d_op_alu_w && d_f3_w == 3'd2;
    assign d_alu_sel_w[4] = d_op_alu_w && d_f3_w == 3'd3;
    assign d_alu_sel_w[5] = d_op_alu_w && d_inv_w && (d_f3_w == 3'd4 || d_f3_w == 3'd6);
    assign d_alu_sel_w[6] = d_op_alu_w && !d_inv_w && (d_f3_w == 3'd4 || d_f3_w == 3'd6);
    assign d_alu_sel_w[7] = d_csr_w || d_zbb_w || (d_op_alu_w && (d_f3_w == 3'd6 ||
        d_f3_w == (d_inv_w ? 3'd7 : 3'd4)));
    assign d_alu_sel_w[8] = d_csr_w || d_zbb_w || (d_op_alu_w && (d_f3_w == 3'd6 ||
        d_f3_w == (d_inv_w ? 3'd4 : 3'd7)));
    assign d_alu_sel_w[9] = d_zba_w;
    assign d_alu_sel_w[10] = d_lui_w || d_auipc_w || d_jal_w || d_jalr_w || d_fencei_w ||
        d_wfi_w;

    // ------------------------------------------------------------------
    // D stage: RF read, bypass and hazards.
    // ------------------------------------------------------------------
    wire rf_we_w;
    wire [4:0] rf_wa_w;
    wire [31:0] rf_wd_w;
    wire [31:0] rf_rd1_w;
    wire [31:0] rf_rd2_w;
    edrv32_ram_cpu2_rf u_rf1 (
        .clk_i(clk_i),
        .wr_en_i(rf_we_w),
        .wr_addr_i(rf_wa_w),
        .wr_data_i(rf_wd_w),
        .rd_addr_i(d_rs1_w),
        .rd_data_o(rf_rd1_w)
    );
    edrv32_ram_cpu2_rf u_rf2 (
        .clk_i(clk_i),
        .wr_en_i(rf_we_w),
        .wr_addr_i(rf_wa_w),
        .wr_data_i(rf_wd_w),
        .rd_addr_i(d_rs2_w),
        .rd_data_o(rf_rd2_w)
    );

    // Producer state per source: E (DE), M (EM), W (MW), RF write port, late result.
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
    assign late_done_w = div_done_w || cvt_valid_w;
    // Without an FPU only DIV writes late, so its own state is enough.
    assign late_owned_w = HAS_FPU ? late_owned_r : div_busy_w;
    assign late_data_w = cvt_valid_w ? cvt_data_w : div_data_w;
    wire de_fwd_ok_w;
    wire em_res_ok_w;
    wire mw_res_ok_w;
    // spec 5.2: E producers that finish in E (ALU/link) or early loads forward from EM.
    assign de_fwd_ok_w = de_alu_r || (de_load_r && de_early_r);
    assign em_res_ok_w = em_done_r && !em_late_r;
    assign mw_res_ok_w = mw_done_r && !mw_late_r;

    function [3:0] src_state;
        input [4:0] rs_i;
        input use_i;
        // Returns {stall, sel_m, sel_w, early_ok}.
        reg e_match;
        reg m_match;
        reg w_match;
        reg d_match;
        begin
            e_match = de_v_w && de_wen_r && de_rd_r == rs_i;
            m_match = em_v_w && em_wen_r && em_rd_r == rs_i;
            w_match = mw_v_w && mw_wen_r && mw_rd_r == rs_i;
            d_match = (late_owned_w && late_rd_r == rs_i) ||
                (de_v_w && de_own_r && de_rd_r == rs_i);
            src_state = 4'b0001;
            if (!use_i || rs_i == 5'd0) begin
                src_state = 4'b0001;
            end else if (d_match) begin
                src_state = 4'b1000;
            end else if (e_match) begin
                src_state = de_fwd_ok_w ? 4'b0100 : 4'b1000;
            end else if (m_match) begin
                if (em_res_ok_w)
                    src_state = 4'b0001;
                else if (em_load_r)
                    src_state = 4'b0010;
                else
                    src_state = 4'b1000;
            end else if (w_match) begin
                src_state = mw_res_ok_w ? 4'b0001 : 4'b1000;
            end
        end
    endfunction

    function [31:0] bypass;
        input [4:0] rs_i;
        input [31:0] rf_data_i;
        input [31:0] port_data_i;
        begin
            if (rs_i == 5'd0)
                bypass = 32'b0;
            else if (em_v_w && em_wen_r && em_rd_r == rs_i)
                bypass = em_res_r;
            else if (mw_v_w && mw_wen_r && mw_rd_r == rs_i)
                bypass = mw_res_r;
            else if (rf_we_w && rf_wa_w == rs_i)
                bypass = port_data_i;
            else
                bypass = rf_data_i;
        end
    endfunction

    wire [3:0] d_src1_w;
    wire [3:0] d_src2_w;
    wire [31:0] d_op1_w;
    wire [31:0] d_op2_w;
    wire d_hazard_w;
    wire d_block_w;
    wire d_early_ok_w;
    wire d_fire_w;
    wire d_go_w;
    wire e_move_w;
    wire e_fire_w;
    wire e_accept_w;
    assign d_src1_w = src_state(d_rs1_w, d_use1_w);
    assign d_src2_w = src_state(d_rs2_w, d_use2_w);
    assign d_op1_w = bypass(d_rs1_w, rf_rd1_w, rf_wd_w);
    assign d_op2_w = bypass(d_rs2_w, rf_rd2_w, rf_wd_w);
    // Early address operand: the WB-stage MUL final add never feeds the D$ address
    // (PDS card 123 critical path); such a load takes the normal E access.
    wire wb_mul_rs1_w;
    wire [31:0] rf_wd_alu_w;
    wire [31:0] d_eop1_w;
    assign wb_mul_rs1_w = wb_valid_r && wb_wen_r && wb_mul_r && wb_rd_r == d_rs1_w;
    assign rf_wd_alu_w = wb_valid_r && wb_wen_r ? wb_res_r : late_data_w;
    assign d_eop1_w = bypass(d_rs1_w, rf_rd1_w, rf_wd_alu_w);
    // WAW against a late result (DIV or FCVT.W), its single owner and the RF port. FCVT.W
    // itself waits for the owner in E.
    assign d_hazard_w = d_src1_w[3] || d_src2_w[3] ||
        (d_wen_w && ((late_owned_w && late_rd_r == d_rd_w) ||
        (de_v_w && de_own_r && de_rd_r == d_rd_w)));
    assign d_block_w = late_done_w ||
        (d_div_w && (late_owned_w || (de_v_w && de_own_r)));
    assign e_accept_w = !de_v_w || e_fire_w;
    assign d_fire_w = ib_valid_i && !flush_any_w && !d_hazard_w && !d_block_w && e_accept_w;
    assign ib_pop_o = d_fire_w;
    // spec 5.2: early address only from RF/completed values; stores never go early.
    assign d_early_ok_w = d_load_w && !d_double_w && d_src1_w[0] && !wb_mul_rs1_w && !ib_err_i;
    assign d_go_w = d_fire_w && d_early_ok_w && dc_d_port_ok_i;
    // Loads use the I-type immediate; no format decode in this path (PDS card 138).
    assign dc_d_addr_o = d_eop1_w + {{20{d_instr_w[31]}}, d_instr_w[31:20]};
    assign dc_d_funct3_o = d_f3_w;
    assign dc_d_go_o = d_go_w;

    // ------------------------------------------------------------------
    // E stage.
    // ------------------------------------------------------------------
    wire [31:0] e_op1_w;
    wire [31:0] e_op2_w;
    wire [31:0] e_b_w;
    wire [31:0] e_sum_w;
    wire e_pick_b_w;
    wire [1:0] e_zbb_sel_w;
    wire [31:0] e_res_w;
    wire e_wait_w;
    wire e_hold_w;
    wire e_cond_w;
    wire e_cf_w;
    wire e_taken_w;
    wire [31:0] e_target_w;
    wire e_tmatch_w;
    wire e_pred_taken_w;
    wire e_mispredict_w;
    wire e_tmis_w;
    wire e_csr_illegal_w;
    wire [31:0] e_addr_w;
    wire e_misaligned_w;
    wire e_cacheable_w;
    wire e_device_w;
    wire e_pma_err_w;
    wire m_fire_w;
    wire w_advance_w;
    wire w_move_w;
    wire w_fire_w;
    wire e_mem_w;
    wire e_high_w;
    wire [31:0] e_src1_w;
    wire [31:0] e_src2_w;
    // ALU/branch/address operands use em_fwd_r; MUL, DIV, store data and CSR use the
    // same values from em_res_r.
    assign e_op1_w = de_sel_m1_r ? em_fwd_r : de_sel_w1_r ? mw_res_r : de_op1_r;
    assign e_op2_w = de_sel_m2_r ? em_fwd_r : de_sel_w2_r ? mw_res_r : de_op2_r;
    assign e_src1_w = de_sel_m1_r ? em_res_r : de_sel_w1_r ? mw_res_r : de_op1_r;
    assign e_src2_w = de_sel_m2_r ? em_res_r : de_sel_w2_r ? mw_res_r : de_op2_r;
    assign e_b_w = de_use_imm_r ? de_imm_r : e_op2_w;
    edrv32_cpu2_alu u_alu (
        .op1_i(e_op1_w),
        .op2_i(e_op2_w),
        .b_i(e_b_w),
        .link_i(de_pcx_r),
        .sel_i(de_alu_sel_r),
        .ext_i(de_ext_r),
        .instr_i(de_instr_r),
        .sum_o(e_sum_w),
        .result_o(e_res_w),
        .pick_b_o(e_pick_b_w),
        .cond_o(e_cond_w)
    );
    // Zbb operations that finish in M (edrv32_cpu2_zbb sel_i): MIN/MAX are OP words; of
    // the OP-IMM words only REV8 has bits 14 and 30 set.
    assign e_zbb_sel_w = {de_zbb_r && !de_instr_r[5], de_zbb_r && (de_instr_r[5] ?
        e_pick_b_w : !(de_instr_r[14] && de_instr_r[30]))};
    assign e_cf_w = de_br_r || de_jal_r || de_jalr_r;
    assign e_taken_w = de_br_r ? e_cond_w : (de_jal_r || de_jalr_r);
    assign e_target_w = de_jalr_r ? {e_sum_w[31:1], 1'b0} : de_target_r;
    assign e_tmatch_w = de_jalr_r ? e_sum_w[31:2] == de_bp_r[29:0] : de_tgt_ok_r;
    assign e_pred_taken_w = de_bp_r[30];
    assign e_mispredict_w = e_cf_w ?
        (e_taken_w != e_pred_taken_w || (e_taken_w && !e_tmatch_w)) : e_pred_taken_w;
    assign e_tmis_w = e_taken_w && e_target_w[1];
    // spec 4.1: CSR legality depends only on the instruction, so it is checked here and
    // never joins the W commit path (PDS card 127).
    edrv32_cpu2_csr_check #(
        .FPU_FORMAT(FPU_FORMAT)
    ) u_csr_check (
        .instr_i(de_instr_r),
        .fs_off_i(fp_fs_off_w),
        .illegal_o(e_csr_illegal_w)
    );
    // Memory address: early loads computed theirs in D. Only FLD and FSD have funct3 3
    // here; their low word checks the alignment, so the high word only sets bit 2.
    assign e_mem_w = de_load_r || de_store_r;
    assign e_high_w = HAS_D && &de_instr_r[13:12] && !de_low_r;
    assign e_addr_w = (de_early_r ? de_eaddr_r : e_sum_w) | {29'b0, e_high_w, 2'b0};
    assign e_misaligned_w = (de_instr_r[13:12] == 2'd1 && e_addr_w[0]) ||
        (de_instr_r[13:12] == 2'd2 && e_addr_w[1:0] != 2'd0) ||
        (de_low_r && e_addr_w[2:0] != 3'd0);
    edrv32_cache_pma u_pma (
        .addr_i(e_addr_w),
        .execute_i(1'b0),
        .store_i(de_store_r),
        .cacheable_o(e_cacheable_w),
        .device_o(e_device_w),
        .err_o(e_pma_err_w)
    );
    // E waits for a forwarded load that has not completed: a failed early load in M,
    // or a load in W still on the slow path.
    assign e_wait_w = ((de_sel_m1_r || de_sel_m2_r) && !em_done_r) ||
        ((de_sel_w1_r || de_sel_w2_r) && !mw_done_r);
    // spec 5.6: fp_wait_w is a register in the FPU.
    assign e_hold_w = e_wait_w || fp_wait_w || (em_v_w && !m_fire_w);
    // The low word moves to M alone; the instruction leaves E with the high word. Nothing
    // can hold the high word in E, so it moves to M when the low word moves to W.
    assign e_move_w = de_v_w && !e_hold_w;
    assign e_fire_w = e_move_w && !de_low_r;

    assign dc_e_port_o = de_v_w && e_mem_w && !de_early_r;
    assign dc_e_valid_o = de_v_w && e_mem_w;
    assign dc_e_addr_o = e_addr_w;
    assign dc_e_funct3_o = de_instr_r[14:12];
    assign dc_e_store_o = de_store_r;
    assign dc_e_early_addr_o = de_eaddr_r[31:2];
    assign dc_e_fire_o = e_move_w && e_mem_w;

    // ------------------------------------------------------------------
    // MUL and DIV.
    // ------------------------------------------------------------------
    wire [31:0] mul_result_w;
    wire [31:0] mul_low_w;
    wire late_start_w;
    wire late_write_w;
    assign late_start_w = e_fire_w && de_own_r;
    edrv32_cpu2_mul u_mul (
        .clk_i(clk_i),
        .e_en_i(e_fire_w && de_mul_r),
        .funct3_i(de_instr_r[13:12]),
        .src1_i(e_src1_w),
        .src2_i(e_src2_w),
        .m_en_i(m_fire_w && em_mul_r),
        .w_en_i(w_fire_w && mw_mul_r),
        .low_o(mul_low_w),
        .result_o(mul_result_w)
    );
    edrv32_cpu2_div u_div (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .capture_i(de_v_w && de_div_r),
        .start_i(e_fire_w && de_div_r),
        .funct3_i(de_instr_r[14:12]),
        .src1_i(e_src1_w),
        .src2_i(e_src2_w),
        .kill_i(flush_all_w && late_uncommitted_r),
        .busy_o(div_busy_w),
        .done_o(div_done_w),
        .data_o(div_data_w),
        .write_i(late_write_w)
    );

    // ------------------------------------------------------------------
    // FPU (spec 5.6).
    // ------------------------------------------------------------------
    generate
        if (HAS_FPU) begin : g_fpu
            edrv32_cpu2_fpu_predecode #(
                .FPU_FORMAT(FPU_FORMAT)
            ) u_predecode (
                .instr_i(d_instr_w),
                .legal_o(d_fp_w),
                .no_rs1_o(d_fp_no_rs1_w),
                .no_rd_o(d_fp_no_rd_w)
            );
            edrv32_cpu2_fpu #(
                .FPU_FORMAT(FPU_FORMAT)
            ) u_fpu (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .d_instr_i(d_instr_w),
                .d_fire_i(d_fire_w),
                .e_valid_i(de_v_w),
                .e_instr_i(de_instr_r),
                .e_fire_i(e_move_w),
                .m_valid_i(em_v_w),
                .m_fire_i(m_fire_w),
                .w_valid_i(mw_v_w),
                .w_commit_i(w_fire_w),
                .e_high_i(e_high_w),
                .w_low_i(w_move_w && mw_low_r),
                .e_int_i(e_src1_w),
                .frm_i(fp_frm_w),
                .fs_off_i(fp_fs_off_w),
                .e_wait_o(fp_wait_w),
                .e_illegal_o(fp_illegal_w),
                .e_store_o(fp_store_w),
                .m_data_o(fp_result_w),
                .w_data_i(mw_res_r),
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
            assign d_fp_w = 1'b0;
            assign d_fp_no_rs1_w = 1'b0;
            assign d_fp_no_rd_w = 1'b0;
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
    wire [31:0] m_res_w;
    edrv32_cpu2_zbb u_zbb (
        .a_i(em_res_r),
        .b_i(em_sdata_r),
        .sel_i(em_zbb_sel_r),
        .count_i(!em_instr_r[14]),
        .ctz_i(em_instr_r[20]),
        .cpop_i(em_instr_r[21]),
        .result_o(m_res_w)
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
    wire w_exc_w;
    wire [31:0] w_cause_w;
    wire [31:0] w_tval_w;
    wire w_irq_w;
    wire w_trap_w;
    wire w_fence_w;
    wire w_fencei_w;
    wire w_mret_w;
    wire w_wfi_w;
    wire w_ready_w;
    wire w_slow_w;
    wire dev_in_m_w;
    wire dev_in_w_w;
    wire w_sys_w;
    wire w_csr_commit_w;
    wire trace_csr_valid_o_w;
    wire [11:0] trace_csr_addr_o_w;
    wire [31:0] trace_csr_data_o_w;
    wire [15:0] hpm_event_w;
    // de_sys/em_sys/mw_sys: {wfi, mret, fencei, fence}.
    assign w_fence_w = mw_sys_r[0];
    assign w_fencei_w = mw_sys_r[1];
    assign w_mret_w = mw_sys_r[2];
    assign w_wfi_w = mw_sys_r[3];
    assign w_exc_w = mw_v_w && mw_exc_r;
    assign w_cause_w = {28'b0, mw_cause_r};
    assign w_tval_w = mw_tval_r;
    // spec 6.2: no interrupt once this instruction started a bus or FENCE.I action.
    assign w_irq_w = mw_v_w && !w_exc_w && irq_r && !mw_started_r && !dc_w_busy_i &&
        fencei_st_r == 2'd0;
    assign w_trap_w = w_exc_w || w_irq_w;
    // Slow path: memory not completed by the pipeline lookup.
    assign w_slow_w = mw_mem_r && !mw_done_r;
    // spec 5.2/5.5: a load younger than a device access in M or W must not finish on its
    // pipeline hit; it takes the W path, which the D$ orders after a maintenance command
    // that the device store has just started.
    assign dev_in_m_w = em_valid_r && em_mem_r && !em_cacheable_r;
    assign dev_in_w_w = mw_valid_r && mw_mem_r && !mw_cacheable_r;
    assign w_ready_w = !w_slow_w &&
        !(mw_store_r && mw_cacheable_r && dc_sq_full_i) && !fp_conflict_w &&
        !(w_fence_w && !dc_sq_empty_i) &&
        !(w_fencei_w && fencei_st_r != 2'd3);
    // The low word of FLD or FSD leaves W without retiring.
    assign w_move_w = mw_v_w && !w_trap_w && w_ready_w;
    assign w_fire_w = w_move_w && !mw_low_r;
    assign w_advance_w = !mw_v_w || w_move_w || w_trap_w;
    assign m_fire_w = em_v_w && w_advance_w;
    // MRET, WFI and CSR words leave W in their first cycle: they never wait for memory,
    // so mw_started_r and fencei_st_r are zero. mw_csr_r excludes an illegal access. The
    // full commit logic stays off the CSR and redirect paths (PDS card 129).
    assign w_sys_w = mw_v_w && !w_trap_w && (w_mret_w || w_wfi_w ||
        (w_fencei_w && fencei_st_r == 2'd3));
    assign w_csr_commit_w = mw_v_w && mw_csr_r && !(irq_r && !dc_w_busy_i);

    assign dc_hold_o = mw_v_w && !w_advance_w;
    assign dc_w_req_o = mw_v_w && !w_trap_w && w_slow_w;
    assign dc_w_cacheable_o = mw_cacheable_r;
    assign dc_w_req_addr_o = mw_addr_r;
    // Each word of FLD or FSD is a word access.
    assign dc_w_funct3_o = {mw_instr_r[14:13],
        mw_instr_r[12] && !(HAS_D && mw_instr_r[13])};
    assign dc_w_req_store_o = mw_store_r;
    assign dc_w_wdata_o = mw_sdata_r;
    // Committed cacheable stores enter the D$ store queue at W.
    assign dc_sq_push_o = w_move_w && mw_store_r && mw_cacheable_r;
    assign dc_sq_addr_o = mw_addr_r;
    assign dc_sq_data_o = mw_sdata_r << {mw_addr_r[1:0], 3'b0};
    assign dc_sq_mask_o = (mw_instr_r[13:12] == 2'd0 ? 4'b0001 :
        mw_instr_r[13:12] == 2'd1 ? 4'b0011 : 4'b1111) << mw_addr_r[1:0];
    assign dc_sq_way_o = mw_way_r;
    assign dc_m_store_o = em_v_w && em_store_r;
    assign dc_m_addr_o = em_addr_r;
    assign dc_w_store_o = mw_v_w && mw_store_r;
    assign dc_w_addr_o = mw_addr_r;
    // No maintenance starts while W holds either word, so a line that accepted the low
    // word is still there for the high word (spec fpu 5.5).
    assign dc_w_pair_o = HAS_D && mw_v_w && mw_mem_r && &mw_instr_r[13:12];
    assign dc_fencei_req_o = mw_v_w && w_fencei_w && !w_trap_w && fencei_st_r == 2'd0 &&
        dc_sq_empty_i;
    assign ic_inv_req_o = fencei_st_r == 2'd2;

    edrv32_cpu2_csr #(
        .FPU_FORMAT(FPU_FORMAT)
    ) u_csr (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .csr_instr_i(mw_instr_r),
        .csr_src_i(mw_res_r),
        .csr_commit_i(w_csr_commit_w),
        .csr_rdata_o(csr_rdata_w),
        .trap_valid_i(w_trap_w),
        .trap_cause_i(w_irq_w && !w_exc_w ? irq_cause_r : w_cause_w),
        .trap_pc_i(mw_pc_r),
        .trap_tval_i(w_irq_w && !w_exc_w ? 32'b0 : w_tval_w),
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
        .retire_count_i({1'b0, w_fire_w}),
        .branch_count_i({1'b0, w_fire_w && mw_cf_r}),
        .hpm_event_i(hpm_event_w),
        .trace_csr_valid_o(trace_csr_valid_o_w),
        .trace_csr_addr_o(trace_csr_addr_o_w),
        .trace_csr_data_o(trace_csr_data_o_w)
    );
    assign irq_wake_o = irq_wake_w;

    // ------------------------------------------------------------------
    // WB stage: RF write.
    // ------------------------------------------------------------------
    // A late result becomes architectural only after its instruction committed at W.
    assign late_write_w = late_done_w && !late_uncommitted_r && !(wb_valid_r && wb_wen_r);
    assign rf_we_w = (wb_valid_r && wb_wen_r) || (late_write_w && late_rd_r != 5'd0);
    assign rf_wa_w = wb_valid_r && wb_wen_r ? wb_rd_r : late_rd_r;
    assign rf_wd_w = wb_valid_r && wb_wen_r ? (wb_mul_r ? mul_result_w : wb_res_r) :
        late_data_w;

    // ------------------------------------------------------------------
    // Sequential state.
    // ------------------------------------------------------------------
    // Redirect: W (trap/MRET/FENCE.I/WFI) has priority over a younger E branch.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            redir_valid_r <= 1'b0;
            redir_all_r <= 1'b0;
            redir_sleep_r <= 1'b0;
        end else begin
            redir_valid_r <= 1'b0;
            redir_all_r <= 1'b0;
            redir_sleep_r <= 1'b0;
            if (w_trap_w || w_sys_w) begin
                redir_valid_r <= 1'b1;
                redir_all_r <= 1'b1;
                redir_sleep_r <= !w_trap_w && w_wfi_w;
            end else if (e_fire_w && e_mispredict_w && !e_tmis_w) begin
                redir_valid_r <= 1'b1;
            end
        end
    end
    always @(posedge clk_i) begin
        if (w_trap_w)
            redir_pc_r <= trap_target_w;
        else if (mw_v_w && w_mret_w)
            redir_pc_r <= mepc_w;
        else if (w_sys_w)
            redir_pc_r <= mw_res_r;
        else
            redir_pc_r <= e_taken_w ? e_target_w : de_pc_r + 32'd4;
    end
    assign redir_valid_o = redir_valid_r;
    assign redir_pc_o = redir_pc_r;
    assign redir_sleep_o = redir_sleep_r;

    // Predictor training event, registered at the E->M edge.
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
            bpu_valid_r <= e_fire_w && (e_cf_w || e_pred_taken_w) && !e_tmis_w &&
                !w_trap_w && !w_sys_w;
    end
    always @(posedge clk_i) begin
        bpu_pc_r <= de_pc_r;
        bpu_bp_r <= de_bp_r;
        bpu_cond_r <= de_br_r;
        bpu_jump_r <= de_jal_r || de_jalr_r;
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

    // D/E: control.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            de_valid_r <= 1'b0;
            de_sel_m1_r <= 1'b0;
            de_sel_w1_r <= 1'b0;
            de_sel_m2_r <= 1'b0;
            de_sel_w2_r <= 1'b0;
        end else if (d_fire_w) begin
            // A producer in E always moves to M with this edge; an unfinished load in M
            // reaches W only if M advances now.
            de_valid_r <= 1'b1;
            de_sel_m1_r <= d_src1_w[2] || (d_src1_w[1] && !m_fire_w);
            de_sel_w1_r <= d_src1_w[1] && m_fire_w;
            de_sel_m2_r <= d_src2_w[2] || (d_src2_w[1] && !m_fire_w);
            de_sel_w2_r <= d_src2_w[1] && m_fire_w;
        end else if (e_fire_w || flush_any_w) begin
            de_valid_r <= 1'b0;
        end else begin
            // E holds: a W producer leaves for WB (captured below), an M producer moves to W.
            if (w_fire_w) begin
                de_sel_w1_r <= 1'b0;
                de_sel_w2_r <= 1'b0;
            end
            if (m_fire_w) begin
                de_sel_m1_r <= 1'b0;
                de_sel_m2_r <= 1'b0;
                if (de_sel_m1_r)
                    de_sel_w1_r <= 1'b1;
                if (de_sel_m2_r)
                    de_sel_w2_r <= 1'b1;
            end
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            de_low_r <= 1'b0;
        else if (d_fire_w)
            de_low_r <= d_double_w;
        else if (e_move_w)
            de_low_r <= 1'b0;
    end
    // D/E: payload.
    always @(posedge clk_i) begin
        if (d_fire_w) begin
            de_pc_r <= ib_pc_i;
            de_instr_r <= d_instr_w;
            de_rd_r <= d_rd_w;
            de_wen_r <= d_wen_w;
            de_alu_r <= d_alu_w;
            de_br_r <= d_br_w;
            de_jal_r <= d_jal_w;
            de_jalr_r <= d_jalr_w;
            de_load_r <= d_load_w;
            de_store_r <= d_store_w;
            de_mul_r <= d_mul_w;
            de_div_r <= d_div_w;
            de_own_r <= d_div_w || d_f2i_w;
            de_fps_r <= d_fps_w;
            de_fsw_r <= d_fsw_w;
            de_csr_r <= d_csr_w;
            de_call_r <= d_call_w;
            de_ret_r <= d_ret_w;
            de_use_imm_r <= d_opimm_w || d_load_w || d_store_w || d_jalr_w;
            de_imm_r <= d_imm_w;
            de_pcx_r <= d_lui_w ? d_imm_w : d_auipc_w ? d_pcimm_w : d_pc4_w;
            de_target_r <= d_pcimm_w;
            de_tgt_ok_r <= d_pcimm_w[31:2] == ib_bp_i[29:0];
            de_op1_r <= d_op1_w;
            de_op2_r <= d_op2_w;
            de_early_r <= d_go_w;
            de_eaddr_r <= dc_d_addr_o;
            de_alu_sel_r <= d_alu_sel_w;
            de_ext_r <= d_ext_w;
            de_zbb_r <= d_zbb_w;
            de_bp_r <= ib_bp_i;
            de_sys_r <= {d_wfi_w, d_mret_w, d_fencei_w, d_fence_w};
            // Exception priority within one instruction: fetch fault, illegal, ECALL/EBREAK.
            de_exc_r <= ib_err_i || !d_legal_w || d_ecall_w || d_ebreak_w;
            de_cause_r <= ib_err_i ? 4'd1 : !d_legal_w ? 4'd2 : d_ecall_w ? 4'd11 : 4'd3;
            de_tval_r <= ib_err_i ? ib_pc_i : !d_legal_w ? d_instr_w :
                d_ebreak_w ? ib_pc_i : 32'b0;
        end else if (de_valid_r && !e_fire_w && w_fire_w) begin
            if (de_sel_w1_r)
                de_op1_r <= mw_res_r;
            if (de_sel_w2_r)
                de_op2_r <= mw_res_r;
        end
    end

    // E/M.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            em_valid_r <= 1'b0;
        else if (e_move_w)
            em_valid_r <= 1'b1;
        else if (m_fire_w || flush_all_w)
            em_valid_r <= 1'b0;
    end
    always @(posedge clk_i) begin
        if (e_move_w) begin
            em_low_r <= de_low_r;
            em_pc_r <= de_pc_r;
            em_instr_r <= de_instr_r;
            em_rd_r <= de_rd_r;
            em_wen_r <= de_wen_r;
            em_late_r <= de_mul_r || de_csr_r || de_zbb_r || de_fps_r;
            em_fps_r <= de_fps_r;
            em_zbb_sel_r <= e_zbb_sel_w;
            em_mem_r <= e_mem_w;
            em_load_r <= de_load_r;
            em_store_r <= de_store_r;
            em_cacheable_r <= e_cacheable_w;
            em_mul_r <= de_mul_r;
            em_own_r <= de_own_r;
            em_csr_r <= de_csr_r;
            em_cf_r <= e_cf_w;
            em_res_r <= de_early_r ? dc_e_data_i : e_res_w;
            em_fwd_r <= de_early_r ? dc_e_data_i : e_res_w;
            em_done_r <= !e_mem_w ||
                (de_early_r && dc_e_hit_i && !dev_in_m_w && !dev_in_w_w);
            em_addr_r <= e_addr_w;
            em_sdata_r <= de_fsw_r ? fp_store_w : e_src2_w;
            em_sys_r <= de_sys_r;
            em_exc_r <= de_exc_r || (de_csr_r && e_csr_illegal_w) || fp_illegal_w || e_tmis_w ||
                (e_mem_w && (e_misaligned_w || e_pma_err_w));
            // Read only with em_exc_r set, so the selects need no E result.
            if (de_exc_r) begin
                em_cause_r <= de_cause_r;
                em_tval_r <= de_tval_r;
            end else if (e_cf_w) begin
                em_cause_r <= 4'd0;
                em_tval_r <= e_target_w;
            end else if (de_csr_r || fp_illegal_w) begin
                em_cause_r <= 4'd2;
                em_tval_r <= de_instr_r;
            end else begin
                em_cause_r <= {2'b01, de_store_r, !e_misaligned_w};
                em_tval_r <= e_addr_w;
            end
        end
    end
    wire unused_device_w = e_device_w;

    // M/W.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            mw_valid_r <= 1'b0;
            mw_started_r <= 1'b0;
        end else begin
            if (m_fire_w)
                mw_valid_r <= 1'b1;
            else if (w_advance_w || flush_all_w)
                mw_valid_r <= 1'b0;
            // After a low word, the high word enters W already started.
            if (w_advance_w || flush_all_w)
                mw_started_r <= w_move_w && mw_low_r;
            else if (dc_w_busy_i)
                mw_started_r <= 1'b1;
        end
    end
    always @(posedge clk_i) begin
        if (m_fire_w) begin
            mw_low_r <= em_low_r;
            mw_pc_r <= em_pc_r;
            mw_instr_r <= em_instr_r;
            mw_rd_r <= em_rd_r;
            mw_wen_r <= em_wen_r;
            mw_late_r <= em_mul_r || em_csr_r;
            mw_mem_r <= em_mem_r;
            mw_load_r <= em_load_r;
            mw_store_r <= em_store_r;
            mw_cacheable_r <= em_cacheable_r;
            mw_mul_r <= em_mul_r;
            mw_own_r <= em_own_r;
            mw_csr_r <= em_csr_r && !em_exc_r;
            mw_cf_r <= em_cf_r;
            mw_addr_r <= em_addr_r;
            mw_sdata_r <= em_sdata_r;
            mw_sys_r <= em_sys_r;
            mw_exc_r <= em_exc_r;
            mw_cause_r <= em_cause_r;
            mw_tval_r <= em_tval_r;
            mw_way_r <= dc_m_way_i;
            if (em_mem_r && !em_done_r) begin
                // spec 5.2: an access not done in E completes in M only on a clean hit.
                mw_res_r <= dc_m_data_i;
                mw_done_r <= em_cacheable_r && dc_m_hit_i && !(em_load_r && dev_in_w_w);
            end else begin
                mw_res_r <= em_fps_r ? fp_result_w : m_res_w;
                mw_done_r <= em_done_r;
            end
            if (em_exc_r)
                mw_done_r <= 1'b1;
        end else if (mw_valid_r) begin
            if (dc_w_done_i) begin
                mw_done_r <= 1'b1;
                mw_res_r <= dc_w_rdata_i;
                mw_way_r <= dc_w_way_i;
                if (dc_w_err_i) begin
                    mw_exc_r <= 1'b1;
                    mw_cause_r <= mw_store_r ? 4'd7 : 4'd5;
                    mw_tval_r <= mw_addr_r;
                end
            end else if (dc_relookup_i && mw_store_r && mw_cacheable_r && !mw_exc_r) begin
                // Maintenance or a refill may have moved the line; look it up again.
                mw_done_r <= 1'b0;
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

    // DIV or FCVT.W owns its rd from E until the late write.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            late_owned_r <= 1'b0;
            late_uncommitted_r <= 1'b0;
        end else if (late_start_w) begin
            late_owned_r <= 1'b1;
            late_uncommitted_r <= 1'b1;
        end else begin
            if ((flush_all_w && late_uncommitted_r) || late_write_w)
                late_owned_r <= 1'b0;
            if (flush_all_w || (w_fire_w && mw_own_r))
                late_uncommitted_r <= 1'b0;
        end
    end
    always @(posedge clk_i) begin
        if (late_start_w)
            late_rd_r <= de_rd_r;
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

    // WB.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            wb_valid_r <= 1'b0;
        else
            wb_valid_r <= w_fire_w;
    end
    always @(posedge clk_i) begin
        if (w_fire_w) begin
            wb_pc_r <= mw_pc_r;
            wb_instr_r <= mw_instr_r;
            wb_rd_r <= mw_rd_r;
            wb_wen_r <= mw_wen_r;
            wb_mul_r <= mw_mul_r;
            wb_own_r <= mw_own_r;
            wb_res_r <= mw_csr_r ? csr_rdata_w : mw_res_r;
            wb_mem_r <= mw_mem_r;
            wb_store_r <= mw_store_r;
            wb_addr_r <= mw_addr_r;
            wb_sdata_r <= mw_store_r ? mw_sdata_r : mw_res_r;
            wb_csr_valid_r <= trace_csr_valid_o_w;
            wb_csr_addr_r <= trace_csr_addr_o_w;
            wb_csr_data_r <= trace_csr_data_o_w;
        end
        // Trace only.
        if (w_move_w && mw_low_r)
            wb_low_r <= mw_store_r ? mw_sdata_r : mw_res_r;
    end

    // ------------------------------------------------------------------
    // HPM events (spec 4.1): codes 4, 9, 11, 12, 13, 14, 16; other codes count nothing.
    // ------------------------------------------------------------------
    wire data_wait_w;
    wire dev_wait_w;
    wire ib_empty_w;
    // Event 9: D waits for a load, MUL or CSR result (DIV waits are not counted).
    assign data_wait_w = ib_valid_i && !flush_any_w && d_hazard_w &&
        !late_owned_w;
    assign dev_wait_w = mw_v_w && w_slow_w && !mw_cacheable_r;
    assign ib_empty_w = !ib_valid_i && !flush_any_w && e_accept_w;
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
        w_fire_w && mw_cf_r,
        3'b0
    };
    assign debug_o[1:0] = fe_debug_i[1:0];
    assign debug_o[4:2] = fe_debug_i[4:2];
    assign debug_o[5] = ib_valid_i;
    assign debug_o[6] = 1'b0;
    assign debug_o[7] = de_v_w;
    assign debug_o[8] = 1'b0;
    assign debug_o[9] = em_v_w;
    assign debug_o[10] = 1'b0;
    assign debug_o[11] = wb_valid_r;
    assign debug_o[12] = 1'b0;
    assign debug_o[13] = ib_valid_i && !d_fire_w;
    assign debug_o[14] = mw_v_w && w_slow_w;
    assign debug_o[15] = fe_debug_i[5];
    assign debug_o[16] = redir_valid_r && !redir_all_r;
    assign debug_o[17] = fe_debug_i[6];
    assign debug_o[18] = w_trap_w;
    assign debug_o[20:19] = {1'b0, wb_valid_r};
    assign debug_o[23:21] = 3'b0;
    assign debug_o[24] = data_wait_w;
    assign debug_o[25] = div_busy_w;
    assign debug_o[26] = dev_wait_w;
    assign debug_o[27] = ic_miss_event_i;
    assign debug_o[28] = dc_miss_event_i;
    assign debug_o[29] = fe_debug_i[7];
    assign debug_o[31:30] = 2'b0;
    assign debug_o[63:32] = wb_pc_r;

    // ------------------------------------------------------------------
    // Trace (spec 3.11, internal wires): retirement in WB, traps at W.
    // ------------------------------------------------------------------
    wire t_double_w;
    assign trace_valid_o = wb_valid_r;
    assign trace_pc_o = wb_pc_r;
    assign trace_instr_o = wb_instr_r;
    assign trace_rd_o = wb_wen_r ? wb_rd_r : (wb_own_r ? wb_instr_r[11:7] : 5'd0);
    assign trace_rd_data_o = wb_wen_r ? rf_wd_w : 32'b0;
    assign trace_rd_late_o = wb_own_r && wb_instr_r[11:7] != 5'd0;
    assign trace_mem_valid_o = wb_mem_r;
    assign trace_mem_store_o = wb_store_r;
    // FLD and FSD retire with the high word but record the whole access.
    assign t_double_w = HAS_D && &wb_instr_r[13:12];
    assign trace_mem_addr_o = wb_addr_r & ~{29'b0, t_double_w, 2'b0};
    assign trace_mem_data_o = t_double_w ? {wb_sdata_r, wb_low_r} : {32'b0, wb_sdata_r};
    assign trace_mem_mask_o = t_double_w ? 8'hff :
        {4'b0, (wb_instr_r[13:12] == 2'd0 ? 4'b0001 :
        wb_instr_r[13:12] == 2'd1 ? 4'b0011 : 4'b1111) << wb_addr_r[1:0]};
    assign trace_csr_valid_o = wb_valid_r && wb_csr_valid_r;
    assign trace_csr_addr_o = wb_csr_addr_r;
    assign trace_csr_data_o = wb_csr_data_r;
    assign trace_late_valid_o = late_write_w && late_rd_r != 5'd0;
    assign trace_late_rd_o = late_rd_r;
    assign trace_late_data_o = late_data_w;
    assign trace_trap_o = w_trap_w;
    assign trace_cause_o = w_irq_w && !w_exc_w ? irq_cause_r : w_cause_w;
    assign trace_trap_pc_o = mw_pc_r;
    assign trace_tval_o = w_irq_w && !w_exc_w ? 32'b0 : w_tval_w;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{unused_device_w, mw_load_r, de_bp_r[113:31], d_src2_w[0], mul_low_w,
        d_fp_no_rs1_w};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
