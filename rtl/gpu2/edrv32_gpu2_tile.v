// File: edrv32_gpu2_tile.v
// Spec: gpu-v2-spec 2.2-2.11; unit interfaces 4.2-4.7 (T package ports).
// Description: T package: list fetch -> front (geometry, setup issue) -> setup planes ->
//              shade (raster, interpolation, perspective, LOD, sample requests) -> texture
//              -> fragment output. A stop drops all work; tile_quiet_o rises once no list
//              or texture read is in flight and nothing is held.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Tile jobs (4.2).
    input wire tjob_valid_i,
    output wire tjob_ready_o,
    input wire tjob_kind_i,
    input wire [4:0] tjob_tile_x_i,
    input wire [4:0] tjob_tile_y_i,
    input wire [31:0] tjob_bin_base_i,
    input wire [11:0] tjob_target_w_i,
    input wire [11:0] tjob_target_h_i,
    input wire tjob_depth24_i,

    // Fragments (4.3).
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

    // Control and performance events (4.4, 4.7).
    input wire gpu_stop_i,
    output wire tile_quiet_o,
    output wire [19:0] perf_tile_o,

    // T list read port (4.5).
    output wire tlist_arvalid_o,
    input wire tlist_arready_i,
    output wire [31:0] tlist_araddr_o,
    output wire [3:0] tlist_arlen_o,
    input wire tlist_rvalid_i,
    output wire tlist_rready_o,
    input wire [255:0] tlist_rdata_i,
    input wire [1:0] tlist_rresp_i,
    input wire tlist_rlast_i,

    // T texture read port (4.5).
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
    // Read responses are checked by P's arbiter (spec 6); beats are counted per record.
    wire [5:0] unused_resp_w;
    assign unused_resp_w = {tlist_rresp_i, tlist_rlast_i, ttex_rresp_i, ttex_rlast_i};

    // ---------------------------------------------------------------- fetch
    wire vram_wr_en_w;
    wire [1:0] vram_wr_pos_w;
    wire [1:0] vram_wr_slot_w;
    wire [1:0] vram_wr_beat_w;
    wire [255:0] vram_wr_data_w;
    wire vram_free_w;
    wire tok_valid_w;
    wire tok_ready_w;
    wire [2:0] tok_type_w;
    wire [1:0] tok_kind_w;
    wire [1:0] tok_provoking_w;
    wire [1:0] tok_slot_w;
    wire tok_ext_w;
    wire [31:0] tok_addr_w;
    wire [31:0] tok_flags_w;
    wire [23:0] tok_scissor_xy_w;
    wire [23:0] tok_scissor_wh_w;
    wire [31:0] tok_factor_w;
    wire [31:0] tok_units_w;
    wire [31:0] tok_tex0_cfg_w;
    wire [31:0] tok_tex0_base_w;
    wire [31:0] tok_tex1_cfg_w;
    wire [31:0] tok_tex1_base_w;
    wire [3:0] tok_tex0_ext_w;
    wire [3:0] tok_tex1_ext_w;
    wire [19:0] tok_tex0_size_w;
    wire [19:0] tok_tex1_size_w;
    wire [15:0] tok_tex0_pitch_w;
    wire [15:0] tok_tex1_pitch_w;
    wire [4:0] tok_tile_x_w;
    wire [4:0] tok_tile_y_w;
    wire [11:0] tok_target_w_w;
    wire [11:0] tok_target_h_w;
    wire tok_depth24_w;
    wire fetch_quiet_w;
    edrv32_gpu2_tile_fetch u_fetch (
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
        .tlist_arvalid_o(tlist_arvalid_o),
        .tlist_arready_i(tlist_arready_i),
        .tlist_araddr_o(tlist_araddr_o),
        .tlist_arlen_o(tlist_arlen_o),
        .tlist_rvalid_i(tlist_rvalid_i),
        .tlist_rready_o(tlist_rready_o),
        .tlist_rdata_i(tlist_rdata_i),
        .vram_wr_en_o(vram_wr_en_w),
        .vram_wr_pos_o(vram_wr_pos_w),
        .vram_wr_slot_o(vram_wr_slot_w),
        .vram_wr_beat_o(vram_wr_beat_w),
        .vram_wr_data_o(vram_wr_data_w),
        .vram_free_i(vram_free_w),
        .tok_valid_o(tok_valid_w),
        .tok_ready_i(tok_ready_w),
        .tok_type_o(tok_type_w),
        .tok_kind_o(tok_kind_w),
        .tok_provoking_o(tok_provoking_w),
        .tok_slot_o(tok_slot_w),
        .tok_ext_o(tok_ext_w),
        .tok_addr_o(tok_addr_w),
        .tok_flags_o(tok_flags_w),
        .tok_scissor_xy_o(tok_scissor_xy_w),
        .tok_scissor_wh_o(tok_scissor_wh_w),
        .tok_factor_o(tok_factor_w),
        .tok_units_o(tok_units_w),
        .tok_tex0_cfg_o(tok_tex0_cfg_w),
        .tok_tex0_base_o(tok_tex0_base_w),
        .tok_tex1_cfg_o(tok_tex1_cfg_w),
        .tok_tex1_base_o(tok_tex1_base_w),
        .tok_tex0_ext_o(tok_tex0_ext_w),
        .tok_tex1_ext_o(tok_tex1_ext_w),
        .tok_tex0_size_o(tok_tex0_size_w),
        .tok_tex1_size_o(tok_tex1_size_w),
        .tok_tex0_pitch_o(tok_tex0_pitch_w),
        .tok_tex1_pitch_o(tok_tex1_pitch_w),
        .tok_tile_x_o(tok_tile_x_w),
        .tok_tile_y_o(tok_tile_y_w),
        .tok_target_w_o(tok_target_w_w),
        .tok_target_h_o(tok_target_h_w),
        .tok_depth24_o(tok_depth24_w),
        .gpu_stop_i(gpu_stop_i),
        .quiet_o(fetch_quiet_w)
    );

    // ---------------------------------------------------------------- vertex RAM
    wire vram_rd_en_w;
    wire [1:0] vram_rd_slot_w;
    wire [1:0] vram_rd_beat_w;
    wire [767:0] vram_rd_data_w;
    edrv32_gpu2_tile_vram u_vram (
        .clk_i(clk_i),
        .wr_en_i(vram_wr_en_w),
        .wr_pos_i(vram_wr_pos_w),
        .wr_slot_i(vram_wr_slot_w),
        .wr_beat_i(vram_wr_beat_w),
        .wr_data_i(vram_wr_data_w),
        .rd_en_i(vram_rd_en_w),
        .rd_slot_i(vram_rd_slot_w),
        .rd_beat_i(vram_rd_beat_w),
        .rd_data_o(vram_rd_data_w)
    );

    // ---------------------------------------------------------------- front
    wire geom_valid_w;
    wire geom_ready_w;
    wire [31:0] geom_ax_w;
    wire [31:0] geom_ay_w;
    wire [31:0] geom_bx_w;
    wire [31:0] geom_by_w;
    wire [31:0] geom_cx_w;
    wire [31:0] geom_cy_w;
    wire [11:0] geom_tile_x_w;
    wire [11:0] geom_tile_y_w;
    wire [11:0] geom_target_w_w;
    wire [11:0] geom_target_h_w;
    wire geom_scissor_en_w;
    wire [11:0] geom_scissor_x_w;
    wire [11:0] geom_scissor_y_w;
    wire [11:0] geom_scissor_w_w;
    wire [11:0] geom_scissor_h_w;
    wire g_valid_w;
    wire g_ready_w;
    wire g_empty_w;
    wire g_swap_w;
    wire [17:0] g_dx1_w;
    wire [17:0] g_dy1_w;
    wire [17:0] g_dx2_w;
    wire [17:0] g_dy2_w;
    wire [32:0] g_inv_m_w;
    wire [11:0] g_inv_e_w;
    wire g_ox_sign_w;
    wire [17:0] g_ox_mag_w;
    wire g_oy_sign_w;
    wire [17:0] g_oy_mag_w;
    wire [12:0] g_rx_tex_w;
    wire [12:0] g_ry_tex_w;
    wire [12:0] g_rx_fix_w;
    wire [12:0] g_ry_fix_w;
    wire [4:0] g_qx0_w;
    wire [4:0] g_qy0_w;
    wire [4:0] g_qx1_w;
    wire [4:0] g_qy1_w;
    wire [5:0] g_clip_x0_w;
    wire [5:0] g_clip_y0_w;
    wire [5:0] g_clip_x1_w;
    wire [5:0] g_clip_y1_w;
    wire [110:0] g_edge_w;
    wire [65:0] g_step_x_w;
    wire [65:0] g_step_y_w;
    wire ctx_we_w;
    wire ctx_bank_w;
    wire [3:0] ctx_slot_w;
    wire ctx_offset_en_w;
    wire [31:0] ctx_factor_w;
    wire [31:0] ctx_units_w;
    wire [1:0] setup_busy_w;
    wire attr_ready_w;
    wire attr_valid_w;
    wire attr_bank_w;
    wire [2:0] attr_kind_w;
    wire [3:0] attr_tag_w;
    wire [31:0] attr_raw0_w;
    wire [31:0] attr_raw1_w;
    wire [31:0] attr_raw2_w;
    wire [2:0] attr_vertex0_w;
    wire [2:0] attr_vertex1_w;
    wire [2:0] attr_vertex2_w;
    wire attr_flat_w;
    wire job_we_w;
    wire [3:0] job_wr_idx_w;
    wire [319:0] job_wr_data_w;
    wire job_commit_w;
    wire job_release_w;
    edrv32_gpu2_tile_front u_front (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(gpu_stop_i),
        .tok_valid_i(tok_valid_w),
        .tok_ready_o(tok_ready_w),
        .tok_type_i(tok_type_w),
        .tok_kind_i(tok_kind_w),
        .tok_provoking_i(tok_provoking_w),
        .tok_slot_i(tok_slot_w),
        .tok_ext_i(tok_ext_w),
        .tok_addr_i(tok_addr_w),
        .tok_flags_i(tok_flags_w),
        .tok_scissor_xy_i(tok_scissor_xy_w),
        .tok_scissor_wh_i(tok_scissor_wh_w),
        .tok_factor_i(tok_factor_w),
        .tok_units_i(tok_units_w),
        .tok_tex0_cfg_i(tok_tex0_cfg_w),
        .tok_tex0_base_i(tok_tex0_base_w),
        .tok_tex1_cfg_i(tok_tex1_cfg_w),
        .tok_tex1_base_i(tok_tex1_base_w),
        .tok_tex0_ext_i(tok_tex0_ext_w),
        .tok_tex1_ext_i(tok_tex1_ext_w),
        .tok_tex0_size_i(tok_tex0_size_w),
        .tok_tex1_size_i(tok_tex1_size_w),
        .tok_tex0_pitch_i(tok_tex0_pitch_w),
        .tok_tex1_pitch_i(tok_tex1_pitch_w),
        .tok_tile_x_i(tok_tile_x_w),
        .tok_tile_y_i(tok_tile_y_w),
        .tok_target_w_i(tok_target_w_w),
        .tok_target_h_i(tok_target_h_w),
        .tok_depth24_i(tok_depth24_w),
        .vram_rd_en_o(vram_rd_en_w),
        .vram_rd_slot_o(vram_rd_slot_w),
        .vram_rd_beat_o(vram_rd_beat_w),
        .vram_rd_data_i(vram_rd_data_w),
        .vram_free_o(vram_free_w),
        .geom_valid_o(geom_valid_w),
        .geom_ready_i(geom_ready_w),
        .geom_ax_o(geom_ax_w),
        .geom_ay_o(geom_ay_w),
        .geom_bx_o(geom_bx_w),
        .geom_by_o(geom_by_w),
        .geom_cx_o(geom_cx_w),
        .geom_cy_o(geom_cy_w),
        .geom_tile_x_o(geom_tile_x_w),
        .geom_tile_y_o(geom_tile_y_w),
        .geom_target_w_o(geom_target_w_w),
        .geom_target_h_o(geom_target_h_w),
        .geom_scissor_en_o(geom_scissor_en_w),
        .geom_scissor_x_o(geom_scissor_x_w),
        .geom_scissor_y_o(geom_scissor_y_w),
        .geom_scissor_w_o(geom_scissor_w_w),
        .geom_scissor_h_o(geom_scissor_h_w),
        .geom_out_valid_i(g_valid_w),
        .geom_out_ready_o(g_ready_w),
        .geom_out_empty_i(g_empty_w),
        .geom_out_swap_i(g_swap_w),
        .geom_out_qx0_i(g_qx0_w),
        .geom_out_qy0_i(g_qy0_w),
        .geom_out_qx1_i(g_qx1_w),
        .geom_out_qy1_i(g_qy1_w),
        .geom_out_clip_x0_i(g_clip_x0_w),
        .geom_out_clip_y0_i(g_clip_y0_w),
        .geom_out_clip_x1_i(g_clip_x1_w),
        .geom_out_clip_y1_i(g_clip_y1_w),
        .geom_out_edge_i(g_edge_w),
        .geom_out_step_x_i(g_step_x_w),
        .geom_out_step_y_i(g_step_y_w),
        .ctx_we_o(ctx_we_w),
        .ctx_bank_o(ctx_bank_w),
        .ctx_slot_o(ctx_slot_w),
        .ctx_offset_en_o(ctx_offset_en_w),
        .ctx_factor_o(ctx_factor_w),
        .ctx_units_o(ctx_units_w),
        .setup_busy_i(setup_busy_w),
        .attr_ready_i(attr_ready_w),
        .attr_valid_o(attr_valid_w),
        .attr_bank_o(attr_bank_w),
        .attr_kind_o(attr_kind_w),
        .attr_tag_o(attr_tag_w),
        .attr_raw0_o(attr_raw0_w),
        .attr_raw1_o(attr_raw1_w),
        .attr_raw2_o(attr_raw2_w),
        .attr_vertex0_o(attr_vertex0_w),
        .attr_vertex1_o(attr_vertex1_w),
        .attr_vertex2_o(attr_vertex2_w),
        .attr_flat_o(attr_flat_w),
        .job_we_o(job_we_w),
        .job_wr_idx_o(job_wr_idx_w),
        .job_wr_data_o(job_wr_data_w),
        .job_commit_o(job_commit_w),
        .job_release_i(job_release_w)
    );

    // ---------------------------------------------------------------- geometry
    edrv32_gpu2_tile_geom u_geom (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(gpu_stop_i),
        .in_valid_i(geom_valid_w),
        .in_ready_o(geom_ready_w),
        .ax_i(geom_ax_w),
        .ay_i(geom_ay_w),
        .bx_i(geom_bx_w),
        .by_i(geom_by_w),
        .cx_i(geom_cx_w),
        .cy_i(geom_cy_w),
        .tile_x_i(geom_tile_x_w),
        .tile_y_i(geom_tile_y_w),
        .target_w_i(geom_target_w_w),
        .target_h_i(geom_target_h_w),
        .scissor_en_i(geom_scissor_en_w),
        .scissor_x_i(geom_scissor_x_w),
        .scissor_y_i(geom_scissor_y_w),
        .scissor_w_i(geom_scissor_w_w),
        .scissor_h_i(geom_scissor_h_w),
        .out_valid_o(g_valid_w),
        .out_ready_i(g_ready_w),
        .out_empty_o(g_empty_w),
        .out_swap_o(g_swap_w),
        .out_dx1_o(g_dx1_w),
        .out_dy1_o(g_dy1_w),
        .out_dx2_o(g_dx2_w),
        .out_dy2_o(g_dy2_w),
        .out_inv_m_o(g_inv_m_w),
        .out_inv_e_o(g_inv_e_w),
        .out_ox_sign_o(g_ox_sign_w),
        .out_ox_mag_o(g_ox_mag_w),
        .out_oy_sign_o(g_oy_sign_w),
        .out_oy_mag_o(g_oy_mag_w),
        .out_rx_tex_o(g_rx_tex_w),
        .out_ry_tex_o(g_ry_tex_w),
        .out_rx_fix_o(g_rx_fix_w),
        .out_ry_fix_o(g_ry_fix_w),
        .out_qx0_o(g_qx0_w),
        .out_qy0_o(g_qy0_w),
        .out_qx1_o(g_qx1_w),
        .out_qy1_o(g_qy1_w),
        .out_clip_x0_o(g_clip_x0_w),
        .out_clip_y0_o(g_clip_y0_w),
        .out_clip_x1_o(g_clip_x1_w),
        .out_clip_y1_o(g_clip_y1_w),
        .out_edge_o(g_edge_w),
        .out_step_x_o(g_step_x_w),
        .out_step_y_o(g_step_y_w)
    );

    // ---------------------------------------------------------------- setup
    wire grad_valid_w;
    wire [2:0] grad_kind_w;
    wire [3:0] grad_tag_w;
    wire [3:0] grad_slot_w;
    wire [47:0] grad_x_w;
    wire [47:0] grad_y_w;
    wire [9:0] grad_exp_w;
    wire tex_start_valid_w;
    wire [3:0] tex_start_tag_w;
    wire [3:0] tex_start_slot_w;
    wire [61:0] tex_start_w;
    wire fix_grad_valid_w;
    wire [3:0] fix_grad_tag_w;
    wire [3:0] fix_grad_slot_w;
    wire [41:0] fix_grad_x_w;
    wire [41:0] fix_grad_y_w;
    wire fix_start_valid_w;
    wire [3:0] fix_start_tag_w;
    wire [3:0] fix_start_slot_w;
    wire [41:0] fix_start_w;
    edrv32_gpu2_tile_setup_attr u_setup (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(gpu_stop_i),
        .ctx_we_i(ctx_we_w),
        .ctx_bank_i(ctx_bank_w),
        .ctx_dx1_i(g_dx1_w),
        .ctx_dy1_i(g_dy1_w),
        .ctx_dx2_i(g_dx2_w),
        .ctx_dy2_i(g_dy2_w),
        .ctx_inv_m_i(g_inv_m_w),
        .ctx_inv_e_i(g_inv_e_w),
        .ctx_ox_sign_i(g_ox_sign_w),
        .ctx_ox_mag_i(g_ox_mag_w),
        .ctx_oy_sign_i(g_oy_sign_w),
        .ctx_oy_mag_i(g_oy_mag_w),
        .ctx_rx_tex_i(g_rx_tex_w),
        .ctx_ry_tex_i(g_ry_tex_w),
        .ctx_rx_fix_i(g_rx_fix_w),
        .ctx_ry_fix_i(g_ry_fix_w),
        .ctx_qx0_i(g_qx0_w),
        .ctx_qy0_i(g_qy0_w),
        .ctx_slot_i(ctx_slot_w),
        .ctx_offset_en_i(ctx_offset_en_w),
        .ctx_factor_i(ctx_factor_w),
        .ctx_units_i(ctx_units_w),
        .busy_o(setup_busy_w),
        .attr_ready_o(attr_ready_w),
        .attr_valid_i(attr_valid_w),
        .attr_bank_i(attr_bank_w),
        .attr_kind_i(attr_kind_w),
        .attr_tag_i(attr_tag_w),
        .attr_raw0_i(attr_raw0_w),
        .attr_raw1_i(attr_raw1_w),
        .attr_raw2_i(attr_raw2_w),
        .attr_vertex0_i(attr_vertex0_w),
        .attr_vertex1_i(attr_vertex1_w),
        .attr_vertex2_i(attr_vertex2_w),
        .attr_flat_i(attr_flat_w),
        .grad_valid_o(grad_valid_w),
        .grad_kind_o(grad_kind_w),
        .grad_tag_o(grad_tag_w),
        .grad_slot_o(grad_slot_w),
        .grad_x_o(grad_x_w),
        .grad_y_o(grad_y_w),
        .grad_exp_o(grad_exp_w),
        .tex_start_valid_o(tex_start_valid_w),
        .tex_start_tag_o(tex_start_tag_w),
        .tex_start_slot_o(tex_start_slot_w),
        .tex_start_o(tex_start_w),
        .fix_grad_valid_o(fix_grad_valid_w),
        .fix_grad_tag_o(fix_grad_tag_w),
        .fix_grad_slot_o(fix_grad_slot_w),
        .fix_grad_x_o(fix_grad_x_w),
        .fix_grad_y_o(fix_grad_y_w),
        .fix_start_valid_o(fix_start_valid_w),
        .fix_start_tag_o(fix_start_tag_w),
        .fix_start_slot_o(fix_start_slot_w),
        .fix_start_o(fix_start_w)
    );
    // Texture plane tags (6-11) are texture kind; the kind is implied by the tag.
    wire [2:0] unused_kind_w;
    assign unused_kind_w = grad_kind_w;

    // ---------------------------------------------------------------- shade
    wire req_valid_w;
    wire req_ready_w;
    wire [1:0] req_kind_w;
    wire req_unit_w;
    wire req_pair_w;
    wire req_normalized_w;
    wire [32:0] req_s_w;
    wire [32:0] req_t_w;
    wire [32:0] req_s1_w;
    wire [32:0] req_t1_w;
    wire [10:0] req_amount_s_w;
    wire [10:0] req_amount_t_w;
    wire [12:0] req_lod_w;
    wire [97:0] req_state0_w;
    wire [97:0] req_state1_w;
    wire pay_we_w;
    wire [319:0] pay_data_w;
    wire pay_pop_w;
    wire raster_busy_w;
    edrv32_gpu2_tile_shade u_shade (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(gpu_stop_i),
        .job_we_i(job_we_w),
        .job_wr_idx_i(job_wr_idx_w),
        .job_wr_data_i(job_wr_data_w),
        .job_commit_i(job_commit_w),
        .job_release_o(job_release_w),
        .grad_valid_i(grad_valid_w),
        .grad_tag_i(grad_tag_w),
        .grad_slot_i(grad_slot_w),
        .grad_x_i(grad_x_w),
        .grad_y_i(grad_y_w),
        .grad_exp_i(grad_exp_w),
        .tex_start_valid_i(tex_start_valid_w),
        .tex_start_tag_i(tex_start_tag_w),
        .tex_start_slot_i(tex_start_slot_w),
        .tex_start_i(tex_start_w),
        .fix_grad_valid_i(fix_grad_valid_w),
        .fix_grad_tag_i(fix_grad_tag_w),
        .fix_grad_slot_i(fix_grad_slot_w),
        .fix_grad_x_i(fix_grad_x_w),
        .fix_grad_y_i(fix_grad_y_w),
        .fix_start_valid_i(fix_start_valid_w),
        .fix_start_tag_i(fix_start_tag_w),
        .fix_start_slot_i(fix_start_slot_w),
        .fix_start_i(fix_start_w),
        .req_valid_o(req_valid_w),
        .req_ready_i(req_ready_w),
        .req_kind_o(req_kind_w),
        .req_unit_o(req_unit_w),
        .req_pair_o(req_pair_w),
        .req_normalized_o(req_normalized_w),
        .req_s_o(req_s_w),
        .req_t_o(req_t_w),
        .req_s1_o(req_s1_w),
        .req_t1_o(req_t1_w),
        .req_amount_s_o(req_amount_s_w),
        .req_amount_t_o(req_amount_t_w),
        .req_lod_o(req_lod_w),
        .req_state0_o(req_state0_w),
        .req_state1_o(req_state1_w),
        .pay_we_o(pay_we_w),
        .pay_data_o(pay_data_w),
        .pay_pop_i(pay_pop_w),
        .raster_busy_o(raster_busy_w)
    );

    // ---------------------------------------------------------------- texture
    wire res_valid_w;
    wire res_ready_w;
    wire [1:0] res_lanes_w;
    wire res_unit_w;
    wire [63:0] res_color_w;
    wire [2:0] perf_miss_w;
    wire tex_idle_w;
    edrv32_gpu2_tile_tex u_tex (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(gpu_stop_i),
        .req_valid_i(req_valid_w),
        .req_ready_o(req_ready_w),
        .req_kind_i(req_kind_w),
        .req_unit_i(req_unit_w),
        .req_pair_i(req_pair_w),
        .req_s0_i(req_s_w),
        .req_t0_i(req_t_w),
        .req_s1_i(req_s1_w),
        .req_t1_i(req_t1_w),
        .req_amount_s_i(req_amount_s_w),
        .req_amount_t_i(req_amount_t_w),
        .req_normalized_i(req_normalized_w),
        .req_lod_i(req_lod_w),
        .req_state0_i(req_state0_w),
        .req_state1_i(req_state1_w),
        .res_valid_o(res_valid_w),
        .res_ready_i(res_ready_w),
        .res_lanes_o(res_lanes_w),
        .res_unit_o(res_unit_w),
        .res_color_o(res_color_w),
        .ttex_arvalid_o(ttex_arvalid_o),
        .ttex_arready_i(ttex_arready_i),
        .ttex_araddr_o(ttex_araddr_o),
        .ttex_arlen_o(ttex_arlen_o),
        .ttex_rvalid_i(ttex_rvalid_i),
        .ttex_rready_o(ttex_rready_o),
        .ttex_rdata_i(ttex_rdata_i),
        .perf_miss_o(perf_miss_w),
        .idle_o(tex_idle_w)
    );
    // Payload entries identify triangle singles and rectangle pairs; results stay ordered.
    wire [2:0] unused_res_w;
    assign unused_res_w = {res_lanes_w, res_unit_w};

    // ---------------------------------------------------------------- output
    edrv32_gpu2_tile_output u_output (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .flush_i(gpu_stop_i),
        .pay_we_i(pay_we_w),
        .pay_data_i(pay_data_w),
        .pay_pop_o(pay_pop_w),
        .res_valid_i(res_valid_w),
        .res_ready_o(res_ready_w),
        .res_color_i(res_color_w),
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
        .frag_coverage_o(frag_coverage_o)
    );

    // ---------------------------------------------------------------- quiet and events
    reg quiet_r;
    reg [19:0] perf_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            quiet_r <= 1'b1;
            perf_r <= 20'd0;
        end else begin
            quiet_r <= fetch_quiet_w && tex_idle_w;
            // 4.7: PERF5 texture line misses, PERF9 setup, PERF10 raster, PERF11 texture
            // busy cycles, PERF14 vertex record reads.
            perf_r <= {3'b0, vram_wr_en_w && vram_wr_beat_w == 2'd0,
                        3'b0, !tex_idle_w,
                        3'b0, raster_busy_w,
                        3'b0, setup_busy_w != 2'b00,
                        1'b0, perf_miss_w};
        end
    end
    assign tile_quiet_o = quiet_r;
    assign perf_tile_o = perf_r;
endmodule
