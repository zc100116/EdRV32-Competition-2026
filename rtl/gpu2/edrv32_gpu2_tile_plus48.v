// File: edrv32_gpu2_tile_plus48.v
// Spec: gpu-v2-spec 2.6.4 (block-float add: align at max(ea,eb)-3 with R, add, N48; a zero
//       operand returns the other unchanged), model tools/gpu/model/v2/setup.py plus().
// Description: a + b for sign/magnitude operands below 2^47 (b normalized or zero; a may be
//              unnormalized). Free-running, four edges.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_plus48 (
    // Clock.
    input wire clk_i,

    // Operands (-1)^sign * mag * 2^exp.
    input wire a_sign_i,
    input wire [46:0] a_mag_i,
    input wire [11:0] a_exp_i,
    input wire b_sign_i,
    input wire [46:0] b_mag_i,
    input wire [11:0] b_exp_i,

    // Sum: normalized, or the nonzero operand unchanged when the other is zero.
    output wire sign_o,
    output wire [46:0] mag_o,
    output wire [11:0] exp_o,
    // Bit length of mag_o (0 for zero, 47 when normalized), ready with the sum.
    output wire [5:0] len_o
);
    // Edge 1: align. The larger exponent shifts left by 3; the other left by 3-d or right by
    // d-3 with rounding half away from zero (nothing survives beyond 48 places). A right
    // shift keeps the floor q and the first dropped bit r; the rounded value is q + r, and r
    // enters the edge-2 adders as a carry. Edge 1 also negates the larger operand for the
    // reverse difference.
    wire a_zero_w;
    wire b_zero_w;
    assign a_zero_w = a_mag_i == 47'd0;
    assign b_zero_w = b_mag_i == 47'd0;
    wire [12:0] diff_w;
    assign diff_w = {a_exp_i[11], a_exp_i} - {b_exp_i[11], b_exp_i};
    wire a_big_w;
    assign a_big_w = !diff_w[12];
    // Both differences in parallel: no negation after the compare.
    wire [12:0] diff_ba_w;
    assign diff_ba_w = {b_exp_i[11], b_exp_i} - {a_exp_i[11], a_exp_i};
    wire [12:0] distance_w;
    assign distance_w = a_big_w ? diff_w : diff_ba_w;
    wire [46:0] small_w;
    assign small_w = a_big_w ? b_mag_i : a_mag_i;
    wire [46:0] big_w;
    assign big_w = a_big_w ? a_mag_i : b_mag_i;
    // First dropped bit of a right shift by j: bit j-1 of the small magnitude.
    wire [47:0] small_drop_w;
    assign small_drop_w = {small_w, 1'b0} >> (distance_w[5:0] - 6'd3);
    reg [49:0] small_q_w;
    reg small_r_w;
    always @(*) begin
        small_r_w = 1'b0;
        if (distance_w <= 13'd3) begin
            small_q_w = {3'b0, small_w} << (2'd3 - distance_w[1:0]);
        end else if (distance_w <= 13'd51) begin
            // Right by j = d-3 in 1..48.
            small_q_w = {3'b0, small_w >> (distance_w[5:0] - 6'd3)};
            small_r_w = small_drop_w[0];
        end else begin
            small_q_w = 50'd0;
        end
    end
    wire [53:0] unused_align_w;
    assign unused_align_w = {distance_w[12:6], small_drop_w[47:1]};
    reg s1_a_big_r;
    reg [49:0] s1_big_r;
    reg [50:0] s1_neg_big_r;
    reg [49:0] s1_q_r;
    reg s1_r_r;
    reg s1_a_sign_r;
    reg s1_b_sign_r;
    reg [11:0] s1_exp_r;
    reg s1_bypass_r;
    reg s1_bypass_sign_r;
    reg [46:0] s1_bypass_mag_r;
    reg [11:0] s1_bypass_exp_r;
    always @(posedge clk_i) begin
        s1_a_big_r <= a_big_w;
        s1_big_r <= {big_w, 3'b0};
        s1_neg_big_r <= {48'd0 - {1'b0, big_w}, 3'b0};
        s1_q_r <= small_q_w;
        s1_r_r <= small_r_w;
        s1_a_sign_r <= a_sign_i;
        s1_b_sign_r <= b_sign_i;
        s1_exp_r <= (a_big_w ? a_exp_i : b_exp_i) - 12'd3;
        s1_bypass_r <= a_zero_w || b_zero_w;
        s1_bypass_sign_r <= b_zero_w ? a_sign_i : b_sign_i;
        s1_bypass_mag_r <= b_zero_w ? a_mag_i : b_mag_i;
        s1_bypass_exp_r <= b_zero_w ? a_exp_i : b_exp_i;
    end

    // Edge 2: the signed sum as sign/magnitude, small value v = q + r. Forward adder:
    // big + v (equal signs) or big - v = big + ~q + !r; reverse adder: v - big. The operand
    // order a, b decides which difference is a - b, as in the model.
    wire sub_w;
    assign sub_w = s1_a_sign_r != s1_b_sign_r;
    wire [50:0] sum_w;
    assign sum_w = {1'b0, s1_big_r} + ({1'b0, s1_q_r} ^ {51{sub_w}}) +
        {50'b0, sub_w ^ s1_r_r};
    wire [50:0] back_w;
    assign back_w = {1'b0, s1_q_r} + s1_neg_big_r + {50'b0, s1_r_r};
    wire borrow_w;
    assign borrow_w = sub_w && (s1_a_big_r ? sum_w[50] : back_w[50]);
    wire forward_w;
    assign forward_w = s1_a_big_r ^ borrow_w;
    reg s2_sign_r;
    reg [50:0] s2_mag_r;
    reg [11:0] s2_exp_r;
    reg s2_bypass_r;
    reg s2_bypass_sign_r;
    reg [46:0] s2_bypass_mag_r;
    reg [11:0] s2_bypass_exp_r;
    always @(posedge clk_i) begin
        s2_sign_r <= borrow_w ? s1_b_sign_r : s1_a_sign_r;
        s2_mag_r <= !sub_w ? sum_w : {1'b0, forward_w ? sum_w[49:0] : back_w[49:0]};
        s2_exp_r <= s1_exp_r;
        s2_bypass_r <= s1_bypass_r;
        s2_bypass_sign_r <= s1_bypass_sign_r;
        s2_bypass_mag_r <= s1_bypass_mag_r;
        s2_bypass_exp_r <= s1_bypass_exp_r;
    end

    // Edges 3-4: N48, with the bypass travelling beside it.
    wire norm_sign_w;
    wire [46:0] norm_mag_w;
    wire [11:0] norm_exp_w;
    edrv32_gpu2_tile_norm48 u_norm (
        .clk_i(clk_i),
        .sign_i(s2_sign_r),
        .mag_i({30'b0, s2_mag_r}),
        .exp_i(s2_exp_r),
        .sign_o(norm_sign_w),
        .mag_o(norm_mag_w),
        .exp_o(norm_exp_w)
    );
    // The bypass select, sign and exponent feed the caller's exponent logic directly, so
    // their delay chains stay in flip-flops (a LUT shift register has a slow output).
    (* syn_srlstyle = "registers" *) reg [1:0] bypass_r;
    (* syn_srlstyle = "registers" *) reg [1:0] bypass_sign_r;
    reg [46:0] bypass_mag_r [0:1];
    (* syn_srlstyle = "registers" *) reg [11:0] bypass_exp_r [0:1];
    // Lengths: the bypass operand may be unnormalized; a normalized sum has 47 bits.
    wire bypass_nonzero_w;
    wire [6:0] bypass_index_w;
    edrv32_gpu2_tile_msb u_msb (
        .value_i({81'b0, s2_bypass_mag_r}),
        .nonzero_o(bypass_nonzero_w),
        .index_o(bypass_index_w)
    );
    wire [5:0] bypass_len_w;
    assign bypass_len_w = bypass_nonzero_w ? bypass_index_w[5:0] + 6'd1 : 6'd0;
    wire unused_bypass_index_w;
    assign unused_bypass_index_w = bypass_index_w[6];
    reg [5:0] bypass_len_r [0:1];
    reg [1:0] norm_zero_r;
    always @(posedge clk_i) begin
        bypass_len_r[0] <= bypass_len_w;
        bypass_len_r[1] <= bypass_len_r[0];
        norm_zero_r <= {norm_zero_r[0], s2_mag_r == 51'd0};
    end
    always @(posedge clk_i) begin
        bypass_r <= {bypass_r[0], s2_bypass_r};
        bypass_sign_r <= {bypass_sign_r[0], s2_bypass_sign_r};
        bypass_mag_r[0] <= s2_bypass_mag_r;
        bypass_mag_r[1] <= bypass_mag_r[0];
        bypass_exp_r[0] <= s2_bypass_exp_r;
        bypass_exp_r[1] <= bypass_exp_r[0];
    end
    assign sign_o = bypass_r[1] ? bypass_sign_r[1] : norm_sign_w;
    assign mag_o = bypass_r[1] ? bypass_mag_r[1] : norm_mag_w;
    assign exp_o = bypass_r[1] ? bypass_exp_r[1] : norm_exp_w;
    assign len_o = bypass_r[1] ? bypass_len_r[1] : (norm_zero_r[1] ? 6'd0 : 6'd47);
endmodule
