// File: edrv32_gpu2_fp32_add.v
// Spec: gpu-v2-spec 2.4, staged DP3/DP4.
// Description: Four-edge independent FP32 RNE adder; no multiplier or fused dot.
// Clock domain: clk_gpu. Free-running data; caller owns validity.
module edrv32_gpu2_fp32_add (
    // Clock and operands.
    input wire clk_i,
    input wire [31:0] a_i,
    input wire [31:0] b_i,

    // Rounded result, including gradual underflow and IEEE development specials.
    output wire [31:0] rounded_o,
    output reg [31:0] result_o
);
    wire a_big_w;
    wire [31:0] big_w;
    wire [30:0] small_w;
    wire [7:0] big_exp_w;
    wire [7:0] a_exp_w;
    wire [7:0] b_exp_w;
    wire [7:0] a_delta_w;
    wire [7:0] b_delta_w;
    wire [4:0] a_shift_w;
    wire [4:0] b_shift_w;
    wire [4:0] shift_w;
    (* keep = "true" *) wire [8:0] raw_exponent_delta_w;
    wire [26:0] small_mantissa_w;
    assign a_big_w = a_i[30:0] >= b_i[30:0];
    assign big_w = a_big_w ? a_i : b_i;
    assign small_w = a_big_w ? b_i[30:0] : a_i[30:0];
    // Normalize and subtract both ways before the magnitude comparison selects.
    assign a_exp_w = a_i[30:23] == 0 ? 8'd1 : a_i[30:23];
    assign b_exp_w = b_i[30:23] == 0 ? 8'd1 : b_i[30:23];
    assign a_delta_w = a_exp_w - b_exp_w;
    assign b_delta_w = b_exp_w - a_exp_w;
    assign a_shift_w = a_delta_w > 8'd27 ? 5'd27 : a_delta_w[4:0];
    assign b_shift_w = b_delta_w > 8'd27 ? 5'd27 : b_delta_w[4:0];
    assign shift_w = a_big_w ? a_shift_w : b_shift_w;
    assign raw_exponent_delta_w = {1'b0, a_i[30:23]} - {1'b0, b_i[30:23]};
    assign big_exp_w = a_big_w ? a_exp_w : b_exp_w;
    assign small_mantissa_w = {|small_w[30:23], small_w[22:0], 3'b0};
    reg [26:0] s1_big_r;
    reg [26:0] s1_small_r;
    (* keep = "true", syn_preserve = 1 *) reg [19:0] s1_shift_r;
    reg s1_near_r;
    reg s1_opposite_r;
    reg s1_sign_r;
    reg [7:0] s1_exp_r;
    reg s1_special_r;
    reg [31:0] s1_special_data_r;
    wire nan_w;
    assign nan_w = a_i[30:0] > 31'h7f800000 || b_i[30:0] > 31'h7f800000
        || (a_i[30:0] == 31'h7f800000 && b_i[30:0] == 31'h7f800000
            && a_i[31] != b_i[31]);
    always @(posedge clk_i) begin
        s1_big_r <= {|big_w[30:23], big_w[22:0], 3'b0};
        s1_small_r <= small_mantissa_w;
        s1_shift_r <= {4{shift_w}};
        s1_near_r <= raw_exponent_delta_w == 9'd0 || raw_exponent_delta_w == 9'd1
            || raw_exponent_delta_w == 9'h1ff
            || (a_i[30:23] == 0 && b_i[30:23] == 2)
            || (b_i[30:23] == 0 && a_i[30:23] == 2);
        s1_opposite_r <= a_i[31] != b_i[31];
        s1_sign_r <= big_w[31];
        s1_exp_r <= big_exp_w;
        s1_special_r <= nan_w || (&a_i[30:23]) || (&b_i[30:23]);
        s1_special_data_r <= nan_w ? 32'h7fc00000 : big_w;
    end
    reg [27:0] s2_sum_r;
    reg [6:0] s2_lz_r;
    reg [7:0] s2_exp_r;
    reg s2_sign_r;
    reg s2_opposite_r;
    reg s2_special_r;
    reg [31:0] s2_special_data_r;
    wire [26:0] aligned_w;
    wire [26:0] aligned_stage_w [0:5] /* verilator split_var */;
    assign aligned_stage_w[0] = s1_small_r;
    genvar stage;
    genvar bit_idx;
    generate
        for (stage = 0; stage < 5; stage = stage+1) begin : g_align
            localparam STEP = 1 << stage;
            for (bit_idx = 0; bit_idx < 27; bit_idx = bit_idx+1) begin : g_bit
                localparam CONTROL = (bit_idx/7)*5 + stage;
                if (bit_idx == 0) begin : g_jam
                    assign aligned_stage_w[stage+1][bit_idx] = s1_shift_r[CONTROL]
                        ? (|aligned_stage_w[stage][STEP:0]) : aligned_stage_w[stage][0];
                end else if (bit_idx+STEP < 27) begin : g_data
                    assign aligned_stage_w[stage+1][bit_idx] = s1_shift_r[CONTROL]
                        ? aligned_stage_w[stage][bit_idx+STEP] : aligned_stage_w[stage][bit_idx];
                end else begin : g_zero
                    assign aligned_stage_w[stage+1][bit_idx] = !s1_shift_r[CONTROL]
                        && aligned_stage_w[stage][bit_idx];
                end
            end
        end
    endgenerate
    assign aligned_w = aligned_stage_w[5];
    wire [27:0] sum_w;
    wire [26:0] near_aligned_w;
    wire [27:0] near_sum_w;
    wire [6:0] sum_lz_w;
    wire [6:0] near_lz_w;
    assign sum_w = {1'b0, s1_big_r}
        + ({1'b0, aligned_w} ^ {28{s1_opposite_r}}) + {27'b0, s1_opposite_r};
    // Cancellation beyond one bit is possible only for exponent gaps zero/one.
    // Its parallel sum therefore needs one alignment mux, independent of the
    // full barrel. Far sums have a leading one in one of their top three bits.
    assign near_aligned_w = s1_shift_r[0]
        ? {1'b0, s1_small_r[26:2], (|s1_small_r[1:0])} : s1_small_r;
    assign near_sum_w = {1'b0, s1_big_r}
        + ({1'b0, near_aligned_w} ^ {28{s1_opposite_r}}) + {27'b0, s1_opposite_r};
    function [2:0] leading_zero8;
        input [7:0] value_i;
        begin
            leading_zero8 = 3'd0;
            casez (value_i)
                8'b1???????: leading_zero8 = 3'd0;
                8'b01??????: leading_zero8 = 3'd1;
                8'b001?????: leading_zero8 = 3'd2;
                8'b0001????: leading_zero8 = 3'd3;
                8'b00001???: leading_zero8 = 3'd4;
                8'b000001??: leading_zero8 = 3'd5;
                8'b0000001?: leading_zero8 = 3'd6;
                8'b00000001: leading_zero8 = 3'd7;
                default: leading_zero8 = 3'd0;
            endcase
        end
    endfunction
    wire [31:0] near_padded_w;
    (* keep = "true" *) wire [3:0] near_group_hit_w;
    (* keep = "true" *) wire [11:0] near_group_count_w;
    (* keep = "true" *) wire [1:0] near_group_w;
    reg [2:0] near_low_count_w;
    assign near_padded_w = {near_sum_w, 4'b0};
    genvar group;
    generate
        for (group = 0; group < 4; group = group+1) begin : g_near_count
            assign near_group_hit_w[group] = |near_padded_w[24-group*8 +: 8];
            assign near_group_count_w[group*3 +: 3]
                = leading_zero8(near_padded_w[24-group*8 +: 8]);
        end
    endgenerate
    assign near_group_w[1] = !near_group_hit_w[0] && !near_group_hit_w[1]
        && (near_group_hit_w[2] || near_group_hit_w[3]);
    assign near_group_w[0] = !near_group_hit_w[0]
        && (near_group_hit_w[1] || (!near_group_hit_w[2] && near_group_hit_w[3]));
    always @(*) begin
        near_low_count_w = near_group_count_w[2:0];
        case (near_group_w)
            2'd0: near_low_count_w = near_group_count_w[2:0];
            2'd1: near_low_count_w = near_group_count_w[5:3];
            2'd2: near_low_count_w = near_group_count_w[8:6];
            2'd3: near_low_count_w = near_group_count_w[11:9];
            default: near_low_count_w = near_group_count_w[2:0];
        endcase
    end
    // CLZ of the padded word: 0..27 for a nonzero sum, 32 for zero.
    // The existing zero flag owns zero-result sign/packing independently.
    assign near_lz_w = {1'b0, !(|near_group_hit_w), near_group_w, near_low_count_w};
    assign sum_lz_w[6:2] = {5{s1_near_r}} & near_lz_w[6:2];
    assign sum_lz_w[1] = (s1_near_r && near_lz_w[1])
        || (!s1_near_r && !sum_w[27] && !sum_w[26]);
    assign sum_lz_w[0] = (s1_near_r && near_lz_w[0])
        || (!s1_near_r && !sum_w[27] && sum_w[26]);
    // E2 captures the exact sum and its normalization count in parallel.
    always @(posedge clk_i) begin
        s2_sum_r <= sum_w;
        s2_lz_r <= sum_lz_w;
        s2_exp_r <= s1_exp_r;
        s2_sign_r <= s1_sign_r;
        s2_opposite_r <= s1_opposite_r;
        s2_special_r <= s1_special_r;
        s2_special_data_r <= s1_special_data_r;
    end
    wire [4:0] s3_shift_w;
    wire [27:0] s3_shifted_w;
    reg [27:0] s3_partial_r;
    reg [7:0] s3_exp_r;
    reg s3_overflow_r;
    reg s3_exp_max_r;
    reg s3_sign_r;
    reg s3_zero_r;
    reg s3_opposite_r;
    reg s3_special_r;
    reg [31:0] s3_special_data_r;
    wire [24:0] s3_rounded_w;
    wire [8:0] normalized_exp_w;
    wire [7:0] s3_rounded_exp_w;
    assign normalized_exp_w = {1'b0, s2_exp_r} + 9'd1 - {4'b0, s3_shift_w};
    assign s3_shift_w = {1'b0, s2_lz_r} > s2_exp_r ? s2_exp_r[4:0] : s2_lz_r[4:0];
    // E3 completes normalization and exponent classification; E4 only rounds/packs.
    always @(posedge clk_i) begin
        s3_partial_r <= s2_sum_r << s3_shift_w;
        s3_exp_r <= normalized_exp_w[7:0];
        s3_overflow_r <= normalized_exp_w >= 9'd255;
        s3_exp_max_r <= normalized_exp_w == 9'd254;
        s3_sign_r <= s2_sign_r;
        s3_zero_r <= !(|s2_sum_r);
        s3_opposite_r <= s2_opposite_r;
        s3_special_r <= s2_special_r;
        s3_special_data_r <= s2_special_data_r;
    end
    assign s3_shifted_w = s3_partial_r;
    assign s3_rounded_w = {1'b0, s3_shifted_w[27:4]}
        + {24'b0, s3_shifted_w[3] && (s3_shifted_w[4] || (|s3_shifted_w[2:0]))};
    assign s3_rounded_exp_w = s3_exp_r + {7'b0, s3_rounded_w[24]};
    assign rounded_o = s3_special_r ? s3_special_data_r
            : s3_zero_r ? {s3_sign_r && !s3_opposite_r, 31'b0}
            : s3_overflow_r || (s3_exp_max_r && s3_rounded_w[24])
                ? {s3_sign_r, 8'hff, 23'b0}
            : {s3_sign_r, s3_rounded_w[23] || s3_rounded_w[24]
                ? s3_rounded_exp_w[7:0] : 8'b0,
                s3_rounded_w[24] ? s3_rounded_w[23:1] : s3_rounded_w[22:0]};
    always @(posedge clk_i) begin
        result_o <= rounded_o;
    end
endmodule
