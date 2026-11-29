// File: edrv32_gpu2_tile_align48.v
// Spec: gpu-v2-spec 2.6.3-4, half-away alignment with three guard bits.
// Description: R(m*8/2^gap), retaining the rounding bit through three radix4 mux levels.
//              Large exponent gaps produce exact rounded zero, without a saturated shift.
// Clock domain: combinational, used in clk_gpu.
module edrv32_gpu2_tile_align48 (
    // Signed48 mantissa and nonnegative exponent gap from the common maximum.
    input wire [47:0] mantissa_i,
    input wire [9:0] gap_i,
    input wire guard_i,

    // Full aligned signed52 operand, including three guard bits.
    output wire [51:0] aligned_o
);
    wire [47:0] magnitude_w;
    wire [52:0] value_w;
    wire [52:0] shift1_w;
    wire [52:0] shift4_w;
    wire [52:0] shift16_w;
    wire [52:0] shifted_w;
    wire [52:0] rounded_w;
    assign magnitude_w = mantissa_i[47] ? -mantissa_i : mantissa_i;
    assign value_w = guard_i ? {1'b0, magnitude_w, 4'b0} : {4'b0, magnitude_w, 1'b0};
    assign shift1_w = gap_i[1] ?
        (gap_i[0] ? {3'b0, value_w[52:3]} : {2'b0, value_w[52:2]}) :
        (gap_i[0] ? {1'b0, value_w[52:1]} : value_w);
    assign shift4_w = gap_i[3] ?
        (gap_i[2] ? {12'b0, shift1_w[52:12]} : {8'b0, shift1_w[52:8]}) :
        (gap_i[2] ? {4'b0, shift1_w[52:4]} : shift1_w);
    assign shift16_w = gap_i[5] ?
        (gap_i[4] ? {48'b0, shift4_w[52:48]} : {32'b0, shift4_w[52:32]}) :
        (gap_i[4] ? {16'b0, shift4_w[52:16]} : shift4_w);
    assign shifted_w = |gap_i[9:6] ? 53'b0 : shift16_w;
    assign rounded_w = {1'b0, shifted_w[52:1]} + {52'b0, shifted_w[0]};
    assign aligned_o = mantissa_i[47] ? -rounded_w[51:0] : rounded_w[51:0];
    wire unused_w;
    assign unused_w = rounded_w[52];
endmodule
