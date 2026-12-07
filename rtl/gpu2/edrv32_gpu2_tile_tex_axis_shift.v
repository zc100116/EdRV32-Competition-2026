// File: edrv32_gpu2_tile_tex_axis_shift.v
// Spec: gpu-v2-spec 2.8 (Q8 texel coordinate), 2.11 (rectangle coordinates).
// Description: Second part of a texture axis shift (after edrv32_gpu2_tile_tex_axis_mag):
//              shift of the base magnitude to Q8 texels (R-shift for normalized
//              coordinates, arithmetic right shift for rectangles) as sign, low 22 bits of
//              the magnitude and a "beyond" flag for higher bits. Input contract:
//              normalized coordinates have |m| < 2^18 (any amount); rectangle coordinates
//              are signed33 with amounts 8..18. Combinational.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis_shift (
    // Base magnitude, sign and clamped amount from tex_axis_mag. Positive amounts shift
    // right with rounding half away from zero (model setup.shift); negative amounts left.
    input wire sign_i,
    input wire [31:0] magnitude_i,
    input wire [5:0] amount_i,
    // Rectangle (2.11): floor(m / 2^A) instead of rounding.
    input wire floor_i,

    // Rounded Q8 magnitude (low 22 bits), its sign, and whether higher bits are set.
    output wire sign_o,
    output wire [21:0] value_o,
    output wire beyond_o
);
    // T = floor(B * 2^(1-A)) from {B, 21 zeros} >> (A+20); c = (T+1) >> 1 when rounding,
    // (T + 2*sign) >> 1 for floor.
    wire [5:0] right_w;
    assign right_w = amount_i + 6'd20;
    wire [52:0] spread_w;
    assign spread_w = {magnitude_i, 21'b0} >> right_w;
    wire [22:0] rounded_w;
    assign rounded_w = {1'b0, spread_w[21:0]} + (floor_i ? {21'd0, sign_i, 1'b0} : 23'd1);
    // T bits above 21 are covered by beyond_o; bit 0 of T+1 is dropped by the >>1.
    wire [31:0] unused_spread_w;
    assign unused_spread_w = {spread_w[52:22], rounded_w[0]};

    // Bits of T at 22 and above exist iff msb(B) >= A + 21 (tree, timing rule A1).
    wire nonzero_w;
    wire [6:0] msb_w;
    edrv32_gpu2_tile_msb u_msb (
        .value_i({96'd0, magnitude_i}),
        .nonzero_o(nonzero_w),
        .index_o(msb_w)
    );
    wire unused_msb_w;
    assign unused_msb_w = msb_w[6];

    assign sign_o = sign_i;
    assign value_o = rounded_w[22:1];
    assign beyond_o = nonzero_w &&
        {msb_w[5], msb_w[5:0]} >= {amount_i[5], amount_i} + 7'd21;
endmodule
