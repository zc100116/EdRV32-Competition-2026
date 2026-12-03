// File: edrv32_gpu2_tile_lod_delta.v
// Spec: gpu-v2-spec 2.6.9-10 (aligned subtraction with max(e)-3, zero rules, N18),
//       model tools/gpu/model/v2/persp.py subtract().
// Description: |a - b| of two N18 values as N18 magnitude and exponent. A zero operand returns
//              the other operand unchanged. Free-running, three edges.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_lod_delta (
    // Clock.
    input wire clk_i,

    // Operands: magnitude 0 or in [2^17, 2^18), sign, exponent signed13.
    input wire a_sign_i,
    input wire [17:0] a_mag_i,
    input wire [12:0] a_exp_i,
    input wire b_sign_i,
    input wire [17:0] b_mag_i,
    input wire [12:0] b_exp_i,

    // |a - b|: magnitude 0 or in [2^17, 2^18), exponent signed13.
    output wire [17:0] mag_o,
    output wire [12:0] exp_o
);
    // Edge 1: align at e = max(ea, eb) - 3; the larger-exponent operand is shifted left by
    // three, the other left by 3-d (d <= 3) or right by d-3 with rounding (model shift()).
    wire a_zero_w;
    wire b_zero_w;
    assign a_zero_w = a_mag_i == 18'd0;
    assign b_zero_w = b_mag_i == 18'd0;
    wire [13:0] diff_w;
    assign diff_w = {a_exp_i[12], a_exp_i} - {b_exp_i[12], b_exp_i};
    wire a_big_w;
    assign a_big_w = !diff_w[13];
    // Both differences in parallel: no negation after the compare.
    wire [13:0] diff_ba_w;
    assign diff_ba_w = {b_exp_i[12], b_exp_i} - {a_exp_i[12], a_exp_i};
    wire [13:0] distance_w;
    assign distance_w = a_big_w ? diff_w : diff_ba_w;
    wire [17:0] small_w;
    assign small_w = a_big_w ? b_mag_i : a_mag_i;
    reg [20:0] small_aligned_w;
    reg [19:0] small_round_w;
    always @(*) begin
        small_round_w = 20'd0;
        if (distance_w <= 14'd3) begin
            small_aligned_w = {3'b0, small_w} << (2'd3 - distance_w[1:0]);
        end else if (distance_w <= 14'd21) begin
            // Right by j = d-3 in 1..18: floor(m*2^(1-j)) + 1, then >> 1.
            small_round_w = ({2'b0, small_w} << 1 >> (distance_w[4:0] - 5'd3)) + 20'd1;
            small_aligned_w = {2'b0, small_round_w[19:1]};
        end else begin
            small_aligned_w = 21'd0;
        end
    end
    reg [20:0] s1_a_r;
    reg [20:0] s1_b_r;
    reg s1_subtract_r;
    reg [12:0] s1_exp_r;
    reg s1_bypass_r;
    reg [17:0] s1_bypass_mag_r;
    reg [12:0] s1_bypass_exp_r;
    always @(posedge clk_i) begin
        s1_a_r <= a_big_w ? {a_mag_i, 3'b0} : small_aligned_w;
        s1_b_r <= a_big_w ? small_aligned_w : {b_mag_i, 3'b0};
        s1_subtract_r <= a_sign_i == b_sign_i;
        s1_exp_r <= (a_big_w ? a_exp_i : b_exp_i) - 13'd3;
        s1_bypass_r <= a_zero_w || b_zero_w;
        s1_bypass_mag_r <= b_zero_w ? a_mag_i : b_mag_i;
        s1_bypass_exp_r <= b_zero_w ? a_exp_i : b_exp_i;
    end
    // Rounding bit 0 is dropped by the >> 1; distances beyond 21 only matter via the zero.
    wire [9:0] unused_align_w;
    assign unused_align_w = {small_round_w[0], distance_w[13:5]};

    // Edge 2: |a - b| on magnitudes (equal signs subtract, different signs add).
    reg [21:0] s2_raw_r;
    reg [12:0] s2_exp_r;
    reg s2_bypass_r;
    reg [17:0] s2_bypass_mag_r;
    reg [12:0] s2_bypass_exp_r;
    always @(posedge clk_i) begin
        if (!s1_subtract_r) begin
            s2_raw_r <= {1'b0, s1_a_r} + {1'b0, s1_b_r};
        end else if (s1_a_r >= s1_b_r) begin
            s2_raw_r <= {1'b0, s1_a_r - s1_b_r};
        end else begin
            s2_raw_r <= {1'b0, s1_b_r - s1_a_r};
        end
        s2_exp_r <= s1_exp_r;
        s2_bypass_r <= s1_bypass_r;
        s2_bypass_mag_r <= s1_bypass_mag_r;
        s2_bypass_exp_r <= s1_bypass_exp_r;
    end

    // Edge 3: N18 of the raw magnitude (at most 22 bits).
    // Most significant one (tree), L = index+1.
    wire nonzero_w;
    wire [6:0] index_w;
    edrv32_gpu2_tile_msb u_msb (
        .value_i({106'b0, s2_raw_r}),
        .nonzero_o(nonzero_w),
        .index_o(index_w)
    );
    // Window with the leading one at bit 18: floor(raw*2^(19-L)).
    wire [40:0] window_w;
    assign window_w = {1'b0, s2_raw_r, 18'b0} >> index_w[4:0];
    wire [17:0] rounded_w;
    assign rounded_w = window_w[18:1] + {17'b0, window_w[0]};
    wire [23:0] unused_window_w;
    assign unused_window_w = {window_w[40:19], index_w[6:5]};
    // The rounding carries out only when the 19 bits from the leading one are all ones
    // (a shorter value has a zero rounding bit); found from the raw bits, beside the shift.
    wire overflow_w;
    assign overflow_w = (s2_raw_r[21] && &s2_raw_r[20:3]) ||
        (s2_raw_r[21:20] == 2'b01 && &s2_raw_r[19:2]) ||
        (s2_raw_r[21:19] == 3'b001 && &s2_raw_r[18:1]) ||
        (s2_raw_r[21:18] == 4'b0001 && &s2_raw_r[17:0]);
    reg [17:0] mag_r;
    reg [12:0] exp_r;
    always @(posedge clk_i) begin
        if (s2_bypass_r) begin
            mag_r <= s2_bypass_mag_r;
            exp_r <= s2_bypass_exp_r;
        end else if (!nonzero_w) begin
            mag_r <= 18'd0;
            exp_r <= 13'd0;
        end else if (overflow_w) begin
            mag_r <= 18'h20000;
            exp_r <= s2_exp_r + {8'b0, index_w[4:0]} - 13'd16;
        end else begin
            mag_r <= rounded_w[17:0];
            exp_r <= s2_exp_r + {8'b0, index_w[4:0]} - 13'd17;
        end
    end
    assign mag_o = mag_r;
    assign exp_o = exp_r;
endmodule
