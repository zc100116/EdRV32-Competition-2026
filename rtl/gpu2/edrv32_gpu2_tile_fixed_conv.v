// File: edrv32_gpu2_tile_fixed_conv.v
// Spec: gpu-v2-spec 2.6.11 (P = R(X*M*2^(e+16)) modulo 2^W), model setup.fixed_plane().
// Description: One signed62 plane field to Q16 fixed point for output scale M: 255 (RGBA),
//              4096 (fog), 65535 (D16), 2^24-1 (D24). Returns the low 42 bits; callers keep
//              their W. Free-running, three edges.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fixed_conv (
    // Clock.
    input wire clk_i,

    // Field X (signed62), plane exponent e (signed10), scale select 0 255, 1 4096,
    // 2 65535, 3 2^24-1.
    input wire [61:0] value_i,
    input wire [9:0] exp_i,
    input wire [1:0] scale_i,

    output wire [41:0] fixed_o
);
    // Edge 1: Y = X*M (signed87) and the net left shift n+1 = e+17, clamped to [-88, 44].
    wire [86:0] value_w;
    assign value_w = {{25{value_i[61]}}, value_i};
    // M = 2^k - 1 (k = 8, 16, 24) or 2^12: one subtractor after the shift select.
    reg [86:0] shifted_w;
    always @(*) begin
        case (scale_i)
            2'd0: shifted_w = value_w << 8;
            2'd1: shifted_w = value_w << 12;
            2'd2: shifted_w = value_w << 16;
            default: shifted_w = value_w << 24;
        endcase
    end
    wire [86:0] scaled_w;
    assign scaled_w = shifted_w - ((scale_i == 2'd1) ? 87'd0 : value_w);
    wire [11:0] shift_w;
    assign shift_w = {{2{exp_i[9]}}, exp_i} + 12'd17;
    // The right-shift amount -shift is formed here from the exponent in parallel
    // (-(e+17) = ~e - 16), so edge 2 starts its mask from a register.
    wire [7:0] neg_shift_w;
    assign neg_shift_w = ~exp_i[7:0] + 8'hf0;
    reg [86:0] s1_scaled_r;
    reg [7:0] s1_shift_r;
    reg [6:0] s1_right_r;
    always @(posedge clk_i) begin
        s1_scaled_r <= scaled_w;
        if (!shift_w[11] && shift_w > 12'd44) begin
            s1_shift_r <= 8'd44;
            s1_right_r <= 7'h54;
        end else if (shift_w[11] && shift_w < 12'hfa8) begin
            s1_shift_r <= 8'ha8;
            s1_right_r <= 7'h58;
        end else begin
            s1_shift_r <= shift_w[7:0];
            s1_right_r <= neg_shift_w[6:0];
        end
    end

    // Edge 2: q = floor(Y*2^(n+1)) low 43 bits; t = Y negative with the right-shifted bits
    // all zero (an exact tie must round away from zero).
    wire [86:0] left_w;
    assign left_w = s1_scaled_r << s1_shift_r[5:0];
    wire [86:0] arith_w;
    assign arith_w = $signed(s1_scaled_r) >>> s1_right_r;
    wire [86:0] below_w;
    assign below_w = s1_scaled_r & ~({87{1'b1}} << s1_right_r);
    reg [42:0] s2_q_r;
    reg s2_tie_r;
    always @(posedge clk_i) begin
        // n+1 <= 0 is a rounded right shift (r = -n >= 1); n+1 = 0 shifts by nothing but a
        // negative Y still needs the tie correction.
        if (!s1_shift_r[7] && s1_shift_r != 8'd0) begin
            s2_q_r <= left_w[42:0];
            s2_tie_r <= 1'b0;
        end else begin
            s2_q_r <= arith_w[42:0];
            s2_tie_r <= s1_scaled_r[86] && below_w == 87'd0;
        end
    end
    wire [88:0] unused_shift_w;
    assign unused_shift_w = {neg_shift_w[7], left_w[86:43], arith_w[86:43]};

    // Edge 3: P = (q + 1 - t) >> 1.
    reg [41:0] fixed_r;
    wire [42:0] sum_w;
    assign sum_w = s2_q_r + {42'b0, !s2_tie_r};
    always @(posedge clk_i) begin
        fixed_r <= sum_w[42:1];
    end
    wire unused_sum_w;
    assign unused_sum_w = sum_w[0];
    assign fixed_o = fixed_r;
endmodule
