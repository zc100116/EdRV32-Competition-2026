// File: edrv32_gpu2_tile_mip_mix.v
// Spec: gpu-v2-spec 2.8, R((a*(256-f)+b*f)/256) across mip levels.
// Description: Dedicated final mip interpolation preserves the two bilinear pipes' II1.
//              Eight existing native APMs, one rounding point, four edges, II1.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_mip_mix (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Two filtered unpremultiplied RGBA8 colors and Q8 mip fraction.
    input wire valid_i,
    input wire [31:0] color0_i,
    input wire [31:0] color1_i,
    input wire [7:0] fraction_i,

    // Final mip-filtered RGBA8.
    output wire valid_o,
    output wire [31:0] color_o
);
    wire [8:0] weight0_w;
    assign weight0_w = 9'd256 - {1'b0, fraction_i};
    genvar channel;
    generate
        for (channel = 0; channel < 4; channel = channel+1) begin : g_channel
            wire [47:0] unused_product0_w;
            wire [47:0] unused_product1_w;
            wire [47:0] unused_cascade0_w;
            wire [47:0] unused_cascade1_w;
            edrv32_apm_gpu2_head u_color0 (
                .clk_i(clk_i),
                .enable_i(1'b1),
                .x_i({17'b0, color0_i[channel*8 +: 8]}),
                .y_i({9'b0, weight0_w}),
                .unused_cpi_i(48'b0),
                .cpo_o(unused_cascade0_w),
                .p_o(unused_product0_w)
            );
            edrv32_apm_gpu2_head u_color1 (
                .clk_i(clk_i),
                .enable_i(1'b1),
                .x_i({17'b0, color1_i[channel*8 +: 8]}),
                .y_i({10'b0, fraction_i}),
                .unused_cpi_i(48'b0),
                .cpo_o(unused_cascade1_w),
                .p_o(unused_product1_w)
            );
            wire [16:0] sum_w;
            assign sum_w = {1'b0, unused_product0_w[15:0]} +
                {1'b0, unused_product1_w[15:0]} + 17'd128;
            reg [7:0] color_r;
            always @(posedge clk_i) begin
                color_r <= sum_w[15:8];
            end
            assign color_o[channel*8 +: 8] = color_r;
            wire unused_w;
            assign unused_w = ^{sum_w[16], sum_w[7:0]};
        end
    endgenerate
    reg [3:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 4'b0;
        else valid_r <= {valid_r[2:0], valid_i};
    end
    assign valid_o = valid_r[3];
endmodule
