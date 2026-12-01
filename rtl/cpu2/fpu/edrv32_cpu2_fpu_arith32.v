// File: edrv32_cpu2_fpu_arith32.v
// Spec: fpu-spec 2.2, 3.1, 5.2-5.4; design 2026-12-01-cpu2-fpu-integration.
// Description: Single-precision add, multiply, FMA and conversions, plus the rounding of
// DIV/SQRT and FCVT.S.D. M is stage 1 and W is stage 2. A committed operation then moves
// one stage per clock and never stalls. Every operation ends in the same three stages: T1
// counts leading zeros, T2 shifts, T3 rounds and packs.
// Clock domain: clk_sys.
module edrv32_cpu2_fpu_arith32 (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // M stage: registered operands and one-hot operation; m_en_i loads the W registers.
    input wire m_en_i,
    input wire m_add_i,
    input wire m_mul_i,
    input wire m_i2f_i,
    input wire m_f2i_i,
    input wire m_uns_i,
    input wire [1:0] m_neg_i,
    input wire [2:0] m_rm_i,
    input wire [4:0] m_rd_i,
    input wire [31:0] m_a_i,
    input wire [31:0] m_b_i,
    input wire [31:0] m_c_i,

    // FCVT.S.D (FD only): significand with its lost bits ORed into bit 0, and the exponent
    // of the window. m_a_i[31] and m_ca_i describe the D source.
    input wire m_d2s_i,
    input wire [43:0] m_d2s_sig_i,
    input wire [8:0] m_d2s_exp_i,

    // Operand classes {snan, nan, inf, zero}; |b| > |a| is shared with the short unit.
    input wire [3:0] m_ca_i,
    input wire [3:0] m_cb_i,
    input wire [3:0] m_cc_i,
    output wire m_greater_o,
    // Magnitude of the FCVT.fmt.W operand, shared with the D datapath.
    output wire [31:0] m_int_o,

    // W stage commits; the caller checked that the tail is free.
    input wire w_long_i,
    input wire w_short_i,
    output wire s3_mul_o,
    output wire s4_fma_o,
    output wire tail_next_o,

    // DIV/SQRT result; it enters T1 when div_valid_i is accepted.
    input wire div_valid_i,
    input wire [25:0] div_q_i,
    input wire div_sticky_i,
    input wire [8:0] div_exp_i,
    input wire [4:0] div_rd_i,
    input wire [2:0] div_rm_i,
    input wire div_sign_i,
    input wire [1:0] div_special_i,
    input wire [1:0] div_flags_i,

    // Stage occupancy: T2 releases its register; T3 produces the result.
    output wire busy_o,
    output wire t2_valid_o,
    output wire [4:0] t2_rd_o,
    output wire t3_valid_o,
    output wire t3_int_o,
    output wire [4:0] t3_rd_o,
    output wire [31:0] t3_data_o,
    output wire [4:0] t3_flags_o
);
    localparam SP_NONE = 2'd0;
    localparam SP_INF = 2'd2;
    localparam SP_NAN = 2'd3;
    localparam RDN = 3'd2;
    // Stage description: {rd, rm, f2i, uns, sign, eop, special, nv, dz, exp}. exp is the
    // biased exponent of window bit 76 minus one, so it is never negative.
    localparam META = 25;

    // ------------------------------------------------------------------
    // M: unpack, special results, exponent difference, operand order for add.
    // ------------------------------------------------------------------
    wire [7:0] m_ea_w;
    wire [7:0] m_eb_w;
    wire [7:0] m_ec_w;
    wire [23:0] m_ma_w;
    wire [23:0] m_mb_w;
    wire [23:0] m_mc_w;
    // Subnormals use exponent 1 without the hidden bit.
    assign m_ea_w = {m_a_i[30:24], m_a_i[23] || m_a_i[30:23] == 8'd0};
    assign m_eb_w = {m_b_i[30:24], m_b_i[23] || m_b_i[30:23] == 8'd0};
    // MUL has no addend: its rs3 field is part of the encoding.
    assign m_ec_w = {m_c_i[30:24] & {7{!m_mul_i}},
        m_c_i[23] || m_c_i[30:23] == 8'd0 || m_mul_i};
    assign m_ma_w = {m_a_i[30:23] != 8'd0, m_a_i[22:0]};
    assign m_mb_w = {m_b_i[30:23] != 8'd0, m_b_i[22:0]};
    assign m_mc_w = {m_c_i[30:23] != 8'd0, m_c_i[22:0]};

    // Product sign for MUL and FMA, first operand sign for add. m_neg_i negates
    // {product, addend}; an add only negates its second operand.
    wire m_fma_w;
    wire m_product_w;
    wire m_one_w;
    wire m_sign_a_w;
    wire m_sign_c_w;
    wire m_swap_w;
    wire m_eop_w;
    // FCVT.W.S and FCVT.S.D have one FP source.
    assign m_one_w = m_f2i_i || m_d2s_i;
    assign m_product_w = !m_add_i && !m_i2f_i && !m_one_w;
    assign m_fma_w = m_product_w && !m_mul_i;
    assign m_sign_a_w = m_add_i ? m_a_i[31] : m_a_i[31] ^ m_b_i[31] ^ m_neg_i[1];
    assign m_sign_c_w = (m_add_i ? m_b_i[31] : m_c_i[31]) ^ m_neg_i[0];
    assign m_eop_w = (m_add_i || m_fma_w) && (m_sign_a_w ^ m_sign_c_w);
    assign m_greater_o = m_b_i[30:0] > m_a_i[30:0];
    assign m_swap_w = m_add_i && m_greater_o;

    // spec 2.2: infinity times zero is invalid even with a quiet NaN addend.
    wire m_inf_a_w;
    wire m_inf_c_w;
    wire m_mulinv_w;
    wire m_nan_w;
    wire m_invalid_w;
    wire m_infinite_w;
    wire m_f2i_over_w;
    wire [1:0] m_special_w;
    wire m_sign_w;
    assign m_inf_a_w = m_ca_i[1] || (m_product_w && m_cb_i[1]);
    assign m_inf_c_w = m_add_i ? m_cb_i[1] : m_fma_w && m_cc_i[1];
    assign m_mulinv_w = m_product_w &&
        ((m_ca_i[1] && m_cb_i[0]) || (m_ca_i[0] && m_cb_i[1]));
    assign m_nan_w = m_ca_i[2] || (!m_one_w && m_cb_i[2]) || (m_fma_w && m_cc_i[2]);
    assign m_invalid_w = m_ca_i[3] || (!m_one_w && m_cb_i[3]) || (m_fma_w && m_cc_i[3]) ||
        m_mulinv_w || (!m_nan_w && m_inf_a_w && m_inf_c_w && m_eop_w);
    assign m_infinite_w = m_inf_a_w || m_inf_c_w;
    // FCVT.W: magnitude 2^32 or more (this includes infinity and NaN).
    assign m_f2i_over_w = m_a_i[30:23] >= 8'd159;
    assign m_special_w = m_i2f_i ? SP_NONE :
        m_f2i_i ? (m_f2i_over_w ? SP_INF : SP_NONE) :
        m_nan_w || m_invalid_w ? SP_NAN : m_infinite_w ? SP_INF : SP_NONE;
    // An infinity takes the sign of the infinite operand; a NaN converts as positive.
    assign m_sign_w = m_i2f_i ? m_a_i[31] && !m_uns_i : m_d2s_i ? m_a_i[31] :
        m_f2i_i ? m_a_i[31] && !m_ca_i[2] :
        m_infinite_w ? (m_inf_a_w ? m_sign_a_w : m_sign_c_w) :
        m_swap_w ? m_sign_c_w : m_sign_a_w;

    wire m_int_neg_w;
    wire [7:0] m_dab_w;
    wire [7:0] m_dba_w;
    wire [7:0] m_diff_w;
    wire [9:0] m_top_w;
    wire signed [10:0] m_align_w;
    // m_sign_w would add the operand classes to this path.
    assign m_int_neg_w = m_a_i[31] && !m_uns_i;
    assign m_int_o = (m_a_i ^ {32{m_int_neg_w}}) + {31'b0, m_int_neg_w};
    assign m_dab_w = m_ea_w - m_eb_w;
    assign m_dba_w = m_eb_w - m_ea_w;
    assign m_diff_w = m_swap_w ? m_dba_w : m_dab_w;
    // Window bit 76 has biased exponent ea + eb - 99 when the product sets the window.
    assign m_top_w = {2'b0, m_ea_w} + {2'b0, m_eb_w} - 10'd99;
    assign m_align_w = $signed({m_top_w[9], m_top_w}) - $signed({3'b0, m_ec_w});

    reg [23:0] w_big_r;
    reg [23:0] w_small_r;
    reg [4:0] w_diff_r;
    reg [23:0] w_mc_r;
    reg [9:0] w_top_r;
    reg [10:0] w_align_r;
    reg [7:0] w_ec_r;
    reg w_pzero_r;
    reg w_mul_r;
    reg w_i2f_r;
    reg w_f2i_r;
    reg w_d2s_r;
    reg [META-10:0] w_meta_r;
    always @(posedge clk_i) begin
        if (m_en_i) begin
            // Conversions reuse the add operands: an integer takes {big, small[7:0]}.
            // FCVT.S.D takes {big, small[23:4]} and its exponent takes top.
            w_big_r <= m_d2s_i ? m_d2s_sig_i[43:20] : m_i2f_i ? m_int_o[31:8] :
                m_swap_w ? m_mb_w : m_ma_w;
            w_small_r <= m_d2s_i ? {m_d2s_sig_i[19:0], 4'b0} :
                m_i2f_i ? {16'b0, m_int_o[7:0]} : m_swap_w ? m_ma_w : m_mb_w;
            w_diff_r <= |m_diff_w[7:5] ? 5'd31 : m_diff_w[4:0];
            w_mc_r <= m_mc_w & {24{m_fma_w}};
            w_top_r <= m_d2s_i ? {1'b0, m_d2s_exp_i} : m_top_w;
            w_align_r <= m_align_w;
            w_ec_r <= m_product_w ? m_ec_w : m_swap_w ? m_eb_w : m_ea_w;
            w_pzero_r <= m_ca_i[0] || m_cb_i[0];
            w_mul_r <= m_mul_i;
            w_i2f_r <= m_i2f_i;
            w_f2i_r <= m_f2i_i;
            w_d2s_r <= m_d2s_i;
            w_meta_r <= {m_rd_i, m_rm_i, m_f2i_i, m_uns_i, m_sign_w, m_eop_w, m_special_w,
                !m_i2f_i && !m_f2i_i && m_invalid_w, 1'b0};
        end
    end

    // ------------------------------------------------------------------
    // Multiplier: X/Y registers at M->W, product valid in stage 5.
    // ------------------------------------------------------------------
    wire [47:0] product_w;
    edrv32_apm_cpu2_u24xu24 u_product (
        .clk_i(clk_i),
        .load_i(m_en_i),
        .a_i(m_ma_w),
        .b_i(m_mb_w),
        .product_o(product_w)
    );

    // ------------------------------------------------------------------
    // W: the add completes here; the product only needs its exponent.
    // ------------------------------------------------------------------
    reg [25:0] w_shift1_w;
    reg [25:0] w_shift2_w;
    reg w_lost1_w;
    reg w_lost2_w;
    wire [26:0] w_aligned_w;
    wire [27:0] w_sum_w;
    wire [31:0] w_high_w;
    wire w_cdom_w;
    wire [9:0] w_exp_w;
    wire [8:0] w_addexp_w;
    // Each step shifts right and reports whether a one left the 26 bits.
    always @(*) begin
        case (w_diff_r[4:3])
            2'd0: {w_shift1_w, w_lost1_w} = {w_small_r, 2'b0, 1'b0};
            2'd1: {w_shift1_w, w_lost1_w} = {8'b0, w_small_r[23:6], |w_small_r[5:0]};
            2'd2: {w_shift1_w, w_lost1_w} = {16'b0, w_small_r[23:14], |w_small_r[13:0]};
            default: {w_shift1_w, w_lost1_w} = {24'b0, w_small_r[23:22], |w_small_r[21:0]};
        endcase
    end
    always @(*) begin
        case (w_diff_r[2:1])
            2'd0: {w_shift2_w, w_lost2_w} = {w_shift1_w, 1'b0};
            2'd1: {w_shift2_w, w_lost2_w} = {2'b0, w_shift1_w[25:2], |w_shift1_w[1:0]};
            2'd2: {w_shift2_w, w_lost2_w} = {4'b0, w_shift1_w[25:4], |w_shift1_w[3:0]};
            default: {w_shift2_w, w_lost2_w} = {6'b0, w_shift1_w[25:6], |w_shift1_w[5:0]};
        endcase
    end
    assign w_aligned_w = {w_diff_r[0] ? {1'b0, w_shift2_w[25:1]} : w_shift2_w,
        w_lost1_w || w_lost2_w || (w_diff_r[0] && w_shift2_w[0])};
    assign w_sum_w = {1'b0, w_big_r, 3'b0} +
        {w_meta_r[4], w_aligned_w ^ {27{w_meta_r[4]}}} + {27'b0, w_meta_r[4]};
    assign w_high_w = w_i2f_r ? {w_big_r, w_small_r[7:0]} : {w_sum_w, 4'b0};
    // The addend sets the window when it starts above the product. The product is then
    // below its round bit, so its exact position does not matter.
    assign w_cdom_w = w_align_r[10] || w_pzero_r;
    assign w_exp_w = (w_cdom_w ? {2'b0, w_ec_r} : w_top_r) - 10'd1;
    // FCVT.W: shift until the units bit reaches window bit 45 (spec 5.2).
    assign w_addexp_w = w_d2s_r ? w_top_r[8:0] : w_i2f_r ? 9'd157 : !w_f2i_r ? {1'b0, w_ec_r} :
        w_ec_r < 8'd125 ? 9'd0 : {1'b0, w_ec_r} - 9'd125;

    // ------------------------------------------------------------------
    // S3..S5: align the FMA addend while the product completes. MUL leaves after S4.
    // ------------------------------------------------------------------
    reg s3_valid_r;
    reg s4_valid_r;
    reg s5_valid_r;
    reg s3_mul_r;
    reg s4_mul_r;
    reg [META-1:0] s3_meta_r;
    reg [META-1:0] s4_meta_r;
    reg [META-1:0] s5_meta_r;
    reg [23:0] s3_mc_r;
    reg [6:0] s3_align_r;
    reg s3_far_r;
    reg [38:0] s4_mc_r;
    reg [2:0] s4_align_r;
    reg s4_far_r;
    reg [76:0] s5_mc_r;
    reg s5_sticky_r;
    wire [38:0] s3_fine_w;
    wire [102:0] s4_coarse_w;
    wire [76:0] s4_window_w;
    assign s3_fine_w = {s3_mc_r, 15'b0} >> s3_align_r[3:0];
    // Bits 102..26 are the window; lower bits only contribute to the sticky bit.
    assign s4_coarse_w = {s4_mc_r, 64'b0} >> {s4_align_r, 4'b0};
    assign s4_window_w = s4_far_r ? 77'b0 : s4_coarse_w[102:26];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            s3_valid_r <= 1'b0;
            s4_valid_r <= 1'b0;
            s5_valid_r <= 1'b0;
        end else begin
            s3_valid_r <= w_long_i;
            s4_valid_r <= s3_valid_r;
            s5_valid_r <= s4_valid_r && !s4_mul_r;
        end
    end
    always @(posedge clk_i) begin
        s3_mul_r <= w_mul_r;
        s3_meta_r <= {w_meta_r, w_exp_w[8:0]};
        s3_mc_r <= w_mc_r;
        s3_align_r <= w_cdom_w ? 7'd0 : w_align_r[6:0];
        s3_far_r <= !w_cdom_w && |w_align_r[9:7];
        s4_mul_r <= s3_mul_r;
        s4_meta_r <= s3_meta_r;
        s4_mc_r <= s3_fine_w;
        s4_align_r <= s3_align_r[6:4];
        // A shift of 80 or more moves every addend bit below the window.
        s4_far_r <= s3_far_r || (s3_align_r[6] && |s3_align_r[5:4]);
        s5_meta_r <= s4_meta_r;
        s5_mc_r <= s4_window_w ^ {77{s4_meta_r[13]}};
        s5_sticky_r <= s4_far_r ? |s4_mc_r : |s4_coarse_w[25:0];
    end
    assign s3_mul_o = s3_valid_r && s3_mul_r;
    assign s4_fma_o = s4_valid_r && !s4_mul_r;

    // S5: P + C, or the magnitude of P - C. A lost addend bit implies P > C, and the
    // difference then rounds toward zero, so the +1 is omitted.
    wire s5_eop_w;
    wire [77:0] s5_sum0_w;
    wire [77:0] s5_sum1_w;
    wire s5_negative_w;
    wire [76:0] s5_mag_w;
    assign s5_eop_w = s5_meta_r[13];
    assign s5_sum0_w = {28'b0, product_w, 2'b0} + {1'b0, s5_mc_r};
    assign s5_sum1_w = {28'b0, product_w, 2'b0} + {1'b0, s5_mc_r} +
        {77'b0, s5_eop_w && !s5_sticky_r};
    assign s5_negative_w = s5_eop_w && !s5_sum1_w[77];
    assign s5_mag_w = s5_negative_w ? ~s5_sum0_w[76:0] : s5_sum1_w[76:0];

    // ------------------------------------------------------------------
    // T1: select the source, count leading zeros, limit the shift at the minimum exponent.
    // ------------------------------------------------------------------
    wire t1_mul_w;
    reg t1_valid_r;
    reg t1_mul_r;
    reg t1_sticky_r;
    reg [76:0] t1_value_r;
    reg [META-1:0] t1_meta_r;
    assign t1_mul_w = s4_valid_r && s4_mul_r;
    assign tail_next_o = t1_mul_w || s5_valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            t1_valid_r <= 1'b0;
        else
            t1_valid_r <= t1_mul_w || s5_valid_r || w_short_i || div_valid_i;
    end
    always @(posedge clk_i) begin
        t1_mul_r <= t1_mul_w;
        t1_sticky_r <= s5_valid_r ? s5_sticky_r : div_valid_i && div_sticky_i;
        // MUL takes its product directly in T1, so its register value is zero.
        t1_value_r <= s5_valid_r ? s5_mag_w : t1_mul_w ? 77'b0 :
            div_valid_i ? {33'b0, div_q_i, 18'b0} :
            w_f2i_r || w_d2s_r ? {33'b0, w_big_r, w_small_r[23:4] & {20{w_d2s_r}}} :
            {w_high_w, 45'b0};
        t1_meta_r <= s5_valid_r ? {s5_meta_r[24:15], s5_meta_r[14] ^
                (s5_negative_w && s5_meta_r[12:11] == SP_NONE), s5_meta_r[13:0]} :
            t1_mul_w ? s4_meta_r :
            div_valid_i ? {div_rd_i, div_rm_i, 2'b0, div_sign_i, 1'b0, div_special_i,
                div_flags_i, div_exp_i} : {w_meta_r, w_addexp_w};
    end

    function [2:0] lead4;
        // {nonzero, position of the first one}.
        input [3:0] value_i;
        lead4 = {|value_i, !value_i[3] && !value_i[2], !value_i[3] &&
            (value_i[2] || !value_i[1])};
    endfunction
    function [4:0] lead16;
        input [15:0] value_i;
        reg [2:0] n3;
        reg [2:0] n2;
        reg [2:0] n1;
        reg [2:0] n0;
        begin
            n3 = lead4(value_i[15:12]);
            n2 = lead4(value_i[11:8]);
            n1 = lead4(value_i[7:4]);
            n0 = lead4(value_i[3:0]);
            lead16 = n3[2] ? {3'b100, n3[1:0]} : n2[2] ? {3'b101, n2[1:0]} :
                n1[2] ? {3'b110, n1[1:0]} : {n0[2], 2'b11, n0[1:0]};
        end
    endfunction
    wire [76:0] t1_value_w;
    wire [79:0] t1_pad_w;
    wire [4:0] t1_n4_w;
    wire [4:0] t1_n3_w;
    wire [4:0] t1_n2_w;
    wire [4:0] t1_n1_w;
    wire [4:0] t1_n0_w;
    wire [6:0] t1_count_w;
    wire t1_limit_w;
    assign t1_value_w = t1_value_r | {27'b0, product_w & {48{t1_mul_r}}, 2'b0};
    assign t1_pad_w = {t1_value_w, 3'b0};
    assign t1_n4_w = lead16(t1_pad_w[79:64]);
    assign t1_n3_w = lead16(t1_pad_w[63:48]);
    assign t1_n2_w = lead16(t1_pad_w[47:32]);
    assign t1_n1_w = lead16(t1_pad_w[31:16]);
    assign t1_n0_w = lead16(t1_pad_w[15:0]);
    assign t1_count_w = t1_n4_w[4] ? {3'd0, t1_n4_w[3:0]} : t1_n3_w[4] ? {3'd1, t1_n3_w[3:0]} :
        t1_n2_w[4] ? {3'd2, t1_n2_w[3:0]} : t1_n1_w[4] ? {3'd3, t1_n1_w[3:0]} :
        {3'd4, t1_n0_w[3:0]};
    assign t1_limit_w = t1_meta_r[8:7] == 2'd0 && t1_count_w > t1_meta_r[6:0];

    // ------------------------------------------------------------------
    // T2: normalize; bits 76..45 hold an integer, bits 76..53 a significand.
    // ------------------------------------------------------------------
    reg t2_valid_r;
    reg t2_zero_r;
    reg t2_sticky_r;
    reg [6:0] t2_shift_r;
    reg [76:0] t2_value_r;
    reg [META-1:0] t2_meta_r;
    reg [63:0] t2_shift1_w;
    reg [39:0] t2_shift2_w;
    reg [33:0] t2_shift3_w;
    reg t2_lost1_w;
    reg t2_lost2_w;
    reg t2_lost3_w;
    wire t2_sign_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            t2_valid_r <= 1'b0;
        else
            t2_valid_r <= t1_valid_r;
    end
    always @(posedge clk_i) begin
        t2_zero_r <= !(t1_n4_w[4] || t1_n3_w[4] || t1_n2_w[4] || t1_n1_w[4] || t1_n0_w[4]);
        t2_sticky_r <= t1_sticky_r;
        t2_shift_r <= t1_limit_w ? t1_meta_r[6:0] : t1_count_w;
        t2_value_r <= t1_value_w;
        t2_meta_r <= t1_meta_r;
    end
    // Each step shifts left, keeps only the bits that can still reach the top 33, and
    // reports whether it dropped a one. The shift is at most 79.
    always @(*) begin
        case (t2_shift_r[6:5])
            2'd0: {t2_shift1_w, t2_lost1_w} = {t2_value_r[76:13], |t2_value_r[12:0]};
            2'd1: {t2_shift1_w, t2_lost1_w} = {t2_value_r[44:0], 19'b0, 1'b0};
            default: {t2_shift1_w, t2_lost1_w} = {t2_value_r[12:0], 51'b0, 1'b0};
        endcase
    end
    always @(*) begin
        case (t2_shift_r[4:3])
            2'd0: {t2_shift2_w, t2_lost2_w} = {t2_shift1_w[63:24], |t2_shift1_w[23:0]};
            2'd1: {t2_shift2_w, t2_lost2_w} = {t2_shift1_w[55:16], |t2_shift1_w[15:0]};
            2'd2: {t2_shift2_w, t2_lost2_w} = {t2_shift1_w[47:8], |t2_shift1_w[7:0]};
            default: {t2_shift2_w, t2_lost2_w} = {t2_shift1_w[39:0], 1'b0};
        endcase
    end
    always @(*) begin
        case (t2_shift_r[2:1])
            2'd0: {t2_shift3_w, t2_lost3_w} = {t2_shift2_w[39:6], |t2_shift2_w[5:0]};
            2'd1: {t2_shift3_w, t2_lost3_w} = {t2_shift2_w[37:4], |t2_shift2_w[3:0]};
            2'd2: {t2_shift3_w, t2_lost3_w} = {t2_shift2_w[35:2], |t2_shift2_w[1:0]};
            default: {t2_shift3_w, t2_lost3_w} = {t2_shift2_w[33:0], 1'b0};
        endcase
    end
    // An exact zero difference is positive except when rounding down.
    assign t2_sign_w = t2_zero_r && t2_meta_r[13] && t2_meta_r[12:11] == SP_NONE ?
        t2_meta_r[19:17] == RDN : t2_meta_r[14];
    assign t2_valid_o = t2_valid_r && !t2_meta_r[16];
    assign t2_rd_o = t2_meta_r[24:20];

    // ------------------------------------------------------------------
    // T3: round, pack and select special results.
    // ------------------------------------------------------------------
    reg t3_valid_r;
    reg t3_zero_r;
    reg t3_even_r;
    reg t3_near_r;
    reg t3_away_r;
    reg t3_sign_r;
    reg t3_f2i_r;
    reg t3_uns_r;
    reg [1:0] t3_special_r;
    reg [1:0] t3_flags_r;
    reg [4:0] t3_rd_r;
    reg [8:0] t3_exp_r;
    reg [31:0] t3_sig_r;
    reg t3_half_r;
    reg t3_sticky_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            t3_valid_r <= 1'b0;
        else
            t3_valid_r <= t2_valid_r;
    end
    always @(posedge clk_i) begin
        t3_zero_r <= t2_zero_r;
        t3_even_r <= t2_meta_r[19:17] == 3'd0;
        t3_near_r <= t2_meta_r[19:17] == 3'd0 || t2_meta_r[19];
        t3_away_r <= t2_meta_r[19:17] == (t2_sign_w ? RDN : 3'd3);
        t3_sign_r <= t2_sign_w;
        t3_f2i_r <= t2_meta_r[16];
        t3_uns_r <= t2_meta_r[15];
        t3_special_r <= t2_meta_r[12:11];
        t3_flags_r <= t2_meta_r[10:9];
        t3_rd_r <= t2_meta_r[24:20];
        t3_exp_r <= t2_meta_r[8:0] - {2'b0, t2_shift_r};
        {t3_sig_r, t3_half_r} <= t2_shift_r[0] ? t2_shift3_w[32:0] : t2_shift3_w[33:1];
        t3_sticky_r <= t2_lost1_w || t2_lost2_w || t2_lost3_w ||
            (!t2_shift_r[0] && t2_shift3_w[0]) || t2_sticky_r;
    end

    wire t3_rest_w;
    wire t3_guard_w;
    wire t3_stk_w;
    wire t3_lsb_w;
    wire t3_inc_w;
    wire t3_fine_w;
    wire t3_inexact_w;
    wire t3_neg_w;
    wire [32:0] t3_a_w;
    wire [32:0] t3_b_w;
    wire [32:0] t3_sum_w;
    wire t3_carry_w;
    wire t3_over_w;
    wire t3_iover_w;
    wire t3_tiny_w;
    wire [30:0] t3_mag_w;
    wire [31:0] t3_int_w;
    assign t3_rest_w = |t3_sig_r[5:0] || t3_half_r || t3_sticky_r;
    assign t3_lsb_w = t3_f2i_r ? t3_sig_r[0] : t3_sig_r[8];
    assign t3_guard_w = t3_f2i_r ? t3_half_r : t3_sig_r[7];
    assign t3_stk_w = t3_f2i_r ? t3_sticky_r : t3_sig_r[6] || t3_rest_w;
    assign t3_inc_w = (t3_guard_w && t3_near_r && (!t3_even_r || t3_stk_w || t3_lsb_w)) ||
        (t3_away_r && (t3_guard_w || t3_stk_w));
    assign t3_inexact_w = t3_guard_w || t3_stk_w;
    // FP: {exp, 0} + {hidden, fraction} + inc, where the hidden bit completes the exponent.
    // Integer: -(x + inc) = ~x + !inc, so one adder rounds and negates.
    assign t3_neg_w = t3_f2i_r && t3_sign_r;
    assign t3_a_w = {1'b0, t3_exp_r, 23'b0} & {33{!t3_f2i_r}};
    assign t3_b_w = t3_f2i_r ? {1'b0, t3_sig_r} ^ {33{t3_neg_w}} : {9'b0, t3_sig_r[31:8]};
    assign t3_sum_w = t3_a_w + t3_b_w + {32'b0, t3_inc_w ^ t3_neg_w};
    // The exponent field of the sum is t3_exp_r + hidden bit + fraction carry. Deciding
    // the overflow from these keeps it off the carry chain.
    assign t3_carry_w = t3_inc_w && &t3_sig_r[30:8];
    assign t3_over_w = t3_exp_r[8] || (&t3_exp_r[7:2] && (&t3_exp_r[1:0] ||
        (t3_exp_r[1] && (t3_sig_r[31] || t3_carry_w)) ||
        (t3_exp_r[0] && t3_sig_r[31] && t3_carry_w)));
    assign t3_iover_w = t3_special_r[1] || t3_sum_w[32] ^ (t3_sum_w[31] && !t3_uns_r);
    // Tiny after rounding: rounding a subnormal to 24 bits must not reach 2^-126.
    assign t3_fine_w = t3_sig_r[7] && ((t3_near_r && t3_sig_r[6]) ||
        (t3_away_r && (t3_sig_r[6] || t3_rest_w)));
    assign t3_tiny_w = !t3_sig_r[31] && !(t3_sum_w[23] && t3_fine_w);

    assign t3_mag_w = t3_special_r == SP_NAN ? 31'h7fc00000 :
        t3_special_r[1] ? 31'h7f800000 : t3_special_r[0] || t3_zero_r ? 31'b0 :
        !t3_over_w ? t3_sum_w[30:0] : t3_near_r || t3_away_r ? 31'h7f800000 : 31'h7f7fffff;
    // Saturation: the largest value of the sign, or zero for a negative unsigned result.
    assign t3_int_w = !t3_iover_w ? t3_sum_w[31:0] :
        {t3_uns_r ? !t3_sign_r : t3_sign_r, {31{!t3_sign_r}}};
    assign t3_data_o = t3_f2i_r ? t3_int_w :
        {t3_sign_r && t3_special_r != SP_NAN, t3_mag_w};
    assign t3_flags_o = t3_f2i_r ? {t3_iover_w, 3'b0, !t3_iover_w && t3_inexact_w} :
        t3_special_r != SP_NONE ? {t3_flags_r, 3'b0} :
        {2'b0, !t3_zero_r && t3_over_w, t3_inexact_w && !t3_over_w && t3_tiny_w,
        !t3_zero_r && (t3_inexact_w || t3_over_w)};
    assign t3_valid_o = t3_valid_r && !t3_f2i_r;
    assign t3_int_o = t3_valid_r && t3_f2i_r;
    assign t3_rd_o = t3_rd_r;
    assign busy_o = s3_valid_r || s4_valid_r || s5_valid_r || t1_valid_r || t2_valid_r ||
        t3_valid_r;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{w_exp_w[9], m_cc_i[0], t3_sum_w[32], s5_sum0_w[77]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
