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
    // d-3 with rounding half away from zero (nothing survives beyond 48 places). The right
    // shift keeps one extra bit; its rounding increment is done at edge 2.
    wire a_zero_w;
    wire b_zero_w;
    assign a_zero_w = a_mag_i == 47'd0;
    assign b_zero_w = b_mag_i == 47'd0;
    wire [12:0] diff_w;
    assign diff_w = {a_exp_i[11], a_exp_i} - {b_exp_i[11], b_exp_i};
    wire a_big_w;
    assign a_big_w = !diff_w[12];
    wire [12:0] distance_w;
    assign distance_w = a_big_w ? diff_w : (13'd0 - diff_w);
    wire [46:0] small_w;
    assign small_w = a_big_w ? b_mag_i : a_mag_i;
    // small_raw: the aligned value (left shift), or floor(m*2^(1-j)) for a right shift by
    // j = d-3 in 1..48 (round: the value becomes (raw + 1) >> 1).
    reg [49:0] small_raw_w;
    reg small_round_w;
    always @(*) begin
        small_round_w = 1'b0;
        if (distance_w <= 13'd3) begin
            small_raw_w = {3'b0, small_w} << (2'd3 - distance_w[1:0]);
        end else if (distance_w <= 13'd51) begin
            small_round_w = 1'b1;
            small_raw_w = {1'b0, ({2'b0, small_w} << 1) >> (distance_w[5:0] - 6'd3)};
        end else begin
            small_raw_w = 50'd0;
        end
    end
    wire [6:0] unused_align_w;
    assign unused_align_w = distance_w[12:6];
    reg s1_a_big_r;
    reg [49:0] s1_big_r;
    reg [49:0] s1_small_r;
    reg s1_round_r;
    reg s1_a_sign_r;
    reg s1_b_sign_r;
    reg [11:0] s1_exp_r;
    reg s1_bypass_r;
    reg s1_bypass_sign_r;
    reg [46:0] s1_bypass_mag_r;
    reg [11:0] s1_bypass_exp_r;
    always @(posedge clk_i) begin
        s1_a_big_r <= a_big_w;
        s1_big_r <= a_big_w ? {a_mag_i, 3'b0} : {b_mag_i, 3'b0};
        s1_small_r <= small_raw_w;
        s1_round_r <= small_round_w;
        s1_a_sign_r <= a_sign_i;
        s1_b_sign_r <= b_sign_i;
        s1_exp_r <= (a_big_w ? a_exp_i : b_exp_i) - 12'd3;
        s1_bypass_r <= a_zero_w || b_zero_w;
        s1_bypass_sign_r <= b_zero_w ? a_sign_i : b_sign_i;
        s1_bypass_mag_r <= b_zero_w ? a_mag_i : b_mag_i;
        s1_bypass_exp_r <= b_zero_w ? a_exp_i : b_exp_i;
    end

    // Edge 2: rounding of the right-shifted operand, then the signed sum as sign/magnitude.
    // One adder gives a+b or a-b; when a-b borrows, the magnitude is b-a.
    wire [49:0] small_inc_w;
    assign small_inc_w = s1_small_r + 50'd1;
    wire [49:0] small_value_w;
    assign small_value_w = s1_round_r ? {1'b0, small_inc_w[49:1]} : s1_small_r;
    wire unused_inc_w;
    assign unused_inc_w = small_inc_w[0];
    wire [49:0] s1_a_r;
    wire [49:0] s1_b_r;
    assign s1_a_r = s1_a_big_r ? s1_big_r : small_value_w;
    assign s1_b_r = s1_a_big_r ? small_value_w : s1_big_r;
    wire sub_w;
    assign sub_w = s1_a_sign_r != s1_b_sign_r;
    wire [50:0] sum_w;
    assign sum_w = {1'b0, s1_a_r} + ({1'b0, s1_b_r} ^ {51{sub_w}}) + {50'b0, sub_w};
    wire [49:0] back_w;
    assign back_w = s1_b_r - s1_a_r;
    wire borrow_w;
    assign borrow_w = sub_w && sum_w[50];
    reg s2_sign_r;
    reg [50:0] s2_mag_r;
    reg [11:0] s2_exp_r;
    reg s2_bypass_r;
    reg s2_bypass_sign_r;
    reg [46:0] s2_bypass_mag_r;
    reg [11:0] s2_bypass_exp_r;
    always @(posedge clk_i) begin
        s2_sign_r <= borrow_w ? s1_b_sign_r : s1_a_sign_r;
        s2_mag_r <= borrow_w ? {1'b0, back_w} : (sub_w ? {1'b0, sum_w[49:0]} : sum_w);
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
    reg [5:0] bypass_len_w;
    integer b;
    always @(*) begin
        bypass_len_w = 6'd0;
        for (b = 0; b < 47; b = b + 1) begin
            if (s2_bypass_mag_r[b]) bypass_len_w = b[5:0] + 6'd1;
        end
    end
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
