// File: edrv32_gpu2_tile_align48.v
// Spec: gpu-v2-spec 2.6.3-4, half-away alignment with three guard bits.
// Description: Exact guarded/vertex alignment using arithmetic shift, guard and sticky.
//              Rounding and optional negation share one final signed52 adder.
// Clock domain: combinational, used in clk_gpu.
module edrv32_gpu2_tile_align48 (
    // Signed48 mantissa and nonnegative exponent gap from the common maximum.
    input wire [47:0] mantissa_i,
    input wire [9:0] gap_i,
    input wire guard_i,
    input wire negate_i,

    // Full aligned signed52 operand, including three guard bits.
    output wire [51:0] aligned_o
);
    wire [52:0] value_w;
    wire [52:0] shift1_w;
    wire [52:0] shift4_w;
    wire [52:0] shift16_w;
    wire [52:0] shifted_w;
    wire [52:0] discarded_w;
    wire sticky_w;
    wire increment_w;
    assign value_w = guard_i ? {mantissa_i[47], mantissa_i, 4'b0} :
        {{4{mantissa_i[47]}}, mantissa_i, 1'b0};
    assign shift1_w = gap_i[1] ?
        (gap_i[0] ? {{3{value_w[52]}}, value_w[52:3]} :
        {{2{value_w[52]}}, value_w[52:2]}) :
        (gap_i[0] ? {value_w[52], value_w[52:1]} : value_w);
    assign shift4_w = gap_i[3] ?
        (gap_i[2] ? {{12{shift1_w[52]}}, shift1_w[52:12]} :
        {{8{shift1_w[52]}}, shift1_w[52:8]}) :
        (gap_i[2] ? {{4{shift1_w[52]}}, shift1_w[52:4]} : shift1_w);
    assign shift16_w = gap_i[5] ?
        (gap_i[4] ? {{48{shift4_w[52]}}, shift4_w[52:48]} :
        {{32{shift4_w[52]}}, shift4_w[52:32]}) :
        (gap_i[4] ? {{16{shift4_w[52]}}, shift4_w[52:16]} : shift4_w);
    assign shifted_w = |gap_i[9:6] ? {53{value_w[52]}} : shift16_w;
    // Independent constant-threshold terms keep sticky off the barrel-shift chain.
    genvar bit_idx;
    generate
        for (bit_idx = 0; bit_idx < 53; bit_idx = bit_idx+1) begin : g_discarded
            localparam [9:0] POSITION = bit_idx;
            assign discarded_w[bit_idx] = value_w[bit_idx] && gap_i > POSITION;
        end
    endgenerate
    assign sticky_w = |discarded_w;
    // Arithmetic shift floors. At negative ties keep the floor; above ties increment.
    assign increment_w = shifted_w[0] && (!mantissa_i[47] || sticky_w);
    assign aligned_o = (shifted_w[52:1] ^ {52{negate_i}}) +
        {51'b0, increment_w ^ negate_i};
endmodule
