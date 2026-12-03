// File: edrv32_gpu2_tile_tex_axis_rect.v
// Spec: gpu-v2-spec 2.11 (rectangle coordinates R-shifted by 8+k), 2.8 (nearest tap, wrap).
// Description: Second-lane axis of a nearest rectangle pixel pair: signed32 Q16.16 level-0
//              coordinate, amount 8..18, one nearest index with REPEAT/MIRRORED/CLAMP.
//              Same results as edrv32_gpu2_tile_tex_axis index0 for these inputs.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis_rect (
    // Coordinate and amount 8+k.
    input wire [32:0] mantissa_i,
    input wire [4:0] amount_i,

    // Level size: POT log2 (0..10), or a linear-layout size-1 (CLAMP only).
    input wire [3:0] size_log2_i,
    input wire linear_size_i,
    input wire [9:0] size_minus1_i,
    input wire [1:0] wrap_i,

    output wire [9:0] index_o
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
    // Bit 0 of T+1 is dropped by the >>1; nearest taps ignore the fraction.
    wire [8:0] unused_rounded_w;
    assign unused_rounded_w = {rounded_w[0], coordinate_w[7:0]};

    wire [22:0] coordinate_w;
    assign coordinate_w = sign_w ? (~{1'b0, value_w} + 23'd1) : {1'b0, value_w};
    wire huge_w;
    assign huge_w = beyond_w || (coordinate_w[22:19] != {4{coordinate_w[22]}});
    wire [11:0] position_w;
    assign position_w = coordinate_w[19:8];
    wire negative_w;
    assign negative_w = huge_w ? sign_w : position_w[11];

    wire [9:0] size_mask_w;
    assign size_mask_w = (10'd1 << size_log2_i) - 10'd1;
    wire [9:0] clamp_max_w;
    assign clamp_max_w = linear_size_i ? size_minus1_i : size_mask_w;

    reg [9:0] index_r;
    always @(*) begin
        index_r = 10'd0;
        case (wrap_i)
            2'd0: index_r = position_w[9:0] & size_mask_w;
            2'd2: index_r = position_w[size_log2_i] ? (~position_w[9:0] & size_mask_w) :
                                                      (position_w[9:0] & size_mask_w);
            default: begin
                if (negative_w) index_r = 10'd0;
                else if (huge_w || position_w[11:10] != 2'd0 || position_w[9:0] > clamp_max_w)
                    index_r = clamp_max_w;
                else index_r = position_w[9:0];
            end
        endcase
    end
    assign index_o = index_r;
endmodule
