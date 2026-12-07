// File: edrv32_gpu2_tile_tex_axis_mag.v
// Spec: gpu-v2-spec 2.8 (Q8 texel coordinate), 2.11 (rectangle coordinates).
// Description: First part of a texture axis shift: the base magnitude of the coordinate
//              mantissa and the clamped shift amount (registered before
//              edrv32_gpu2_tile_tex_axis_shift; timing rule: one carry chain per stage).
//              Combinational.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis_mag (
    // Coordinate m*2^e; amount = -e-8-log2(level size). floor: rectangle (2.11).
    input wire [32:0] mantissa_i,
    input wire [10:0] amount_i,
    input wire floor_i,

    // Base B (|m| when rounding; m or |m|-1 = ~m when flooring), sign, clamped amount.
    output wire sign_o,
    output wire [31:0] magnitude_o,
    output wire [5:0] amount_o
);
    // Every result is floor((B + bias) / 2^A) of a base B: rounding uses B = |m| and
    // bias 2^(A-1); floor uses B = m for m >= 0 and, for m < 0, the magnitude
    // ceil(|m| / 2^A) = floor((|m|-1) / 2^A) + 1 with |m|-1 = ~m (no carry chain).
    // Mantissas are at least -2^31, whose 32-bit negation is the magnitude 2^31.
    assign sign_o = mantissa_i[32];
    assign magnitude_o = mantissa_i[32] ? (~mantissa_i[31:0] + {31'd0, !floor_i}) :
        mantissa_i[31:0];
    // Amounts outside [-20, 19] give the same low 20 bits and clamp decision (contract).
    assign amount_o = (amount_i[10] && amount_i < 11'h7ec) ? 6'h2c :
        (!amount_i[10] && amount_i > 11'd19) ? 6'd19 : amount_i[5:0];
endmodule
