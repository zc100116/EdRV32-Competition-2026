// File: edrv32_cpu2_fpu_arith64.v
// Spec: fpu-spec 2.2, 3.1, 5.2-5.4; design 2026-12-01-cpu2-fpu-fd.
// Description: Double-precision add, multiply, FMA and conversions, plus the rounding of
// D DIV/SQRT. It follows arith32: M is stage 1, W is stage 2, and a committed operation
// never stalls. Three APMs build the product in four rows, so MUL and FMA start at least
// four clocks apart. Every operation ends in T1 (count zeros), T2 (shift), T3 (round).
// Clock domain: clk_sys.
module edrv32_cpu2_fpu_arith64 (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // M stage: registered operands and one-hot operation. m_en_i loads the W registers;
    // m_load_i also loads the multiplier and is set only for a D MUL or FMA.
    input wire m_en_i,
    input wire m_load_i,
    input wire m_add_i,
    input wire m_mul_i,
    input wire m_i2f_i,
    input wire m_f2i_i,
    input wire m_s2d_i,
    input wire m_uns_i,
    input wire [1:0] m_neg_i,
    input wire [2:0] m_rm_i,
    input wire [4:0] m_rd_i,
    input wire [31:0] m_int_i,
    input wire [63:0] m_a_i,
    input wire [63:0] m_b_i,
    input wire [63:0] m_c_i,

    // Operand classes {snan, nan, inf, zero}, those of the S source for FCVT.D.S;
    // |b| > |a| is shared with the short unit.
    input wire [3:0] m_ca_i,
    input wire [3:0] m_cb_i,
    input wire [3:0] m_cc_i,
    output wire m_greater_o,

    // W stage commits; the caller checked the write-back slot, which also frees the tail.
    input wire w_long_i,
    input wire w_short_i,

    // DIV/SQRT result; it enters T1 when div_valid_i is accepted.
    input wire div_valid_i,
    input wire [55:0] div_q_i,
    input wire div_sticky_i,
    input wire [11:0] div_exp_i,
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
    output wire [63:0] t3_data_o,
    output wire [4:0] t3_flags_o
);
    localparam SP_NONE = 2'd0;
    localparam SP_INF = 2'd2;
    localparam SP_NAN = 2'd3;
    localparam RDN = 3'd2;
    // Stage description: {rd, rm, f2i, uns, sign, eop, special, nv, dz, exp}. exp is the
    // biased exponent of window bit 163 minus one, so it is never negative.
    localparam META = 28;

    // ------------------------------------------------------------------
    // M: unpack, special results, exponent difference, operand order for add.
    // ------------------------------------------------------------------
    wire [10:0] m_ea_w;
    wire [10:0] m_eb_w;
    wire [10:0] m_ec_w;
    wire [52:0] m_ma_w;
    wire [52:0] m_mb_w;
    wire [52:0] m_mc_w;
    // Subnormals use exponent 1 without the hidden bit.
    assign m_ea_w = {m_a_i[62:53], m_a_i[52] || m_a_i[62:52] == 11'd0};
    assign m_eb_w = {m_b_i[62:53], m_b_i[52] || m_b_i[62:52] == 11'd0};
    // MUL has no addend: its rs3 field is part of the encoding.
    assign m_ec_w = {m_c_i[62:53] & {10{!m_mul_i}},
        m_c_i[52] || m_c_i[62:52] == 11'd0 || m_mul_i};
    assign m_ma_w = {m_a_i[62:52] != 11'd0, m_a_i[51:0]};
    assign m_mb_w = {m_b_i[62:52] != 11'd0, m_b_i[51:0]};
    assign m_mc_w = {m_c_i[62:52] != 11'd0, m_c_i[51:0]};

    // FCVT.D.S: every S value is exact in D, and even its subnormals are normal there.
    wire [52:0] m_ms_w;
    wire [10:0] m_es_w;
    wire m_es0_w;
    assign m_es0_w = m_a_i[23] || m_a_i[30:23] == 8'd0;
    assign m_ms_w = {m_a_i[30:23] != 8'd0, m_a_i[22:0], 29'b0};
    // es + 1023 - 127.
    assign m_es_w = {m_a_i[30], {3{!m_a_i[30]}}, m_a_i[29:24], m_es0_w};

    // Product sign for MUL and FMA, first operand sign for add. m_neg_i negates
    // {product, addend}; an add only negates its second operand.
    wire m_convert_w;
    wire m_one_w;
    wire m_product_w;
    wire m_fma_w;
    wire m_sign_a_w;
    wire m_sign_c_w;
    wire m_swap_w;
    wire m_eop_w;
    assign m_convert_w = m_i2f_i || m_f2i_i || m_s2d_i;
    // Conversions have one FP source (FCVT.D.W has none; its special result is masked).
    assign m_one_w = m_f2i_i || m_s2d_i;
    assign m_product_w = !m_add_i && !m_convert_w;
    assign m_fma_w = m_product_w && !m_mul_i;
    assign m_sign_a_w = m_add_i ? m_a_i[63] : m_a_i[63] ^ m_b_i[63] ^ m_neg_i[1];
    assign m_sign_c_w = (m_add_i ? m_b_i[63] : m_c_i[63]) ^ m_neg_i[0];
    assign m_eop_w = (m_add_i || m_fma_w) && (m_sign_a_w ^ m_sign_c_w);
    assign m_greater_o = m_b_i[62:0] > m_a_i[62:0];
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
    assign m_f2i_over_w = m_a_i[62:52] >= 11'd1055;
    assign m_special_w = m_i2f_i ? SP_NONE :
        m_f2i_i ? (m_f2i_over_w ? SP_INF : SP_NONE) :
        m_nan_w || m_invalid_w ? SP_NAN : m_infinite_w ? SP_INF : SP_NONE;
    // An infinity takes the sign of the infinite operand; a NaN converts as positive.
    assign m_sign_w = m_i2f_i ? m_a_i[31] && !m_uns_i : m_s2d_i ? m_a_i[31] :
        m_f2i_i ? m_a_i[63] && !m_ca_i[2] :
        m_infinite_w ? (m_inf_a_w ? m_sign_a_w : m_sign_c_w) :
        m_swap_w ? m_sign_c_w : m_sign_a_w;

    wire [10:0] m_dab_w;
    wire [10:0] m_dba_w;
    wire [10:0] m_diff_w;
    wire [12:0] m_top_w;
    wire [12:0] m_align_w;
    assign m_dab_w = m_ea_w - m_eb_w;
    assign m_dba_w = m_eb_w - m_ea_w;
    assign m_diff_w = m_swap_w ? m_dba_w : m_dab_w;
    // Window bit 163 has biased exponent ea + eb - 966 when the product sets the window.
    assign m_top_w = {2'b0, m_ea_w} + {2'b0, m_eb_w} - 13'd966;
    assign m_align_w = m_top_w - {2'b0, m_ec_w};

    reg [52:0] w_big_r;
    reg [52:0] w_small_r;
    reg [5:0] w_diff_r;
    reg [52:0] w_mc_r;
    reg [12:0] w_top_r;
    reg [12:0] w_align_r;
    reg [10:0] w_ec_r;
    reg w_pzero_r;
    reg w_mul_r;
    reg [META-13:0] w_meta_r;
    always @(posedge clk_i) begin
        if (m_en_i) begin
            // A conversion is an add with a zero second operand.
            w_big_r <= m_i2f_i ? {m_int_i, 21'b0} : m_s2d_i ? m_ms_w :
                m_swap_w ? m_mb_w : m_ma_w;
            w_small_r <= (m_swap_w ? m_ma_w : m_mb_w) & {53{!m_convert_w}};
            w_diff_r <= |m_diff_w[10:6] ? 6'd63 : m_diff_w[5:0];
            w_mc_r <= m_mc_w & {53{m_fma_w}};
            w_top_r <= m_top_w;
            w_align_r <= m_align_w;
            w_ec_r <= m_product_w ? m_ec_w : m_i2f_i ? 11'd1054 : m_s2d_i ? m_es_w :
                m_swap_w ? m_eb_w : m_ea_w;
            w_pzero_r <= m_ca_i[0] || m_cb_i[0];
            w_mul_r <= m_mul_i;
            w_meta_r <= {m_rd_i, m_rm_i, m_f2i_i, m_uns_i, m_sign_w, m_eop_w, m_special_w,
                !m_i2f_i && !m_f2i_i && m_invalid_w, 1'b0};
        end
    end

    // ------------------------------------------------------------------
    // W: align the add. The product only needs its exponent.
    // ------------------------------------------------------------------
    reg [54:0] w_shift1_w;
    reg [54:0] w_shift2_w;
    reg [54:0] w_shift3_w;
    reg w_lost1_w;
    reg w_lost2_w;
    reg w_lost3_w;
    wire w_cdom_w;
    wire [12:0] w_exp_w;
    wire [10:0] w_addexp_w;
    // Each step shifts right and reports whether a one left the 55 bits.
    always @(*) begin
        case (w_diff_r[5:4])
            2'd0: {w_shift1_w, w_lost1_w} = {w_small_r, 2'b0, 1'b0};
            2'd1: {w_shift1_w, w_lost1_w} = {16'b0, w_small_r[52:14], |w_small_r[13:0]};
            2'd2: {w_shift1_w, w_lost1_w} = {32'b0, w_small_r[52:30], |w_small_r[29:0]};
            default: {w_shift1_w, w_lost1_w} = {48'b0, w_small_r[52:46], |w_small_r[45:0]};
        endcase
    end
    always @(*) begin
        case (w_diff_r[3:2])
            2'd0: {w_shift2_w, w_lost2_w} = {w_shift1_w, 1'b0};
            2'd1: {w_shift2_w, w_lost2_w} = {4'b0, w_shift1_w[54:4], |w_shift1_w[3:0]};
            2'd2: {w_shift2_w, w_lost2_w} = {8'b0, w_shift1_w[54:8], |w_shift1_w[7:0]};
            default: {w_shift2_w, w_lost2_w} = {12'b0, w_shift1_w[54:12], |w_shift1_w[11:0]};
        endcase
    end
    always @(*) begin
        case (w_diff_r[1:0])
            2'd0: {w_shift3_w, w_lost3_w} = {w_shift2_w, 1'b0};
            2'd1: {w_shift3_w, w_lost3_w} = {1'b0, w_shift2_w[54:1], w_shift2_w[0]};
            2'd2: {w_shift3_w, w_lost3_w} = {2'b0, w_shift2_w[54:2], |w_shift2_w[1:0]};
            default: {w_shift3_w, w_lost3_w} = {3'b0, w_shift2_w[54:3], |w_shift2_w[2:0]};
        endcase
    end
    // The addend sets the window when it starts above the product. The product is then
    // below its round bit, so its exact position does not matter.
    assign w_cdom_w = w_align_r[12] || w_pzero_r;
    assign w_exp_w = (w_cdom_w ? {2'b0, w_ec_r} : w_top_r) - 13'd1;
    // FCVT.W: shift until the units bit reaches window bit 132 (spec 5.2).
    assign w_addexp_w = !w_meta_r[7] ? w_ec_r :
        w_ec_r < 11'd1021 ? 11'd0 : w_ec_r - 11'd1021;

    // S3: add, or the fraction of FCVT.W.
    reg s3_add_r;
    reg [52:0] s3_big_r;
    reg [55:0] s3_small_r;
    reg [META-1:0] s3_meta_r;
    wire [56:0] s3_sum_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            s3_add_r <= 1'b0;
        else
            s3_add_r <= w_short_i;
    end
    always @(posedge clk_i) begin
        s3_big_r <= w_big_r;
        s3_small_r <= {w_shift3_w, w_lost1_w || w_lost2_w || w_lost3_w};
        s3_meta_r <= {w_meta_r, 1'b0, w_addexp_w};
    end
    assign s3_sum_w = {1'b0, s3_big_r, 3'b0} +
        {s3_meta_r[16], s3_small_r ^ {56{s3_meta_r[16]}}} + {56'b0, s3_meta_r[16]};

    // ------------------------------------------------------------------
    // Multiplier. X and the first Y slice load at M->W; the other three slices follow the
    // commit. Row r is in the P registers in stage 4 + r, in row_r in stage 5 + r and in
    // the sum in stage 6 + r, so the product is complete only in stage 9.
    // ------------------------------------------------------------------
    reg [10:3] s_valid_r;
    reg [38:0] w_mb_r;
    reg [66:0] row_r;
    reg [66:0] sum_r;
    reg [41:0] low_r;
    wire next_slice_w;
    wire [37:0] p0_w;
    wire [37:0] p1_w;
    wire [18:0] p2_w;
    wire [105:0] product_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            s_valid_r <= 8'b0;
        else
            s_valid_r <= {s_valid_r[9:3], w_long_i};
    end
    assign next_slice_w = w_long_i || s_valid_r[3] || s_valid_r[4];
    edrv32_apm_cpu2_u53xu14 u_product (
        .clk_i(clk_i),
        .load_a_i(m_load_i),
        .load_b_i(m_load_i || next_slice_w),
        .a_i(m_ma_w),
        .b_i(m_load_i ? m_mb_w[13:0] : w_mb_r[13:0]),
        .p0_o(p0_w),
        .p1_o(p1_w),
        .p2_o(p2_w)
    );
    always @(posedge clk_i) begin
        if (m_load_i)
            w_mb_r <= m_mb_w[52:14];
        else if (next_slice_w)
            w_mb_r <= {14'b0, w_mb_r[38:14]};
        row_r <= {p2_w, 10'b0, p0_w} + {5'b0, p1_w, 24'b0};
        sum_r <= row_r + ({14'b0, sum_r[66:14]} & {67{!s_valid_r[5]}});
        low_r <= {sum_r[13:0], low_r[41:14]};
    end
    // b has 53 bits, so the top three bits of the 56-bit slices are zero.
    assign product_w = {sum_r[63:0], low_r};

    // ------------------------------------------------------------------
    // FMA addend: each step holds its value for four clocks. H1 is loaded at the commit,
    // H2 (fine shift) after stage 6 and H3 (window) after stage 8. MUL leaves from H2.
    // ------------------------------------------------------------------
    reg h1_mul_r;
    reg h2_mul_r;
    reg h1_far_r;
    reg [52:0] h1_mc_r;
    reg [7:0] h1_align_r;
    reg [67:0] h2_mc_r;
    reg [1:0] h2_align_r;
    // Shift by 64 * h2_coarse_r; 3 moves every addend bit below the window.
    reg [1:0] h2_coarse_r;
    reg [163:0] h3_mc_r;
    reg h3_sticky_r;
    reg [META-1:0] h1_meta_r;
    reg [META-1:0] h2_meta_r;
    reg [META-1:0] h3_meta_r;
    wire [115:0] h2_fine_w;
    reg [163:0] h2_window_w;
    reg h2_sticky_w;
    wire t1_mul_w;
    reg s9_fma_r;
    reg s10_fma_r;
    assign h2_fine_w = {h2_mc_r, 48'b0} >> {h2_align_r, 4'b0};
    always @(*) begin
        case (h2_coarse_r)
            2'd0: h2_window_w = {h2_fine_w, 48'b0};
            2'd1: h2_window_w = {64'b0, h2_fine_w[115:16]};
            2'd2: h2_window_w = {128'b0, h2_fine_w[115:80]};
            default: h2_window_w = 164'b0;
        endcase
    end
    always @(*) begin
        case (h2_coarse_r)
            2'd0: h2_sticky_w = 1'b0;
            2'd1: h2_sticky_w = |h2_fine_w[15:0];
            2'd2: h2_sticky_w = |h2_fine_w[79:0];
            default: h2_sticky_w = |h2_fine_w;
        endcase
    end
    assign t1_mul_w = s_valid_r[8] && h2_mul_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            s9_fma_r <= 1'b0;
            s10_fma_r <= 1'b0;
        end else begin
            s9_fma_r <= s_valid_r[8] && !h2_mul_r;
            s10_fma_r <= s9_fma_r;
        end
    end
    always @(posedge clk_i) begin
        if (w_long_i) begin
            h1_mul_r <= w_mul_r;
            h1_mc_r <= w_mc_r;
            h1_align_r <= w_cdom_w ? 8'd0 : w_align_r[7:0];
            h1_far_r <= !w_cdom_w && |w_align_r[11:8];
            h1_meta_r <= {w_meta_r, w_exp_w[11:0]};
        end
        if (s_valid_r[6]) begin
            h2_mul_r <= h1_mul_r;
            h2_mc_r <= {h1_mc_r, 15'b0} >> h1_align_r[3:0];
            h2_align_r <= h1_align_r[5:4];
            h2_coarse_r <= h1_far_r || h1_align_r[7:4] >= 4'd11 ? 2'd3 : h1_align_r[7:6];
            h2_meta_r <= h1_meta_r;
        end
        if (s_valid_r[8]) begin
            h3_mc_r <= h2_window_w ^ {164{h2_meta_r[16]}};
            h3_sticky_r <= h2_sticky_w;
            h3_meta_r <= h2_meta_r;
        end
    end

    // S9 adds the low half, S10 the high half: P + C, or the magnitude of P - C. A lost
    // addend bit implies P > C, and the difference then rounds toward zero, so the +1 is
    // omitted.
    reg [82:0] s10_low0_r;
    reg [82:0] s10_low1_r;
    reg [25:0] s10_product_r;
    wire h3_eop_w;
    wire [26:0] s10_mid0_w;
    wire [26:0] s10_mid1_w;
    wire [56:0] s10_inc_w;
    wire [55:0] s10_top_w;
    wire s10_negative_w;
    wire [163:0] s10_mag_w;
    assign h3_eop_w = h3_meta_r[16];
    always @(posedge clk_i) begin
        s10_low0_r <= {1'b0, product_w[79:0], 2'b0} + {1'b0, h3_mc_r[81:0]};
        s10_low1_r <= {1'b0, product_w[79:0], 2'b0} + {1'b0, h3_mc_r[81:0]} +
            {82'b0, h3_eop_w && !h3_sticky_r};
        s10_product_r <= product_w[105:80];
    end
    // Above the product, both sums are the addend plus a carry.
    assign s10_mid0_w = {1'b0, s10_product_r} + {1'b0, h3_mc_r[107:82]} +
        {26'b0, s10_low0_r[82]};
    assign s10_mid1_w = {1'b0, s10_product_r} + {1'b0, h3_mc_r[107:82]} +
        {26'b0, s10_low1_r[82]};
    assign s10_inc_w = {1'b0, h3_mc_r[163:108]} + 57'd1;
    assign s10_negative_w = h3_eop_w && !(s10_mid1_w[26] && s10_inc_w[56]);
    assign s10_top_w = (s10_negative_w ? s10_mid0_w[26] : s10_mid1_w[26]) ? s10_inc_w[55:0] :
        h3_mc_r[163:108];
    assign s10_mag_w = {164{s10_negative_w}} ^ {s10_top_w, s10_negative_w ?
        {s10_mid0_w[25:0], s10_low0_r[81:0]} : {s10_mid1_w[25:0], s10_low1_r[81:0]}};

    // ------------------------------------------------------------------
    // T1: select the source, count leading zeros, limit the shift at the minimum exponent.
    // ------------------------------------------------------------------
    reg t1_valid_r;
    reg t1_mul_r;
    reg t1_sticky_r;
    reg [163:0] t1_value_r;
    reg [META-1:0] t1_meta_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            t1_valid_r <= 1'b0;
        else
            t1_valid_r <= t1_mul_w || s10_fma_r || s3_add_r || div_valid_i;
    end
    always @(posedge clk_i) begin
        t1_mul_r <= t1_mul_w;
        t1_sticky_r <= s10_fma_r ? h3_sticky_r : div_valid_i && div_sticky_i;
        // MUL takes its product directly in T1, so its register value is zero. DIV/SQRT
        // starts below the round bit, so its window covers every subnormal result.
        t1_value_r <= s10_fma_r ? s10_mag_w : t1_mul_w ? 164'b0 :
            div_valid_i ? {56'b0, div_q_i, 52'b0} :
            s3_meta_r[19] ? {33'b0, s3_big_r, 78'b0} : {s3_sum_w, 107'b0};
        t1_meta_r <= s10_fma_r ? {h3_meta_r[27:18], h3_meta_r[17] ^
                (s10_negative_w && h3_meta_r[15:14] == SP_NONE), h3_meta_r[16:0]} :
            t1_mul_w ? h2_meta_r :
            div_valid_i ? {div_rd_i, div_rm_i, 2'b0, div_sign_i, 1'b0, div_special_i,
                div_flags_i, div_exp_i} : s3_meta_r;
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
    wire [163:0] t1_value_w;
    wire [175:0] t1_pad_w;
    wire [54:0] t1_n_w;
    wire [10:0] t1_any_w;
    wire [3:0] t1_group_w;
    reg [3:0] t1_low_w;
    wire [7:0] t1_count_w;
    wire t1_limit_w;
    assign t1_value_w = t1_value_r | {56'b0, product_w & {106{t1_mul_r}}, 2'b0};
    assign t1_pad_w = {t1_value_w, 12'b0};
    // Group 0 is the most significant.
    genvar g;
    generate
        for (g = 0; g < 11; g = g + 1) begin : g_lead
            assign t1_n_w[5 * g +: 5] = lead16(t1_pad_w[175 - 16 * g -: 16]);
            assign t1_any_w[g] = t1_n_w[5 * g + 4];
        end
    endgenerate
    assign t1_group_w = |t1_any_w[3:0] ? (|t1_any_w[1:0] ? {3'd0, !t1_any_w[0]} :
            {3'd1, !t1_any_w[2]}) :
        |t1_any_w[7:4] ? (|t1_any_w[5:4] ? {3'd2, !t1_any_w[4]} : {3'd3, !t1_any_w[6]}) :
        t1_any_w[8] ? 4'd8 : t1_any_w[9] ? 4'd9 : 4'd10;
    always @(*) begin
        case (t1_group_w)
            4'd0: t1_low_w = t1_n_w[3:0];
            4'd1: t1_low_w = t1_n_w[8:5];
            4'd2: t1_low_w = t1_n_w[13:10];
            4'd3: t1_low_w = t1_n_w[18:15];
            4'd4: t1_low_w = t1_n_w[23:20];
            4'd5: t1_low_w = t1_n_w[28:25];
            4'd6: t1_low_w = t1_n_w[33:30];
            4'd7: t1_low_w = t1_n_w[38:35];
            4'd8: t1_low_w = t1_n_w[43:40];
            4'd9: t1_low_w = t1_n_w[48:45];
            default: t1_low_w = t1_n_w[53:50];
        endcase
    end
    assign t1_count_w = {t1_group_w, t1_low_w};
    assign t1_limit_w = t1_meta_r[11:8] == 4'd0 && t1_count_w > t1_meta_r[7:0];

    // ------------------------------------------------------------------
    // T2: normalize; bits 163..132 hold an integer, bits 163..111 a significand.
    // ------------------------------------------------------------------
    reg t2_valid_r;
    reg t2_zero_r;
    reg t2_sticky_r;
    reg [7:0] t2_shift_r;
    reg [163:0] t2_value_r;
    reg [META-1:0] t2_meta_r;
    reg [117:0] t2_shift1_w;
    reg [69:0] t2_shift2_w;
    reg [57:0] t2_shift3_w;
    reg [54:0] t2_shift4_w;
    reg t2_lost1_w;
    reg t2_lost2_w;
    reg t2_lost3_w;
    reg t2_lost4_w;
    wire t2_sign_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            t2_valid_r <= 1'b0;
        else
            t2_valid_r <= t1_valid_r;
    end
    always @(posedge clk_i) begin
        t2_zero_r <= t1_any_w == 11'b0;
        t2_sticky_r <= t1_sticky_r;
        t2_shift_r <= t1_limit_w ? t1_meta_r[7:0] : t1_count_w;
        t2_value_r <= t1_value_w;
        t2_meta_r <= t1_meta_r;
    end
    // Each step shifts left, keeps only the bits that can still reach the top 55, and
    // reports whether it dropped a one. The shift is at most 175.
    always @(*) begin
        case (t2_shift_r[7:6])
            2'd0: {t2_shift1_w, t2_lost1_w} = {t2_value_r[163:46], |t2_value_r[45:0]};
            2'd1: {t2_shift1_w, t2_lost1_w} = {t2_value_r[99:0], 18'b0, 1'b0};
            default: {t2_shift1_w, t2_lost1_w} = {t2_value_r[35:0], 82'b0, 1'b0};
        endcase
    end
    always @(*) begin
        case (t2_shift_r[5:4])
            2'd0: {t2_shift2_w, t2_lost2_w} = {t2_shift1_w[117:48], |t2_shift1_w[47:0]};
            2'd1: {t2_shift2_w, t2_lost2_w} = {t2_shift1_w[101:32], |t2_shift1_w[31:0]};
            2'd2: {t2_shift2_w, t2_lost2_w} = {t2_shift1_w[85:16], |t2_shift1_w[15:0]};
            default: {t2_shift2_w, t2_lost2_w} = {t2_shift1_w[69:0], 1'b0};
        endcase
    end
    always @(*) begin
        case (t2_shift_r[3:2])
            2'd0: {t2_shift3_w, t2_lost3_w} = {t2_shift2_w[69:12], |t2_shift2_w[11:0]};
            2'd1: {t2_shift3_w, t2_lost3_w} = {t2_shift2_w[65:8], |t2_shift2_w[7:0]};
            2'd2: {t2_shift3_w, t2_lost3_w} = {t2_shift2_w[61:4], |t2_shift2_w[3:0]};
            default: {t2_shift3_w, t2_lost3_w} = {t2_shift2_w[57:0], 1'b0};
        endcase
    end
    always @(*) begin
        case (t2_shift_r[1:0])
            2'd0: {t2_shift4_w, t2_lost4_w} = {t2_shift3_w[57:3], |t2_shift3_w[2:0]};
            2'd1: {t2_shift4_w, t2_lost4_w} = {t2_shift3_w[56:2], |t2_shift3_w[1:0]};
            2'd2: {t2_shift4_w, t2_lost4_w} = {t2_shift3_w[55:1], t2_shift3_w[0]};
            default: {t2_shift4_w, t2_lost4_w} = {t2_shift3_w[54:0], 1'b0};
        endcase
    end
    // An exact zero difference is positive except when rounding down.
    assign t2_sign_w = t2_zero_r && t2_meta_r[16] && t2_meta_r[15:14] == SP_NONE ?
        t2_meta_r[22:20] == RDN : t2_meta_r[17];
    assign t2_valid_o = t2_valid_r && !t2_meta_r[19];
    assign t2_rd_o = t2_meta_r[27:23];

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
    reg [11:0] t3_exp_r;
    // {significand or integer, guard, next bit}; lower bits are in t3_sticky_r. FCVT.W
    // also collects the bits between its next bit and t3_sticky_r.
    reg [54:0] t3_sig_r;
    reg t3_sticky_r;
    reg t3_low_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            t3_valid_r <= 1'b0;
        else
            t3_valid_r <= t2_valid_r;
    end
    always @(posedge clk_i) begin
        t3_zero_r <= t2_zero_r;
        t3_even_r <= t2_meta_r[22:20] == 3'd0;
        t3_near_r <= t2_meta_r[22:20] == 3'd0 || t2_meta_r[22];
        t3_away_r <= t2_meta_r[22:20] == (t2_sign_w ? RDN : 3'd3);
        t3_sign_r <= t2_sign_w;
        t3_f2i_r <= t2_meta_r[19];
        t3_uns_r <= t2_meta_r[18];
        t3_special_r <= t2_meta_r[15:14];
        t3_flags_r <= t2_meta_r[13:12];
        t3_rd_r <= t2_meta_r[27:23];
        t3_exp_r <= t2_meta_r[11:0] - {4'b0, t2_shift_r};
        t3_sig_r <= t2_shift4_w;
        t3_sticky_r <= t2_lost1_w || t2_lost2_w || t2_lost3_w || t2_lost4_w || t2_sticky_r;
        t3_low_r <= t2_meta_r[19] && |t2_shift4_w[21:1];
    end

    wire t3_guard_w;
    wire t3_stk_w;
    wire t3_lsb_w;
    wire t3_inc_w;
    wire t3_fine_w;
    wire t3_inexact_w;
    wire t3_neg_w;
    wire [63:0] t3_a_w;
    wire [63:0] t3_b_w;
    wire [63:0] t3_sum_w;
    wire t3_carry_w;
    wire t3_over_w;
    wire t3_iover_w;
    wire t3_tiny_w;
    wire [62:0] t3_mag_w;
    wire [31:0] t3_int_w;
    assign t3_lsb_w = t3_f2i_r ? t3_sig_r[23] : t3_sig_r[2];
    assign t3_guard_w = t3_f2i_r ? t3_sig_r[22] : t3_sig_r[1];
    assign t3_stk_w = t3_sticky_r || t3_sig_r[0] || t3_low_r;
    assign t3_inc_w = (t3_guard_w && t3_near_r && (!t3_even_r || t3_stk_w || t3_lsb_w)) ||
        (t3_away_r && (t3_guard_w || t3_stk_w));
    assign t3_inexact_w = t3_guard_w || t3_stk_w;
    // FP: {exp, 0} + {hidden, fraction} + inc, where the hidden bit completes the exponent.
    // Integer: -(x + inc) = ~x + !inc, so one adder rounds and negates.
    assign t3_neg_w = t3_f2i_r && t3_sign_r;
    assign t3_a_w = {t3_exp_r, 52'b0} & {64{!t3_f2i_r}};
    assign t3_b_w = t3_f2i_r ? {31'b0, {1'b0, t3_sig_r[54:23]} ^ {33{t3_neg_w}}} :
        {11'b0, t3_sig_r[54:2]};
    assign t3_sum_w = t3_a_w + t3_b_w + {63'b0, t3_inc_w ^ t3_neg_w};
    // The exponent field of the sum is t3_exp_r + hidden bit + fraction carry. Deciding
    // the overflow from these keeps it off the carry chain.
    assign t3_carry_w = t3_inc_w && &t3_sig_r[53:2];
    assign t3_over_w = t3_exp_r[11] || (&t3_exp_r[10:2] && (&t3_exp_r[1:0] ||
        (t3_exp_r[1] && (t3_sig_r[54] || t3_carry_w)) ||
        (t3_exp_r[0] && t3_sig_r[54] && t3_carry_w)));
    assign t3_iover_w = t3_special_r[1] || t3_sum_w[32] ^ (t3_sum_w[31] && !t3_uns_r);
    // Tiny after rounding: rounding a subnormal to 53 bits must not reach 2^-1022.
    assign t3_fine_w = t3_sig_r[1] && ((t3_near_r && t3_sig_r[0]) ||
        (t3_away_r && (t3_sig_r[0] || t3_sticky_r)));
    assign t3_tiny_w = !t3_sig_r[54] && !(t3_sum_w[52] && t3_fine_w);

    assign t3_mag_w = t3_special_r == SP_NAN ? 63'h7ff8000000000000 :
        t3_special_r[1] ? 63'h7ff0000000000000 : t3_special_r[0] || t3_zero_r ? 63'b0 :
        !t3_over_w ? t3_sum_w[62:0] : t3_near_r || t3_away_r ? 63'h7ff0000000000000 :
        63'h7fefffffffffffff;
    // Saturation: the largest value of the sign, or zero for a negative unsigned result.
    assign t3_int_w = !t3_iover_w ? t3_sum_w[31:0] :
        {t3_uns_r ? !t3_sign_r : t3_sign_r, {31{!t3_sign_r}}};
    assign t3_data_o = t3_f2i_r ? {32'b0, t3_int_w} :
        {t3_sign_r && t3_special_r != SP_NAN, t3_mag_w};
    assign t3_flags_o = t3_f2i_r ? {t3_iover_w, 3'b0, !t3_iover_w && t3_inexact_w} :
        t3_special_r != SP_NONE ? {t3_flags_r, 3'b0} :
        {2'b0, !t3_zero_r && t3_over_w, t3_inexact_w && !t3_over_w && t3_tiny_w,
        !t3_zero_r && (t3_inexact_w || t3_over_w)};
    assign t3_valid_o = t3_valid_r && !t3_f2i_r;
    assign t3_int_o = t3_valid_r && t3_f2i_r;
    assign t3_rd_o = t3_rd_r;
    assign busy_o = s3_add_r || |s_valid_r || s9_fma_r || s10_fma_r || t1_valid_r ||
        t2_valid_r || t3_valid_r;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{w_exp_w[12], m_cc_i[0], sum_r[66:64], t3_sum_w[63]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
