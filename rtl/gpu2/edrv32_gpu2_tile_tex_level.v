// File: edrv32_gpu2_tile_tex_level.v
// Spec: gpu-v2-spec 2.8 (MIN/MAG choice with c, mip-nearest tie, mip-linear levels).
// Description: Signed Q8 lambda and filter state to the sampled level(s), the level filter
//              and the trilinear fraction. A zero fraction or the last level needs one pass.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_level (
    // Lambda is saturated by the producer to signed 13 bits.
    input wire [12:0] lod_i,
    input wire [2:0] min_filter_i,
    input wire mag_filter_i,
    input wire [3:0] level_max_i,

    output wire filter_linear_o,
    output wire [3:0] level0_o,
    output wire [3:0] level1_o,
    output wire trilinear_o,
    output wire [7:0] fraction_o
);
    // c = 0.5 only for LINEAR magnification with a NEAREST-level mip minification.
    wire half_w;
    assign half_w = mag_filter_i && (min_filter_i == 3'd2 || min_filter_i == 3'd4);
    wire magnify_w;
    assign magnify_w = lod_i[12] || (lod_i[11:0] <= {4'b0, half_w, 7'b0});

    // lambda > c >= 0 here; clamp to (levels-1)*256.
    wire [11:0] top_w;
    assign top_w = {level_max_i, 8'b0};
    wire [11:0] clamped_w;
    assign clamped_w = (lod_i[11:0] > top_w) ? top_w : lod_i[11:0];
    // (lambda + 127) >> 8 fits four bits: lambda <= 2560.
    wire [11:0] rounded_w;
    assign rounded_w = clamped_w + 12'd127;
    wire [7:0] unused_rounded_w;
    assign unused_rounded_w = rounded_w[7:0];

    wire mipmap_w;
    wire mip_linear_w;
    assign mipmap_w = !magnify_w && min_filter_i[2:1] != 2'b00;
    assign mip_linear_w = min_filter_i[2];

    assign filter_linear_o = magnify_w ? mag_filter_i : min_filter_i[0];
    assign level0_o = !mipmap_w ? 4'd0 :
                      mip_linear_w ? clamped_w[11:8] : rounded_w[11:8];
    assign level1_o = clamped_w[11:8] + 4'd1;
    assign fraction_o = clamped_w[7:0];
    assign trilinear_o = mipmap_w && mip_linear_w && clamped_w[7:0] != 8'd0;
endmodule
