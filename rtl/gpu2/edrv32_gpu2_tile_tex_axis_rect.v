// File: edrv32_gpu2_tile_tex_axis_rect.v
// Spec: gpu-v2-spec 2.11 (rectangle coordinates R-shifted by 8+k).
// Description: Shift half of the second-lane axis of a nearest rectangle pixel pair:
//              signed33 Q16.16 level-0 coordinate, amount 8..18. Same outputs as
//              edrv32_gpu2_tile_tex_axis_shift for these inputs. Combinational.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis_rect (
    // Coordinate and amount 8+k.
    input wire [32:0] mantissa_i,
    input wire [4:0] amount_i,

    // Rounded Q8 magnitude (low 22 bits), its sign, and whether higher bits are set.
    output wire sign_o,
    output wire [21:0] value_o,
    output wire beyond_o
);
    wire sign_w;
    wire [31:0] magnitude_w;
    // Mantissas are at least -2^31, whose 32-bit negation is the magnitude 2^31.
    assign sign_w = mantissa_i[32];
    assign magnitude_w = sign_w ? (~mantissa_i[31:0] + 32'd1) : mantissa_i[31:0];

    // T = |m| >> (A-1), c = (T+1) >> 1; only the low 21 bits of c and a "beyond" flag.
    wire [4:0] right_w;
    assign right_w = amount_i - 5'd1;
    wire [31:0] spread_w;
    assign spread_w = magnitude_w >> right_w;
    wire [22:0] rounded_w;
    assign rounded_w = {1'b0, spread_w[21:0]} + 23'd1;
    wire [21:0] value_w;
    assign value_w = rounded_w[22:1];
    wire beyond_w;
    assign beyond_w = spread_w[31:22] != 10'd0;
    // Bit 0 of T+1 is dropped by the >>1.
    wire unused_rounded_w;
    assign unused_rounded_w = rounded_w[0];
    assign sign_o = sign_w;
    assign value_o = value_w;
    assign beyond_o = beyond_w;
endmodule
