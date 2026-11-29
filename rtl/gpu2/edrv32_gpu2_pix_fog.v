// File: edrv32_gpu2_pix_fog.v
// Spec: gpu-v2-spec 2.9, fog and coverage alpha.
// Description: Three fog products and one coverage product, five sampling edges, II1.
//              Each RGB uses (C-K)*f+4096*K, with one final Q12 rounding.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_fog (
    // Clock and validity; arithmetic payload is not reset.
    input wire clk_i,
    input wire rst_n_i,
    input wire flush_i,
    input wire valid_i,
    output wire valid_o,

    // UNORM8 source, Q12 factor and coverage from the tile consumer.
    input wire [31:0] color_i,
    input wire enable_i,
    input wire [12:0] factor_i,
    input wire [23:0] fog_i,
    input wire [7:0] coverage_i,
    output wire [31:0] color_o
);
    reg [4:0] valid_r;
    wire [12:0] factor_w;
    wire [7:0] result_w [0:3];
    genvar c;
    assign factor_w = enable_i ? factor_i : 13'd4096;
    assign valid_o = valid_r[4];
    assign color_o = {result_w[3], result_w[2], result_w[1], result_w[0]};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 5'b0;
        else if (flush_i) valid_r <= 5'b0;
        else valid_r <= {valid_r[3:0], valid_i};
    end
    generate
        // Four APMs/lane, all have X/Y, MULT and P register boundaries.
        for (c = 0; c < 4; c = c + 1) begin : g_channel
            wire [24:0] x_w;
            wire [17:0] y_w;
            wire [47:0] unused_product_w;
            wire [47:0] unused_cascade_w;
            reg [7:0] result_r;
            if (c == 3) begin : g_alpha
                reg [16:0] temp_r;
                wire [16:0] unused_divided_w;
                assign x_w = {17'b0, color_i[31:24]};
                assign y_w = {10'b0, coverage_i};
                assign unused_divided_w = temp_r + {9'b0, temp_r[15:8]};
                always @(posedge clk_i) begin
                    temp_r <= {1'b0, unused_product_w[15:0]} + 17'd128;
                    result_r <= unused_divided_w[15:8];
                end
            end else begin : g_rgb
                wire signed [8:0] delta_w;
                reg [7:0] fog0_r;
                reg [7:0] fog1_r;
                reg [7:0] fog2_r;
                reg signed [25:0] unused_sum_r;
                assign delta_w = $signed({1'b0, color_i[c*8 +: 8]}) -
                    $signed({1'b0, fog_i[c*8 +: 8]});
                assign x_w = {{16{delta_w[8]}}, delta_w};
                assign y_w = {5'b0, factor_w};
                always @(posedge clk_i) begin
                    fog0_r <= fog_i[c*8 +: 8];
                    fog1_r <= fog0_r;
                    fog2_r <= fog1_r;
                    unused_sum_r <= $signed(unused_product_w[25:0]) +
                        $signed({6'b0, fog2_r, 12'b0}) + 26'sd2048;
                    result_r <= unused_sum_r[19:12];
                end
            end
            edrv32_apm_gpu2_setup_head u_product (
                .clk_i(clk_i),
                .enable_i(1'b1),
                .x_i(x_w),
                .y_i(y_w),
                .unused_cpi_i(48'b0),
                .cpo_o(unused_cascade_w),
                .p_o(unused_product_w)
            );
            assign result_w[c] = result_r;
        end
    endgenerate
endmodule
