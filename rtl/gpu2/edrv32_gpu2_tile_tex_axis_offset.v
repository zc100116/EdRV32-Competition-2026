// File: edrv32_gpu2_tile_tex_axis_offset.v
// Spec: gpu-v2-spec 2.8 (Q8 texel coordinates), 2.11 (rectangle coordinates).
// Description: Restore the coordinate sign and subtract the optional half texel with
//              one modular add. Prepare the integer position, fraction and clamp sign.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis_offset (
    // Rounded Q8 magnitude from the shift half and the filtering mode.
    input wire sign_i,
    input wire [21:0] value_i,
    input wire beyond_i,
    input wire filter_linear_i,

    // Prepared axis: 22 bits carried across the offset/wrap boundary.
    output wire sign_o,
    output wire huge_o,
    output wire [11:0] position0_o,
    output wire [7:0] fraction_o
);
    wire [22:0] operand_w;
    wire [22:0] bias_w;
    wire [22:0] offset_w;
    assign operand_w = sign_i ? ~{1'b0, value_i} : {1'b0, value_i};
    assign bias_w = sign_i ? (filter_linear_i ? 23'h7fff81 : 23'd1) :
        (filter_linear_i ? 23'h7fff80 : 23'd0);
    assign offset_w = operand_w + bias_w;

    assign sign_o = sign_i;
    assign huge_o = beyond_i || (offset_w[22:19] != {4{offset_w[22]}});
    assign position0_o = offset_w[19:8];
    assign fraction_o = offset_w[7:0];
endmodule
