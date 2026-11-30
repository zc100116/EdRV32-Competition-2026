// File: edrv32_gpu2_tile_fixed_multiply.v
// Spec: gpu-v2-spec 2.6; G2-08 B1 fixed setup pipeline.
// Description: Final registered boundary for an exact setup arithmetic core.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fixed_multiply (
    input wire clk_i,
    input wire rst_n_i,
    input wire [48:0] a_i,
    input wire [32:0] b_i,
    input wire [9:0] exponent_a_i,
    input wire [9:0] exponent_b_i,
    output wire [81:0] product_o,
    output wire [9:0] exponent_o,
    output wire [32:0] q31_o
);
    wire [81:0] product_w;
    reg [81:0] product_r;
    wire [9:0] exponent_w;
    reg [9:0] exponent_r;
    wire [32:0] q31_w;
    reg [32:0] q31_r;
    wire unused_valid_w;
    edrv32_gpu2_tile_multiply u_core (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .valid_i(1'b1),
                .a_i(a_i),
                .b_i(b_i),
                .exponent_a_i(exponent_a_i),
                .exponent_b_i(exponent_b_i),
                .write_product_o(product_w),
                .write_exponent_o(exponent_w),
                .write_q31_o(q31_w),
                .write_valid_o(unused_valid_w)
    );
    always @(posedge clk_i) begin
        product_r <= product_w;
        exponent_r <= exponent_w;
        q31_r <= q31_w;
    end
    assign product_o = product_r;
    assign exponent_o = exponent_r;
    assign q31_o = q31_r;
endmodule
