// File: edrv32_gpu2_pix_color.v
// Spec: gpu-v2-spec 2.9; unit-interfaces 4.3.
// Description: Two lanes share env0/env1 by feedback, followed by fog and coverage.
//              Thirty-two metadata credits absorb fixed-latency arithmetic and RMW stalls.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_color (
    // Fragment pair, immutable environment state, result stream and control.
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
    output wire result_valid_o,
    input wire result_ready_i,
    output wire [10:0] result_pair_addr_o,
    output wire [1:0] result_lane_valid_o,
    output wire [47:0] result_depth_o,
    output wire [63:0] result_color_o,
    output wire quiet_o
);
    reg [5:0] allocated_r;
    reg [5:0] completed_r;
    reg [4:0] input_pointer_r;
    reg [4:0] result_pointer_r;
    reg feedback_valid_r;
    reg fog_valid_r;
    (* keep = "true", syn_preserve = 1 *) reg [4:0] captured_slot_r;
    (* keep = "true", syn_preserve = 1 *) reg [63:0] captured_color_r;
    (* keep = "true", syn_preserve = 1 *) reg [63:0] captured_primary_r;
    (* keep = "true", syn_preserve = 1 *) reg [63:0] captured_tex1_r;
    reg configuration_ready_r;
    (* keep = "true" *) wire [2:0] feedback_decode_w;
    (* keep = "true", syn_preserve = 1 *) reg [25:0] captured_factor_r;
    (* keep = "true", syn_preserve = 1 *) reg [15:0] captured_coverage_r;
    reg [59:0] env_tag_r;
    reg [24:0] fog_tag_r;
    wire accept_w;
    wire result_accept_w;
    wire two_stages_w;
    wire env_input_valid_w;
    wire env_enable_w;
    wire [2:0] env_base_format_w;
    wire [2:0] env_mode_w;
    wire [31:0] env_constant_w;
    wire [30:0] env_combine_w;
    wire select_env1_w;
    wire [1:0] env_valid_w;
    wire [1:0] fog_valid_w;
    wire [63:0] env_color_w;
    wire [63:0] fog_color_w;
    wire [191:0] env_metadata_w;
    wire [191:0] unused_env_metadata_w;
    wire [63:0] header_w;
    wire [63:0] unused_header_w;
    wire color_write_w;
    wire [1:0] allocated_change_w;
    wire [1:0] completed_change_w;
    genvar column;
    genvar lane;

    assign two_stages_w = env0_enable_i && env1_enable_i;
    assign ready_o = configuration_ready_r && allocated_r < 6'd32 && !feedback_valid_r && !stop_i;
    assign accept_w = valid_i && ready_o;
    assign result_valid_o = completed_r != 6'd0 && !stop_i;
    assign result_accept_w = result_valid_o && result_ready_i;
    assign color_write_w = fog_valid_w[0] && !stop_i;
    assign quiet_o = allocated_r == 6'd0;
    assign allocated_change_w = {accept_w, result_accept_w};
    assign completed_change_w = {color_write_w, result_accept_w};
    assign env_input_valid_w = (accept_w || feedback_valid_r) && !stop_i;
    assign select_env1_w = !env0_enable_i;
    assign env_enable_w = select_env1_w ? env1_enable_i : env0_enable_i;
    assign env_base_format_w = select_env1_w ? env1_base_format_i : env0_base_format_i;
    assign env_mode_w = select_env1_w ? env1_mode_i : env0_mode_i;
    assign env_constant_w = select_env1_w ? env1_constant_i : env0_constant_i;
    assign env_combine_w = select_env1_w ? env1_combine_i : env0_combine_i;
    assign env_metadata_w = {22'b0, coverage_i, fog_factor_i, tex1_i, primary_i};
    assign header_w = {3'b0, lane_valid_i, pair_addr_i, depth_i};
    assign result_depth_o = unused_header_w[47:0];
    assign result_pair_addr_o = unused_header_w[58:48];
    assign result_lane_valid_o = unused_header_w[60:59];

    // Feedback identity is copied per lane/channel at the metadata capture edge.
    // State profiles precede the registered operand preparation stage.
    assign feedback_decode_w[0] = env_valid_w[0] && two_stages_w && !env_tag_r[59];
    assign feedback_decode_w[1] = env_valid_w[0] && two_stages_w && !env_tag_r[59];
    assign feedback_decode_w[2] = env_valid_w[0] && two_stages_w && !env_tag_r[59];

    // Metadata and final colors use independent read addresses without read replicas.
    generate
        for (column = 0; column < 6; column = column + 1) begin : g_env_metadata
            edrv32_ram_gpu2_pixel32 u_ram (
                .clk_i(clk_i),
                .wr_en_i(accept_w),
                .wr_addr_i(input_pointer_r),
                .wr_data_i(env_metadata_w[column*32 +: 32]),
                .rd_addr_i(env_tag_r[58:54]),
                .rd_data_o(unused_env_metadata_w[column*32 +: 32])
            );
        end
        for (column = 0; column < 2; column = column + 1) begin : g_header
            edrv32_ram_gpu2_pixel32 u_ram (
                .clk_i(clk_i),
                .wr_en_i(accept_w),
                .wr_addr_i(input_pointer_r),
                .wr_data_i(header_w[column*32 +: 32]),
                .rd_addr_i(result_pointer_r),
                .rd_data_o(unused_header_w[column*32 +: 32])
            );
        end
        for (column = 0; column < 2; column = column + 1) begin : g_color
            edrv32_ram_gpu2_pixel32 u_ram (
                .clk_i(clk_i),
                .wr_en_i(color_write_w),
                .wr_addr_i(fog_tag_r[24:20]),
                .wr_data_i(fog_color_w[column*32 +: 32]),
                .rd_addr_i(result_pointer_r),
                .rd_data_o(result_color_o[column*32 +: 32])
            );
        end
        for (lane = 0; lane < 2; lane = lane + 1) begin : g_lane
            wire [95:0] selected_arguments_w;
            wire [11:0] selected_functions_w;
            (* keep = "true", syn_preserve = 1 *) reg [3:0] scale_r;
            wire [3:0] first_scale_w;
            wire [3:0] feedback_scale_w;
            genvar c;
            assign first_scale_w = env_enable_w && env_mode_w == 3'd5 ?
                {env_combine_w[30:29], env_combine_w[28:27]} : 4'b0;
            assign feedback_scale_w = env1_enable_i && env1_mode_i == 3'd5 ?
                {env1_combine_i[30:29], env1_combine_i[28:27]} : 4'b0;
            always @(posedge clk_i) begin
                scale_r <= feedback_decode_w[0] ? feedback_scale_w : first_scale_w;
            end
            for (c = 0; c < 4; c = c + 1) begin : g_select
                wire [11:0] first_selectors_w;
                wire [11:0] feedback_selectors_w;
                wire [2:0] first_invert_w;
                wire [2:0] feedback_invert_w;
                wire [2:0] first_functions_w;
                wire [2:0] feedback_functions_w;
                (* keep = "true", syn_preserve = 1 *) reg [33:0] profile_r;
                (* keep = "true", syn_preserve = 1 *) reg [2:0] feedback_r;
                (* keep = "true", syn_preserve = 1 *) reg first_tex0_r;
                wire [15:0] previous_w;
                wire [15:0] texture_w;
                wire [15:0] primary_w;
                edrv32_gpu2_pix_env_config #(.CHANNEL(c)) u_first_config (
                    .enable_i(env_enable_w),
                    .base_format_i(env_base_format_w),
                    .mode_i(env_mode_w),
                    .combine_i(env_combine_w),
                    .selectors_o(first_selectors_w),
                    .invert_o(first_invert_w),
                    .functions_o(first_functions_w)
                );
                edrv32_gpu2_pix_env_config #(.CHANNEL(c)) u_feedback_config (
                    .enable_i(env1_enable_i),
                    .base_format_i(env1_base_format_i),
                    .mode_i(env1_mode_i),
                    .combine_i(env1_combine_i),
                    .selectors_o(feedback_selectors_w),
                    .invert_o(feedback_invert_w),
                    .functions_o(feedback_functions_w)
                );
                // These state profiles precede operand selection by one existing edge.
                // Process keep also retains distinct FF cells in the Yosys reference.
                (* keep = "true" *) always @(posedge clk_i) begin
                    first_tex0_r <= env0_enable_i;
                    profile_r <= feedback_decode_w[0] ?
                        {env1_constant_i[31:24], env1_constant_i[c*8 +: 8],
                        feedback_functions_w, feedback_invert_w, feedback_selectors_w} :
                        {env_constant_w[31:24], env_constant_w[c*8 +: 8],
                        first_functions_w, first_invert_w, first_selectors_w};
                end
                (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i) feedback_r <= 3'b0;
                    else if (stop_i) feedback_r <= 3'b0;
                    else feedback_r <= feedback_decode_w;
                end
                assign previous_w = feedback_r[0] ?
                    {captured_color_r[lane*32+24 +: 8], captured_color_r[lane*32+c*8 +: 8]} :
                    {primary_i[lane*32+24 +: 8], primary_i[lane*32+c*8 +: 8]};
                assign texture_w = feedback_r[1] ?
                    {captured_tex1_r[lane*32+24 +: 8], captured_tex1_r[lane*32+c*8 +: 8]} :
                    first_tex0_r ? {tex0_i[lane*32+24 +: 8], tex0_i[lane*32+c*8 +: 8]} :
                    {tex1_i[lane*32+24 +: 8], tex1_i[lane*32+c*8 +: 8]};
                assign primary_w = feedback_r[2] ?
                    {captured_primary_r[lane*32+24 +: 8], captured_primary_r[lane*32+c*8 +: 8]} :
                    {primary_i[lane*32+24 +: 8], primary_i[lane*32+c*8 +: 8]};
                assign selected_functions_w[c*3 +: 3] = profile_r[17:15];
                edrv32_gpu2_pix_env_pick u_pick (
                    .previous_i(previous_w),
                    .texture_i(texture_w),
                    .primary_i(primary_w),
                    .constant_i(profile_r[33:18]),
                    .selectors_i(profile_r[11:0]),
                    .invert_i(profile_r[14:12]),
                    .arguments_o(selected_arguments_w[c*24 +: 24])
                );
            end
            edrv32_gpu2_pix_env_math u_env (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .flush_i(stop_i),
                .valid_i(env_input_valid_w),
                .valid_o(env_valid_w[lane]),
                .arguments_i(selected_arguments_w),
                .functions_i(selected_functions_w),
                .dot_i(selected_functions_w[2:1] == 2'b11),
                .scale_i(scale_r),
                .color_o(env_color_w[lane*32 +: 32])
            );
            edrv32_gpu2_pix_fog u_fog (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .flush_i(stop_i),
                .valid_i(fog_valid_r),
                .valid_o(fog_valid_w[lane]),
                .color_i(captured_color_r[lane*32 +: 32]),
                .enable_i(fog_enable_i),
                .factor_i(captured_factor_r[lane*13 +: 13]),
                .fog_i(fog_color_i),
                .coverage_i(captured_coverage_r[lane*8 +: 8]),
                .color_o(fog_color_w[lane*32 +: 32])
            );
        end
    endgenerate

    // RAM read at env output, then capture; the following edge enters env feedback/fog.
    always @(posedge clk_i) begin
        env_tag_r <= {env_tag_r[53:0], feedback_valid_r,
            feedback_valid_r ? captured_slot_r : input_pointer_r};
        fog_tag_r <= {fog_tag_r[19:0], captured_slot_r};
    end
    // Explicit RAM/ALU capture boundary. PDS may physically pack these FFs into
    // the LUTRAM DOLQ sites (mem_doreg); that launch is captured_*_r, not the
    // asynchronous RAM data pin. Retain the stage across synthesis optimization.
    (* keep = "true" *) always @(posedge clk_i) begin
        captured_slot_r <= env_tag_r[58:54];
        captured_color_r <= env_color_w;
        captured_primary_r <= unused_env_metadata_w[63:0];
        captured_tex1_r <= unused_env_metadata_w[127:64];
        captured_factor_r <= unused_env_metadata_w[153:128];
        captured_coverage_r <= unused_env_metadata_w[169:154];
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            configuration_ready_r <= 1'b0;
            allocated_r <= 6'b0;
            completed_r <= 6'b0;
            input_pointer_r <= 5'b0;
            result_pointer_r <= 5'b0;
            feedback_valid_r <= 1'b0;
            fog_valid_r <= 1'b0;
        end else if (stop_i) begin
            configuration_ready_r <= 1'b0;
            allocated_r <= 6'b0;
            completed_r <= 6'b0;
            input_pointer_r <= 5'b0;
            result_pointer_r <= 5'b0;
            feedback_valid_r <= 1'b0;
            fog_valid_r <= 1'b0;
        end else begin
            configuration_ready_r <= !state_update_i;
            feedback_valid_r <= env_valid_w[0] && two_stages_w && !env_tag_r[59];
            fog_valid_r <= env_valid_w[0] && (!two_stages_w || env_tag_r[59]);
            if (accept_w) input_pointer_r <= input_pointer_r + 5'd1;
            if (result_accept_w) result_pointer_r <= result_pointer_r + 5'd1;
            case (allocated_change_w)
                2'b10: allocated_r <= allocated_r + 6'd1;
                2'b01: allocated_r <= allocated_r - 6'd1;
                default: begin end
            endcase
            begin
                case (completed_change_w)
                    2'b10: completed_r <= completed_r + 6'd1;
                    2'b01: completed_r <= completed_r - 6'd1;
                    default: begin end
                endcase
            end
        end
    end
    wire unused_env_lane1_valid_w;
    wire unused_fog_lane1_valid_w;
    assign unused_env_lane1_valid_w = env_valid_w[1];
    assign unused_fog_lane1_valid_w = fog_valid_w[1];
endmodule
