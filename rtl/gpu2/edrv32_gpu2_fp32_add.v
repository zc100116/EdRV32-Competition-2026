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
    assign shift_w = a_big_w ? a_shift_w : b_shift_w;
    assign raw_exponent_delta_w = {1'b0, a_i[30:23]} - {1'b0, b_i[30:23]};
    assign big_exp_w = a_big_w ? a_exp_w : b_exp_w;
    assign small_mantissa_w = a_big_w ? a_pre_aligned_w : b_pre_aligned_w;
    reg [26:0] s1_big_r;
    reg [26:0] s1_small_r;
    (* keep = "true", syn_preserve = 1 *) reg [11:0] s1_shift_r;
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
    wire [6:0] sum_lz_w;
    assign sum_w = {1'b0, s1_big_r}
        + ({1'b0, aligned_w} ^ {28{s1_opposite_r}}) + {27'b0, s1_opposite_r};
    // Cancellation beyond one bit is possible only for exponent gaps zero/one.
    // Only opposite-sign near operands need the cancellation count. A same-
    // sign subnormal sum needs at most one left shift because its exponent is 1.
    assign near_sum_w[27] = 1'b0;
    assign near_sum_w[26:0] = s1_big_r - s1_small_r;
    wire [29:0] near_padded_w;
    (* keep = "true" *) wire [4:0] near_group_hit_w;
    (* keep = "true" *) wire [24:0] near_group_count_w;
    (* keep = "true" *) wire [4:0] near_select_w;
    wire [4:0] near_count_w;
    assign near_padded_w = {near_sum_w, 2'b0};
    genvar group;
    generate
        for (group = 0; group < 5; group = group+1) begin : g_near_count
            localparam [4:0] BASE = group*6;
            wire [5:0] data_w;
            reg [4:0] count_w;
            assign data_w = near_padded_w[24-group*6 +: 6];
            assign near_group_hit_w[group] = |data_w;
            // Each count bit is a six-input truth table. Byte-sized groups
            // need a second priority level before selecting the winning group.
            always @(*) begin
                count_w = BASE;
                casez (data_w)
                    6'b1?????: count_w = BASE;
                    6'b01????: count_w = BASE + 5'd1;
                    6'b001???: count_w = BASE + 5'd2;
                    6'b0001??: count_w = BASE + 5'd3;
                    6'b00001?: count_w = BASE + 5'd4;
                    6'b000001: count_w = BASE + 5'd5;
                    default: count_w = BASE;
                endcase
            end
            assign near_group_count_w[group*5 +: 5] = count_w;
            if (group == 0) begin : g_first
                assign near_select_w[group] = near_group_hit_w[group];
            end else begin : g_later
                assign near_select_w[group] = near_group_hit_w[group]
                    && !(|near_group_hit_w[group-1:0]);
            end
        end
    endgenerate
    assign near_count_w = ({5{near_select_w[0]}} & near_group_count_w[4:0])
        | ({5{near_select_w[1]}} & near_group_count_w[9:5])
        | ({5{near_select_w[2]}} & near_group_count_w[14:10])
        | ({5{near_select_w[3]}} & near_group_count_w[19:15])
        | ({5{near_select_w[4]}} & near_group_count_w[24:20]);
    // Zero is handled by the existing independent zero-result packing flag.
    assign sum_lz_w = {1'b0, !(|near_group_hit_w), near_count_w};
    // E2 captures the exact sum and its normalization count in parallel.
    always @(posedge clk_i) begin
        s2_sum_r <= sum_w;
        s2_lz_r <= sum_lz_w;
        s2_far_count_r <= {2{s1_opposite_r && !sum_w[27] && !sum_w[26],
            !sum_w[27] && (!s1_opposite_r || sum_w[26])}};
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
    (* keep = "true" *) wire [55:0] s3_low_candidates_w;
    (* keep = "true" *) wire [27:0] s3_low_selected_w;
    (* keep = "true" *) wire [27:0] s3_pair_w;
    (* keep = "true" *) wire s3_cap_w;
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
    assign s3_cap_w = {1'b0, s2_lz_r} > s2_exp_r;
    assign s3_near_shift_w = s3_cap_w ? s2_exp_r[4:0] : s2_lz_r[4:0];
    assign s3_shift_w = s2_near_r[2] ? s3_near_shift_w : {3'b0, s2_far_count_r[1:0]};
    assign s3_low_selected_w = s3_cap_w
        ? s3_low_candidates_w[55:28] : s3_low_candidates_w[27:0];
    genvar low_mode;
    genvar normal_bit;
    genvar choice;
    generate
        for (low_mode = 0; low_mode < 2; low_mode = low_mode+1) begin : g_normal_low
            localparam MODE = low_mode;
            wire [1:0] amount_w;
            assign amount_w = MODE == 0 ? s2_lz_r[1:0] : s2_exp_r[1:0];
            for (normal_bit = 0; normal_bit < 28; normal_bit = normal_bit+1) begin : g_bit
                wire [3:0] choices_w;
                reg selected_w;
                for (choice = 0; choice < 4; choice = choice+1) begin : g_choice
                    localparam SOURCE = normal_bit - choice;
                    if (SOURCE < 0) begin : g_zero
                        assign choices_w[choice] = 1'b0;
                    end else begin : g_sum
                        assign choices_w[choice] = s2_sum_r[SOURCE];
                    end
                end
                always @(*) begin
                    selected_w = choices_w[0];
                    case (amount_w)
                        2'd0: selected_w = choices_w[0];
                        2'd1: selected_w = choices_w[1];
                        2'd2: selected_w = choices_w[2];
                        2'd3: selected_w = choices_w[3];
                        default: selected_w = choices_w[0];
                    endcase
                end
                assign s3_low_candidates_w[MODE*28+normal_bit] = selected_w;
            end
        end
        // The exponent cap selects only after these speculative low shifts.
        // Its comparison therefore precedes three remaining shift bits, not five.
        for (normal_bit = 0; normal_bit < 28; normal_bit = normal_bit+1) begin : g_normal_mid
            wire [3:0] choices_w;
            reg selected_w;
            for (choice = 0; choice < 4; choice = choice+1) begin : g_choice
                localparam SOURCE = normal_bit - (choice << 2);
                if (SOURCE < 0) begin : g_zero
                    assign choices_w[choice] = 1'b0;
                end else begin : g_data
                    assign choices_w[choice] = s3_low_selected_w[SOURCE];
                end
            end
            always @(*) begin
                selected_w = choices_w[0];
                case (s3_near_shift_w[3:2])
                    2'd0: selected_w = choices_w[0];
                    2'd1: selected_w = choices_w[1];
                    2'd2: selected_w = choices_w[2];
                    2'd3: selected_w = choices_w[3];
                    default: selected_w = choices_w[0];
                endcase
            end
            assign s3_pair_w[normal_bit] = selected_w;
            if (normal_bit < 16) begin : g_zero
                assign s3_near_normalized_w[normal_bit] = !s3_near_shift_w[4]
                    && s3_pair_w[normal_bit];
            end else begin : g_select
                assign s3_near_normalized_w[normal_bit] = s3_near_shift_w[4]
                    ? s3_pair_w[normal_bit-16] : s3_pair_w[normal_bit];
            end
        end
    endgenerate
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
