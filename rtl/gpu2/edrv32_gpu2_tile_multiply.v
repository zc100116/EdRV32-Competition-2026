// File: edrv32_gpu2_tile_multiply.v
// Spec: gpu-v2-spec 2.6; G2-08 A arithmetic result-register absorption.
// Description: Exact signed49 by signed33 full product plus physical exponent.
//              One result per edge; scratch captures the sixth arithmetic edge directly.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_multiply (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Full signed factors and their exponents.
    input wire valid_i,
    input wire [48:0] a_i,
    input wire [32:0] b_i,
    input wire [9:0] exponent_a_i,
    input wire [9:0] exponent_b_i,

    // Direct scratch write signals, no separate result register.
    output wire write_valid_o,
    output wire [81:0] write_product_o,
    output wire [9:0] write_exponent_o,
    // Newton operands only: both factors are zero-extended unsigned32.
    output wire [32:0] write_q31_o
);
    reg [4:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 5'b0;
        else valid_r <= {valid_r[3:0], valid_i};
    end
    reg [9:0] exponent0_r;
    reg [9:0] exponent1_r;
    reg [9:0] exponent2_r;
    reg [9:0] exponent3_r;
    reg [9:0] exponent4_r;
    always @(posedge clk_i) begin
        exponent0_r <= exponent_a_i + exponent_b_i;
        exponent1_r <= exponent0_r;
        exponent2_r <= exponent1_r;
        exponent3_r <= exponent2_r;
        exponent4_r <= exponent3_r;
    end
    edrv32_apm_gpu2_tile_s49xs33 u_product (
        .clk_i(clk_i),
        .a_i(a_i),
        .b_i(b_i),
        .write_product_o(write_product_o),
        .write_q31_o(write_q31_o)
    );
    assign write_valid_o = valid_r[4];
    assign write_exponent_o = exponent4_r;
endmodule
