// File: edrv32_gpu2_tile_add.v
// Spec: gpu-v2-spec 2.6.3-5; G2-08 A final arithmetic register absorption.
// Description: Raw signed82 numerator addition/subtraction or guarded BF48 addition.
//              First edge aligns operands; scratch owns the second full-result edge.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_add (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // bf=1 selects low signed48 fields; bf=0 uses complete raw signed82 fields.
    input wire valid_i,
    input wire bf_i,
    input wire difference_i,
    input wire subtract_i,
    input wire [81:0] a_i,
    input wire [81:0] b_i,
    input wire [9:0] exponent_a_i,
    input wire [9:0] exponent_b_i,
    input wire [9:0] common_exponent_i,

    // One zero BF operand must preserve the other representation through later N48.
    output wire write_valid_o,
    output wire [81:0] write_sum_o,
    output wire [9:0] write_exponent_o,
    output wire write_passthrough_o
);
    wire [9:0] maximum_w;
    wire [9:0] gap_a_w;
    wire [9:0] gap_b_w;
    wire [51:0] aligned_a_w;
    wire [51:0] aligned_b_w;
    assign maximum_w = difference_i ? common_exponent_i :
        ($signed(exponent_a_i) > $signed(exponent_b_i) ? exponent_a_i : exponent_b_i);
    assign gap_a_w = maximum_w - exponent_a_i;
    assign gap_b_w = maximum_w - exponent_b_i;
    edrv32_gpu2_tile_align48 u_align_a (
        .mantissa_i(a_i[47:0]),
        .gap_i(gap_a_w),
        .guard_i(!difference_i),
        .negate_i(1'b0),
        .aligned_o(aligned_a_w)
    );
    edrv32_gpu2_tile_align48 u_align_b (
        .mantissa_i(b_i[47:0]),
        .gap_i(gap_b_w),
        .guard_i(!difference_i),
        .negate_i(difference_i && subtract_i),
        .aligned_o(aligned_b_w)
    );
    reg valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 1'b0;
        else valid_r <= valid_i;
    end
    reg [81:0] a_r;
    reg [81:0] b_r;
    reg [9:0] exponent_r;
    reg passthrough_r;
    always @(posedge clk_i) begin
        if (!bf_i) begin
            a_r <= a_i;
            b_r <= subtract_i ? -b_i : b_i;
            exponent_r <= exponent_a_i;
            passthrough_r <= 1'b0;
        end else if (difference_i) begin
            // Step 3: shared three-vertex exponent, without ADD's three guards.
            a_r <= {{30{aligned_a_w[51]}}, aligned_a_w};
            b_r <= {{30{aligned_b_w[51]}}, aligned_b_w};
            exponent_r <= common_exponent_i;
            passthrough_r <= 1'b0;
        end else if (a_i[47:0] == 48'b0) begin
            a_r <= {{34{b_i[47]}}, b_i[47:0]};
            b_r <= 82'b0;
            exponent_r <= b_i[47:0] == 48'b0 ? 10'b0 : exponent_b_i;
            passthrough_r <= 1'b1;
        end else if (b_i[47:0] == 48'b0) begin
            a_r <= {{34{a_i[47]}}, a_i[47:0]};
            b_r <= 82'b0;
            exponent_r <= exponent_a_i;
            passthrough_r <= 1'b1;
        end else begin
            a_r <= {{30{aligned_a_w[51]}}, aligned_a_w};
            b_r <= {{30{aligned_b_w[51]}}, aligned_b_w};
            exponent_r <= maximum_w - 10'd3;
            passthrough_r <= 1'b0;
        end
    end
    assign write_valid_o = valid_r;
    assign write_sum_o = a_r + b_r;
    assign write_exponent_o = exponent_r;
    assign write_passthrough_o = passthrough_r;
endmodule
