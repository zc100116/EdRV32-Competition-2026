// File: edrv32_gpu2_tile.v
// Spec: gpu-v2-spec 2.2-2.9; frozen unit-interfaces 4.2-4.7.
// Description: Ordered tile/list consumption, source48 triangle setup and two-lane fragments.
//              State/clear/invalidation barriers and both native read ports terminate here.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile #(
    parameter MAX_TEXTURE_SIZE = 256,
    parameter TEXTURE_CACHE_KIB = 64
) (
    input wire clk_i,
    input wire rst_n_i,
    input wire tjob_valid_i,
    output wire tjob_ready_o,
    input wire tjob_kind_i,
    input wire [4:0] tjob_tile_x_i,
    input wire [4:0] tjob_tile_y_i,
    input wire [31:0] tjob_bin_base_i,
    input wire [11:0] tjob_target_w_i,
    input wire [11:0] tjob_target_h_i,
    input wire tjob_depth24_i,
    output wire frag_valid_o,
    input wire frag_ready_i,
    output wire [2:0] frag_kind_o,
    output wire [1:0] frag_lane_valid_o,
    output wire [11:0] frag_x_o,
    output wire [11:0] frag_y_o,
    output wire [47:0] frag_depth_o,
    output wire [63:0] frag_primary_o,
    output wire [63:0] frag_tex0_o,
    output wire [63:0] frag_tex1_o,
    output wire [25:0] frag_fog_o,
    output wire [15:0] frag_coverage_o,
    input wire gpu_stop_i,
    output wire tile_quiet_o,
    output wire [19:0] perf_tile_o,
    output wire tlist_arvalid_o,
    input wire tlist_arready_i,
    output wire [31:0] tlist_araddr_o,
    output wire [3:0] tlist_arlen_o,
    input wire tlist_rvalid_i,
    output wire tlist_rready_o,
    input wire [255:0] tlist_rdata_i,
    input wire [1:0] tlist_rresp_i,
    input wire tlist_rlast_i,
    output wire ttex_arvalid_o,
    input wire ttex_arready_i,
    output wire [31:0] ttex_araddr_o,
    output wire [3:0] ttex_arlen_o,
    input wire ttex_rvalid_i,
    output wire ttex_rready_o,
    input wire [255:0] ttex_rdata_i,
    input wire [1:0] ttex_rresp_i,
    input wire ttex_rlast_i
);
    wire reference_ready_w;
    wire setup_reference_ready_w;
    wire vertex_reference_ready_w;
    wire triangle_reference_w;
    wire [15:0] attribute_mask_w;
    wire frontend_quiet_w;
    wire vertex_quiet_w;
    wire vertex_miss_w;
    wire setup_busy_w;
    wire raster_busy_w;
    wire texture_busy_w;
    wire texture_miss_w;
    wire fragment_idle_w;
    wire emit_valid_w;
    wire emit_ready_w;
    wire draw_emit_valid_w;
    wire draw_emit_ready_w;
    wire reference_done_w;
    wire list_arvalid_w;
    wire list_arready_w;
    reg list_pending_r;
    reg texture_pending_r;
    reg quiet_r;
    wire list_ar_fire_w;
    wire list_last_fire_w;
    wire texture_ar_fire_w;
    wire texture_last_fire_w;
    wire next_list_pending_w;
    wire next_texture_pending_w;
    reg [19:0] perf_r;
    wire tile_begin_w;
    wire [4:0] tile_x_w;
    wire [4:0] tile_y_w;
    wire [11:0] target_w_w;
    wire [11:0] target_h_w;
    wire depth24_w;
    wire reference_valid_w;
    wire [1:0] reference_kind_w;
    wire [1:0] reference_provoking_w;
    wire [31:0] reference_addr0_w;
    wire [31:0] reference_addr1_w;
    wire [31:0] reference_addr2_w;
    wire state_valid_w;
    wire state_ready_w;
    wire [10:0] state_flags_w;
    wire [11:0] state_scissor_x_w;
    wire [11:0] state_scissor_y_w;
    wire [11:0] state_scissor_w_w;
    wire [11:0] state_scissor_h_w;
    wire [31:0] state_offset_factor_w;
    wire [31:0] state_offset_units_w;
    wire [24:0] state_texture0_w;
    wire [31:0] state_texture0_base_w;
    wire [24:0] state_texture1_w;
    wire [31:0] state_texture1_base_w;
    wire control_valid_w;
    wire control_ready_w;
    wire [2:0] control_kind_w;
    wire [31:0] control_address_w;
    wire invalidate_valid_w;
    wire invalidate_ready_w;
    wire invalidate_done_w;
    wire vertex_arvalid_w;
    wire vertex_arready_w;
    wire [31:0] vertex_araddr_w;
    wire [3:0] vertex_arlen_w;
    wire vertex_rvalid_w;
    wire vertex_rready_w;
    wire [255:0] vertex_rdata_w;
    wire [1:0] vertex_rresp_w;
    wire vertex_rlast_w;
    wire [3:0] reference_context_w;
    wire orientation_valid_w;
    wire [3:0] orientation_context_w;
    wire orientation_back_w;
    wire orientation_degenerate_w;
    wire header_valid_w;
    wire header_ready_w;
    wire [3:0] header_context_w;
    wire [17:0] header_dx1_w;
    wire [17:0] header_dy1_w;
    wire [17:0] header_dx2_w;
    wire [17:0] header_dy2_w;
    wire [17:0] header_offset_x_w;
    wire [17:0] header_offset_y_w;
    wire [6:0] header_tile_x_w;
    wire [6:0] header_tile_y_w;
    wire header_clockwise_w;
    wire request_valid_w;
    wire request_ready_w;
    wire [5:0] request_slot_w;
    wire [3:0] request_attribute_w;
    wire request_last_w;
    wire source_valid_w;
    wire source_last_w;
    wire [5:0] source_slot_w;
    wire [3:0] source_attribute_w;
    wire [95:0] source_values_w;
    wire offset_valid_w;
    wire offset_ready_w;
    wire [3:0] offset_context_w;
    wire [48:0] offset_a_w;
    wire [32:0] offset_b_w;
    wire offset_result_valid_w;
    wire [81:0] offset_product_w;
    wire head_valid_w;
    wire head_ready_w;
    wire head_degenerate_w;
    wire [3:0] head_context_w;
    wire [13:0] head_tile_relative_w;
    wire [36:0] edge0_w;
    wire [21:0] step_x0_w;
    wire [21:0] step_y0_w;
    wire [36:0] edge1_w;
    wire [21:0] step_x1_w;
    wire [21:0] step_y1_w;
    wire [36:0] edge2_w;
    wire [21:0] step_x2_w;
    wire [21:0] step_y2_w;
    wire [2:0] top_left_w;
    wire plane_query_valid_w;
    wire [3:0] plane_query_attribute_w;
    wire plane_response_valid_w;
    wire [3:0] plane_response_attribute_w;
    wire [47:0] plane_response_start_w;
    wire [47:0] plane_response_gx_w;
    wire [47:0] plane_response_gy_w;
    wire [9:0] plane_response_exponent_w;
    wire [1:0] draw_emit_lane_valid_w;
    wire [11:0] draw_emit_x_w;
    wire [11:0] draw_emit_y_w;
    wire [47:0] draw_emit_depth_w;
    wire [63:0] draw_emit_primary_w;
    wire [63:0] draw_emit_tex0_w;
    wire [63:0] draw_emit_tex1_w;
    wire [25:0] draw_emit_fog_w;
    wire [2:0] emit_kind_w;
    wire [1:0] emit_lane_valid_w;
    wire [11:0] emit_x_w;
    wire [11:0] emit_y_w;
    wire [47:0] emit_depth_w;
    wire [63:0] emit_primary_w;
    wire [63:0] emit_tex0_w;
    wire [63:0] emit_tex1_w;
    wire [25:0] emit_fog_w;
    wire [15:0] emit_coverage_w;
    assign triangle_reference_w = reference_kind_w == 2'd0;
    // G2-09 width-one point/line integration follows triangle resource convergence.
    assign reference_ready_w = setup_reference_ready_w && vertex_reference_ready_w &&
        triangle_reference_w;
    assign attribute_mask_w = 16'h3c04 | (state_flags_w[10] ? 16'h4000 : 16'b0) |
        (state_texture0_w[0] ? 16'h0070 : 16'b0) |
        (state_texture1_w[0] ? 16'h0380 : 16'b0);
    assign tlist_arvalid_o = list_arvalid_w && !gpu_stop_i;
    assign list_arready_w = tlist_arready_i && !gpu_stop_i;
    assign control_ready_w = emit_ready_w;
    assign draw_emit_ready_w = emit_ready_w && !control_valid_w;
    assign emit_valid_w = (control_valid_w || draw_emit_valid_w) && !gpu_stop_i;
    assign emit_kind_w = control_valid_w ? control_kind_w : 3'b0;
    assign emit_lane_valid_w = control_valid_w ? 2'b01 : draw_emit_lane_valid_w;
    assign emit_x_w = control_valid_w ? 12'b0 : draw_emit_x_w;
    assign emit_y_w = control_valid_w ? 12'b0 : draw_emit_y_w;
    assign emit_depth_w = control_valid_w ? 48'b0 : draw_emit_depth_w;
    assign emit_primary_w = control_valid_w ? {32'b0,control_address_w} : draw_emit_primary_w;
    assign emit_tex0_w = control_valid_w ? 64'b0 : draw_emit_tex0_w;
    assign emit_tex1_w = control_valid_w ? 64'b0 : draw_emit_tex1_w;
    assign emit_fog_w = control_valid_w ? 26'b0 : draw_emit_fog_w;
    assign emit_coverage_w = control_valid_w ? 16'b0 : 16'hffff;
    assign list_ar_fire_w = tlist_arvalid_o && tlist_arready_i;
    assign list_last_fire_w = tlist_rvalid_i && tlist_rready_o && tlist_rlast_i;
    assign texture_ar_fire_w = ttex_arvalid_o && ttex_arready_i;
    assign texture_last_fire_w = ttex_rvalid_i && ttex_rready_o && ttex_rlast_i;
    assign next_list_pending_w = (list_pending_r && !list_last_fire_w) || list_ar_fire_w;
    assign next_texture_pending_w = (texture_pending_r &&
            !texture_last_fire_w) || texture_ar_fire_w;
    assign tile_quiet_o = quiet_r;
    assign perf_tile_o = perf_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            list_pending_r <= 1'b0; texture_pending_r <= 1'b0; quiet_r <= 1'b1;
            perf_r <= 20'b0;
        end else begin
            list_pending_r <= next_list_pending_w;
            texture_pending_r <= next_texture_pending_w;
            quiet_r <= !next_list_pending_w && !next_texture_pending_w;
            perf_r <= {3'b0,vertex_miss_w && !gpu_stop_i,
                3'b0,texture_busy_w && !gpu_stop_i,3'b0,raster_busy_w && !gpu_stop_i,
                3'b0,setup_busy_w && !gpu_stop_i,3'b0,texture_miss_w && !gpu_stop_i};
        end
    end
    edrv32_gpu2_tile_frontend u_frontend (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .tjob_valid_i(tjob_valid_i),
        .tjob_ready_o(tjob_ready_o),
        .tjob_kind_i(tjob_kind_i),
        .tjob_tile_x_i(tjob_tile_x_i),
        .tjob_tile_y_i(tjob_tile_y_i),
        .tjob_bin_base_i(tjob_bin_base_i),
        .tjob_target_w_i(tjob_target_w_i),
        .tjob_target_h_i(tjob_target_h_i),
        .tjob_depth24_i(tjob_depth24_i),
        .tile_begin_o(tile_begin_w),
        .tile_x_o(tile_x_w),
        .tile_y_o(tile_y_w),
        .target_w_o(target_w_w),
        .target_h_o(target_h_w),
        .depth24_o(depth24_w),
        .reference_valid_o(reference_valid_w),
        .reference_ready_i(reference_ready_w),
        .reference_done_i(reference_done_w),
        .reference_kind_o(reference_kind_w),
        .reference_provoking_o(reference_provoking_w),
        .reference_addr0_o(reference_addr0_w),
        .reference_addr1_o(reference_addr1_w),
        .reference_addr2_o(reference_addr2_w),
        .state_valid_o(state_valid_w),
        .state_ready_i(state_ready_w),
        .state_flags_o(state_flags_w),
        .state_scissor_x_o(state_scissor_x_w),
        .state_scissor_y_o(state_scissor_y_w),
        .state_scissor_w_o(state_scissor_w_w),
        .state_scissor_h_o(state_scissor_h_w),
        .state_offset_factor_o(state_offset_factor_w),
        .state_offset_units_o(state_offset_units_w),
        .state_texture0_o(state_texture0_w),
        .state_texture0_base_o(state_texture0_base_w),
        .state_texture1_o(state_texture1_w),
        .state_texture1_base_o(state_texture1_base_w),
        .control_valid_o(control_valid_w),
        .control_ready_i(control_ready_w),
        .control_kind_o(control_kind_w),
        .control_address_o(control_address_w),
        .invalidate_valid_o(invalidate_valid_w),
        .invalidate_ready_i(invalidate_ready_w),
        .invalidate_done_i(invalidate_done_w),
        .vertex_arvalid_i(vertex_arvalid_w),
        .vertex_arready_o(vertex_arready_w),
        .vertex_araddr_i(vertex_araddr_w),
        .vertex_arlen_i(vertex_arlen_w),
        .vertex_rvalid_o(vertex_rvalid_w),
        .vertex_rready_i(vertex_rready_w),
        .vertex_rdata_o(vertex_rdata_w),
        .vertex_rresp_o(vertex_rresp_w),
        .vertex_rlast_o(vertex_rlast_w),
        .tlist_arvalid_o(list_arvalid_w),
        .tlist_arready_i(list_arready_w),
        .tlist_araddr_o(tlist_araddr_o),
        .tlist_arlen_o(tlist_arlen_o),
        .tlist_rvalid_i(tlist_rvalid_i),
        .tlist_rready_o(tlist_rready_o),
        .tlist_rdata_i(tlist_rdata_i),
        .tlist_rresp_i(tlist_rresp_i),
        .tlist_rlast_i(tlist_rlast_i),
        .gpu_stop_i(gpu_stop_i),
        .quiet_o(frontend_quiet_w)
    );
    edrv32_gpu2_tile_vertices u_vertices (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .tile_begin_i(tile_begin_w),
        .tile_x_i(tile_x_w),
        .tile_y_i(tile_y_w),
        .reference_valid_i(reference_valid_w && setup_reference_ready_w && triangle_reference_w),
        .reference_ready_o(vertex_reference_ready_w),
        .reference_context_i(reference_context_w),
        .reference_provoking_i(reference_provoking_w),
        .reference_addr0_i(reference_addr0_w),
        .reference_addr1_i(reference_addr1_w),
        .reference_addr2_i(reference_addr2_w),
        .flat_i(state_flags_w[7]),
        .double_i(state_flags_w[8]),
        .clockwise_i(state_flags_w[9]),
        .orientation_valid_i(orientation_valid_w),
        .orientation_context_i(orientation_context_w),
        .orientation_back_i(orientation_back_w),
        .orientation_degenerate_i(orientation_degenerate_w),
        .header_valid_o(header_valid_w),
        .header_ready_i(header_ready_w),
        .header_context_o(header_context_w),
        .header_dx1_o(header_dx1_w),
        .header_dy1_o(header_dy1_w),
        .header_dx2_o(header_dx2_w),
        .header_dy2_o(header_dy2_w),
        .header_offset_x_o(header_offset_x_w),
        .header_offset_y_o(header_offset_y_w),
        .header_tile_x_o(header_tile_x_w),
        .header_tile_y_o(header_tile_y_w),
        .header_clockwise_o(header_clockwise_w),
        .request_valid_i(request_valid_w),
        .request_ready_o(request_ready_w),
        .request_slot_i(request_slot_w),
        .request_attribute_i(request_attribute_w),
        .request_last_i(request_last_w),
        .source_valid_o(source_valid_w),
        .source_last_o(source_last_w),
        .source_slot_o(source_slot_w),
        .source_attribute_o(source_attribute_w),
        .source_values_o(source_values_w),
        .arvalid_o(vertex_arvalid_w),
        .arready_i(vertex_arready_w),
        .araddr_o(vertex_araddr_w),
        .arlen_o(vertex_arlen_w),
        .rvalid_i(vertex_rvalid_w),
        .rready_o(vertex_rready_w),
        .rdata_i(vertex_rdata_w),
        .rresp_i(vertex_rresp_w),
        .rlast_i(vertex_rlast_w),
        .miss_o(vertex_miss_w),
        .gpu_stop_i(gpu_stop_i),
        .quiet_o(vertex_quiet_w)
    );
    edrv32_gpu2_tile_setup u_setup (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .reference_valid_i(reference_valid_w && vertex_reference_ready_w && triangle_reference_w),
        .reference_ready_o(setup_reference_ready_w),
        .reference_attributes_i(attribute_mask_w),
        .reference_context_o(reference_context_w),
        .header_valid_i(header_valid_w),
        .header_ready_o(header_ready_w),
        .header_context_i(header_context_w),
        .header_dx1_i(header_dx1_w),
        .header_dy1_i(header_dy1_w),
        .header_dx2_i(header_dx2_w),
        .header_dy2_i(header_dy2_w),
        .header_offset_x_i(header_offset_x_w),
        .header_offset_y_i(header_offset_y_w),
        .header_tile_x_i(header_tile_x_w),
        .header_tile_y_i(header_tile_y_w),
        .header_clockwise_i(header_clockwise_w),
        .offset_valid_i(offset_valid_w),
        .offset_ready_o(offset_ready_w),
        .offset_context_i(offset_context_w),
        .offset_a_i(offset_a_w),
        .offset_b_i(offset_b_w),
        .offset_result_valid_o(offset_result_valid_w),
        .offset_product_o(offset_product_w),
        .request_valid_o(request_valid_w),
        .request_ready_i(request_ready_w),
        .request_slot_o(request_slot_w),
        .request_attribute_o(request_attribute_w),
        .request_last_o(request_last_w),
        .source_valid_i(source_valid_w),
        .source_last_i(source_last_w),
        .source_slot_i(source_slot_w),
        .source_attribute_i(source_attribute_w),
        .source_values_i(source_values_w),
        .orientation_valid_o(orientation_valid_w),
        .orientation_context_o(orientation_context_w),
        .orientation_back_o(orientation_back_w),
        .orientation_degenerate_o(orientation_degenerate_w),
        .head_valid_o(head_valid_w),
        .head_ready_o(head_ready_w),
        .head_degenerate_o(head_degenerate_w),
        .head_context_o(head_context_w),
        .head_tile_relative_o(head_tile_relative_w),
        .head_retire_i(reference_done_w),
        .edge0_o(edge0_w),
        .step_x0_o(step_x0_w),
        .step_y0_o(step_y0_w),
        .edge1_o(edge1_w),
        .step_x1_o(step_x1_w),
        .step_y1_o(step_y1_w),
        .edge2_o(edge2_w),
        .step_x2_o(step_x2_w),
        .step_y2_o(step_y2_w),
        .top_left_o(top_left_w),
        .plane_read_valid_i(plane_query_valid_w),
        .plane_read_attribute_i(plane_query_attribute_w),
        .plane_read_valid_o(plane_response_valid_w),
        .plane_read_attribute_o(plane_response_attribute_w),
        .plane_read_start_o(plane_response_start_w),
        .plane_read_gx_o(plane_response_gx_w),
        .plane_read_gy_o(plane_response_gy_w),
        .plane_read_exponent_o(plane_response_exponent_w),
        .busy_o(setup_busy_w),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_draw #(
        .MAX_TEXTURE_SIZE(MAX_TEXTURE_SIZE),
        .TEXTURE_CACHE_KIB(TEXTURE_CACHE_KIB)
    ) u_draw (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .head_valid_i(head_valid_w),
        .head_ready_i(head_ready_w),
        .head_degenerate_i(head_degenerate_w),
        .head_context_i(head_context_w),
        .head_tile_relative_i(head_tile_relative_w),
        .head_retire_o(reference_done_w),
        .attribute_mask_i(attribute_mask_w),
        .edge0_i(edge0_w),
        .step_x0_i(step_x0_w),
        .step_y0_i(step_y0_w),
        .edge1_i(edge1_w),
        .step_x1_i(step_x1_w),
        .step_y1_i(step_y1_w),
        .edge2_i(edge2_w),
        .step_x2_i(step_x2_w),
        .step_y2_i(step_y2_w),
        .top_left_i(top_left_w),
        .tile_x_i(tile_x_w),
        .tile_y_i(tile_y_w),
        .target_w_i(target_w_w),
        .target_h_i(target_h_w),
        .depth24_i(depth24_w),
        .state_valid_i(state_valid_w),
        .state_ready_o(state_ready_w),
        .state_flags_i(state_flags_w),
        .state_scissor_x_i(state_scissor_x_w),
        .state_scissor_y_i(state_scissor_y_w),
        .state_scissor_w_i(state_scissor_w_w),
        .state_scissor_h_i(state_scissor_h_w),
        .state_offset_factor_i(state_offset_factor_w),
        .state_offset_units_i(state_offset_units_w),
        .state_texture0_base_i(state_texture0_base_w),
        .state_texture1_base_i(state_texture1_base_w),
        .state_texture0_i(state_texture0_w),
        .state_texture1_i(state_texture1_w),
        .plane_read_valid_o(plane_query_valid_w),
        .plane_read_attribute_o(plane_query_attribute_w),
        .plane_read_valid_i(plane_response_valid_w),
        .plane_read_attribute_i(plane_response_attribute_w),
        .plane_read_start_i(plane_response_start_w),
        .plane_read_gx_i(plane_response_gx_w),
        .plane_read_gy_i(plane_response_gy_w),
        .plane_read_exponent_i(plane_response_exponent_w),
        .offset_valid_o(offset_valid_w),
        .offset_ready_i(offset_ready_w),
        .offset_context_o(offset_context_w),
        .offset_a_o(offset_a_w),
        .offset_b_o(offset_b_w),
        .offset_result_valid_i(offset_result_valid_w),
        .offset_product_i(offset_product_w),
        .emit_valid_o(draw_emit_valid_w),
        .emit_ready_i(draw_emit_ready_w),
        .emit_lane_valid_o(draw_emit_lane_valid_w),
        .emit_x_o(draw_emit_x_w),
        .emit_y_o(draw_emit_y_w),
        .emit_depth_o(draw_emit_depth_w),
        .emit_primary_o(draw_emit_primary_w),
        .emit_tex0_o(draw_emit_tex0_w),
        .emit_tex1_o(draw_emit_tex1_w),
        .emit_fog_o(draw_emit_fog_w),
        .arvalid_o(ttex_arvalid_o),
        .arready_i(ttex_arready_i),
        .araddr_o(ttex_araddr_o),
        .arlen_o(ttex_arlen_o),
        .rvalid_i(ttex_rvalid_i),
        .rready_o(ttex_rready_o),
        .rdata_i(ttex_rdata_i),
        .rresp_i(ttex_rresp_i),
        .rlast_i(ttex_rlast_i),
        .invalidate_valid_i(invalidate_valid_w),
        .invalidate_ready_o(invalidate_ready_w),
        .invalidate_done_o(invalidate_done_w),
        .raster_busy_o(raster_busy_w),
        .texture_busy_o(texture_busy_w),
        .miss_o(texture_miss_w),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_fragments u_fragments (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .emit_valid_i(emit_valid_w),
        .emit_ready_o(emit_ready_w),
        .emit_kind_i(emit_kind_w),
        .emit_lane_valid_i(emit_lane_valid_w),
        .emit_x_i(emit_x_w),
        .emit_y_i(emit_y_w),
        .emit_depth_i(emit_depth_w),
        .emit_primary_i(emit_primary_w),
        .emit_tex0_i(emit_tex0_w),
        .emit_tex1_i(emit_tex1_w),
        .emit_fog_i(emit_fog_w),
        .emit_coverage_i(emit_coverage_w),
        .frag_valid_o(frag_valid_o),
        .frag_ready_i(frag_ready_i),
        .frag_kind_o(frag_kind_o),
        .frag_lane_valid_o(frag_lane_valid_o),
        .frag_x_o(frag_x_o),
        .frag_y_o(frag_y_o),
        .frag_depth_o(frag_depth_o),
        .frag_primary_o(frag_primary_o),
        .frag_tex0_o(frag_tex0_o),
        .frag_tex1_o(frag_tex1_o),
        .frag_fog_o(frag_fog_o),
        .frag_coverage_o(frag_coverage_o),
        .gpu_stop_i(gpu_stop_i),
        .idle_o(fragment_idle_w)
    );
    wire unused_w;
    assign unused_w = ^reference_provoking_w ^ frontend_quiet_w ^ vertex_quiet_w ^ fragment_idle_w;
endmodule
