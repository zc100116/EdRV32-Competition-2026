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
    wire exponent_a_big_w;
    wire [31:0] big_w;
    wire [7:0] big_exp_w;
    wire [7:0] a_exp_w;
    wire [7:0] b_exp_w;
    (* keep = "true" *) wire [7:0] a_delta_w;
    (* keep = "true" *) wire [7:0] b_delta_w;
    wire a_correction_w;
    wire b_correction_w;
    wire [1:0] a_low_shift_w;
    wire [1:0] b_low_shift_w;
    wire [2:0] a_distance_w;
    wire [2:0] b_distance_w;
    wire [2:0] a_shift_w;
    wire [2:0] b_shift_w;
    wire [2:0] shift_w;
    (* keep = "true" *) wire [26:0] a_pre_aligned_w;
    (* keep = "true" *) wire [26:0] b_pre_aligned_w;
    (* keep = "true" *) wire [8:0] raw_exponent_delta_w;
    wire [26:0] small_mantissa_w;
    assign a_big_w = a_i[30:0] >= b_i[30:0];
    // Equal exponents select the same exponent irrespective of the fractions.
    // Keep exponent routing off the longer full-magnitude ordering path.
    assign exponent_a_big_w = a_i[30:23] >= b_i[30:23];
    assign big_w = a_big_w ? a_i : b_i;
    // Normalize and subtract both ways before the magnitude comparison selects.
    assign a_exp_w = a_i[30:23] == 0 ? 8'd1 : a_i[30:23];
    assign b_exp_w = b_i[30:23] == 0 ? 8'd1 : b_i[30:23];
    // Raw exponent subtraction runs beside zero classification. Only the
    // selected larger exponent can need a one-bit subnormal correction.
    assign a_delta_w = a_i[30:23] - b_i[30:23];
    assign b_delta_w = b_i[30:23] - a_i[30:23];
    assign a_correction_w = b_i[30:23] == 0 && a_i[30:23] != 0;
    assign b_correction_w = a_i[30:23] == 0 && b_i[30:23] != 0;
    assign a_low_shift_w = a_delta_w[1:0] - {1'b0, a_correction_w};
    assign b_low_shift_w = b_delta_w[1:0] - {1'b0, b_correction_w};
    assign a_distance_w = a_delta_w[4:2]
        - {2'b0, a_correction_w && a_delta_w[1:0] == 0};
    assign b_distance_w = b_delta_w[4:2]
        - {2'b0, b_correction_w && b_delta_w[1:0] == 0};
    // Large gaps use a high shift of 28; every original mantissa bit then
    // contributes only to jam, irrespective of the speculative low shift.
    assign a_shift_w = a_delta_w > 8'd28 || (a_delta_w == 28 && !a_correction_w)
        ? 3'd7 : a_distance_w;
    assign b_shift_w = b_delta_w > 8'd28 || (b_delta_w == 28 && !b_correction_w)
        ? 3'd7 : b_distance_w;
    // Both low shifts run before magnitude selection. The three appended zero
    // bits mean that shifting by 0..3 loses no bits and needs no sticky logic.
    assign a_pre_aligned_w = {|b_i[30:23], b_i[22:0], 3'b0} >> a_low_shift_w;
    assign b_pre_aligned_w = {|a_i[30:23], a_i[22:0], 3'b0} >> b_low_shift_w;
    // Fraction ordering cannot affect the distance when exponents are equal.
    assign shift_w = exponent_a_big_w ? a_shift_w : b_shift_w;
    assign raw_exponent_delta_w = {1'b0, a_i[30:23]} - {1'b0, b_i[30:23]};
    assign big_exp_w = exponent_a_big_w ? a_exp_w : b_exp_w;
    assign small_mantissa_w = a_big_w ? a_pre_aligned_w : b_pre_aligned_w;
    reg [26:0] s1_big_r;
    reg [26:0] s1_small_r;
    (* keep = "true", syn_preserve = 1 *) reg [11:0] s1_shift_r;
    reg s1_near_r;
    reg s1_opposite_r;
    reg s1_sign_r;
    reg [7:0] s1_exp_r;
    reg [26:0] s1_cap_mask_r;
    wire [26:0] cap_mask_w;
    reg s1_special_r;
    reg [31:0] s1_special_data_r;
    wire nan_w;
    assign nan_w = a_i[30:0] > 31'h7f800000 || b_i[30:0] > 31'h7f800000
        || (a_i[30:0] == 31'h7f800000 && b_i[30:0] == 31'h7f800000
            && a_i[31] != b_i[31]);
    always @(posedge clk_i) begin
        s1_big_r <= {(|{a_i[30:23], b_i[30:23]}), big_w[22:0], 3'b0};
        s1_small_r <= small_mantissa_w;
        s1_shift_r <= {4{shift_w}};
        s1_near_r <= raw_exponent_delta_w == 9'd0 || raw_exponent_delta_w == 9'd1
            || raw_exponent_delta_w == 9'h1ff
            || (a_i[30:23] == 0 && b_i[30:23] == 2)
            || (b_i[30:23] == 0 && a_i[30:23] == 2);
        s1_opposite_r <= a_i[31] != b_i[31];
        s1_sign_r <= big_w[31];
        s1_exp_r <= big_exp_w;
        s1_cap_mask_r <= cap_mask_w;
        s1_special_r <= nan_w || (&a_i[30:23]) || (&b_i[30:23]);
        s1_special_data_r <= nan_w ? 32'h7fc00000 : big_w;
    end
    reg [27:0] s2_sum_r;
    reg [4:0] s2_lz_r;
    reg s2_cap_r;
    (* keep = "true", syn_preserve = 1 *) reg [3:0] s2_far_count_r;
    (* keep = "true", syn_preserve = 1 *) reg [2:0] s2_near_r;
    reg [7:0] s2_exp_r;
    reg s2_sign_r;
    reg s2_opposite_r;
    reg s2_special_r;
    reg [31:0] s2_special_data_r;
    wire [26:0] aligned_w;
    (* keep = "true" *) wire [26:1] aligned_pair_w;
    (* keep = "true" *) wire [26:0] jam_terms_w;
    wire [26:1] plain_aligned_w;
    assign jam_terms_w[0] = s1_small_r[0];
    genvar align_bit;
    genvar align_choice;
    generate
        for (align_bit = 1; align_bit < 27; align_bit = align_bit+1) begin : g_align
            localparam CONTROL = (align_bit/7)*3;
            localparam [4:0] POSITION = align_bit+3;
            localparam [2:0] LIMIT = POSITION[4:2];
            wire [3:0] choices_w;
            reg selected_w;
            for (align_choice = 0; align_choice < 4;
                align_choice = align_choice+1) begin : g_choice
                localparam SOURCE = align_bit + (align_choice << 2);
                if (SOURCE >= 27) begin : g_zero
                    assign choices_w[align_choice] = 1'b0;
                end else begin : g_data
                    assign choices_w[align_choice] = s1_small_r[SOURCE];
                end
            end
            always @(*) begin
                selected_w = choices_w[0];
                case (s1_shift_r[CONTROL +: 2])
                    2'd0: selected_w = choices_w[0];
                    2'd1: selected_w = choices_w[1];
                    2'd2: selected_w = choices_w[2];
                    2'd3: selected_w = choices_w[3];
                    default: selected_w = choices_w[0];
                endcase
            end
            assign aligned_pair_w[align_bit] = selected_w;
            assign jam_terms_w[align_bit] = s1_small_r[align_bit]
                && s1_shift_r[CONTROL +: 3] >= LIMIT;
            if (align_bit+16 < 27) begin : g_data
                assign plain_aligned_w[align_bit] = s1_shift_r[CONTROL+2]
                    ? aligned_pair_w[align_bit+16] : aligned_pair_w[align_bit];
            end else begin : g_zero
                assign plain_aligned_w[align_bit] = !s1_shift_r[CONTROL+2]
                    && aligned_pair_w[align_bit];
            end
        end
    endgenerate
    assign aligned_w = {plain_aligned_w[26:1], (|jam_terms_w)};
    wire [27:0] sum_w;
    (* keep = "true" *) wire [27:0] near_sum_w;
    wire [6:0] unused_near_count_w;
    assign sum_w = {1'b0, s1_big_r}
        + ({1'b0, aligned_w} ^ {28{s1_opposite_r}}) + {27'b0, s1_opposite_r};
    // Cancellation beyond one bit is possible only for exponent gaps zero/one.
    // Only opposite-sign near operands need the cancellation count. A same-
    // sign subnormal sum needs at most one left shift because its exponent is 1.
    assign near_sum_w[27] = 1'b0;
    assign near_sum_w[26:0] = s1_big_r - s1_small_r;
    wire [26:0] cap_terms_w;
    wire far_below_w;
    wire far_carry_w;
    wire far_fraction_greater_w;
    wire far_fraction_equal_w;
    // Existing balanced tree; a zero count of 56 is ignored by zero packing.
    edrv32_gpu2_fp32_lz56 u_near_count (
        .data_i({near_sum_w, 28'b0}),
        .count_o(unused_near_count_w)
    );
    genvar cap_bit;
    generate
        for (cap_bit = 0; cap_bit < 27; cap_bit = cap_bit+1) begin : g_cap
            localparam [7:0] DISTANCE = 27-cap_bit;
            // Capture the exponent threshold alongside the operands. E2 then
            // reduces only sum bits masked by one-sink registered controls.
            // LZ == exponent selects the identical shift, so >= is sufficient.
            // DISTANCE is at least one, so the subnormal effective exponent
            // of one never changes this predicate on the raw exponents.
            assign cap_mask_w[cap_bit] = a_i[30:23] > DISTANCE
                || b_i[30:23] > DISTANCE;
            assign cap_terms_w[cap_bit] = near_sum_w[cap_bit] && s1_cap_mask_r[cap_bit];
        end
    endgenerate
    // Two direct leading tests avoid waiting for carry through the jammed sum.
    // Far opposite-sign operands have the hidden bit; compare their fraction.
    // A positive sum cannot carry from the three low bits of the large operand.
    assign far_fraction_greater_w = aligned_w[26:3] > {1'b0, s1_big_r[25:3]};
    assign far_fraction_equal_w = aligned_w[26:3] == {1'b0, s1_big_r[25:3]};
    assign far_below_w = far_fraction_greater_w
        || (far_fraction_equal_w && (|aligned_w[2:0]));
    assign far_carry_w = aligned_w[26:3] > ~s1_big_r[26:3];
    // E2 captures the exact sum and its normalization count in parallel.
    always @(posedge clk_i) begin
        s2_sum_r <= sum_w;
        s2_lz_r <= unused_near_count_w[4:0];
        s2_cap_r <= !(|cap_terms_w);
        s2_far_count_r <= {2{s1_opposite_r && far_below_w,
            s1_opposite_r ? !far_below_w : !far_carry_w}};
        s2_near_r <= {3{s1_near_r && s1_opposite_r}};
        s2_exp_r <= s1_exp_r;
        s2_sign_r <= s1_sign_r;
        s2_opposite_r <= s1_opposite_r;
        s2_special_r <= s1_special_r;
        s2_special_data_r <= s1_special_data_r;
    end
    (* keep = "true" *) wire [4:0] s3_shift_w;
    (* keep = "true" *) wire [4:0] s3_near_shift_w;
    (* keep = "true" *) wire [27:0] s3_near_normalized_w;
    (* keep = "true" *) wire [27:0] s3_far_normalized_w;
    wire [27:0] s3_shifted_w;
    wire [27:0] s3_normalized_w;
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
    assign s3_near_shift_w = s2_cap_r ? s2_exp_r[4:0] : s2_lz_r[4:0];
    assign s3_shift_w = s2_near_r[2] ? s3_near_shift_w : {3'b0, s2_far_count_r[1:0]};
    assign s3_near_normalized_w = s2_sum_r << s3_near_shift_w;
    genvar normal_region;
    generate
        for (normal_region = 0; normal_region < 2; normal_region = normal_region+1)
            begin : g_normal_region
            wire [27:0] unused_far_w;
            // Far opposite-sign operands have exponent >=3 and need <=2 shifts;
            // same-sign operands need 0/1. Neither path needs the exponent cap.
            assign unused_far_w = s2_sum_r << s2_far_count_r[normal_region*2 +: 2];
            assign s3_far_normalized_w[normal_region*14 +: 14]
                = unused_far_w[normal_region*14 +: 14];
            assign s3_normalized_w[normal_region*14 +: 14] = s2_near_r[normal_region]
                ? s3_near_normalized_w[normal_region*14 +: 14]
                : s3_far_normalized_w[normal_region*14 +: 14];
        end
    endgenerate
    // E3 completes normalization and exponent classification; E4 only rounds/packs.
    always @(posedge clk_i) begin
        s3_partial_r <= s3_normalized_w;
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
