// File: edrv32_fpga_probe_gpu2_pixel_top.v
// Spec: gpu-v2-spec 2.9; G-RP arithmetic PDS calibration at 220 MHz.
// Description: Two independent II1 lanes, local LFSRs, per-port observation registers.
//              Parallel unit paths retain all arithmetic without RMW scheduling.
// Clock domain: clk_gpu, directly supplied at clk_i.
module edrv32_fpga_probe_gpu2_pixel_top (
    // Probe clock and LFSR/valid control reset.
    input wire clk_i,
    input wire rst_n_i,

    // Every arithmetic output contributes through an observation FF to this pin.
    output reg fold_o
);
    wire [1:0] lane_fold_w;
    genvar lane;

    function [3:0] source_factor;
        input [3:0] selector_i;
        begin
            source_factor = 4'd0;
            case (selector_i)
                4'd0, 4'd1, 4'd4, 4'd5, 4'd6, 4'd7, 4'd8, 4'd9, 4'd10:
                    source_factor = selector_i;
                default: source_factor = 4'd0;
            endcase
        end
    endfunction
    function [3:0] destination_factor;
        input [3:0] selector_i;
        begin
            destination_factor = 4'd0;
            case (selector_i)
                4'd0, 4'd1, 4'd2, 4'd3, 4'd6, 4'd7, 4'd8, 4'd9:
                    destination_factor = selector_i;
                default: destination_factor = 4'd0;
            endcase
        end
    endfunction

    generate
        for (lane = 0; lane < 2; lane = lane + 1) begin : g_lane
            (* keep = "true", syn_preserve = 1 *) reg [31:0] stim0_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] stim1_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] stim2_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] stim3_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] stim4_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] stim5_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] stim6_r;
            reg [2:0] env_mode_r;
            reg [2:0] base_format_r;
            reg [30:0] combine_r;
            reg [12:0] fog_factor_r;
            reg [3:0] source_factor_r;
            reg [3:0] destination_factor_r;
            reg [2:0] stencil_fail_r;
            reg [2:0] depth_fail_r;
            reg [2:0] depth_pass_r;
            wire env_valid_w;
            wire [31:0] env_color_w;
            wire fog_valid_w;
            wire [31:0] fog_color_w;
            wire blend_valid_w;
            wire [31:0] blend_color_w;
            wire color_pass_w;
            wire [23:0] depth_w;
            wire [7:0] stencil_w;
            wire [31:0] logic_w;
            (* keep = "true", syn_preserve = 1 *) reg env_valid_observed_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] env_color_observed_r;
            (* keep = "true", syn_preserve = 1 *) reg fog_valid_observed_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] fog_color_observed_r;
            (* keep = "true", syn_preserve = 1 *) reg blend_valid_observed_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] blend_color_observed_r;
            (* keep = "true", syn_preserve = 1 *) reg color_pass_observed_r;
            (* keep = "true", syn_preserve = 1 *) reg [23:0] depth_observed_r;
            (* keep = "true", syn_preserve = 1 *) reg [7:0] stencil_observed_r;
            (* keep = "true", syn_preserve = 1 *) reg [31:0] logic_observed_r;
            reg lane_fold_r;

            // Independent nonzero streams; stimulus FFs are reported separately from DUTs.
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    stim0_r <= lane == 0 ? 32'h1234abcd : 32'h2375f2ea;
                    stim1_r <= lane == 0 ? 32'h89abcdef : 32'hb8ea94c8;
                    stim2_r <= lane == 0 ? 32'h13579bdf : 32'h2216c2f8;
                    stim3_r <= lane == 0 ? 32'h2468ace1 : 32'h1529f5c6;
                    stim4_r <= lane == 0 ? 32'hdeadbeef : 32'hefece7c8;
                    stim5_r <= lane == 0 ? 32'h76543210 : 32'h47156b37;
                    stim6_r <= lane == 0 ? 32'h97531bdf : 32'ha61242f8;
                end else begin
                    stim0_r <= {stim0_r[30:0], stim0_r[31] ^ stim0_r[21] ^
                        stim0_r[1] ^ stim0_r[0]};
                    stim1_r <= {stim1_r[30:0], stim1_r[31] ^ stim1_r[21] ^
                        stim1_r[1] ^ stim1_r[0]};
                    stim2_r <= {stim2_r[30:0], stim2_r[31] ^ stim2_r[21] ^
                        stim2_r[1] ^ stim2_r[0]};
                    stim3_r <= {stim3_r[30:0], stim3_r[31] ^ stim3_r[21] ^
                        stim3_r[1] ^ stim3_r[0]};
                    stim4_r <= {stim4_r[30:0], stim4_r[31] ^ stim4_r[21] ^
                        stim4_r[1] ^ stim4_r[0]};
                    stim5_r <= {stim5_r[30:0], stim5_r[31] ^ stim5_r[21] ^
                        stim5_r[1] ^ stim5_r[0]};
                    stim6_r <= {stim6_r[30:0], stim6_r[31] ^ stim6_r[21] ^
                        stim6_r[1] ^ stim6_r[0]};
                end
            end

            // Registered legalization keeps stimulus-only decoders out of DUT input paths.
            always @(posedge clk_i) begin
                env_mode_r <= stim4_r[2:0] < 3'd6 ? stim4_r[2:0] : 3'd0;
                base_format_r <= stim4_r[5:3] < 3'd5 ? stim4_r[5:3] : 3'd4;
                combine_r <= {
                    stim5_r[30:29] == 2'd3 ? 2'd2 : stim5_r[30:29],
                    stim5_r[28:27] == 2'd3 ? 2'd2 : stim5_r[28:27],
                    stim5_r[26:6],
                    stim5_r[5:3] < 3'd6 ? stim5_r[5:3] : 3'd0,
                    stim5_r[2:0]};
                fog_factor_r <= stim6_r[12] ? 13'd4096 : {1'b0, stim6_r[11:0]};
                source_factor_r <= source_factor(stim4_r[15:12]);
                destination_factor_r <= destination_factor(stim4_r[19:16]);
                stencil_fail_r <= stim6_r[15:13] < 3'd6 ? stim6_r[15:13] : 3'd0;
                depth_fail_r <= stim6_r[18:16] < 3'd6 ? stim6_r[18:16] : 3'd0;
                depth_pass_r <= stim6_r[21:19] < 3'd6 ? stim6_r[21:19] : 3'd0;
            end

            edrv32_gpu2_pix_env u_env (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .valid_i(stim4_r[31] ^ stim4_r[28]),
                .valid_o(env_valid_w),
                .previous_i(stim0_r),
                .texture_i(stim1_r),
                .primary_i(stim2_r),
                .constant_i(stim3_r),
                .enable_i(stim4_r[6]),
                .base_format_i(base_format_r),
                .mode_i(env_mode_r),
                .combine_i(combine_r),
                .color_o(env_color_w)
            );
            edrv32_gpu2_pix_fog u_fog (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .valid_i(stim4_r[30] ^ stim6_r[22]),
                .valid_o(fog_valid_w),
                .color_i(stim0_r),
                .enable_i(stim4_r[7]),
                .factor_i(fog_factor_r),
                .fog_i(stim3_r[23:0]),
                .coverage_i(stim6_r[31:24]),
                .color_o(fog_color_w)
            );
            edrv32_gpu2_pix_blend u_blend (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .valid_i(stim4_r[29] ^ stim6_r[23]),
                .valid_o(blend_valid_w),
                .source_i(stim0_r),
                .destination_i(stim1_r),
                .rgba8_i(stim4_r[8]),
                .enable_i(stim4_r[9]),
                .source_factor_i(source_factor_r),
                .destination_factor_i(destination_factor_r),
                .color_o(blend_color_w)
            );
            edrv32_gpu2_pix_tests u_tests (
                .alpha_i(stim0_r[31:24]),
                .depth_i(stim0_r[23:0]),
                .stored_depth_i(stim1_r[23:0]),
                .stored_stencil_i(stim1_r[31:24]),
                .alpha_enable_i(stim4_r[10]),
                .alpha_function_i(stim4_r[22:20]),
                .alpha_reference_i(stim2_r[7:0]),
                .stencil_enable_i(stim4_r[11]),
                .stencil_function_i(stim5_r[2:0]),
                .stencil_reference_i(stim2_r[15:8]),
                .stencil_read_mask_i(stim3_r[7:0]),
                .stencil_write_mask_i(stim3_r[15:8]),
                .stencil_fail_i(stencil_fail_r),
                .depth_fail_i(depth_fail_r),
                .depth_pass_i(depth_pass_r),
                .depth_enable_i(stim4_r[23]),
                .depth_function_i(stim4_r[26:24]),
                .depth_mask_i(stim4_r[27]),
                .color_pass_o(color_pass_w),
                .depth_o(depth_w),
                .stencil_o(stencil_w)
            );
            edrv32_gpu2_pix_logic u_logic (
                .source_i(stim0_r),
                .destination_i(stim1_r),
                .operation_i(stim5_r[31:28]),
                .value_o(logic_w)
            );
            // Every DUT port first terminates at its own full-width FF boundary.
            always @(posedge clk_i) begin
                env_valid_observed_r <= env_valid_w;
                env_color_observed_r <= env_color_w;
                fog_valid_observed_r <= fog_valid_w;
                fog_color_observed_r <= fog_color_w;
                blend_valid_observed_r <= blend_valid_w;
                blend_color_observed_r <= blend_color_w;
                color_pass_observed_r <= color_pass_w;
                depth_observed_r <= depth_w;
                stencil_observed_r <= stencil_w;
                logic_observed_r <= logic_w;
                lane_fold_r <= env_valid_observed_r ^ (^env_color_observed_r) ^
                    fog_valid_observed_r ^ (^fog_color_observed_r) ^
                    blend_valid_observed_r ^ (^blend_color_observed_r) ^
                    color_pass_observed_r ^ (^depth_observed_r) ^
                    (^stencil_observed_r) ^ (^logic_observed_r);
            end
            assign lane_fold_w[lane] = lane_fold_r;
        end
    endgenerate
    always @(posedge clk_i) fold_o <= ^lane_fold_w;
endmodule
