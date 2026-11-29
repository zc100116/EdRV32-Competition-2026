// File: edrv32_gpu2_pix_tests.v
// Spec: gpu-v2-spec 2.9 steps 2-5.
// Description: Parallel alpha/stencil/depth comparisons with ordered visibility.
//              Alpha failure suppresses every write; disabled depth cannot write depth.
// Clock domain: combinational in clk_gpu.
module edrv32_gpu2_pix_tests (
    // New fragment and stored tile-buffer values.
    input wire [7:0] alpha_i,
    input wire [23:0] depth_i,
    input wire [23:0] stored_depth_i,
    input wire [7:0] stored_stencil_i,

    // Captured pixel-state fields.
    input wire alpha_enable_i,
    input wire [2:0] alpha_function_i,
    input wire [7:0] alpha_reference_i,
    input wire stencil_enable_i,
    input wire [2:0] stencil_function_i,
    input wire [7:0] stencil_reference_i,
    input wire [7:0] stencil_read_mask_i,
    input wire [7:0] stencil_write_mask_i,
    input wire [2:0] stencil_fail_i,
    input wire [2:0] depth_fail_i,
    input wire [2:0] depth_pass_i,
    input wire depth_enable_i,
    input wire [2:0] depth_function_i,
    input wire depth_mask_i,

    // RMW results; color pass also controls logic/blend/mask visibility.
    output wire color_pass_o,
    output wire [23:0] depth_o,
    output wire [7:0] stencil_o
);
    wire alpha_compare_w;
    wire stencil_compare_w;
    wire depth_compare_w;
    wire alpha_pass_w;
    wire stencil_pass_w;
    wire depth_pass_w;
    wire [2:0] operation_w;
    wire [7:0] stencil_w;

    edrv32_gpu2_pix_compare u_alpha (
        .function_i(alpha_function_i),
        .source_i({16'b0, alpha_i}),
        .destination_i({16'b0, alpha_reference_i}),
        .pass_o(alpha_compare_w)
    );
    edrv32_gpu2_pix_compare u_stencil (
        .function_i(stencil_function_i),
        .source_i({16'b0, stencil_reference_i & stencil_read_mask_i}),
        .destination_i({16'b0, stored_stencil_i & stencil_read_mask_i}),
        .pass_o(stencil_compare_w)
    );
    edrv32_gpu2_pix_compare u_depth (
        .function_i(depth_function_i),
        .source_i(depth_i),
        .destination_i(stored_depth_i),
        .pass_o(depth_compare_w)
    );
    assign alpha_pass_w = !alpha_enable_i || alpha_compare_w;
    assign stencil_pass_w = !stencil_enable_i || stencil_compare_w;
    assign depth_pass_w = !depth_enable_i || depth_compare_w;
    assign operation_w = !stencil_pass_w ? stencil_fail_i :
                            !depth_pass_w ? depth_fail_i : depth_pass_i;
    edrv32_gpu2_pix_stencil u_operation (
        .stored_i(stored_stencil_i),
        .operation_i(operation_w),
        .reference_i(stencil_reference_i),
        .mask_i(stencil_write_mask_i),
        .value_o(stencil_w)
    );
    assign color_pass_o = alpha_pass_w && stencil_pass_w && depth_pass_w;
    assign depth_o = color_pass_o && depth_enable_i && depth_mask_i ?
                        depth_i : stored_depth_i;
    assign stencil_o = alpha_pass_w && stencil_enable_i ? stencil_w : stored_stencil_i;
endmodule
