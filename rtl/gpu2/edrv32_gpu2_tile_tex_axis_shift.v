// File: edrv32_gpu2_tile_tex_axis_shift.v
// Spec: gpu-v2-spec 2.8 (Q8 texel coordinate), 2.11 (rectangle coordinates).
// Description: First half of a texture axis: shift of the coordinate mantissa to Q8
//              texels (R-shift for normalized coordinates, arithmetic right shift for
//              rectangles) as sign, low 22 bits of the magnitude and a "beyond" flag for
//              higher bits. Input contract: normalized coordinates have |m| < 2^18 (any
//              amount); rectangle coordinates are signed33 with amounts 8..18.
//              Combinational.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis_shift (
    // Coordinate m*2^e; amount = -e-8-log2(level size). Positive amounts shift right with
    // rounding half away from zero (model setup.shift); negative amounts shift left.
    input wire [32:0] mantissa_i,
    input wire [10:0] amount_i,
    // Rectangle (2.11): floor(m / 2^A) instead of rounding.
    input wire floor_i,

    // Rounded Q8 magnitude (low 22 bits), its sign, and whether higher bits are set.
    output wire sign_o,
    output wire [21:0] value_o,
    output wire beyond_o
);
    // Every result is floor((B + bias) / 2^A) of a base B: rounding uses B = |m| and
    // bias 2^(A-1); floor uses B = m for m >= 0 and, for m < 0, the magnitude
    // ceil(|m| / 2^A) = floor((|m|-1) / 2^A) + 1 with |m|-1 = ~m (no carry chain).
    wire sign_w;
    wire [31:0] magnitude_w;
    // Mantissas are at least -2^31, whose 32-bit negation is the magnitude 2^31.
    assign sign_w = mantissa_i[32];
    assign magnitude_w = sign_w ? (~mantissa_i[31:0] + {31'd0, !floor_i}) : mantissa_i[31:0];

    // Amounts outside [-20, 19] give the same low 20 bits and clamp decision (contract).
    wire [5:0] amount_w;
    assign amount_w = (amount_i[10] && amount_i < 11'h7ec) ? 6'h2c :
        (!amount_i[10] && amount_i > 11'd19) ? 6'd19 : amount_i[5:0];
    // T = floor(B * 2^(1-A)) from {B, 21 zeros} >> (A+20); c = (T+1) >> 1 when rounding,
    // (T + 2*sign) >> 1 for floor.
    wire [5:0] right_w;
    assign right_w = amount_w + 6'd20;
    wire [52:0] spread_w;
    assign spread_w = {magnitude_w, 21'b0} >> right_w;
    wire [22:0] rounded_w;
    assign rounded_w = {1'b0, spread_w[21:0]} + (floor_i ? {21'd0, sign_w, 1'b0} : 23'd1);
    wire [21:0] value_w;
    assign value_w = rounded_w[22:1];
    // T bits above 21 are covered by beyond_w; bit 0 of T+1 is dropped by the >>1.
    wire [31:0] unused_spread_w;
    assign unused_spread_w = {spread_w[52:22], rounded_w[0]};

    // Bits of T at 22 and above exist iff msb(B) >= A + 21 (tree, timing rule A1).
    wire nonzero_w;
    wire [6:0] msb_w;
    edrv32_gpu2_tile_msb u_msb (
        .value_i({96'd0, magnitude_w}),
        .nonzero_o(nonzero_w),
        .index_o(msb_w)
    );
    wire beyond_w;
    assign beyond_w = nonzero_w && {msb_w[5], msb_w[5:0]} >= {amount_w[5], amount_w} + 7'd21;
    wire unused_msb_w;
    assign unused_msb_w = msb_w[6];

    assign sign_o = sign_w;
    assign value_o = value_w;
    assign beyond_o = beyond_w;
endmodule
