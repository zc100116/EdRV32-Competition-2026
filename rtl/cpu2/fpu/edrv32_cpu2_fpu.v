// File: edrv32_cpu2_fpu.v
// Spec: cpu-v2-spec 5.6; fpu-spec 3, 5; design 2026-12-01-cpu2-fpu-integration.
// Description: F or FD FPU beside pipe 0. It owns the FP RF, the hazard check that holds
// an instruction in E, the E/M operand registers, the execution units and the single FP
// write-back. Nothing is cancelled after the W commit. The low words are always present;
// the high words and the D units exist only in FD (g_double).
// Clock domain: clk_sys.
module edrv32_cpu2_fpu #(
    parameter [31:0] FPU_FORMAT = "F"
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Pipe-0 stages: instructions, live valids and advances. A killed or flushed
    // instruction has a low valid or never fires.
    input wire [31:0] d_instr_i,
    input wire d_fire_i,
    input wire e_valid_i,
    input wire [31:0] e_instr_i,
    input wire e_fire_i,
    input wire m_valid_i,
    input wire m_fire_i,
    input wire w_valid_i,
    input wire w_commit_i,

    // FLD and FSD pass E, M and W as two words (spec fpu 5.5): e_high_i selects the high
    // word of FSD, and w_low_i marks a low word leaving W. Only the high word commits.
    input wire e_high_i,
    input wire w_low_i,

    // E: integer operand and FP state; hold, illegal instruction and FSW/FSD data.
    input wire [31:0] e_int_i,
    input wire [2:0] frm_i,
    input wire fs_off_i,
    output wire e_wait_o,
    output wire e_illegal_o,
    output wire [31:0] e_store_o,

    // M: result of a short operation. W: that result or FLW data; conflict holds W.
    output wire [31:0] m_data_o,
    input wire [31:0] w_data_i,
    output wire w_conflict_o,

    // FCVT.W result, written by the shared late integer write. late_busy_i covers DIV and
    // FCVT.W after E.
    input wire late_busy_i,
    output wire cvt_valid_o,
    output wire [31:0] cvt_data_o,
    input wire cvt_take_i,

    // CSR updates.
    output wire [4:0] flags_o,
    output wire dirty_o,

    // Retirement trace.
    output wire trace_fp_valid_o,
    output wire [4:0] trace_fp_rd_o,
    output wire [63:0] trace_fp_data_o
);
    localparam HAS_D = FPU_FORMAT == "FD";

    // ------------------------------------------------------------------
    // Decode. Bits: 0 ADD/SUB, 1 MUL, 2 FMA, 3 FCVT.S.W, 4 FCVT.W.S, 5 DIV/SQRT,
    // 6 FP result ready in W (short operation or FLW), 7 any FP instruction,
    // 8 writes an FP register, 9 CSR instruction, 10 DIV/REM. FD only: 11 FCVT.S.D/D.S,
    // 12 arithmetic in the D format (its result for conversions between formats), 13 FLD.
    // ------------------------------------------------------------------
    localparam K = 14;
    localparam K_ADD = 0;
    localparam K_MUL = 1;
    localparam K_FMA = 2;
    localparam K_I2F = 3;
    localparam K_F2I = 4;
    localparam K_DIV = 5;
    localparam K_N2 = 6;
    localparam K_FP = 7;
    localparam K_WEN = 8;
    localparam K_CSR = 9;
    localparam K_IDIV = 10;
    localparam K_F2F = 11;
    localparam K_DP = 12;
    localparam K_FLD = 13;
    /* verilator lint_off UNUSEDSIGNAL */
    function [K-1:0] decode;
        input [31:0] instr_i;
        reg op;
        reg fma;
        reg load;
        begin
            op = instr_i[6:2] == 5'b10100;
            fma = instr_i[6:4] == 3'b100;
            load = instr_i[6:2] == 5'b00001;
            decode[K_ADD] = op && instr_i[31:28] == 4'b0000;
            decode[K_MUL] = op && instr_i[31:27] == 5'b00010;
            decode[K_FMA] = fma;
            decode[K_I2F] = op && instr_i[31:27] == 5'b11010;
            decode[K_F2I] = op && instr_i[31:27] == 5'b11000;
            decode[K_DIV] = op && !instr_i[31] && instr_i[28:27] == 2'b11;
            decode[K_N2] = load || (op && instr_i[29] && (!instr_i[31] || instr_i[28]));
            decode[K_FP] = op || fma || load || instr_i[6:2] == 5'b01001;
            decode[K_WEN] = fma || load || (op && (!instr_i[31] || instr_i[28]));
            decode[K_CSR] = instr_i[6:2] == 5'b11100 && |instr_i[13:12];
            decode[K_IDIV] = instr_i[6:2] == 5'b01100 && instr_i[25] && instr_i[14] &&
                !instr_i[27];
            decode[K_F2F] = HAS_D && op && instr_i[31:27] == 5'b01000;
            decode[K_DP] = HAS_D && (op || fma) && instr_i[25];
            decode[K_FLD] = HAS_D && load && instr_i[12];
        end
    endfunction
    function is_mul64;
        input [K-1:0] kind_i;
        is_mul64 = kind_i[K_DP] && (kind_i[K_MUL] || kind_i[K_FMA]);
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */

    wire [31:0] c_instr_w;
    wire [K-1:0] c_kind_w;
    reg [K-1:0] e_kind_r;
    reg [K-1:0] m_kind_r;
    reg [K-1:0] w_kind_r;
    reg [4:0] w_rd_r;
    reg [31:0] m_instr_r;
    reg [2:0] m_rm_r;
    reg [31:0] m_a_r;
    reg [31:0] m_b_r;
    reg [31:0] m_c_r;
    reg w_nv_r;

    // FD: the high word of each operand, and the D units. Constant in F.
    wire [31:0] e_ah_w;
    wire [31:0] e_bh_w;
    wire [31:0] e_ch_w;
    wire [31:0] m_ah_w;
    wire [31:0] fwb_high_w;
    wire [31:0] short64_data_w;
    wire short64_nv_w;
    wire arith64_busy_w;
    wire d_t2_valid_w;
    wire [4:0] d_t2_rd_w;
    wire d_t3_valid_w;
    wire d_t3_int_w;
    wire [4:0] d_t3_rd_w;
    wire [63:0] d_t3_data_w;
    wire [4:0] d_t3_flags_w;
    wire conflict64_w;
    wire [3:0] m_dca_w;
    wire d_div_take_w;
    wire [31:0] w_low_w;
    always @(posedge clk_i) begin
        // D never fires while the checker looks at E.
        if (d_fire_i)
            e_kind_r <= c_kind_w;
        if (e_fire_i) begin
            m_kind_r <= e_kind_r;
            m_instr_r <= e_instr_i;
        end
        if (m_fire_i) begin
            w_kind_r <= m_kind_r;
            w_rd_r <= m_instr_r[11:7];
        end
    end

    // ------------------------------------------------------------------
    // Hazards (spec cpu 5.6). One checker looks at the instruction in D, or at the one in
    // E while it waits. Its result only goes to wait_r.
    // ------------------------------------------------------------------
    reg wait_r;
    reg [31:0] busy_r;
    reg fwb_valid_r;
    reg [4:0] fwb_rd_r;
    reg [31:0] fwb_data_r;
    reg [4:0] flags_r;
    reg conflict_r;
    wire arith32_busy_w;
    wire arith_busy_w;
    assign arith_busy_w = arith32_busy_w || arith64_busy_w;
    wire div_busy_w;
    wire c_fma_w;
    wire c_op_w;
    wire c_use1_w;
    wire c_use2_w;
    wire c_fpcsr_w;
    wire e_live_w;
    wire m_live_w;
    wire w_live_w;
    wire w_pending_w;
    wire c_wait_w;
    assign c_instr_w = wait_r ? e_instr_i : d_instr_i;
    assign c_kind_w = decode(c_instr_w);
    assign c_fma_w = c_kind_w[K_FMA];
    assign c_op_w = c_instr_w[6:2] == 5'b10100;
    assign c_use1_w = c_fma_w || (c_op_w && !(&c_instr_w[31:30] && c_instr_w[28]));
    assign c_use2_w = c_fma_w || c_instr_w[6:2] == 5'b01001 || (c_op_w && !c_instr_w[30]);
    assign c_fpcsr_w = c_kind_w[K_CSR] &&
        (c_instr_w[31:20] == 12'h300 || (c_instr_w[31:22] == 10'b0 && |c_instr_w[21:20]));
    // While it waits, the checked instruction is the one in E.
    assign e_live_w = e_valid_i && !wait_r;
    assign m_live_w = m_valid_i;
    assign w_live_w = w_valid_i;
    // A W result that commits now can be bypassed in E in the next cycle.
    assign w_pending_w = w_live_w && w_kind_r[K_WEN] && !(w_kind_r[K_N2] && w_commit_i);
    function reg_wait;
        input [4:0] reg_i;
        input use_i;
        reg_wait = use_i && (busy_r[reg_i] ||
            (e_live_w && e_kind_r[K_WEN] && e_instr_i[11:7] == reg_i) ||
            (m_live_w && m_kind_r[K_WEN] && m_instr_r[11:7] == reg_i) ||
            (w_pending_w && w_rd_r == reg_i));
    endfunction
    assign c_wait_w = reg_wait(c_instr_w[19:15], c_use1_w) ||
        reg_wait(c_instr_w[24:20], c_use2_w) || reg_wait(c_instr_w[31:27], c_fma_w) ||
        reg_wait(c_instr_w[11:7], c_kind_w[K_WEN]) ||
        (c_kind_w[K_DIV] && (div_busy_w || (e_live_w && e_kind_r[K_DIV]) ||
            (m_live_w && m_kind_r[K_DIV]) || (w_live_w && w_kind_r[K_DIV]))) ||
        // Two D products start at least four clocks apart (spec fpu 5.3).
        (is_mul64(c_kind_w) && ((e_live_w && is_mul64(e_kind_r)) ||
            (m_live_w && is_mul64(m_kind_r)) || (w_live_w && is_mul64(w_kind_r)))) ||
        (c_kind_w[K_F2I] && (late_busy_i ||
            (e_live_w && (e_kind_r[K_F2I] || e_kind_r[K_IDIV])))) ||
        // A CSR instruction never waits in W, so its result is visible in E after W.
        ((c_kind_w[K_FP] || c_fpcsr_w) &&
            ((e_live_w && e_kind_r[K_CSR]) || (m_live_w && m_kind_r[K_CSR]))) ||
        (c_fpcsr_w && (arith_busy_w || div_busy_w || (e_live_w && e_kind_r[K_FP]) ||
            (m_live_w && m_kind_r[K_FP]) || (w_live_w && w_kind_r[K_FP])));
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            wait_r <= 1'b0;
        else
            wait_r <= c_wait_w && (d_fire_i || (wait_r && e_valid_i));
    end
    assign e_wait_o = wait_r;

    // Long results are marked at commit and released one cycle before the write, when the
    // bypass to E can be used.
    wire w_mark_w;
    wire s_t2_valid_w;
    wire [4:0] s_t2_rd_w;
    wire t2_valid_w;
    wire [4:0] t2_rd_w;
    // Both tails have three stages, so one write-back slot means one T2.
    assign t2_valid_w = s_t2_valid_w || d_t2_valid_w;
    assign t2_rd_w = d_t2_valid_w ? d_t2_rd_w : s_t2_rd_w;
    assign w_mark_w = w_commit_i && w_kind_r[K_WEN] && !w_kind_r[K_N2];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            busy_r <= 32'b0;
        else
            busy_r <= (busy_r & ~({32{t2_valid_w}} & (32'd1 << t2_rd_w))) |
                ({32{w_mark_w}} & (32'd1 << w_rd_r));
    end

    // ------------------------------------------------------------------
    // E: FP RF with write-back bypass.
    // ------------------------------------------------------------------
    wire [31:0] rf_a_w;
    wire [31:0] rf_b_w;
    wire [31:0] rf_c_w;
    wire [31:0] e_a_w;
    wire [31:0] e_b_w;
    wire [31:0] e_c_w;
    wire [2:0] e_rm_w;
    edrv32_ram_cpu2_rf u_rf_a (
        .clk_i(clk_i),
        .wr_en_i(fwb_valid_r),
        .wr_addr_i(fwb_rd_r),
        .wr_data_i(fwb_data_r),
        .rd_addr_i(e_instr_i[19:15]),
        .rd_data_o(rf_a_w)
    );
    edrv32_ram_cpu2_rf u_rf_b (
        .clk_i(clk_i),
        .wr_en_i(fwb_valid_r),
        .wr_addr_i(fwb_rd_r),
        .wr_data_i(fwb_data_r),
        .rd_addr_i(e_instr_i[24:20]),
        .rd_data_o(rf_b_w)
    );
    edrv32_ram_cpu2_rf u_rf_c (
        .clk_i(clk_i),
        .wr_en_i(fwb_valid_r),
        .wr_addr_i(fwb_rd_r),
        .wr_data_i(fwb_data_r),
        .rd_addr_i(e_instr_i[31:27]),
        .rd_data_o(rf_c_w)
    );
    // FCVT.fmt.W and FMV.W.X take an integer source. In FD, an S operand that is not
    // NaN-boxed becomes the canonical NaN, except for FMV.X.W and FSW (spec fpu 2.3).
    wire [31:0] e_al_w;
    wire [31:0] e_bl_w;
    wire [31:0] e_cl_w;
    wire e_box_w;
    assign e_al_w = fwb_valid_r && fwb_rd_r == e_instr_i[19:15] ? fwb_data_r : rf_a_w;
    assign e_bl_w = fwb_valid_r && fwb_rd_r == e_instr_i[24:20] ? fwb_data_r : rf_b_w;
    assign e_cl_w = fwb_valid_r && fwb_rd_r == e_instr_i[31:27] ? fwb_data_r : rf_c_w;
    assign e_box_w = HAS_D && (e_kind_r[K_DP] == e_kind_r[K_F2F]) &&
        (e_kind_r[K_FMA] || e_instr_i[6:2] == 5'b10100) &&
        !(e_instr_i[6:2] == 5'b10100 && e_instr_i[31:27] == 5'b11100 && !e_instr_i[12]);
    assign e_a_w = e_instr_i[6:2] == 5'b10100 && &e_instr_i[31:30] && e_instr_i[28] ?
        e_int_i : e_box_w && !(&e_ah_w) ? 32'h7fc00000 : e_al_w;
    assign e_b_w = e_box_w && !(&e_bh_w) ? 32'h7fc00000 : e_bl_w;
    assign e_c_w = e_box_w && !(&e_ch_w) ? 32'h7fc00000 : e_cl_w;
    assign e_store_o = HAS_D && e_high_i ? e_bh_w : e_bl_w;
    assign e_rm_w = &e_instr_i[14:12] ? frm_i : e_instr_i[14:12];
    // Operations with instr[29] set use funct3 as an opcode, not as a rounding mode.
    assign e_illegal_o = e_kind_r[K_FP] && (fs_off_i || (e_rm_w[2] && |e_rm_w[1:0] &&
        (e_kind_r[K_FMA] || (e_instr_i[6:2] == 5'b10100 && !e_instr_i[29]))));
    always @(posedge clk_i) begin
        if (e_fire_i) begin
            m_rm_r <= e_rm_w;
            m_a_r <= e_a_w;
            m_b_r <= e_b_w;
            m_c_r <= e_c_w;
        end
    end

    // ------------------------------------------------------------------
    // M: operand classes {snan, nan, inf, zero}; first stage of every operation.
    // ------------------------------------------------------------------
    /* verilator lint_off UNUSEDSIGNAL */
    function [3:0] classify;
        input [31:0] value_i;
        reg ones;
        reg frac;
        begin
            ones = &value_i[30:23];
            frac = |value_i[22:0];
            classify = {ones && frac && !value_i[22], ones && frac, ones && !frac,
                !frac && value_i[30:23] == 8'd0};
        end
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */
    wire [3:0] m_ca_w;
    wire [3:0] m_cb_w;
    wire [3:0] m_cc_w;
    wire m_greater_w;
    wire [31:0] m_int_w;
    wire m_nv_w;
    wire [31:0] short32_data_w;
    assign m_ca_w = classify(m_a_r);
    assign m_cb_w = classify(m_b_r);
    assign m_cc_w = classify(m_c_r);
    edrv32_cpu2_fpu_short32 u_short (
        .instr_i(m_instr_r),
        .a_i(m_a_r),
        .b_i(m_b_r),
        .ca_i(m_ca_w),
        .cb_i(m_cb_w),
        .greater_i(m_greater_w),
        .data_o(short32_data_w),
        .nv_o(m_nv_w)
    );
    assign m_data_o = m_kind_r[K_DP] ? short64_data_w : short32_data_w;
    always @(posedge clk_i) begin
        if (m_fire_i)
            w_nv_r <= m_instr_r[6:2] == 5'b10100 && m_instr_r[29] &&
                (m_kind_r[K_DP] ? short64_nv_w : m_nv_w);
    end

    // ------------------------------------------------------------------
    // Execution. A DIV/SQRT result enters the shared tail when no other operation does.
    // ------------------------------------------------------------------
    wire m_d2s_w;
    wire [10:0] m_de_w;
    wire [52:0] m_ds_w;
    wire [10:0] m_dexp_w;
    wire w_short_w;
    wire s3_mul_w;
    wire s4_fma_w;
    wire tail_next_w;
    wire div_done_w;
    wire div_take_w;
    wire div_double_w;
    wire [55:0] div_q_w;
    wire div_sticky_w;
    wire [11:0] div_exp_w;
    wire [4:0] div_rd_w;
    wire [2:0] div_rm_w;
    wire div_sign_w;
    wire [1:0] div_special_w;
    wire [1:0] div_flags_w;
    wire t3_valid_w;
    wire t3_int_w;
    wire [4:0] t3_rd_w;
    wire [31:0] t3_data_w;
    wire [4:0] t3_flags_w;
    assign w_short_w = (w_kind_r[K_ADD] || w_kind_r[K_I2F] || w_kind_r[K_F2I] ||
        w_kind_r[K_F2F]) && !w_kind_r[K_DP];
    assign div_take_w = HAS_D ? d_div_take_w :
        div_done_w && !tail_next_w && !(w_live_w && w_short_w);

    // FCVT.S.D enters the S tail with its first bit at window bit 43. Lost bits stay in
    // bit 0, so a tiny value is never an exact zero. The biased exponent of the window is
    // ed - 896 + 33, limited to the 9 bits that still overflow (spec fpu 2.2).
    assign m_d2s_w = m_kind_r[K_F2F] && !m_kind_r[K_DP];
    assign m_de_w = m_ah_w[30:20];
    assign m_ds_w = {m_de_w != 11'd0, m_ah_w[19:0], m_a_r};
    assign m_dexp_w = m_de_w - 11'd864;
    edrv32_cpu2_fpu_arith32 u_arith (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .m_en_i(m_fire_i),
        .m_add_i(m_kind_r[K_ADD]),
        .m_mul_i(m_kind_r[K_MUL]),
        .m_i2f_i(m_kind_r[K_I2F]),
        .m_f2i_i(m_kind_r[K_F2I]),
        .m_uns_i(m_instr_r[20]),
        .m_neg_i(m_kind_r[K_ADD] ? {1'b0, m_instr_r[27]} : m_kind_r[K_MUL] ? 2'b0 :
            m_instr_r[3:2]),
        .m_rm_i(m_rm_r),
        .m_rd_i(m_instr_r[11:7]),
        .m_a_i({m_d2s_w ? m_ah_w[31] : m_a_r[31], m_a_r[30:0]}),
        .m_b_i(m_b_r),
        .m_c_i(m_c_r),
        .m_d2s_i(m_d2s_w),
        .m_d2s_sig_i({m_ds_w[52:10], |m_ds_w[9:0]}),
        .m_d2s_exp_i(m_de_w < 11'd864 ? 9'd0 : |m_dexp_w[10:9] ? 9'd511 : m_dexp_w[8:0]),
        .m_ca_i(m_d2s_w ? m_dca_w : m_ca_w),
        .m_cb_i(m_cb_w),
        .m_cc_i(m_cc_w),
        .m_greater_o(m_greater_w),
        .m_int_o(m_int_w),
        .w_long_i(w_commit_i && (w_kind_r[K_MUL] || w_kind_r[K_FMA]) &&
            !w_kind_r[K_DP]),
        .w_short_i(w_commit_i && w_short_w),
        .s3_mul_o(s3_mul_w),
        .s4_fma_o(s4_fma_w),
        .tail_next_o(tail_next_w),
        .div_valid_i(div_take_w && !div_double_w),
        .div_q_i(div_q_w[25:0]),
        .div_sticky_i(div_sticky_w),
        .div_exp_i(div_exp_w[8:0]),
        .div_rd_i(div_rd_w),
        .div_rm_i(div_rm_w),
        .div_sign_i(div_sign_w),
        .div_special_i(div_special_w),
        .div_flags_i(div_flags_w),
        .busy_o(arith32_busy_w),
        .t2_valid_o(s_t2_valid_w),
        .t2_rd_o(s_t2_rd_w),
        .t3_valid_o(t3_valid_w),
        .t3_int_o(t3_int_w),
        .t3_rd_o(t3_rd_w),
        .t3_data_o(t3_data_w),
        .t3_flags_o(t3_flags_w)
    );
    // ------------------------------------------------------------------
    // Write-back reservation (spec fpu 5.4). The conflict of the instruction that will be
    // in W is computed one cycle early. An add or conversion enters T1 at its commit, a
    // MUL three cycles later and an FMA four; a short result is written one cycle later.
    // ------------------------------------------------------------------
    // FD tracks both formats with one reservation register instead (conflict64_w).
    wire add_next_w;
    assign add_next_w = s3_mul_w || s4_fma_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            conflict_r <= 1'b0;
        else if (HAS_D)
            conflict_r <= conflict64_w;
        else if (m_fire_i)
            conflict_r <= ((m_kind_r[K_ADD] || m_kind_r[K_I2F] || m_kind_r[K_F2I]) &&
                add_next_w) || (m_kind_r[K_N2] && t2_valid_w) ||
                (m_kind_r[K_MUL] && w_live_w && w_kind_r[K_FMA]);
        else
            conflict_r <= (w_short_w && add_next_w) || (w_kind_r[K_N2] && t2_valid_w);
    end
    assign w_conflict_o = conflict_r;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            fwb_valid_r <= 1'b0;
            flags_r <= 5'b0;
        end else begin
            fwb_valid_r <= t3_valid_w || d_t3_valid_w || (w_commit_i && w_kind_r[K_N2]);
            flags_r <= ({5{t3_valid_w || t3_int_w}} & t3_flags_w) |
                ({5{d_t3_valid_w || d_t3_int_w}} & d_t3_flags_w) |
                {w_commit_i && w_nv_r, 4'b0};
        end
    end
    always @(posedge clk_i) begin
        fwb_rd_r <= t3_valid_w ? t3_rd_w : d_t3_valid_w ? d_t3_rd_w : w_rd_r;
        fwb_data_r <= t3_valid_w ? t3_data_w : d_t3_valid_w ? d_t3_data_w[31:0] :
            w_kind_r[K_FLD] ? w_low_w : w_data_i;
    end
    assign flags_o = flags_r;
    assign dirty_o = (w_commit_i && w_kind_r[K_WEN]) || |flags_r;

    reg cvt_valid_r;
    reg [31:0] cvt_data_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            cvt_valid_r <= 1'b0;
        else
            cvt_valid_r <= t3_int_w || d_t3_int_w || (cvt_valid_r && !cvt_take_i);
    end
    always @(posedge clk_i) begin
        if (t3_int_w || d_t3_int_w)
            cvt_data_r <= d_t3_int_w ? d_t3_data_w[31:0] : t3_data_w;
    end
    assign cvt_valid_o = cvt_valid_r;
    assign cvt_data_o = cvt_data_r;

    assign trace_fp_valid_o = fwb_valid_r;
    assign trace_fp_rd_o = fwb_rd_r;
    assign trace_fp_data_o = {fwb_high_w, fwb_data_r};

    // ------------------------------------------------------------------
    // FD only: the high words, the D units and the shared divider.
    // ------------------------------------------------------------------
    generate
        if (HAS_D) begin : g_double
            wire [31:0] rf_ah_w;
            wire [31:0] rf_bh_w;
            wire [31:0] rf_ch_w;
            reg [31:0] m_ah_r;
            reg [31:0] m_bh_r;
            reg [31:0] m_ch_r;
            reg [31:0] fwb_high_r;
            // FLD: the low word. Short operation: the high word of its result.
            reg [31:0] w_extra_r;
            edrv32_ram_cpu2_rf u_rf_ah (
                .clk_i(clk_i),
                .wr_en_i(fwb_valid_r),
                .wr_addr_i(fwb_rd_r),
                .wr_data_i(fwb_high_r),
                .rd_addr_i(e_instr_i[19:15]),
                .rd_data_o(rf_ah_w)
            );
            edrv32_ram_cpu2_rf u_rf_bh (
                .clk_i(clk_i),
                .wr_en_i(fwb_valid_r),
                .wr_addr_i(fwb_rd_r),
                .wr_data_i(fwb_high_r),
                .rd_addr_i(e_instr_i[24:20]),
                .rd_data_o(rf_bh_w)
            );
            edrv32_ram_cpu2_rf u_rf_ch (
                .clk_i(clk_i),
                .wr_en_i(fwb_valid_r),
                .wr_addr_i(fwb_rd_r),
                .wr_data_i(fwb_high_r),
                .rd_addr_i(e_instr_i[31:27]),
                .rd_data_o(rf_ch_w)
            );
            assign e_ah_w = fwb_valid_r && fwb_rd_r == e_instr_i[19:15] ? fwb_high_r : rf_ah_w;
            assign e_bh_w = fwb_valid_r && fwb_rd_r == e_instr_i[24:20] ? fwb_high_r : rf_bh_w;
            assign e_ch_w = fwb_valid_r && fwb_rd_r == e_instr_i[31:27] ? fwb_high_r : rf_ch_w;
            assign m_ah_w = m_ah_r;
            assign fwb_high_w = fwb_high_r;

            /* verilator lint_off UNUSEDSIGNAL */
            function [3:0] classify64;
                input [63:0] value_i;
                reg ones;
                reg frac;
                begin
                    ones = &value_i[62:52];
                    frac = |value_i[51:0];
                    classify64 = {ones && frac && !value_i[51], ones && frac,
                        ones && !frac, !frac && value_i[62:52] == 11'd0};
                end
            endfunction
            /* verilator lint_on UNUSEDSIGNAL */
            wire [3:0] m_dcb_w;
            wire [3:0] m_dcc_w;
            wire m_s2d_w;
            wire m_greater64_w;
            wire [63:0] short_w;
            assign m_dca_w = classify64({m_ah_r, m_a_r});
            assign m_dcb_w = classify64({m_bh_r, m_b_r});
            assign m_dcc_w = classify64({m_ch_r, m_c_r});
            assign m_s2d_w = m_kind_r[K_F2F] && m_kind_r[K_DP];
            edrv32_cpu2_fpu_short64 u_short64 (
                .instr_i(m_instr_r),
                .a_i({m_ah_r, m_a_r}),
                .b_i({m_bh_r, m_b_r}),
                .ca_i(m_dca_w),
                .cb_i(m_dcb_w),
                .greater_i(m_greater64_w),
                .data_o(short_w),
                .nv_o(short64_nv_w)
            );
            assign short64_data_w = short_w[31:0];
            always @(posedge clk_i) begin
                if (e_fire_i) begin
                    m_ah_r <= e_ah_w;
                    m_bh_r <= e_bh_w;
                    m_ch_r <= e_ch_w;
                end
                if (w_low_i)
                    w_extra_r <= w_data_i;
                else if (m_fire_i)
                    w_extra_r <= short_w[63:32] | {32{!m_kind_r[K_DP]}};
                // S results, FLW and FMV.W.X are NaN-boxed.
                fwb_high_r <= t3_valid_w ? 32'hffffffff : d_t3_valid_w ?
                    d_t3_data_w[63:32] : w_kind_r[K_FLD] ? w_data_i : w_extra_r;
            end
            assign w_low_w = w_extra_r;

            // Bit i of slot_r: a result leaves T3 i clocks from now (spec fpu 5.4). The
            // masks give the distance from the W commit, N - 2. FCVT.W reserves its slot
            // too, because it uses the same tail.
            function [11:0] slot_mask;
                input [K-1:0] kind_i;
                reg short_op;
                begin
                    short_op = kind_i[K_ADD] || kind_i[K_I2F] || kind_i[K_F2I] ||
                        kind_i[K_F2F];
                    slot_mask = 12'b0;
                    slot_mask[0] = kind_i[K_N2];
                    slot_mask[3] = short_op && !kind_i[K_DP];
                    slot_mask[4] = short_op && kind_i[K_DP];
                    slot_mask[5] = kind_i[K_MUL] && !kind_i[K_DP];
                    slot_mask[6] = kind_i[K_FMA] && !kind_i[K_DP];
                    slot_mask[9] = kind_i[K_MUL] && kind_i[K_DP];
                    slot_mask[11] = kind_i[K_FMA] && kind_i[K_DP];
                end
            endfunction
            reg [11:0] slot_r;
            wire [11:0] w_mask_w;
            wire [11:0] slot_w;
            assign w_mask_w = slot_mask(w_kind_r);
            assign slot_w = slot_r | (w_mask_w & {12{w_commit_i}}) | {8'b0, div_take_w, 3'b0};
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    slot_r <= 12'b0;
                else
                    slot_r <= {1'b0, slot_w[11:1]};
            end
            assign conflict64_w = |({1'b0, slot_w[11:1]} &
                (m_fire_i ? slot_mask(m_kind_r) : w_mask_w));
            // The result enters T1 in the next clock and leaves T3 three clocks from now.
            assign d_div_take_w = div_done_w && !slot_r[3] && !(w_live_w && w_mask_w[3]);

            edrv32_cpu2_fpu_arith64 u_arith64 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .m_en_i(m_fire_i),
                .m_load_i(m_fire_i && m_live_w && is_mul64(m_kind_r)),
                .m_add_i(m_kind_r[K_ADD]),
                .m_mul_i(m_kind_r[K_MUL]),
                .m_i2f_i(m_kind_r[K_I2F]),
                .m_f2i_i(m_kind_r[K_F2I]),
                .m_s2d_i(m_s2d_w),
                .m_uns_i(m_instr_r[20]),
                .m_neg_i(m_kind_r[K_ADD] ? {1'b0, m_instr_r[27]} : m_kind_r[K_MUL] ? 2'b0 :
                    m_instr_r[3:2]),
                .m_rm_i(m_rm_r),
                .m_rd_i(m_instr_r[11:7]),
                .m_int_i(m_int_w),
                .m_a_i({m_ah_r, m_a_r}),
                .m_b_i({m_bh_r, m_b_r}),
                .m_c_i({m_ch_r, m_c_r}),
                .m_ca_i(m_s2d_w ? m_ca_w : m_dca_w),
                .m_cb_i(m_dcb_w),
                .m_cc_i(m_dcc_w),
                .m_greater_o(m_greater64_w),
                .w_long_i(w_commit_i && is_mul64(w_kind_r)),
                .w_short_i(w_commit_i && w_mask_w[4]),
                .div_valid_i(div_take_w && div_double_w),
                .div_q_i(div_q_w),
                .div_sticky_i(div_sticky_w),
                .div_exp_i(div_exp_w),
                .div_rd_i(div_rd_w),
                .div_rm_i(div_rm_w),
                .div_sign_i(div_sign_w),
                .div_special_i(div_special_w),
                .div_flags_i(div_flags_w),
                .busy_o(arith64_busy_w),
                .t2_valid_o(d_t2_valid_w),
                .t2_rd_o(d_t2_rd_w),
                .t3_valid_o(d_t3_valid_w),
                .t3_int_o(d_t3_int_w),
                .t3_rd_o(d_t3_rd_w),
                .t3_data_o(d_t3_data_w),
                .t3_flags_o(d_t3_flags_w)
            );
            edrv32_cpu2_fpu_div64 u_div (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .load_i(m_fire_i && m_live_w && m_kind_r[K_DIV]),
                .double_i(m_kind_r[K_DP]),
                .sqrt_i(m_instr_r[30]),
                .a_i({m_ah_r, m_a_r}),
                .b_i({m_bh_r, m_b_r}),
                .ca_i(m_kind_r[K_DP] ? m_dca_w : m_ca_w),
                .cb_i(m_kind_r[K_DP] ? m_dcb_w : m_cb_w),
                .rm_i(m_rm_r),
                .rd_i(m_instr_r[11:7]),
                .start_i(w_commit_i && w_kind_r[K_DIV]),
                .busy_o(div_busy_w),
                .done_o(div_done_w),
                .double_o(div_double_w),
                .take_i(div_take_w),
                .q_o(div_q_w),
                .sticky_o(div_sticky_w),
                .exp_o(div_exp_w),
                .rd_o(div_rd_w),
                .rm_o(div_rm_w),
                .sign_o(div_sign_w),
                .special_o(div_special_w),
                .flags_o(div_flags_w)
            );

            /* verilator lint_off UNUSEDSIGNAL */
            wire unused_double_w = ^{slot_w[0], s3_mul_w, s4_fma_w, tail_next_w, add_next_w};
            /* verilator lint_on UNUSEDSIGNAL */
        end else begin : g_single
            assign e_ah_w = 32'b0;
            assign e_bh_w = 32'b0;
            assign e_ch_w = 32'b0;
            assign m_ah_w = 32'b0;
            assign fwb_high_w = 32'b0;
            assign w_low_w = 32'b0;
            assign short64_data_w = 32'b0;
            assign short64_nv_w = 1'b0;
            assign arith64_busy_w = 1'b0;
            assign d_t2_valid_w = 1'b0;
            assign d_t2_rd_w = 5'b0;
            assign d_t3_valid_w = 1'b0;
            assign d_t3_int_w = 1'b0;
            assign d_t3_rd_w = 5'b0;
            assign d_t3_data_w = 64'b0;
            assign d_t3_flags_w = 5'b0;
            assign conflict64_w = 1'b0;
            assign m_dca_w = 4'b0;
            assign d_div_take_w = 1'b0;
            assign div_double_w = 1'b0;
            assign div_q_w[55:26] = 30'b0;
            assign div_exp_w[11:9] = 3'b0;
            edrv32_cpu2_fpu_div32 u_div (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .load_i(m_fire_i && m_live_w && m_kind_r[K_DIV]),
                .sqrt_i(m_instr_r[30]),
                .a_i(m_a_r),
                .b_i(m_b_r),
                .ca_i(m_ca_w),
                .cb_i(m_cb_w),
                .rm_i(m_rm_r),
                .rd_i(m_instr_r[11:7]),
                .start_i(w_commit_i && w_kind_r[K_DIV]),
                .busy_o(div_busy_w),
                .done_o(div_done_w),
                .take_i(div_take_w),
                .q_o(div_q_w[25:0]),
                .sticky_o(div_sticky_w),
                .exp_o(div_exp_w[8:0]),
                .rd_o(div_rd_w),
                .rm_o(div_rm_w),
                .sign_o(div_sign_w),
                .special_o(div_special_w),
                .flags_o(div_flags_w)
            );
            /* verilator lint_off UNUSEDSIGNAL */
            wire unused_single_w = ^{e_high_i, w_low_i, e_ah_w, e_bh_w, e_ch_w, m_int_w,
                d_t3_data_w[63:32], div_q_w[55:26], div_exp_w[11:9]};
            /* verilator lint_on UNUSEDSIGNAL */
        end
    endgenerate
endmodule
