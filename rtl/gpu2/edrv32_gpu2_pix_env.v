// File: edrv32_gpu2_pix_env.v
// Spec: gpu-v2-spec 2.9; approved 32-APM P microstructure.
// Description: Four APMs, nine sampling edges, II1 texture environment lane.
//              INTERPOLATE uses a difference product; scale precedes the sole rounding.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_env (
    // Clock and control validity; payload registers are not reset.
    input wire clk_i,
    input wire rst_n_i,
    input wire flush_i,
    input wire valid_i,
    output wire valid_o,

    // Format-expanded colors and immutable texture environment state.
    input wire [31:0] previous_i,
    input wire [31:0] texture_i,
    input wire [31:0] primary_i,
    input wire [31:0] constant_i,
    input wire enable_i,
    input wire [2:0] base_format_i,
    input wire [2:0] mode_i,
    input wire [30:0] combine_i,
    output wire [31:0] color_o
);
    wire [95:0] arguments_w;
    wire [31:0] functions_w;
    wire dot_w;
    wire [3:0] scale_w;
    edrv32_gpu2_pix_env_args u_arguments (
        .previous_i(previous_i),
        .texture_i(texture_i),
        .primary_i(primary_i),
        .constant_i(constant_i),
        .enable_i(enable_i),
        .base_format_i(base_format_i),
        .mode_i(mode_i),
        .combine_i(combine_i),
        .arguments_o(arguments_w),
        .functions_o(functions_w),
        .dot_o(dot_w),
        .scale_o(scale_w)
    );
    edrv32_gpu2_pix_env_math u_math (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(flush_i),
        .valid_i(valid_i),
        .valid_o(valid_o),
        .arguments_i(arguments_w),
        .functions_i(functions_w),
        .dot_i(dot_w),
        .scale_i(scale_w),
        .color_o(color_o)
    );
endmodule
