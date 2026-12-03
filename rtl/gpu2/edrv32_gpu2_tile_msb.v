// File: edrv32_gpu2_tile_msb.v
// Spec: gpu-v2-spec 2.6 (normalization lengths); rewrite microarchitecture 5 (timing).
// Description: Index of the most significant one of a 128-bit value as a radix-4 tree
//              (about five LUT levels for 128 bits, fewer for zero-padded inputs) instead of
//              a linear priority chain. Index 0 and nonzero 0 for a zero value. Callers pad
//              narrower values with zeros; synthesis removes the constant branches.
// Clock domain: combinational clk_gpu datapath.
module edrv32_gpu2_tile_msb (
    // Value and its most significant one.
    input wire [127:0] value_i,
    output wire nonzero_o,
    output wire [6:0] index_o
);
    // Highest set bit of four (bit 0 or none: 0).
    function [1:0] top4;
        input [3:1] a_i;
        begin
            top4 = a_i[3] ? 2'd3 : a_i[2] ? 2'd2 : a_i[1] ? 2'd1 : 2'd0;
        end
    endfunction

    // Level 0: 32 groups of 4 bits.
    wire [31:0] any0_w;
    wire [63:0] pos0_w;
    // Level 1: 8 groups of 4 level-0 groups (4-bit positions).
    wire [7:0] any1_w;
    wire [31:0] pos1_w;
    // Level 2: 2 groups of 4 level-1 groups (6-bit positions).
    wire [1:0] any2_w;
    wire [11:0] pos2_w;
    genvar g;
    generate
        for (g = 0; g < 32; g = g + 1) begin : g_l0
            assign any0_w[g] = value_i[g*4 +: 4] != 4'd0;
            assign pos0_w[g*2 +: 2] = top4(value_i[g*4+1 +: 3]);
        end
        for (g = 0; g < 8; g = g + 1) begin : g_l1
            wire [1:0] sel_w;
            wire [7:0] pos_w;
            assign pos_w = pos0_w[g*8 +: 8];
            assign sel_w = top4(any0_w[g*4+1 +: 3]);
            assign any1_w[g] = any0_w[g*4 +: 4] != 4'd0;
            assign pos1_w[g*4 +: 4] = {sel_w, sel_w == 2'd3 ? pos_w[7:6] :
                sel_w == 2'd2 ? pos_w[5:4] : sel_w == 2'd1 ? pos_w[3:2] : pos_w[1:0]};
        end
        for (g = 0; g < 2; g = g + 1) begin : g_l2
            wire [1:0] sel_w;
            wire [15:0] pos_w;
            assign pos_w = pos1_w[g*16 +: 16];
            assign sel_w = top4(any1_w[g*4+1 +: 3]);
            assign any2_w[g] = any1_w[g*4 +: 4] != 4'd0;
            assign pos2_w[g*6 +: 6] = {sel_w, sel_w == 2'd3 ? pos_w[15:12] :
                sel_w == 2'd2 ? pos_w[11:8] : sel_w == 2'd1 ? pos_w[7:4] : pos_w[3:0]};
        end
    endgenerate

    // Level 3: the two halves.
    assign nonzero_o = any2_w != 2'd0;
    assign index_o = any2_w[1] ? {1'b1, pos2_w[11:6]} : {1'b0, pos2_w[5:0]};
endmodule
