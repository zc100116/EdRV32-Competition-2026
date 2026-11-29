// File: edrv32_gpu2_tile_normalize48.v
// Spec: gpu-v2-spec 2.6.1-5; G2-08 A result register absorption.
// Description: Exact signed82 N48 with the fourth result edge owned by scratch RAM.
//              The write signals settle after edge three; RAM captures them on edge four.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_normalize48 (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Full source intermediate and exponent; accepts one operation every edge.
    input wire valid_i,
    input wire passthrough_i,
    input wire [81:0] mantissa_i,
    input wire [9:0] exponent_i,

    // Direct RAM write, no intervening result register or same-address forwarding.
    output wire write_valid_o,
    output wire [47:0] write_mantissa_o,
    output wire [9:0] write_exponent_o,
    output wire [9:0] write_key_o
);
    wire unused_valid_w;
    wire [47:0] unused_mantissa_w;
    wire [9:0] unused_exponent_w;
    edrv32_gpu2_setup_normalize u_normalize (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(valid_i),
        .passthrough_i(passthrough_i),
        .mantissa_i(mantissa_i),
        .exponent_i(exponent_i),
        .valid_o(unused_valid_w),
        .mantissa_o(unused_mantissa_w),
        .exponent_o(unused_exponent_w),
        .write_valid_o(write_valid_o),
        .write_mantissa_o(write_mantissa_o),
        .write_exponent_o(write_exponent_o),
        .write_key_o(write_key_o)
    );
endmodule
