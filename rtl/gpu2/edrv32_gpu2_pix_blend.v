// File: edrv32_gpu2_pix_blend.v
// Spec: gpu-v2-spec 2.9 steps 6-7, target formats in 2.2.
// Description: Eight products/lane, exact two-product blend and direct target rounding.
//              Nine sampling edges, II1; registered factor selection drives APM X/Y.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_blend (
    // Clock and validity; all arithmetic data registers are unreset.
    input wire clk_i,
    input wire rst_n_i,
    input wire valid_i,
    output wire valid_o,

    // Source UNORM8, native target destination and immutable blend state.
    input wire [31:0] source_i,
    input wire [31:0] destination_i,
    input wire rgba8_i,
    input wire enable_i,
    input wire [3:0] source_factor_i,
    input wire [3:0] destination_factor_i,
    output wire [31:0] color_o
);
    wire [31:0] destination_w;
    wire [3:0] source_factor_w;
    wire [3:0] destination_factor_w;
    wire [7:0] result_w [0:3];
    wire [31:0] result_wide_w;
    reg [8:0] valid_r;
    reg [8:0] rgba8_r;
    genvar c;

    function [7:0] factor;
        input [3:0] selector_i;
        input [7:0] source_byte_i;
        input [7:0] destination_byte_i;
        input [7:0] source_alpha_i;
        input [7:0] destination_alpha_i;
        input alpha_channel_i;
        begin
            factor = 8'b0;
            case (selector_i)
                4'd0: factor = 8'b0;
                4'd1: factor = 8'hff;
                4'd2: factor = source_byte_i;
                4'd3: factor = ~source_byte_i;
                4'd4: factor = destination_byte_i;
                4'd5: factor = ~destination_byte_i;
                4'd6: factor = source_alpha_i;
                4'd7: factor = ~source_alpha_i;
                4'd8: factor = destination_alpha_i;
                4'd9: factor = ~destination_alpha_i;
                4'd10: factor = alpha_channel_i ? 8'hff :
                    source_alpha_i < ~destination_alpha_i ? source_alpha_i :
                    ~destination_alpha_i;
                default: factor = 8'b0;
            endcase
        end
    endfunction

    assign destination_w = rgba8_i ? destination_i : {8'hff,
        destination_i[4:0], destination_i[4:2], destination_i[10:5], destination_i[10:9],
        destination_i[15:11], destination_i[15:13]};
    assign source_factor_w = enable_i ? source_factor_i : 4'd1;
    assign destination_factor_w = enable_i ? destination_factor_i : 4'd0;
    assign result_wide_w = {result_w[3], result_w[2], result_w[1], result_w[0]};
    assign color_o = rgba8_r[8] ? result_wide_w :
                    {16'b0, result_wide_w[4:0], result_wide_w[13:8], result_wide_w[20:16]};
    assign valid_o = valid_r[8];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 9'b0;
        else valid_r <= {valid_r[7:0], valid_i};
    end
    always @(posedge clk_i) rgba8_r <= {rgba8_r[7:0], rgba8_i};

    generate
        // Four channels, two full products/channel; no independently rounded terms.
        for (c = 0; c < 4; c = c + 1) begin : g_channel
            wire [7:0] source_factor_byte_w;
            wire [7:0] destination_factor_byte_w;
            reg [7:0] source_r;
            reg [7:0] destination_r;
            reg [7:0] source_factor_r;
            reg [7:0] destination_factor_r;
            wire [47:0] unused_source_product_w;
            wire [47:0] unused_destination_product_w;
            wire [47:0] unused_source_cascade_w;
            wire [47:0] unused_destination_cascade_w;
            wire [16:0] sum_w;
            reg [15:0] sum_r;
            reg [21:0] numerator_r;
            reg [14:0] high_r;
            reg [14:0] fold_r;
            wire [15:0] unused_fold_quotient_w;
            reg [14:0] quotient_r;
            wire [15:0] unused_final_quotient_w;
            reg [16:0] rgba_temp_r;
            wire [16:0] unused_rgba_quotient_w;
            reg [7:0] rgba0_r;
            reg [7:0] rgba1_r;
            reg [7:0] result_r;

            assign source_factor_byte_w = factor(source_factor_w, source_i[c*8 +: 8],
                destination_w[c*8 +: 8], source_i[31:24], destination_w[31:24], c == 3);
            assign destination_factor_byte_w = factor(destination_factor_w,
                source_i[c*8 +: 8], destination_w[c*8 +: 8], source_i[31:24],
                destination_w[31:24], c == 3);
            edrv32_apm_gpu2_setup_head u_source_product (
                .clk_i(clk_i),
                .enable_i(1'b1),
                .x_i({17'b0, source_r}),
                .y_i({10'b0, source_factor_r}),
                .unused_cpi_i(48'b0),
                .cpo_o(unused_source_cascade_w),
                .p_o(unused_source_product_w)
            );
            edrv32_apm_gpu2_setup_head u_destination_product (
                .clk_i(clk_i),
                .enable_i(1'b1),
                .x_i({17'b0, destination_r}),
                .y_i({10'b0, destination_factor_r}),
                .unused_cpi_i(48'b0),
                .cpo_o(unused_destination_cascade_w),
                .p_o(unused_destination_product_w)
            );
            assign sum_w = {1'b0, unused_source_product_w[15:0]} +
                            {1'b0, unused_destination_product_w[15:0]};
            // floor(floor(n/255)/255) = floor(n/65025). The folds are exact,
            // not sequential color quantization; the half-quantum joins n first.
            assign unused_fold_quotient_w = {1'b0, fold_r} + 16'd1 +
                                            {9'b0, fold_r[14:8]};
            assign unused_final_quotient_w = {1'b0, quotient_r} + 16'd1 +
                                            {9'b0, quotient_r[14:8]};
            assign unused_rgba_quotient_w = rgba_temp_r + {9'b0, rgba_temp_r[15:8]};
            assign result_w[c] = result_r;
            always @(posedge clk_i) begin
                // PDS card 116: cut factor/format selection before native X/Y FFs.
                source_r <= source_i[c*8 +: 8];
                destination_r <= destination_w[c*8 +: 8];
                source_factor_r <= source_factor_byte_w;
                destination_factor_r <= destination_factor_byte_w;
                sum_r <= sum_w >= 17'd65025 ? 16'd65025 : sum_w[15:0];
                if (c == 1)
                    numerator_r <= ({6'b0, sum_r} << 6) - {6'b0, sum_r} + 22'd32512;
                else numerator_r <= ({6'b0, sum_r} << 5) - {6'b0, sum_r} + 22'd32512;
                high_r <= {1'b0, numerator_r[21:8]};
                fold_r <= {1'b0, numerator_r[21:8]} + {7'b0, numerator_r[7:0]};
                quotient_r <= high_r + {7'b0, unused_fold_quotient_w[15:8]};
                rgba_temp_r <= {1'b0, sum_r} + 17'd128;
                rgba0_r <= unused_rgba_quotient_w[15:8];
                rgba1_r <= rgba0_r;
                result_r <= rgba8_r[7] ? rgba1_r : unused_final_quotient_w[15:8];
            end
        end
    endgenerate
endmodule
