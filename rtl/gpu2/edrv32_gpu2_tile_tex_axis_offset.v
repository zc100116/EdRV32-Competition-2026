// File: edrv32_gpu2_tile_tex_axis_offset.v
// Spec: gpu-v2-spec 2.8 (Q8 texel coordinate, nearest/linear taps).
// Description: Signed Q8 coordinate with the linear half-texel offset, its two integer tap
//              positions and the fraction (before the wrap in edrv32_gpu2_tile_tex_axis).
//              Negation, offset and the second tap are one adder each, side by side
//              (timing rule: one carry chain per stage). Combinational.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis_offset (
    // Rounded Q8 magnitude from the shift half.
    input wire sign_i,
    input wire [21:0] value_i,
    input wire beyond_i,
    // Linear filtering subtracts half a texel.
    input wire filter_linear_i,

    // Integer tap positions (exact modulo 2^12), "huge" (beyond any clamp decision), the
    // clamp side of each tap, and the Q8 fraction.
    output wire [11:0] position0_o,
    output wire [11:0] position1_o,
    output wire huge_o,
    output wire negative0_o,
    output wire negative1_o,
    output wire [7:0] fraction_o
);
    // offset = +-value - 128*linear modulo 2^23; the second tap adds 256.
    wire [22:0] value_w;
    assign value_w = {1'b0, value_i};
    wire [22:0] k0_w;
    wire [22:0] k1_w;
    assign k0_w = filter_linear_i ? 23'h7fff80 : 23'd0;
    assign k1_w = filter_linear_i ? 23'd128 : 23'd256;
    wire [22:0] offset0_w;
    wire [22:0] offset1_w;
    assign offset0_w = sign_i ? k0_w - value_w : value_w + k0_w;
    assign offset1_w = sign_i ? k1_w - value_w : value_w + k1_w;
    wire huge_w;
    assign huge_w = beyond_i || (offset0_w[22:19] != {4{offset0_w[22]}});
    // Bits above 19 of the second tap and below 8 equal those of the first.
    wire [10:0] unused_offset_w;
    assign unused_offset_w = {offset1_w[22:20], offset1_w[7:0]};

    assign position0_o = offset0_w[19:8];
    assign position1_o = offset1_w[19:8];
    assign huge_o = huge_w;
    assign negative0_o = huge_w ? sign_i : offset0_w[19];
    assign negative1_o = huge_w ? sign_i : offset1_w[19];
    assign fraction_o = offset0_w[7:0];
endmodule
