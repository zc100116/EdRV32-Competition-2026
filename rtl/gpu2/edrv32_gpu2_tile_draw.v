// File: edrv32_gpu2_tile_draw.v
// Spec: gpu-v2-spec 2.6-2.9 and unit-interfaces 4.3; triangle retirement datapath.
// Description: Source-plane relocation, exact raster pairs and ordered quantized/texture fields.
//              Both texture units visit every helper quad before covered fragments retire.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_draw #(
    parameter MAX_TEXTURE_SIZE = 256,
    parameter TEXTURE_CACHE_KIB = 64
) (
    input wire clk_i,
    input wire rst_n_i,
    input wire head_valid_i,
    input wire head_ready_i,
    input wire head_degenerate_i,
    input wire [3:0] head_context_i,
    input wire [13:0] head_tile_relative_i,
    output wire head_retire_o,
    input wire [15:0] attribute_mask_i,
    input wire [36:0] edge0_i,
    input wire [21:0] step_x0_i,
    input wire [21:0] step_y0_i,
    input wire [36:0] edge1_i,
    input wire [21:0] step_x1_i,
    input wire [21:0] step_y1_i,
    input wire [36:0] edge2_i,
    input wire [21:0] step_x2_i,
    input wire [21:0] step_y2_i,
    input wire [2:0] top_left_i,
    input wire [4:0] tile_x_i,
    input wire [4:0] tile_y_i,
    input wire [11:0] target_w_i,
    input wire [11:0] target_h_i,
    input wire depth24_i,
    input wire state_valid_i,
    output wire state_ready_o,
    input wire [10:0] state_flags_i,
    input wire [11:0] state_scissor_x_i,
    input wire [11:0] state_scissor_y_i,
    input wire [11:0] state_scissor_w_i,
    input wire [11:0] state_scissor_h_i,
    input wire [31:0] state_offset_factor_i,
    input wire [31:0] state_offset_units_i,
    input wire [31:0] state_texture0_base_i,
    input wire [31:0] state_texture1_base_i,
    input wire [24:0] state_texture0_i,
    input wire [24:0] state_texture1_i,
    output wire plane_read_valid_o,
    output wire [3:0] plane_read_attribute_o,
    input wire plane_read_valid_i,
    input wire [3:0] plane_read_attribute_i,
    input wire [47:0] plane_read_start_i,
    input wire [47:0] plane_read_gx_i,
    input wire [47:0] plane_read_gy_i,
    input wire [9:0] plane_read_exponent_i,
    output wire offset_valid_o,
    input wire offset_ready_i,
    output wire [3:0] offset_context_o,
    output wire [48:0] offset_a_o,
    output wire [32:0] offset_b_o,
    input wire offset_result_valid_i,
    input wire [81:0] offset_product_i,
    output wire emit_valid_o,
    input wire emit_ready_i,
    output wire [1:0] emit_lane_valid_o,
    output wire [11:0] emit_x_o,
    output wire [11:0] emit_y_o,
    output wire [47:0] emit_depth_o,
    output wire [63:0] emit_primary_o,
    output wire [63:0] emit_tex0_o,
    output wire [63:0] emit_tex1_o,
    output wire [25:0] emit_fog_o,
    output wire arvalid_o,
    input wire arready_i,
    output wire [31:0] araddr_o,
    output wire [3:0] arlen_o,
    input wire rvalid_i,
    output wire rready_o,
    input wire [255:0] rdata_i,
    input wire [1:0] rresp_i,
    input wire rlast_i,
    input wire invalidate_valid_i,
    output wire invalidate_ready_o,
    output wire invalidate_done_o,
    output wire raster_busy_o,
    output wire texture_busy_o,
    output wire miss_o,
    input wire gpu_stop_i
);
    reg [2:0] state_r;
    reg [15:0] load_mask_r;
    reg [15:0] pending_mask_r;
    wire [3:0] selected_attribute_w;
    reg offset_done_r;
    wire begin_w;
    wire degenerate_w;
    wire read_plane_w;
    reg [3:0] position_r;
    wire [3:0] metadata_position_w;
    wire [31:0] metadata_write_w [0:3];
    wire [31:0] metadata_read_w [0:3];
    reg [3:0] relocate_valid_r;
    wire unused_relocate_valid_w;
    wire [61:0] relocated_start_w;
    wire [3:0] relocated_attribute_w;
    wire [47:0] relocated_gx_w;
    wire [47:0] relocated_gy_w;
    wire [9:0] relocated_exponent_w;
    wire offset_load_ready_w;
    wire packet_valid_w;
    wire [2:0] packet_mode_w;
    wire [111:0] packet_a_w;
    wire [23:0] packet_b_w;
    wire raster_triangle_ready_w;
    wire raster_valid_w;
    wire raster_ready_w;
    wire [5:0] raster_x_w;
    wire [5:0] raster_y_w;
    wire [1:0] raster_mask_w;
    wire raster_last_w;
    wire pair_fire_w;
    wire queue_ready_w;
    wire [6:0] queue_token_w;
    wire queue_last_w;
    wire queue_idle_w;
    wire has_texture_w;
    wire dual_texture_w;
    wire first_unit_w;
    reg [1:0] replay_r;
    wire replay_w;
    wire perspective_valid_w;
    wire perspective_ready_w;
    wire perspective_row_w;
    wire perspective_unit_w;
    wire [15:0] perspective_tag_w;
    reg [5:0] replay_tag_r;
    wire [24:0] perspective_config_w;
    wire [25*(1+1)-1:0] texture_config_w;
    wire [124*(1+1)-1:0] s_w;
    wire [124*(1+1)-1:0] t_w;
    wire [124*(1+1)-1:0] q_w;
    wire [10*(1+1)-1:0] se_w;
    wire [10*(1+1)-1:0] te_w;
    wire [10*(1+1)-1:0] qe_w;
    reg [123:0] hold_s_r [0:1];
    // Packed read aliases avoid PDS wire-array RAM inference.
    wire [247:0] hold_s_r_mux_w;
    assign hold_s_r_mux_w[0 +: 124] = hold_s_r[0];
    assign hold_s_r_mux_w[124 +: 124] = hold_s_r[1];
    reg [123:0] hold_t_r [0:1];
    // Packed read aliases avoid PDS wire-array RAM inference.
    wire [247:0] hold_t_r_mux_w;
    assign hold_t_r_mux_w[0 +: 124] = hold_t_r[0];
    assign hold_t_r_mux_w[124 +: 124] = hold_t_r[1];
    reg [123:0] hold_q_r [0:1];
    // Packed read aliases avoid PDS wire-array RAM inference.
    wire [247:0] hold_q_r_mux_w;
    assign hold_q_r_mux_w[0 +: 124] = hold_q_r[0];
    assign hold_q_r_mux_w[124 +: 124] = hold_q_r[1];
    wire [123:0] perspective_s_w;
    wire [123:0] perspective_t_w;
    wire [123:0] perspective_q_w;
    wire sample_valid_w;
    wire sample_ready_w;
    wire sample_row_w;
    wire sample_unit_w;
    wire [15:0] sample_tag_w;
    wire [57:0] sample_u_w;
    wire [57:0] sample_v_w;
    wire [19:0] sample_lambda_w;
    wire perspective_idle_w;
    wire sampler_idle_w;
    wire texture_result_valid_w;
    wire texture_result_unit_w;
    wire texture_result_row_w;
    wire [15:0] texture_result_tag_w;
    wire [63:0] texture_result_rgba_w;
    wire primary_valid_w;
    wire [6:0] primary_token_w;
    wire [63:0] primary_w;
    wire [25:0] fog_w;
    wire depth_valid_w;
    wire [6:0] depth_token_w;
    wire [47:0] depth_w;
    wire [123:0] depth_value_w;
    wire [9:0] depth_exponent_w;
    wire [123:0] texture0_s_value_w;
    wire [9:0] texture0_s_exponent_w;
    wire [123:0] texture0_t_value_w;
    wire [9:0] texture0_t_exponent_w;
    wire [123:0] texture0_q_value_w;
    wire [9:0] texture0_q_exponent_w;
    wire [123:0] texture1_s_value_w;
    wire [9:0] texture1_s_exponent_w;
    wire [123:0] texture1_t_value_w;
    wire [9:0] texture1_t_exponent_w;
    wire [123:0] texture1_q_value_w;
    wire [9:0] texture1_q_exponent_w;
    wire [123:0] red_value_w;
    wire [9:0] red_exponent_w;
    wire [123:0] green_value_w;
    wire [9:0] green_exponent_w;
    wire [123:0] blue_value_w;
    wire [9:0] blue_exponent_w;
    wire [123:0] alpha_value_w;
    wire [9:0] alpha_exponent_w;
    wire [123:0] fog_value_w;
    wire [9:0] fog_exponent_w;
    localparam [2:0] S_IDLE = 3'd0;
    localparam [2:0] S_LOAD = 3'd1;
    localparam [2:0] S_DRAIN = 3'd2;
    localparam [2:0] S_START = 3'd3;
    localparam [2:0] S_RUN = 3'd4;
    localparam [2:0] S_RETIRE = 3'd5;
    function [2:0] first_eight;
        input [7:0] bits_i;
        begin
            first_eight = bits_i[0] ? 3'd0 : bits_i[1] ? 3'd1 : bits_i[2] ? 3'd2 :
                bits_i[3] ? 3'd3 : bits_i[4] ? 3'd4 : bits_i[5] ? 3'd5 :
                bits_i[6] ? 3'd6 : bits_i[7] ? 3'd7 : 3'd0;
        end
    endfunction
    assign begin_w = state_r == S_IDLE && head_valid_i && head_ready_i &&
        !head_degenerate_i && !gpu_stop_i;
    assign degenerate_w = state_r == S_IDLE && head_valid_i && head_ready_i &&
        head_degenerate_i && !gpu_stop_i;
    assign head_retire_o = (degenerate_w || queue_last_w) && !gpu_stop_i;
    assign selected_attribute_w = |load_mask_r[7:0] ?
        {1'b0,first_eight(load_mask_r[7:0])} : {1'b1,first_eight(load_mask_r[15:8])};
    assign read_plane_w = state_r == S_LOAD && |load_mask_r && !gpu_stop_i;
    assign plane_read_valid_o = read_plane_w;
    assign plane_read_attribute_o = selected_attribute_w;
    assign metadata_position_w = position_r - 4'd3;
    assign metadata_write_w[0] = plane_read_gx_i[31:0];
    assign metadata_write_w[1] = {plane_read_gy_i[15:0],plane_read_gx_i[47:32]};
    assign metadata_write_w[2] = plane_read_gy_i[47:16];
    assign metadata_write_w[3] = {18'b0,plane_read_attribute_i,plane_read_exponent_i};
    assign relocated_attribute_w = metadata_read_w[3][13:10];
    assign relocated_exponent_w = metadata_read_w[3][9:0];
    assign relocated_gx_w = {metadata_read_w[1][15:0],metadata_read_w[0]};
    assign relocated_gy_w = {metadata_read_w[2],metadata_read_w[1][31:16]};
    assign texture_config_w[(0)*25 +: 25] = state_texture0_i;
    assign texture_config_w[(1)*25 +: 25] = state_texture1_i;
    assign has_texture_w = state_texture0_i[0] || state_texture1_i[0];
    assign dual_texture_w = state_texture0_i[0] && state_texture1_i[0];
    assign first_unit_w = !state_texture0_i[0];
    assign replay_w = replay_r != 2'b0;
    assign perspective_row_w = replay_w ? replay_r == 2'd2 : raster_y_w[0];
    assign perspective_unit_w = replay_w ? 1'b1 : first_unit_w;
    assign perspective_tag_w = {10'b0,replay_w ? replay_tag_r : queue_token_w[6:1]};
    assign perspective_config_w = texture_config_w[(perspective_unit_w)*25 +: 25];
    assign perspective_valid_w = has_texture_w && !gpu_stop_i &&
        (replay_w || (state_r == S_RUN && raster_valid_w && queue_ready_w));
    assign raster_ready_w = state_r == S_RUN && !replay_w && queue_ready_w &&
        (!has_texture_w || perspective_ready_w) && !gpu_stop_i;
    assign pair_fire_w = raster_valid_w && raster_ready_w;
    assign perspective_s_w = replay_w ? hold_s_r_mux_w[(perspective_row_w)*124 +: 124] :
        s_w[(first_unit_w)*124 +: 124];
    assign perspective_t_w = replay_w ? hold_t_r_mux_w[(perspective_row_w)*124 +: 124] :
        t_w[(first_unit_w)*124 +: 124];
    assign perspective_q_w = replay_w ? hold_q_r_mux_w[(perspective_row_w)*124 +: 124] :
        q_w[(first_unit_w)*124 +: 124];
    assign raster_busy_o = state_r != S_IDLE;
    assign texture_busy_o = !perspective_idle_w || !sampler_idle_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin state_r <= S_IDLE; offset_done_r <= 1'b0; end
        else if (gpu_stop_i) begin state_r <= S_IDLE; offset_done_r <= 1'b0; end
        else begin
            if (begin_w) offset_done_r <= 1'b0;
            else if (packet_valid_w) offset_done_r <= 1'b1;
            case (state_r)
                S_IDLE: if (begin_w) state_r <= S_LOAD;
                S_LOAD: if (load_mask_r == 16'b0) state_r <= S_DRAIN;
                S_DRAIN: if (pending_mask_r == 16'b0 && offset_done_r) state_r <= S_START;
                S_START: if (raster_triangle_ready_w) state_r <= S_RUN;
                S_RUN: if (pair_fire_w && raster_last_w) state_r <= S_RETIRE;
                S_RETIRE: if (queue_last_w) state_r <= S_IDLE;
                default: begin end
            endcase
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin replay_r <= 2'b0; relocate_valid_r <= 4'b0; position_r <= 4'b0; end
        else if (gpu_stop_i) begin replay_r <= 2'b0; relocate_valid_r <= 4'b0;
            position_r <= position_r + 4'd1; end
        else begin
            position_r <= position_r + 4'd1;
            relocate_valid_r <= {relocate_valid_r[2:0],plane_read_valid_i};
            if (pair_fire_w && raster_y_w[0] && dual_texture_w) replay_r <= 2'd1;
            else if (replay_w && perspective_ready_w)
                replay_r <= replay_r == 2'd1 ? 2'd2 : 2'd0;
        end
    end
    always @(posedge clk_i) begin
        if (begin_w) begin load_mask_r <= attribute_mask_i; pending_mask_r <= attribute_mask_i; end
        else begin
            if (read_plane_w) load_mask_r <= load_mask_r & ~(16'b1 << selected_attribute_w);
            if (relocate_valid_r[3])
                pending_mask_r <= pending_mask_r & ~(16'b1 << relocated_attribute_w);
        end
        if (pair_fire_w && dual_texture_w) begin
            hold_s_r[raster_y_w[0]] <= s_w[(1)*124 +: 124];
            hold_t_r[raster_y_w[0]] <= t_w[(1)*124 +: 124];
            hold_q_r[raster_y_w[0]] <= q_w[(1)*124 +: 124];
            replay_tag_r <= queue_token_w[6:1];
        end
    end
    edrv32_gpu2_setup_relocate u_relocate (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(1'b1),
        .start_i(plane_read_start_i),
        .gx_i(plane_read_gx_i),
        .gy_i(plane_read_gy_i),
        .tile_x_i(head_tile_relative_i[6:0]),
        .tile_y_i(head_tile_relative_i[13:7]),
        .valid_o(unused_relocate_valid_w),
        .start_o(relocated_start_w)
    );
    genvar metadata_word;
    generate
        for (metadata_word = 0; metadata_word < 4; metadata_word = metadata_word+1) begin
            : g_metadata
            edrv32_ram_gpu2_tile_16x32 u_storage (
                .clk_i(clk_i),
                .wr_en_i(1'b1),
                .wr_addr_i(position_r),
                .wr_data_i(metadata_write_w[metadata_word]),
                .rd_en_i(1'b1),
                .rd_addr_i(metadata_position_w),
                .rd_data_o(metadata_read_w[metadata_word])
            );
        end
    endgenerate
    edrv32_gpu2_tile_interpolate u_interpolate (
        .clk_i(clk_i),
        .load_valid_i(relocate_valid_r[3]),
        .load_attribute_i(relocated_attribute_w),
        .load_start_i(relocated_start_w),
        .load_gx_i(relocated_gx_w),
        .load_gy_i(relocated_gy_w),
        .load_exponent_i(relocated_exponent_w),
        .advance_i(pair_fire_w),
        .pair_x_i(raster_x_w),
        .pair_y_i(raster_y_w),
        .depth_value_o(depth_value_w),
        .depth_exponent_o(depth_exponent_w),
        .texture0_s_value_o(texture0_s_value_w),
        .texture0_s_exponent_o(texture0_s_exponent_w),
        .texture0_t_value_o(texture0_t_value_w),
        .texture0_t_exponent_o(texture0_t_exponent_w),
        .texture0_q_value_o(texture0_q_value_w),
        .texture0_q_exponent_o(texture0_q_exponent_w),
        .texture1_s_value_o(texture1_s_value_w),
        .texture1_s_exponent_o(texture1_s_exponent_w),
        .texture1_t_value_o(texture1_t_value_w),
        .texture1_t_exponent_o(texture1_t_exponent_w),
        .texture1_q_value_o(texture1_q_value_w),
        .texture1_q_exponent_o(texture1_q_exponent_w),
        .red_value_o(red_value_w),
        .red_exponent_o(red_exponent_w),
        .green_value_o(green_value_w),
        .green_exponent_o(green_exponent_w),
        .blue_value_o(blue_value_w),
        .blue_exponent_o(blue_exponent_w),
        .alpha_value_o(alpha_value_w),
        .alpha_exponent_o(alpha_exponent_w),
        .fog_value_o(fog_value_w),
        .fog_exponent_o(fog_exponent_w)
    );
    assign s_w[(0)*124 +: 124] = texture0_s_value_w;
    assign se_w[(0)*10 +: 10] = texture0_s_exponent_w;
    assign t_w[(0)*124 +: 124] = texture0_t_value_w;
    assign te_w[(0)*10 +: 10] = texture0_t_exponent_w;
    assign q_w[(0)*124 +: 124] = texture0_q_value_w;
    assign qe_w[(0)*10 +: 10] = texture0_q_exponent_w;
    assign s_w[(1)*124 +: 124] = texture1_s_value_w;
    assign se_w[(1)*10 +: 10] = texture1_s_exponent_w;
    assign t_w[(1)*124 +: 124] = texture1_t_value_w;
    assign te_w[(1)*10 +: 10] = texture1_t_exponent_w;
    assign q_w[(1)*124 +: 124] = texture1_q_value_w;
    assign qe_w[(1)*10 +: 10] = texture1_q_exponent_w;
    edrv32_gpu2_tile_raster u_raster (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .triangle_valid_i(state_r == S_START && !gpu_stop_i),
        .triangle_ready_o(raster_triangle_ready_w),
        .edge0_i(edge0_i),
        .edge1_i(edge1_i),
        .edge2_i(edge2_i),
        .step_x0_i(step_x0_i),
        .step_x1_i(step_x1_i),
        .step_x2_i(step_x2_i),
        .step_y0_i(step_y0_i),
        .step_y1_i(step_y1_i),
        .step_y2_i(step_y2_i),
        .top_left_i(top_left_i),
        .tile_x_i(tile_x_i),
        .tile_y_i(tile_y_i),
        .target_w_i(target_w_i),
        .target_h_i(target_h_i),
        .scissor_enable_i(state_flags_i[0]),
        .scissor_x_i(state_scissor_x_i),
        .scissor_y_i(state_scissor_y_i),
        .scissor_w_i(state_scissor_w_i),
        .scissor_h_i(state_scissor_h_i),
        .pair_valid_o(raster_valid_w),
        .pair_ready_i(raster_ready_w),
        .pair_x_o(raster_x_w),
        .pair_y_o(raster_y_w),
        .pair_covered_o(raster_mask_w),
        .pair_last_o(raster_last_w),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_offset u_offset (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .load_valid_i(plane_read_valid_i && plane_read_attribute_i == 4'd2 && !gpu_stop_i),
        .load_ready_o(offset_load_ready_w),
        .load_context_i(head_context_i),
        .load_gx_i(plane_read_gx_i),
        .load_gy_i(plane_read_gy_i),
        .load_exponent_i(plane_read_exponent_i),
        .load_enable_i(state_flags_i[6]),
        .load_depth24_i(depth24_i),
        .load_factor_i(state_offset_factor_i),
        .load_units_i(state_offset_units_i),
        .multiply_valid_o(offset_valid_o),
        .multiply_ready_i(offset_ready_i),
        .multiply_context_o(offset_context_o),
        .multiply_a_o(offset_a_o),
        .multiply_b_o(offset_b_o),
        .product_valid_i(offset_result_valid_i),
        .product_i(offset_product_i),
        .packet_valid_o(packet_valid_w),
        .packet_mode_o(packet_mode_w),
        .packet_a_o(packet_a_w),
        .packet_b_o(packet_b_w),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_quantize_pair u_quantize (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(pair_fire_w),
        .token_i(queue_token_w),
        .depth_value_i(depth_value_w),
        .depth_exponent_i(depth_exponent_w),
        .red_value_i(red_value_w),
        .red_exponent_i(red_exponent_w),
        .green_value_i(green_value_w),
        .green_exponent_i(green_exponent_w),
        .blue_value_i(blue_value_w),
        .blue_exponent_i(blue_exponent_w),
        .alpha_value_i(alpha_value_w),
        .alpha_exponent_i(alpha_exponent_w),
        .fog_value_i(fog_value_w),
        .fog_exponent_i(fog_exponent_w),
        .fog_enabled_i(state_flags_i[10]),
        .depth24_i(depth24_i),
        .packet_mode_i(packet_mode_w),
        .packet_a_i(packet_a_w),
        .packet_b_i(packet_b_w),
        .primary_valid_o(primary_valid_w),
        .primary_token_o(primary_token_w),
        .primary_o(primary_w),
        .fog_o(fog_w),
        .depth_valid_o(depth_valid_w),
        .depth_token_o(depth_token_w),
        .depth_o(depth_w),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_perspective u_perspective (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .pair_valid_i(perspective_valid_w),
        .pair_ready_o(perspective_ready_w),
        .pair_row_i(perspective_row_w),
        .pair_unit_i(perspective_unit_w),
        .pair_tag_i(perspective_tag_w),
        .log_width_i(perspective_config_w[10:7]),
        .log_height_i(perspective_config_w[14:11]),
        .s0_i(perspective_s_w[0 +: 62]),
        .s0_exponent_i(se_w[(perspective_unit_w)*10 +: 10]),
        .t0_i(perspective_t_w[0 +: 62]),
        .t0_exponent_i(te_w[(perspective_unit_w)*10 +: 10]),
        .q0_i(perspective_q_w[0 +: 62]),
        .q0_exponent_i(qe_w[(perspective_unit_w)*10 +: 10]),
        .s1_i(perspective_s_w[62 +: 62]),
        .s1_exponent_i(se_w[(perspective_unit_w)*10 +: 10]),
        .t1_i(perspective_t_w[62 +: 62]),
        .t1_exponent_i(te_w[(perspective_unit_w)*10 +: 10]),
        .q1_i(perspective_q_w[62 +: 62]),
        .q1_exponent_i(qe_w[(perspective_unit_w)*10 +: 10]),
        .sample_valid_o(sample_valid_w),
        .sample_ready_i(sample_ready_w),
        .sample_row_o(sample_row_w),
        .sample_unit_o(sample_unit_w),
        .sample_tag_o(sample_tag_w),
        .sample_u_o(sample_u_w),
        .sample_v_o(sample_v_w),
        .sample_lambda_o(sample_lambda_w),
        .gpu_stop_i(gpu_stop_i),
        .idle_o(perspective_idle_w)
    );
    edrv32_gpu2_tile_sampler #(
        .MAX_TEXTURE_SIZE(MAX_TEXTURE_SIZE),
        .TEXTURE_CACHE_KIB(TEXTURE_CACHE_KIB)
    ) u_sampler (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .config_valid_i(state_valid_i),
        .config_ready_o(state_ready_o),
        .config_texture0_i(state_texture0_i),
        .config_base0_i(state_texture0_base_i),
        .config_texture1_i(state_texture1_i),
        .config_base1_i(state_texture1_base_i),
        .sample_valid_i(sample_valid_w),
        .sample_ready_o(sample_ready_w),
        .sample_unit_i(sample_unit_w),
        .sample_row_i(sample_row_w),
        .sample_tag_i(sample_tag_w),
        .sample_u_i(sample_u_w),
        .sample_v_i(sample_v_w),
        .sample_lambda_i(sample_lambda_w),
        .result_valid_o(texture_result_valid_w),
        .result_ready_i(1'b1),
        .result_unit_o(texture_result_unit_w),
        .result_row_o(texture_result_row_w),
        .result_tag_o(texture_result_tag_w),
        .result_rgba_o(texture_result_rgba_w),
        .arvalid_o(arvalid_o),
        .arready_i(arready_i),
        .araddr_o(araddr_o),
        .arlen_o(arlen_o),
        .rvalid_i(rvalid_i),
        .rready_o(rready_o),
        .rdata_i(rdata_i),
        .rresp_i(rresp_i),
        .rlast_i(rlast_i),
        .invalidate_valid_i(invalidate_valid_i),
        .invalidate_ready_o(invalidate_ready_o),
        .invalidate_done_o(invalidate_done_o),
        .gpu_stop_i(gpu_stop_i),
        .idle_o(sampler_idle_w),
        .miss_o(miss_o)
    );
    edrv32_gpu2_tile_draw_queue u_retirement (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .allocate_valid_i(pair_fire_w),
        .allocate_ready_o(queue_ready_w),
        .allocate_token_o(queue_token_w),
        .allocate_x_i(raster_x_w),
        .allocate_y_i(raster_y_w),
        .allocate_mask_i(raster_mask_w),
        .allocate_last_i(raster_last_w),
        .texture0_enabled_i(state_texture0_i[0]),
        .texture1_enabled_i(state_texture1_i[0]),
        .primary_valid_i(primary_valid_w),
        .primary_token_i(primary_token_w),
        .primary_i(primary_w),
        .fog_i(fog_w),
        .depth_valid_i(depth_valid_w),
        .depth_token_i(depth_token_w),
        .depth_i(depth_w),
        .texture_valid_i(texture_result_valid_w),
        .texture_token_i({texture_result_tag_w[5:0],texture_result_row_w}),
        .texture_unit_i(texture_result_unit_w),
        .texture_rgba_i(texture_result_rgba_w),
        .emit_valid_o(emit_valid_o),
        .emit_ready_i(emit_ready_i),
        .emit_lane_valid_o(emit_lane_valid_o),
        .emit_x_o(emit_x_o),
        .emit_y_o(emit_y_o),
        .emit_depth_o(emit_depth_o),
        .emit_primary_o(emit_primary_o),
        .emit_tex0_o(emit_tex0_o),
        .emit_tex1_o(emit_tex1_o),
        .emit_fog_o(emit_fog_o),
        .last_retired_o(queue_last_w),
        .idle_o(queue_idle_w),
        .gpu_stop_i(gpu_stop_i)
    );
    wire unused_w;
    assign unused_w = unused_relocate_valid_w ^ offset_load_ready_w ^ queue_idle_w ^
        ^texture_result_tag_w[15:6] ^ ^metadata_read_w[3][31:14] ^
        ^state_flags_i[9:7] ^ ^state_flags_i[5:1] ^
        ^perspective_config_w[24:15] ^ ^perspective_config_w[6:0];
endmodule
