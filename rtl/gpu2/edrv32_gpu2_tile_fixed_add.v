// File: edrv32_gpu2_tile_fixed_add.v
// Spec: gpu-v2-spec 2.6; G2-08 B1 fixed setup pipeline.
// Description: Final registered boundary for an exact setup arithmetic core.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fixed_add (
    input wire clk_i,
    input wire rst_n_i,
    input wire bf_i,
    input wire difference_i,
    input wire subtract_i,
    input wire [81:0] a_i,
    input wire [81:0] b_i,
    input wire [9:0] exponent_a_i,
    input wire [9:0] exponent_b_i,
    input wire [9:0] common_exponent_i,
    output wire [81:0] sum_o,
    output wire [9:0] exponent_o,
    output wire [0:0] passthrough_o
);
    wire [81:0] sum_w;
    reg [81:0] sum_r;
    wire [9:0] exponent_w;
    reg [9:0] exponent_r;
    wire [0:0] passthrough_w;
    reg [0:0] passthrough_r;
    wire unused_valid_w;
    edrv32_gpu2_tile_add u_core (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .valid_i(1'b1),
                .bf_i(bf_i),
                .difference_i(difference_i),
                .subtract_i(subtract_i),
                .a_i(a_i),
                .b_i(b_i),
                .exponent_a_i(exponent_a_i),
                .exponent_b_i(exponent_b_i),
                .common_exponent_i(common_exponent_i),
                .write_sum_o(sum_w),
                .write_exponent_o(exponent_w),
                .write_passthrough_o(passthrough_w),
                .write_valid_o(unused_valid_w)
    );
    always @(posedge clk_i) begin
        sum_r <= sum_w;
        exponent_r <= exponent_w;
        passthrough_r <= passthrough_w;
    end
    assign sum_o = sum_r;
    assign exponent_o = exponent_r;
    assign passthrough_o = passthrough_r;
endmodule
