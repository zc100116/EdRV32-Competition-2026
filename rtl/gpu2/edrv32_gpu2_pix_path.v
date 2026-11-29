// File: edrv32_gpu2_pix_path.v
// Spec: gpu-v2-spec 2.9/2.10; unit-interfaces 4.3.
// Description: Paired color pipeline and tile RMW with load/store maintenance access.
//              The owner drains quiet before changing state or selecting maintenance.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_path #(
    parameter COLOR_BITS = 16,
    parameter DEPTH_BITS = 16
) (
    // Fragment stream, immutable pixel state, tile load/store access and status.
    input wire clk_i,
    input wire rst_n_i,
    input wire stop_i,
    input wire state_update_i,
    input wire valid_i,
    output wire ready_o,
    input wire [10:0] pair_addr_i,
    input wire [1:0] lane_valid_i,
    input wire [47:0] depth_i,
    input wire [63:0] primary_i,
    input wire [63:0] tex0_i,
    input wire [63:0] tex1_i,
    input wire [25:0] fog_factor_i,
    input wire [15:0] coverage_i,
    input wire env0_enable_i,
    input wire [2:0] env0_base_format_i,
    input wire [2:0] env0_mode_i,
    input wire [31:0] env0_constant_i,
    input wire [30:0] env0_combine_i,
    input wire env1_enable_i,
    input wire [2:0] env1_base_format_i,
    input wire [2:0] env1_mode_i,
    input wire [31:0] env1_constant_i,
    input wire [30:0] env1_combine_i,
    input wire fog_enable_i,
    input wire [23:0] fog_color_i,
    input wire rgba8_i,
    input wire depth24_i,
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
    input wire blend_enable_i,
    input wire [3:0] source_factor_i,
    input wire [3:0] destination_factor_i,
    input wire logic_enable_i,
    input wire [3:0] logic_operation_i,
    input wire [3:0] color_mask_i,
    input wire maintenance_i,
    input wire maintenance_wr_en_i,
    input wire [10:0] maintenance_wr_addr_i,
    input wire [2*COLOR_BITS-1:0] maintenance_wr_color_i,
    input wire [2*DEPTH_BITS-1:0] maintenance_wr_depth_i,
    input wire [15:0] maintenance_wr_stencil_i,
    input wire maintenance_rd_en_i,
    input wire [10:0] maintenance_rd_addr_i,
    output wire [2*COLOR_BITS-1:0] maintenance_rd_color_o,
    output wire [2*DEPTH_BITS-1:0] maintenance_rd_depth_o,
    output wire [15:0] maintenance_rd_stencil_o,
    output wire quiet_o,
    output wire [1:0] passed_o
);
    wire result_valid_w;
    wire result_ready_w;
    wire [10:0] result_pair_addr_w;
    wire [1:0] result_lane_valid_w;
    wire [47:0] result_depth_w;
    wire [63:0] result_color_w;
    wire color_quiet_w;
    wire rmw_quiet_w;
    wire buffer_rd_en_w;
    wire [10:0] buffer_rd_addr_w;
    wire buffer_wr_en_w;
    wire [10:0] buffer_wr_addr_w;
    wire [2*COLOR_BITS-1:0] buffer_wr_color_w;
    wire [2*DEPTH_BITS-1:0] buffer_wr_depth_w;
    wire [15:0] buffer_wr_stencil_w;

    assign quiet_o = color_quiet_w && rmw_quiet_w;
    edrv32_gpu2_pix_color u_color (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .stop_i(stop_i),
        .state_update_i(state_update_i),
        .valid_i(valid_i),
        .ready_o(ready_o),
        .pair_addr_i(pair_addr_i),
        .lane_valid_i(lane_valid_i),
        .depth_i(depth_i),
        .primary_i(primary_i),
        .tex0_i(tex0_i),
        .tex1_i(tex1_i),
        .fog_factor_i(fog_factor_i),
        .coverage_i(coverage_i),
        .env0_enable_i(env0_enable_i),
        .env0_base_format_i(env0_base_format_i),
        .env0_mode_i(env0_mode_i),
        .env0_constant_i(env0_constant_i),
        .env0_combine_i(env0_combine_i),
        .env1_enable_i(env1_enable_i),
        .env1_base_format_i(env1_base_format_i),
        .env1_mode_i(env1_mode_i),
        .env1_constant_i(env1_constant_i),
        .env1_combine_i(env1_combine_i),
        .fog_enable_i(fog_enable_i),
        .fog_color_i(fog_color_i),
        .result_valid_o(result_valid_w),
        .result_ready_i(result_ready_w),
        .result_pair_addr_o(result_pair_addr_w),
        .result_lane_valid_o(result_lane_valid_w),
        .result_depth_o(result_depth_w),
        .result_color_o(result_color_w),
        .quiet_o(color_quiet_w)
    );
    edrv32_gpu2_pix_rmw #(
        .COLOR_BITS(COLOR_BITS),
        .DEPTH_BITS(DEPTH_BITS)
    ) u_rmw (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .stop_i(stop_i),
        .valid_i(result_valid_w),
        .ready_o(result_ready_w),
        .pair_addr_i(result_pair_addr_w),
        .lane_valid_i(result_lane_valid_w),
        .color_i(result_color_w),
        .depth_i(result_depth_w),
        .rgba8_i(rgba8_i),
        .depth24_i(depth24_i),
        .alpha_enable_i(alpha_enable_i),
        .alpha_function_i(alpha_function_i),
        .alpha_reference_i(alpha_reference_i),
        .stencil_enable_i(stencil_enable_i),
        .stencil_function_i(stencil_function_i),
        .stencil_reference_i(stencil_reference_i),
        .stencil_read_mask_i(stencil_read_mask_i),
        .stencil_write_mask_i(stencil_write_mask_i),
        .stencil_fail_i(stencil_fail_i),
        .depth_fail_i(depth_fail_i),
        .depth_pass_i(depth_pass_i),
        .depth_enable_i(depth_enable_i),
        .depth_function_i(depth_function_i),
        .depth_mask_i(depth_mask_i),
        .blend_enable_i(blend_enable_i),
        .source_factor_i(source_factor_i),
        .destination_factor_i(destination_factor_i),
        .logic_enable_i(logic_enable_i),
        .logic_operation_i(logic_operation_i),
        .color_mask_i(color_mask_i),
        .buffer_rd_en_o(buffer_rd_en_w),
        .buffer_rd_addr_o(buffer_rd_addr_w),
        .buffer_rd_color_i(maintenance_rd_color_o),
        .buffer_rd_depth_i(maintenance_rd_depth_o),
        .buffer_rd_stencil_i(maintenance_rd_stencil_o),
        .buffer_wr_en_o(buffer_wr_en_w),
        .buffer_wr_addr_o(buffer_wr_addr_w),
        .buffer_wr_color_o(buffer_wr_color_w),
        .buffer_wr_depth_o(buffer_wr_depth_w),
        .buffer_wr_stencil_o(buffer_wr_stencil_w),
        .quiet_o(rmw_quiet_w),
        .passed_o(passed_o)
    );
    edrv32_gpu2_pix_buffer #(
        .COLOR_BITS(COLOR_BITS),
        .DEPTH_BITS(DEPTH_BITS)
    ) u_buffer (
        .clk_i(clk_i),
        .wr_en_i(maintenance_i ? maintenance_wr_en_i : buffer_wr_en_w),
        .wr_addr_i(maintenance_i ? maintenance_wr_addr_i : buffer_wr_addr_w),
        .wr_color_i(maintenance_i ? maintenance_wr_color_i : buffer_wr_color_w),
        .wr_depth_i(maintenance_i ? maintenance_wr_depth_i : buffer_wr_depth_w),
        .wr_stencil_i(maintenance_i ? maintenance_wr_stencil_i : buffer_wr_stencil_w),
        .rd_en_i(maintenance_i ? maintenance_rd_en_i : buffer_rd_en_w),
        .rd_addr_i(maintenance_i ? maintenance_rd_addr_i : buffer_rd_addr_w),
        .rd_color_o(maintenance_rd_color_o),
        .rd_depth_o(maintenance_rd_depth_o),
        .rd_stencil_o(maintenance_rd_stencil_o)
    );
endmodule
