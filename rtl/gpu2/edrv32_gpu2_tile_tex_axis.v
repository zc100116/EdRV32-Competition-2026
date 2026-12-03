// File: edrv32_gpu2_tile_tex_axis.v
// Spec: gpu-v2-spec 2.8 (Q8 texel coordinate, nearest/linear taps, wrap), 2.11 (mirror,
//       rectangle coordinates).
// Description: Second half of a texture axis (after tex_axis_shift or tex_axis_rect):
//              linear half-texel offset, tap pair and fraction, REPEAT/MIRRORED_REPEAT/CLAMP.
//              Combinational.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis (
    // Rounded Q8 magnitude from the shift half.
    input wire sign_i,
    input wire [21:0] value_i,
    input wire beyond_i,

    // Level size: POT log2 (0..10), or a linear-layout size-1 (CLAMP only).
    input wire [3:0] size_log2_i,
    input wire linear_size_i,
    input wire [9:0] size_minus1_i,

    // Linear filtering subtracts half a texel; wrap 0 REPEAT, 1 CLAMP, 2 MIRRORED.
    input wire filter_linear_i,
    input wire [1:0] wrap_i,

    // Tap indices (second = first+1 before wrap) and Q8 fraction.
    output wire [9:0] index0_o,
    output wire [9:0] index1_o,
    output wire [7:0] fraction_o
);
    // Signed Q8 coordinate modulo 2^23; "huge" marks values beyond any clamp decision.
    wire [22:0] coordinate_w;
    assign coordinate_w = sign_i ? (~{1'b0, value_i} + 23'd1) : {1'b0, value_i};
    wire [22:0] offset_w;
    assign offset_w = filter_linear_i ? coordinate_w - 23'd128 : coordinate_w;
    wire huge_w;
    assign huge_w = beyond_i || (offset_w[22:19] != {4{offset_w[22]}});
    wire negative0_w;
    wire negative1_w;

    assign fraction_o = offset_w[7:0];

    // Integer tap positions; low bits are exact modulo 2^11 even when huge.
    wire [11:0] position0_w;
    wire [11:0] position1_w;
    assign position0_w = offset_w[19:8];
    assign position1_w = offset_w[19:8] + 12'd1;
    assign negative0_w = huge_w ? sign_i : position0_w[11];
    assign negative1_w = huge_w ? sign_i : position1_w[11];

    // 10-bit arithmetic: 1<<10 wraps to 0, so size 1024 gives the full mask 0x3ff.
    wire [9:0] size_mask_w;
    assign size_mask_w = (10'd1 << size_log2_i) - 10'd1;
    wire [9:0] clamp_max_w;
    assign clamp_max_w = linear_size_i ? size_minus1_i : size_mask_w;

    // MIRRORED_REPEAT: period 2^(s+1), upper half reflected.
    function [9:0] mirror_index;
        input [11:0] position_i;
        input [3:0] log2_i;
        input [9:0] mask_i;
        begin
            mirror_index = position_i[log2_i] ? (~position_i[9:0] & mask_i) :
                (position_i[9:0] & mask_i);
        end
    endfunction

    // CLAMP_TO_EDGE: negative -> 0, beyond the edge -> size-1.
    function [9:0] clamp_index;
        input [11:0] position_i;
        input negative_i;
        input huge_i;
        input [9:0] maximum_i;
        begin
            if (negative_i) clamp_index = 10'd0;
            else if (huge_i || position_i[11:10] != 2'd0 || position_i[9:0] > maximum_i)
                clamp_index = maximum_i;
            else clamp_index = position_i[9:0];
        end
    endfunction

    reg [9:0] index0_r;
    reg [9:0] index1_r;
    always @(*) begin
        index0_r = 10'd0;
        index1_r = 10'd0;
        case (wrap_i)
            2'd0: begin
                index0_r = position0_w[9:0] & size_mask_w;
                index1_r = position1_w[9:0] & size_mask_w;
            end
            2'd2: begin
                index0_r = mirror_index(position0_w, size_log2_i, size_mask_w);
                index1_r = mirror_index(position1_w, size_log2_i, size_mask_w);
            end
            default: begin
                index0_r = clamp_index(position0_w, negative0_w, huge_w, clamp_max_w);
                index1_r = clamp_index(position1_w, negative1_w, huge_w, clamp_max_w);
            end
        endcase
    end
    assign index0_o = index0_r;
    assign index1_o = index1_r;
endmodule
