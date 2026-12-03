// File: edrv32_gpu2_tile_tex_axis.v
// Spec: gpu-v2-spec 2.8 (Q8 texel coordinate, nearest/linear taps, wrap), 2.11 (mirror,
//       rectangle coordinates).
// Description: Second half of a texture axis (after tex_axis_shift or tex_axis_rect):
//              linear half-texel offset, tap pair and fraction, REPEAT/MIRRORED_REPEAT/CLAMP.
//              Combinational.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis (
    // Rounded Q8 magnitude from the shift half.
    input wire sign_i,
    input wire [21:0] value_i,
    input wire beyond_i,

    // Level size: POT log2 (0..10), or a linear-layout size-1 (CLAMP only).
    input wire [3:0] size_log2_i,
    input wire linear_size_i,
    input wire [9:0] size_minus1_i,

    // Linear filtering subtracts half a texel; wrap 0 REPEAT, 1 CLAMP, 2 MIRRORED.
    input wire filter_linear_i,
    input wire [1:0] wrap_i,

    // Tap indices (second = first+1 before wrap) and Q8 fraction.
    output wire [9:0] index0_o,
    output wire [9:0] index1_o,
    output wire [7:0] fraction_o
);
    wire sign_w;
    wire huge_w;
    wire [11:0] position0_w;
    wire [7:0] fraction_w;
    edrv32_gpu2_tile_tex_axis_offset u_offset (
        .sign_i(sign_i),
        .value_i(value_i),
        .beyond_i(beyond_i),
        .filter_linear_i(filter_linear_i),
        .sign_o(sign_w),
        .huge_o(huge_w),
        .position0_o(position0_w),
        .fraction_o(fraction_w)
    );

    // 10-bit arithmetic: size 1024 gives the full mask 0x3ff.
    wire [9:0] size_mask_w;
    wire [9:0] clamp_max_w;
    assign size_mask_w = (10'd1 << size_log2_i) - 10'd1;
    assign clamp_max_w = linear_size_i ? size_minus1_i : size_mask_w;
    edrv32_gpu2_tile_tex_axis_wrap u_wrap (
        .sign_i(sign_w),
        .huge_i(huge_w),
        .position0_i(position0_w),
        .fraction_i(fraction_w),
        .size_log2_i(size_log2_i),
        .size_mask_i(size_mask_w),
        .clamp_max_i(clamp_max_w),
        .wrap_i(wrap_i),
        .index0_o(index0_o),
        .index1_o(index1_o),
        .fraction_o(fraction_o)
    );
endmodule
