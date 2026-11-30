// File: edrv32_gpu2_sfu_prepare.v
// Spec: gpu-v2-spec 2.4; M-6 small-table centers and exact residuals.
// Description: Five-stage numerical front end; two edges separate normalization from table indexing.
// Clock domain: clk_gpu. Caller pairs fields with the synchronous ROM responses.
module edrv32_gpu2_sfu_prepare (
    // Free-running clock and scalar request.
    input wire clk_i,
    input wire [1:0] op_i,
    input wire [31:0] x_i,

    // Two-edge index for the first synchronous ROM read.
    output wire [5:0] index_o,
    output wire [9:0] table_address_o,

    // Five-edge fields: field0 is RCP/RSQ operand or LOG exponent; field3 is LOG/EXP residual.
    // EXP field0 and RCP/RSQ field3 are unused. op 0 RCP, 1 RSQ, 2 LOG2, 3 EXP2.
    output reg [31:0] field0_o,
    output reg [31:0] field3_o,
    output reg signed [9:0] scale_o,
    output reg sign_o,
    output reg exp_fma_o,
    output reg special_o,
    output reg [31:0] special_data_o
);
    wire [23:0] mantissa_w;
    wire [6:0] lz_w;
    wire [23:0] normalized_w;
    wire signed [9:0] exponent_w;
    assign mantissa_w = {|x_i[30:23], x_i[22:0]};
    edrv32_gpu2_fp32_lz24 u_lz_input (
        .data_i(mantissa_w),
        .count_o(lz_w)
    );
    // Card112 request -> ROM was 14 levels: isolate LZ, normalization and indexing.
    reg [23:0] input_mantissa_r;
    reg [6:0] input_lz_r;
    reg signed [9:0] input_exponent_r;
    reg [31:0] input_x_r;
    reg [1:0] input_op_r;
    reg [23:0] normalized_r;
    reg signed [9:0] exponent_r;
    reg [31:0] normalized_x_r;
    reg normalized_exp_small_r;
    reg [23:0] normalized_exp_mask_r;
    reg [15:0] normalized_exp_magnitude_r;
    reg normalized_exp_correction_r;
    reg [1:0] normalized_log_sticky_r;
    // Capture LOG guard-tail reductions beside normalization. A prefix mux uses
    // the existing input/LZ FF, avoiding a 17-bit reduction after normalized_r.
    reg [1:0] log_sticky_w;
    always @(*) begin
        log_sticky_w = 2'b0;
        case (input_lz_r[4:0])
            5'd0: log_sticky_w = {(|input_mantissa_r[16:0]), (|input_mantissa_r[15:0])};
            5'd1: log_sticky_w = {(|input_mantissa_r[15:0]), (|input_mantissa_r[14:0])};
            5'd2: log_sticky_w = {(|input_mantissa_r[14:0]), (|input_mantissa_r[13:0])};
            5'd3: log_sticky_w = {(|input_mantissa_r[13:0]), (|input_mantissa_r[12:0])};
            5'd4: log_sticky_w = {(|input_mantissa_r[12:0]), (|input_mantissa_r[11:0])};
            5'd5: log_sticky_w = {(|input_mantissa_r[11:0]), (|input_mantissa_r[10:0])};
            5'd6: log_sticky_w = {(|input_mantissa_r[10:0]), (|input_mantissa_r[9:0])};
            5'd7: log_sticky_w = {(|input_mantissa_r[9:0]), (|input_mantissa_r[8:0])};
            5'd8: log_sticky_w = {(|input_mantissa_r[8:0]), (|input_mantissa_r[7:0])};
            5'd9: log_sticky_w = {(|input_mantissa_r[7:0]), (|input_mantissa_r[6:0])};
            5'd10: log_sticky_w = {(|input_mantissa_r[6:0]), (|input_mantissa_r[5:0])};
            5'd11: log_sticky_w = {(|input_mantissa_r[5:0]), (|input_mantissa_r[4:0])};
            5'd12: log_sticky_w = {(|input_mantissa_r[4:0]), (|input_mantissa_r[3:0])};
            5'd13: log_sticky_w = {(|input_mantissa_r[3:0]), (|input_mantissa_r[2:0])};
            5'd14: log_sticky_w = {(|input_mantissa_r[2:0]), (|input_mantissa_r[1:0])};
            5'd15: log_sticky_w = {(|input_mantissa_r[1:0]), (|input_mantissa_r[0:0])};
            5'd16: log_sticky_w = {(|input_mantissa_r[0:0]), 1'b0};
            default: log_sticky_w = 2'b0;
        endcase
    end
    wire [23:0] input_exp_mask_w;
    wire [23:0] unused_input_exp_shifted_w;
    wire input_exp_small_w;
    wire signed [9:0] input_normal_exponent_w;
    wire [4:0] input_exp_shift_w;
    assign input_exp_small_w = input_exponent_r < -10'sd6;
    assign input_exp_mask_w = ~(24'hffffff << input_exp_shift_w);
    assign unused_input_exp_shifted_w = input_mantissa_r >> input_exp_shift_w;
    assign input_normal_exponent_w = input_exponent_r - $signed({3'b0, input_lz_r});
    // Every subnormal is below 2^-6, so EXP indexing never needs its normalized exponent.
    assign input_exp_shift_w = input_exp_small_w
        || input_exponent_r > 10'sd7 ? 5'b0 : 5'd17 - input_exponent_r[4:0];
    reg [1:0] normalized_op_r;
    always @(posedge clk_i) begin
        input_mantissa_r <= mantissa_w;
        input_lz_r <= lz_w;
        input_exponent_r <= x_i[30:23] == 0 ? -10'sd126
            : $signed({2'b0, x_i[30:23]}) - 10'sd127;
        input_x_r <= x_i;
        input_op_r <= op_i;
        normalized_r <= input_mantissa_r << input_lz_r[4:0];
        exponent_r <= input_normal_exponent_w;
        normalized_exp_small_r <= input_exp_small_w;
        normalized_exp_mask_r <= input_exp_mask_w;
        normalized_exp_magnitude_r <= input_exp_small_w ? 16'b0 : unused_input_exp_shifted_w[15:0];
        normalized_exp_correction_r <= (|(input_mantissa_r & input_exp_mask_w))
            || (input_exp_small_w && (|input_x_r[30:0]));
        normalized_log_sticky_r <= log_sticky_w;
        normalized_x_r <= input_x_r;
        normalized_op_r <= input_op_r;
    end
    assign normalized_w = normalized_r;
    assign exponent_w = exponent_r;
    wire [7:0] rsq_numerator_w;
    wire [5:0] rsq_index_w;
    wire [1:0] rsq_remainder_w;
    assign rsq_numerator_w = (exponent_w[0] ? normalized_w[23:16]
        : {1'b0, normalized_w[23:17]}) - 8'd64;
    // Base16 division: n=16*h+l; q=16*floor(h/3)+floor((16*(h%3)+l)/3).
    // Only the low six quotient bits address the64-entry RSQ table.
    // Each case below has at most six input bits and maps to one LUT level.
    function [1:0] quotient_high;
        input [3:0] high_i;
        begin
            quotient_high = 2'b0;
            case (high_i)
                4'd0, 4'd1, 4'd2, 4'd12, 4'd13, 4'd14: quotient_high = 2'd0;
                4'd3, 4'd4, 4'd5, 4'd15: quotient_high = 2'd1;
                4'd6, 4'd7, 4'd8: quotient_high = 2'd2;
                4'd9, 4'd10, 4'd11: quotient_high = 2'd3;
                default: quotient_high = 2'd0;
            endcase
        end
    endfunction
    function [1:0] remainder_high;
        input [3:0] high_i;
        begin
            remainder_high = 2'b0;
            case (high_i)
                4'd0, 4'd3, 4'd6, 4'd9, 4'd12, 4'd15: remainder_high = 2'd0;
                4'd1, 4'd4, 4'd7, 4'd10, 4'd13: remainder_high = 2'd1;
                4'd2, 4'd5, 4'd8, 4'd11, 4'd14: remainder_high = 2'd2;
                default: remainder_high = 2'd0;
            endcase
        end
    endfunction
    function [3:0] quotient_low;
        input [5:0] residual_i;
        begin
            quotient_low = 4'b0;
            case (residual_i)
                6'd0, 6'd1, 6'd2: quotient_low = 4'd0;
                6'd3, 6'd4, 6'd5: quotient_low = 4'd1;
                6'd6, 6'd7, 6'd8: quotient_low = 4'd2;
                6'd9, 6'd10, 6'd11: quotient_low = 4'd3;
                6'd12, 6'd13, 6'd14: quotient_low = 4'd4;
                6'd15, 6'd16, 6'd17: quotient_low = 4'd5;
                6'd18, 6'd19, 6'd20: quotient_low = 4'd6;
                6'd21, 6'd22, 6'd23: quotient_low = 4'd7;
                6'd24, 6'd25, 6'd26: quotient_low = 4'd8;
                6'd27, 6'd28, 6'd29: quotient_low = 4'd9;
                6'd30, 6'd31, 6'd32: quotient_low = 4'd10;
                6'd33, 6'd34, 6'd35: quotient_low = 4'd11;
                6'd36, 6'd37, 6'd38: quotient_low = 4'd12;
                6'd39, 6'd40, 6'd41: quotient_low = 4'd13;
                6'd42, 6'd43, 6'd44: quotient_low = 4'd14;
                6'd45, 6'd46, 6'd47: quotient_low = 4'd15;
                6'd48, 6'd49, 6'd50: quotient_low = 4'd0;
                6'd51, 6'd52, 6'd53: quotient_low = 4'd1;
                6'd54, 6'd55, 6'd56: quotient_low = 4'd2;
                6'd57, 6'd58, 6'd59: quotient_low = 4'd3;
                6'd60, 6'd61, 6'd62: quotient_low = 4'd4;
                6'd63: quotient_low = 4'd5;
                default: quotient_low = 4'b0;
            endcase
        end
    endfunction
    assign rsq_remainder_w = remainder_high(rsq_numerator_w[7:4]);
    assign rsq_index_w = {quotient_high(rsq_numerator_w[7:4]),
        quotient_low({rsq_remainder_w, rsq_numerator_w[3:0]})};
    (* keep = "true" *) wire log_high_w;
    (* keep = "true" *) wire [24:0] log_fixed_w;
    (* keep = "true" *) wire [5:0] log_distance_w;
    (* keep = "true" *) wire [5:0] log_index_w;
    wire [24:0] log_center_w;
    wire signed [24:0] log_delta_w;
    (* keep = "true" *) wire [23:0] log_negative_delta_w;
    wire signed [9:0] log_exponent_w;
    assign log_high_w = normalized_w[23] && normalized_w[22];
    assign log_fixed_w = log_high_w ? {1'b0, normalized_w} : {normalized_w, 1'b0};
    // Subtracting C00000 affects only the two high bits of this six-bit slice.
    assign log_distance_w = {log_fixed_w[23] ^ log_fixed_w[22],
        !log_fixed_w[22], log_fixed_w[21:18]};
    assign log_index_w = log_distance_w + {5'b0, log_fixed_w[17]
        && (log_fixed_w[18] || (log_high_w
            ? normalized_log_sticky_r[1] : normalized_log_sticky_r[0]))};
    assign log_center_w = 25'h0c00000 + {1'b0, log_index_w[5:0], 18'b0};
    assign log_delta_w = $signed(log_fixed_w) - $signed(log_center_w);
    assign log_negative_delta_w = log_center_w[23:0] - log_fixed_w[23:0];
    assign log_exponent_w = exponent_w + $signed({9'b0, log_high_w});
    wire exp_small_w;
    wire [23:0] exp_remainder_w;
    wire [15:0] exp_magnitude_fixed_w;
    wire signed [15:0] exp_fixed_w;
    wire [23:0] exp_residual_w;
    assign exp_small_w = normalized_exp_small_r;
    assign exp_remainder_w = normalized_w & normalized_exp_mask_r;
    assign exp_magnitude_fixed_w = normalized_exp_magnitude_r;
    assign exp_fixed_w = normalized_x_r[31] ? $signed(~exp_magnitude_fixed_w)
        + $signed({15'b0, !normalized_exp_correction_r}) : $signed(exp_magnitude_fixed_w);
    assign exp_residual_w = normalized_x_r[31] && exp_remainder_w != 0
        ? (-exp_remainder_w & normalized_exp_mask_r) : exp_remainder_w;
    assign index_o = normalized_op_r == 2'd0 ? normalized_w[22:17]
        : normalized_op_r == 2'd1 ? rsq_index_w
        : normalized_op_r == 2'd2 ? log_index_w[5:0] : exp_fixed_w[5:0];
    assign table_address_o = normalized_op_r == 2'd0 ? {4'b0, normalized_w[22:17]}
        : normalized_op_r == 2'd1 ? {4'b0001, rsq_index_w}
        : normalized_op_r == 2'd2 ? {4'b0010, log_index_w}
        : 10'd226 + {4'b0, exp_fixed_w[5:0]};
    reg [1:0] s1_op_r;
    reg [31:0] s1_norm_r;
    reg [31:0] s1_x_r;
    reg s1_small_r;
    reg [23:0] s1_delta_r;
    reg s1_delta_sign_r;
    reg [7:0] s1_delta_biased_r;
    reg signed [9:0] s1_log_exp_r;
    reg signed [9:0] scale_r [0:1];
    reg sign_r [0:1];
    reg exp_fma_r [0:1];
    reg special_r [0:1];
    reg [31:0] special_data_r [0:1];
    wire nan_w;
    wire zero_w;
    wire inf_w;
    wire special_w;
    reg [31:0] special_data_w;
    assign nan_w = normalized_x_r[30:0] > 31'h7f800000;
    assign zero_w = normalized_x_r[30:0] == 0;
    assign inf_w = normalized_x_r[30:0] == 31'h7f800000;
    assign special_w = nan_w || inf_w || ((normalized_op_r != 2'd3) && zero_w)
        || ((normalized_op_r == 2'd1 || normalized_op_r == 2'd2) && normalized_x_r[31])
        || (normalized_op_r == 2'd3 && (normalized_x_r[31] ? normalized_x_r[30:0] >= 31'h43160000
            : normalized_x_r[30:0] >= 31'h43000000));
    always @(*) begin
        special_data_w = 32'h7fc00000;
        if (!nan_w) begin
            case (normalized_op_r)
                2'd0: special_data_w = {normalized_x_r[31], zero_w ? 8'hff : 8'b0, 23'b0};
                2'd1: special_data_w = zero_w ? 32'h7f800000 : normalized_x_r[31]
                    ? 32'h7fc00000 : 32'b0;
                2'd2: special_data_w = zero_w ? 32'hff800000 : normalized_x_r[31]
                    ? 32'h7fc00000 : 32'h7f800000;
                2'd3: special_data_w = normalized_x_r[31] ? 32'b0 : 32'h7f800000;
                default: special_data_w = 32'h7fc00000;
            endcase
        end
    end
    always @(posedge clk_i) begin
        s1_op_r <= normalized_op_r;
        s1_norm_r <= normalized_op_r == 2'd0 ? {1'b1, 8'd127, normalized_w[22:0]}
            : {1'b1, 7'd63, exponent_w[0], normalized_w[22:0]};
        s1_x_r <= normalized_x_r;
        s1_small_r <= exp_small_w;
        s1_delta_r <= normalized_op_r == 2'd2 ? (log_delta_w[24]
            ? log_negative_delta_w : log_delta_w[23:0]) : exp_residual_w;
        s1_delta_sign_r <= normalized_op_r == 2'd2 && log_delta_w[24];
        s1_delta_biased_r <= normalized_op_r == 2'd2 ? 8'd126 : exponent_w[7:0] + 8'd127;
        s1_log_exp_r <= log_exponent_w;
        scale_r[0] <= normalized_op_r == 2'd0 ? -exponent_w
            : normalized_op_r == 2'd1 ? -($signed({exponent_w[9:1], 1'b0}) >>> 1)
            : normalized_op_r == 2'd3 ? $signed(exp_fixed_w[15:6]) : 10'sd0;
        sign_r[0] <= normalized_op_r == 2'd0 && normalized_x_r[31];
        exp_fma_r[0] <= normalized_op_r == 2'd3 && exp_small_w && normalized_x_r[31] && !zero_w;
        special_r[0] <= special_w;
        special_data_r[0] <= special_data_w;
        scale_r[1] <= scale_r[0];
        sign_r[1] <= sign_r[0];
        exp_fma_r[1] <= exp_fma_r[0];
        special_r[1] <= special_r[0];
        special_data_r[1] <= special_data_r[0];
        scale_o <= scale_r[1];
        sign_o <= sign_r[1];
        exp_fma_o <= exp_fma_r[1];
        special_o <= special_r[1];
        special_data_o <= special_data_r[1];
    end
    wire [31:0] delta_fp_w;
    wire [31:0] exponent_fp_w;
    edrv32_gpu2_sfu_integer u_delta (
        .sign_i(s1_delta_sign_r),
        .magnitude_i(s1_delta_r),
        .biased_i(s1_delta_biased_r),
        .data_o(delta_fp_w)
    );
    edrv32_gpu2_sfu_integer u_exponent (
        .sign_i(s1_log_exp_r[9]),
        .magnitude_i({14'b0, s1_log_exp_r[9] ? -s1_log_exp_r : s1_log_exp_r}),
        .biased_i(8'd150),
        .data_o(exponent_fp_w)
    );
    reg [31:0] s2_field0_r;
    reg [31:0] s2_field3_r;
    always @(posedge clk_i) begin
        s2_field0_r <= s1_op_r == 2'd2 ? exponent_fp_w : s1_norm_r;
        s2_field3_r <= s1_op_r == 2'd3 && s1_small_r ? s1_x_r : delta_fp_w;
        field0_o <= s2_field0_r;
        field3_o <= s2_field3_r;
    end
endmodule
