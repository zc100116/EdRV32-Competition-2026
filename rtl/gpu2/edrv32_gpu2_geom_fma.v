// File: edrv32_gpu2_geom_fma.v
// Spec: gpu-v2-spec 2.4 (FP32 RNE, IEEE subnormals, NaN result 0x7FC00000); design
//       2026-12-08-gpu2-geom-rewrite section 1.
// Description: One FP32 fused multiply-add lane, a*b+c rounded once to nearest-even.
// ADD and MUL are issued as FMA(a, 1.0, b) and FMA(a, b, zero with the product sign).
// Fixed latency of nine clocks from in_valid_i to out_valid_o, one operation per clock,
// no stall. The datapath follows the CPU v2 FP32 unit (edrv32_cpu2_fpu_arith32) with only
// its FMA path and round-to-nearest-even.
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_fma (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Operands; registered here first.
    input wire in_valid_i,
    input wire [31:0] in_a_i,
    input wire [31:0] in_b_i,
    input wire [31:0] in_c_i,

    // Result, registered.
    output wire out_valid_o,
    output wire [31:0] out_data_o
);
    localparam SP_NONE = 2'd0;
    localparam SP_INF = 2'd2;
    localparam SP_NAN = 2'd3;
    // Stage description {sign, eop, special[1:0], exp[8:0]}; exp is the biased exponent of
    // window bit 76 minus one, never negative.
    localparam META = 13;

    // ------------------------------------------------------------------
    // R: operand registers.
    // ------------------------------------------------------------------
    reg r_valid_r;
    reg [31:0] r_a_r;
    reg [31:0] r_b_r;
    reg [31:0] r_c_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            r_valid_r <= 1'b0;
        end else begin
            r_valid_r <= in_valid_i;
        end
    end
    always @(posedge clk_i) begin
        r_a_r <= in_a_i;
        r_b_r <= in_b_i;
        r_c_r <= in_c_i;
    end

    // ------------------------------------------------------------------
    // M: unpack, special results, product exponent and addend alignment.
    // ------------------------------------------------------------------
    wire [7:0] m_ea_w;
    wire [7:0] m_eb_w;
    wire [7:0] m_ec_w;
    wire [23:0] m_ma_w;
    wire [23:0] m_mb_w;
    wire [23:0] m_mc_w;
    // Subnormals use exponent 1 without the hidden bit.
    assign m_ea_w = {r_a_r[30:24], r_a_r[23] || r_a_r[30:23] == 8'd0};
    assign m_eb_w = {r_b_r[30:24], r_b_r[23] || r_b_r[30:23] == 8'd0};
    assign m_ec_w = {r_c_r[30:24], r_c_r[23] || r_c_r[30:23] == 8'd0};
    assign m_ma_w = {r_a_r[30:23] != 8'd0, r_a_r[22:0]};
    assign m_mb_w = {r_b_r[30:23] != 8'd0, r_b_r[22:0]};
    assign m_mc_w = {r_c_r[30:23] != 8'd0, r_c_r[22:0]};

    wire m_max_a_w;
    wire m_max_b_w;
    wire m_max_c_w;
    wire m_frac_a_w;
    wire m_frac_b_w;
    wire m_frac_c_w;
    assign m_max_a_w = &r_a_r[30:23];
    assign m_max_b_w = &r_b_r[30:23];
    assign m_max_c_w = &r_c_r[30:23];
    assign m_frac_a_w = |r_a_r[22:0];
    assign m_frac_b_w = |r_b_r[22:0];
    assign m_frac_c_w = |r_c_r[22:0];
    wire m_zero_a_w;
    wire m_zero_b_w;
    assign m_zero_a_w = r_a_r[30:23] == 8'd0 && !m_frac_a_w;
    assign m_zero_b_w = r_b_r[30:23] == 8'd0 && !m_frac_b_w;

    wire m_sign_p_w;
    wire m_eop_w;
    wire m_inf_p_w;
    wire m_inf_c_w;
    wire m_nan_w;
    wire [1:0] m_special_w;
    wire m_sign_w;
    assign m_sign_p_w = r_a_r[31] ^ r_b_r[31];
    assign m_eop_w = m_sign_p_w ^ r_c_r[31];
    assign m_inf_p_w = (m_max_a_w && !m_frac_a_w) || (m_max_b_w && !m_frac_b_w);
    assign m_inf_c_w = m_max_c_w && !m_frac_c_w;
    // spec 2.4: any NaN operand, infinity times zero and opposite infinities give NaN.
    assign m_nan_w = (m_max_a_w && m_frac_a_w) || (m_max_b_w && m_frac_b_w) ||
        (m_max_c_w && m_frac_c_w) ||
        (m_max_a_w && !m_frac_a_w && m_zero_b_w) || (m_max_b_w && !m_frac_b_w && m_zero_a_w) ||
        (m_inf_p_w && m_inf_c_w && m_eop_w);
    assign m_special_w = m_nan_w ? SP_NAN : (m_inf_p_w || m_inf_c_w) ? SP_INF : SP_NONE;
    assign m_sign_w = m_inf_p_w ? m_sign_p_w : m_inf_c_w ? r_c_r[31] : m_sign_p_w;

    wire [9:0] m_top_w;
    wire signed [10:0] m_align_w;
    // Window bit 76 has biased exponent ea + eb - 99 when the product sets the window.
    assign m_top_w = {2'b0, m_ea_w} + {2'b0, m_eb_w} - 10'd99;
    assign m_align_w = $signed({m_top_w[9], m_top_w}) - $signed({3'b0, m_ec_w});

    reg w_valid_r;
    reg [23:0] w_mc_r;
    reg [9:0] w_top_r;
    reg [10:0] w_align_r;
    reg [7:0] w_ec_r;
    reg w_pzero_r;
    reg [3:0] w_meta_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            w_valid_r <= 1'b0;
        end else begin
            w_valid_r <= r_valid_r;
        end
    end
    always @(posedge clk_i) begin
        w_mc_r <= m_mc_w;
        w_top_r <= m_top_w;
        w_align_r <= m_align_w;
        w_ec_r <= m_ec_w;
        w_pzero_r <= m_zero_a_w || m_zero_b_w;
        w_meta_r <= {m_sign_w, m_eop_w, m_special_w};
    end

    // Product: operands loaded on the M->W edge, valid in S5.
    wire [47:0] product_w;
    edrv32_apm_gpu2_u24xu24 u_product (
        .clk_i(clk_i),
        .enable_i(6'h3f),
        .a_i(m_ma_w),
        .b_i(m_mb_w),
        .product_o(product_w)
    );

    // ------------------------------------------------------------------
    // W: window exponent. The addend sets the window when it starts above the product;
    // the product is then below its round bit, so its exact position does not matter.
    // ------------------------------------------------------------------
    wire w_cdom_w;
    wire [9:0] w_exp_w;
    assign w_cdom_w = w_align_r[10] || w_pzero_r;
    assign w_exp_w = (w_cdom_w ? {2'b0, w_ec_r} : w_top_r) - 10'd1;

    // ------------------------------------------------------------------
    // S3..S5: align the addend while the product completes.
    // ------------------------------------------------------------------
    reg s3_valid_r;
    reg s4_valid_r;
    reg s5_valid_r;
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
            s3_valid_r <= w_valid_r;
            s4_valid_r <= s3_valid_r;
            s5_valid_r <= s4_valid_r;
        end
    end
    always @(posedge clk_i) begin
        s3_meta_r <= {w_meta_r, w_exp_w[8:0]};
        s3_mc_r <= w_mc_r;
        s3_align_r <= w_cdom_w ? 7'd0 : w_align_r[6:0];
        s3_far_r <= !w_cdom_w && |w_align_r[9:7];
        s4_meta_r <= s3_meta_r;
        s4_mc_r <= s3_fine_w;
        s4_align_r <= s3_align_r[6:4];
        // A shift of 80 or more moves every addend bit below the window.
        s4_far_r <= s3_far_r || (s3_align_r[6] && |s3_align_r[5:4]);
        s5_meta_r <= s4_meta_r;
        s5_mc_r <= s4_window_w ^ {77{s4_meta_r[11]}};
        s5_sticky_r <= s4_far_r ? |s4_mc_r : |s4_coarse_w[25:0];
    end

    // S5: P + C, or the magnitude of P - C. A lost addend bit implies P > C, and the
    // difference then rounds toward zero, so the +1 is omitted.
    wire s5_eop_w;
    wire [77:0] s5_sum0_w;
    wire [77:0] s5_sum1_w;
    wire s5_negative_w;
    wire [76:0] s5_mag_w;
    assign s5_eop_w = s5_meta_r[11];
    assign s5_sum0_w = {28'b0, product_w, 2'b0} + {1'b0, s5_mc_r};
    assign s5_sum1_w = {28'b0, product_w, 2'b0} + {1'b0, s5_mc_r} +
        {77'b0, s5_eop_w && !s5_sticky_r};
    assign s5_negative_w = s5_eop_w && !s5_sum1_w[77];
    assign s5_mag_w = s5_negative_w ? ~s5_sum0_w[76:0] : s5_sum1_w[76:0];

    // ------------------------------------------------------------------
    // T1: count leading zeros, limit the shift at the minimum exponent.
    // ------------------------------------------------------------------
    reg t1_valid_r;
    reg t1_sticky_r;
    reg [76:0] t1_value_r;
    reg [META-1:0] t1_meta_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            t1_valid_r <= 1'b0;
        end else begin
            t1_valid_r <= s5_valid_r;
        end
    end
    always @(posedge clk_i) begin
        t1_sticky_r <= s5_sticky_r;
        t1_value_r <= s5_mag_w;
        t1_meta_r <= {s5_meta_r[12] ^ (s5_negative_w && s5_meta_r[10:9] == SP_NONE),
            s5_meta_r[11:0]};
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
    wire [79:0] t1_pad_w;
    wire [4:0] t1_n4_w;
    wire [4:0] t1_n3_w;
    wire [4:0] t1_n2_w;
    wire [4:0] t1_n1_w;
    wire [4:0] t1_n0_w;
    wire [6:0] t1_count_w;
    wire t1_limit_w;
    assign t1_pad_w = {t1_value_r, 3'b0};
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
    // T2: normalize; bits 76..53 hold the significand.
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
        if (!rst_n_i) begin
            t2_valid_r <= 1'b0;
        end else begin
            t2_valid_r <= t1_valid_r;
        end
    end
    always @(posedge clk_i) begin
        t2_zero_r <= !(t1_n4_w[4] || t1_n3_w[4] || t1_n2_w[4] || t1_n1_w[4] || t1_n0_w[4]);
        t2_sticky_r <= t1_sticky_r;
        t2_shift_r <= t1_limit_w ? t1_meta_r[6:0] : t1_count_w;
        t2_value_r <= t1_value_r;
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
    // An exact zero difference is +0 under round-to-nearest-even.
    assign t2_sign_w = !(t2_zero_r && t2_meta_r[11] && t2_meta_r[10:9] == SP_NONE) &&
        t2_meta_r[12];

    // ------------------------------------------------------------------
    // T3: round, pack and select special results.
    // ------------------------------------------------------------------
    reg t3_valid_r;
    reg t3_zero_r;
    reg t3_sign_r;
    reg [1:0] t3_special_r;
    reg [8:0] t3_exp_r;
    reg [31:0] t3_sig_r;
    reg t3_half_r;
    reg t3_sticky_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            t3_valid_r <= 1'b0;
        end else begin
            t3_valid_r <= t2_valid_r;
        end
    end
    always @(posedge clk_i) begin
        t3_zero_r <= t2_zero_r;
        t3_sign_r <= t2_sign_w;
        t3_special_r <= t2_meta_r[10:9];
        t3_exp_r <= t2_meta_r[8:0] - {2'b0, t2_shift_r};
        {t3_sig_r, t3_half_r} <= t2_shift_r[0] ? t2_shift3_w[32:0] : t2_shift3_w[33:1];
        t3_sticky_r <= t2_lost1_w || t2_lost2_w || t2_lost3_w ||
            (!t2_shift_r[0] && t2_shift3_w[0]) || t2_sticky_r;
    end

    wire t3_inc_w;
    wire [32:0] t3_sum_w;
    wire t3_carry_w;
    wire t3_over_w;
    wire [30:0] t3_mag_w;
    // Round to nearest, ties to even: guard bit 7, the rest below it is sticky.
    assign t3_inc_w = t3_sig_r[7] && (t3_sig_r[8] || |t3_sig_r[6:0] || t3_half_r ||
        t3_sticky_r);
    // {exp, 0} + {hidden, fraction} + inc, where the hidden bit completes the exponent.
    assign t3_sum_w = {1'b0, t3_exp_r, 23'b0} + {9'b0, t3_sig_r[31:8]} + {32'b0, t3_inc_w};
    // The exponent field of the sum is t3_exp_r + hidden bit + fraction carry. Deciding
    // the overflow from these keeps it off the carry chain.
    assign t3_carry_w = t3_inc_w && &t3_sig_r[30:8];
    assign t3_over_w = t3_exp_r[8] || (&t3_exp_r[7:2] && (&t3_exp_r[1:0] ||
        (t3_exp_r[1] && (t3_sig_r[31] || t3_carry_w)) ||
        (t3_exp_r[0] && t3_sig_r[31] && t3_carry_w)));
    assign t3_mag_w = t3_special_r == SP_NAN ? 31'h7fc00000 :
        t3_special_r == SP_INF || (!t3_zero_r && t3_over_w) ? 31'h7f800000 :
        t3_zero_r ? 31'b0 : t3_sum_w[30:0];

    reg out_valid_r;
    reg [31:0] out_data_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            out_valid_r <= 1'b0;
        end else begin
            out_valid_r <= t3_valid_r;
        end
    end
    always @(posedge clk_i) begin
        out_data_r <= {t3_sign_r && t3_special_r != SP_NAN, t3_mag_w};
    end
    assign out_valid_o = out_valid_r;
    assign out_data_o = out_data_r;

    wire [3:0] unused_w;
    assign unused_w = {w_exp_w[9], s5_sum0_w[77], t3_sum_w[32:31]};
endmodule
