// File: edrv32_gpu2_tile_tex_axis.v
// Spec: gpu-v2-spec 2.8 (nearest/linear taps, wrap), 2.11 (mirror, rectangle coordinates).
// Description: Wrap of the two tap positions of a texture axis (after
//              edrv32_gpu2_tile_tex_axis_offset): REPEAT/MIRRORED_REPEAT/CLAMP.
//              Combinational.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis (
    // Tap positions and clamp terms from tex_axis_offset.
    input wire [11:0] position0_i,
    input wire [11:0] position1_i,
    input wire huge_i,
    input wire negative0_i,
    input wire negative1_i,

    // Level size: POT log2 (0..10), or a linear-layout size-1 (CLAMP only).
    input wire [3:0] size_log2_i,
    input wire linear_size_i,
    input wire [9:0] size_minus1_i,

    // Wrap 0 REPEAT, 1 CLAMP, 2 MIRRORED.
    input wire [1:0] wrap_i,

    // Tap indices (second = first+1 before wrap).
    output wire [9:0] index0_o,
    output wire [9:0] index1_o
);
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
        input far_i;
        input [9:0] maximum_i;
        begin
            if (negative_i) clamp_index = 10'd0;
            else if (far_i || position_i[11:10] != 2'd0 || position_i[9:0] > maximum_i)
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
                index0_r = position0_i[9:0] & size_mask_w;
                index1_r = position1_i[9:0] & size_mask_w;
            end
            2'd2: begin
                index0_r = mirror_index(position0_i, size_log2_i, size_mask_w);
                index1_r = mirror_index(position1_i, size_log2_i, size_mask_w);
            end
            default: begin
                index0_r = clamp_index(position0_i, negative0_i, huge_i, clamp_max_w);
                index1_r = clamp_index(position1_i, negative1_i, huge_i, clamp_max_w);
            end
        endcase
    end
    assign index0_o = index0_r;
    assign index1_o = index1_r;
endmodule
