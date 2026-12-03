// File: edrv32_gpu2_tile_tex_axis.v
// Spec: gpu-v2-spec 2.8 (Q8 texel coordinate, nearest/linear taps, wrap), 2.11 (mirror).
// Description: One texture axis: R-shift of the coordinate mantissa to Q8 texels, linear
//              half-texel offset, tap pair and fraction, REPEAT/MIRRORED_REPEAT/CLAMP.
//              Combinational; the caller registers the result.
// Clock domain: none (combinational).
module edrv32_gpu2_tile_tex_axis (
    // Coordinate m*2^e; amount = -e-8-log2(level size). Positive amounts shift right with
    // rounding half away from zero (model setup.shift); negative amounts shift left.
    input wire [32:0] mantissa_i,
    input wire [10:0] amount_i,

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
    wire sign_w;
    wire [32:0] magnitude_w;
    assign sign_w = mantissa_i[32];
    assign magnitude_w = sign_w ? (~mantissa_i + 33'd1) : mantissa_i;

    // amount > 0: (|m| + 2^(A-1)) >> A; amounts above 34 always give zero.
    wire right_mode_w;
    assign right_mode_w = !amount_i[10] && amount_i != 11'd0;
    wire [5:0] right_w;
    assign right_w = (amount_i[9:0] > 10'd34) ? 6'd34 : amount_i[5:0];
    wire [34:0] half_w;
    assign half_w = 35'd1 << (right_w - 6'd1);
    wire [34:0] sum_w;
    assign sum_w = {2'b0, magnitude_w} + half_w;
    wire [34:0] right_result_w;
    assign right_result_w = sum_w >> right_w;

    // amount <= 0: keep the low 40 bits exactly and flag any bit beyond them.
    wire [10:0] left_amount_w;
    assign left_amount_w = ~amount_i + 11'd1;
    wire [5:0] left_w;
    assign left_w = (left_amount_w > 11'd40) ? 6'd40 : left_amount_w[5:0];
    wire [79:0] left_full_w;
    assign left_full_w = {47'b0, magnitude_w} << left_w;
    wire left_overflow_w;
    assign left_overflow_w = (|left_full_w[79:40]) || (left_amount_w > 11'd40 && |magnitude_w);

    wire [39:0] shifted_w;
    assign shifted_w = right_mode_w ? {5'b0, right_result_w} : left_full_w[39:0];

    // Signed Q8 coordinate modulo 2^41; "huge" marks values beyond any clamp decision.
    wire [40:0] coordinate_w;
    assign coordinate_w = sign_w ? (~{1'b0, shifted_w} + 41'd1) : {1'b0, shifted_w};
    wire [40:0] offset_w;
    assign offset_w = filter_linear_i ? coordinate_w - 41'd128 : coordinate_w;
    wire huge_w;
    assign huge_w = (!right_mode_w && left_overflow_w) ||
                    (offset_w[40:19] != {22{offset_w[40]}});
    wire negative0_w;
    wire negative1_w;

    assign fraction_o = offset_w[7:0];

    // Integer tap positions; low bits are exact modulo 2^11 even when huge.
    wire [11:0] position0_w;
    wire [11:0] position1_w;
    assign position0_w = offset_w[19:8];
    assign position1_w = offset_w[19:8] + 12'd1;
    assign negative0_w = huge_w ? sign_w : position0_w[11];
    assign negative1_w = huge_w ? sign_w : position1_w[11];

    // 10-bit arithmetic: 1<<10 wraps to 0, so size 1024 gives the full mask 0x3ff.
    wire [9:0] size_mask_w;
    assign size_mask_w = (10'd1 << size_log2_i) - 10'd1;
    wire [9:0] clamp_max_w;
    assign clamp_max_w = linear_size_i ? size_minus1_i : size_mask_w;

    // MIRRORED_REPEAT: period 2^(s+1), upper half reflected.
    function [9:0] mirror_index;
        input [11:0] position;
        input [3:0] log2;
        input [9:0] mask;
        begin
            mirror_index = position[log2] ? (~position[9:0] & mask) : (position[9:0] & mask);
        end
    endfunction

    // CLAMP_TO_EDGE: negative -> 0, beyond the edge -> size-1.
    function [9:0] clamp_index;
        input [11:0] position;
        input negative;
        input huge;
        input [9:0] maximum;
        begin
            if (negative) clamp_index = 10'd0;
            else if (huge || position[11:10] != 2'd0 || position[9:0] > maximum)
                clamp_index = maximum;
            else clamp_index = position[9:0];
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
