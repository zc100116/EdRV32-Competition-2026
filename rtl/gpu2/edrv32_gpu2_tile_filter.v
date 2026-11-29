// File: edrv32_gpu2_tile_filter.v
// Spec: gpu-v2-spec 2.8, Q8 bilinear weights and single final rounding.
// Description: Four weight APMs plus sixteen color APMs, II1, nine clocks.
//              fy=0 implements exact mip blending; fx=fy=0 implements nearest.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_filter (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Four decoded RGBA8 taps in row order; no premultiplication.
    input wire valid_i,
    input wire [127:0] taps_i,
    input wire [7:0] fraction_x_i,
    input wire [7:0] fraction_y_i,

    // Free-running arithmetic; the sampler reserves downstream storage at issue.
    output wire valid_o,
    output wire [31:0] rgba_o
);
    reg [8:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 9'b0;
        else valid_r <= {valid_r[7:0], valid_i};
    end
    assign valid_o = valid_r[8];
    wire [8:0] fx_w;
    wire [8:0] fy_w;
    wire [8:0] inverse_x_w;
    wire [8:0] inverse_y_w;
    assign fx_w = {1'b0, fraction_x_i};
    assign fy_w = {1'b0, fraction_y_i};
    assign inverse_x_w = 9'd256 - fx_w;
    assign inverse_y_w = 9'd256 - fy_w;
    wire [35:0] weight_x_w;
    wire [35:0] weight_y_w;
    assign weight_x_w = {fx_w, inverse_x_w, fx_w, inverse_x_w};
    assign weight_y_w = {fy_w, fy_w, inverse_y_w, inverse_y_w};
    wire [67:0] weights_w;
    wire [127:0] delayed_taps_w;
    genvar tap;
    generate
        for (tap = 0; tap < 4; tap = tap+1) begin : g_weight
            wire [47:0] product_w;
            wire [47:0] cascade_w;
            edrv32_apm_gpu2_head u_weight (
                .clk_i(clk_i),
                .enable_i(1'b1),
                .x_i({16'b0, weight_x_w[tap*9 +: 9]}),
                .y_i({9'b0, weight_y_w[tap*9 +: 9]}),
                .unused_cpi_i(48'b0),
                .cpo_o(cascade_w),
                .p_o(product_w)
            );
            assign weights_w[tap*17 +: 17] = product_w[16:0];
            // Three clocks match X/Y, MULT, P in the weight APM.
            reg [31:0] taps1_r;
            reg [31:0] taps2_r;
            reg [31:0] taps3_r;
            always @(posedge clk_i) begin
                taps1_r <= taps_i[tap*32 +: 32];
                taps2_r <= taps1_r;
                taps3_r <= taps2_r;
            end
            assign delayed_taps_w[tap*32 +: 32] = taps3_r;
            wire unused_w;
            assign unused_w = ^{product_w[47:17], cascade_w};
        end
    endgenerate
    genvar channel;
    generate
        for (channel = 0; channel < 4; channel = channel+1) begin : g_channel
            wire [99:0] products_w;
            for (tap = 0; tap < 4; tap = tap+1) begin : g_color
                wire [47:0] product_w;
                wire [47:0] cascade_w;
                edrv32_apm_gpu2_head u_color (
                    .clk_i(clk_i),
                    .enable_i(1'b1),
                    .x_i({8'b0, weights_w[tap*17 +: 17]}),
                    .y_i({10'b0, delayed_taps_w[tap*32+channel*8 +: 8]}),
                    .unused_cpi_i(48'b0),
                    .cpo_o(cascade_w),
                    .p_o(product_w)
                );
                assign products_w[tap*25 +: 25] = product_w[24:0];
                wire unused_w;
                assign unused_w = ^{product_w[47:25], cascade_w};
            end
            reg [25:0] sum01_r;
            reg [25:0] sum23_r;
            reg [26:0] sum_r;
            reg [7:0] color_r;
            wire [27:0] rounded_w;
            assign rounded_w = {1'b0, sum_r} + 28'd32768;
            always @(posedge clk_i) begin
                sum01_r <= {1'b0, products_w[24:0]} + {1'b0, products_w[49:25]};
                sum23_r <= {1'b0, products_w[74:50]} + {1'b0, products_w[99:75]};
                sum_r <= {1'b0, sum01_r} + {1'b0, sum23_r};
                color_r <= rounded_w[23:16];
            end
            assign rgba_o[channel*8 +: 8] = color_r;
            wire unused_w;
            assign unused_w = ^{rounded_w[27:24], rounded_w[15:0]};
        end
    endgenerate
endmodule
