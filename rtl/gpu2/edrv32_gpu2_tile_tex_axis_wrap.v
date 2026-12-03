// File: edrv32_gpu2_tile_tex_axis_wrap.v
// Spec: gpu-v2-spec 2.8 (nearest/linear taps, wrap), 2.11 (mirror, linear sizes).
// Description: Select wrapped or clamped taps from a prepared Q8 axis. Size masks and
//              clamp maxima are supplied by the preceding pipeline stage.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis_wrap (
    // Prepared axis from the offset half.
    input wire sign_i,
    input wire huge_i,
    input wire [11:0] position0_i,
    input wire [7:0] fraction_i,

    // Per-level size and wrap controls, shared across lanes.
    input wire [3:0] size_log2_i,
    input wire [9:0] size_mask_i,
    input wire [9:0] clamp_max_i,
    input wire [1:0] wrap_i,

    // Tap indices and the unchanged Q8 fraction.
    output wire [9:0] index0_o,
    output wire [9:0] index1_o,
    output wire [7:0] fraction_o
);
    wire [11:0] position1_w;
    wire negative0_w;
    wire negative1_w;
    assign position1_w = position0_i + 12'd1;
    assign negative0_w = huge_i ? sign_i : position0_i[11];
    assign negative1_w = huge_i ? sign_i : position1_w[11];
    assign fraction_o = fraction_i;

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
        input clamp_huge_i;
        input [9:0] maximum_i;
        begin
            if (negative_i) clamp_index = 10'd0;
            else if (clamp_huge_i || position_i[11:10] != 2'd0 || position_i[9:0] > maximum_i)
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
                index0_r = position0_i[9:0] & size_mask_i;
                index1_r = position1_w[9:0] & size_mask_i;
            end
            2'd2: begin
                index0_r = mirror_index(position0_i, size_log2_i, size_mask_i);
                index1_r = mirror_index(position1_w, size_log2_i, size_mask_i);
            end
            default: begin
                index0_r = clamp_index(position0_i, negative0_w, huge_i, clamp_max_i);
                index1_r = clamp_index(position1_w, negative1_w, huge_i, clamp_max_i);
            end
        endcase
    end
    assign index0_o = index0_r;
    assign index1_o = index1_r;
endmodule
