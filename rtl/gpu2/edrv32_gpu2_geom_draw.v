// File: edrv32_gpu2_geom_draw.v
// Spec: gpu-v2-spec 2.2-2.5/5/6, geometry draw and deterministic record allocation.
// Description: Assemble before FIFO lookup; retain all outputs, clip, project, cull and bin.
// Clock domain: clk_gpu. Attribute-use scan precedes execution, avoiding DMA-dependent scheduling.
module edrv32_gpu2_geom_draw (
    input wire clk_i,
    input wire rst_n_i,
    input wire cfg_valid_i,
    input wire [1:0] cfg_beat_i,
    input wire [255:0] cfg_data_i,
    input wire [31:0] cfg_pixel_i,
    output reg cfg_done_o,
    input wire program_write_i,
    input wire [9:0] program_addr_i,
    input wire [175:0] program_data_i,
    input wire constant_write_i,
    input wire [6:0] constant_addr_i,
    input wire [127:0] constant_data_i,
    input wire frame_valid_i,
    input wire [11:0] frame_width_i,
    input wire [11:0] frame_height_i,
    input wire [4:0] frame_columns_i,
    input wire [31:0] frame_vertex_i,
    input wire [31:0] frame_clip_i,

    input wire draw_valid_i,
    output wire draw_ready_o,
    input wire [2:0] draw_kind_i,
    input wire draw_indexed_i,
    input wire [31:0] draw_index_base_i,
    input wire [31:0] draw_first_i,
    input wire [31:0] draw_count_i,
    output reg done_o,
    output wire idle_o,

    output wire bin_valid_o,
    input wire bin_ready_i,
    output wire [7:0] bin_tile_o,
    output wire [95:0] bin_item_o,
    output wire [31:0] bin_pixel_o,
    input wire bin_done_i,

    output wire grd_arvalid_o,
    input wire grd_arready_i,
    output wire [31:0] grd_araddr_o,
    output wire [3:0] grd_arlen_o,
    input wire grd_rvalid_i,
    output wire grd_rready_o,
    input wire [255:0] grd_rdata_i,
    input wire [1:0] grd_rresp_i,
    input wire grd_rlast_i,
    output wire gwr_awvalid_o,
    input wire gwr_awready_i,
    output wire [31:0] gwr_awaddr_o,
    output wire [3:0] gwr_awlen_o,
    output wire gwr_wvalid_o,
    input wire gwr_wready_i,
    output wire [255:0] gwr_wdata_o,
    output wire [31:0] gwr_wstrb_o,
    output wire gwr_wlast_o,
    input wire gwr_bvalid_i,
    output wire gwr_bready_o,
    input wire [1:0] gwr_bresp_i,
    output wire write_active_o,

    input wire gpu_stop_i,
    output wire quiet_o,
    output reg [19:0] perf_o
);
    localparam G_IDLE = 4'd0;
    localparam G_CFG_ADD = 4'd1;
    localparam G_CFG_ADD_WAIT = 4'd2;
    localparam G_CFG_MUL = 4'd3;
    localparam G_CFG_MUL_WAIT = 4'd4;
    localparam G_SCAN_ADDR = 4'd5;
    localparam G_SCAN_CAPTURE = 4'd6;
    localparam G_RUN = 4'd7;
    localparam G_START = 4'd8;
    localparam G_SCAN_DECODE = 4'd9;
    localparam B_WAIT = 6'd0;
    localparam B_QREAD = 6'd1;
    localparam B_QWAIT = 6'd2;
    localparam B_META = 6'd3;
    localparam B_WAIT_ORIGINAL = 6'd4;
    localparam B_SLOW_START = 6'd5;
    localparam B_SLOW_WAIT = 6'd6;
    localparam B_QNEXT = 6'd7;
    localparam B_WAIT_DONE = 6'd8;
    localparam B_QCLASS = 6'd10;
    localparam B_META_DECIDE = 6'd11;
    localparam S_COPY_READ = 6'd34;
    localparam S_COPY_WRITE = 6'd35;
    localparam S_CLIP_START = 6'd36;
    localparam S_CLIP_WAIT = 6'd37;
    localparam S_FINAL_META_READ = 6'd38;
    localparam S_FINAL_NEXT = 6'd41;
    localparam S_TRI_META_READ = 6'd42;
    localparam S_AREA = 6'd44;
    localparam S_AREA_WAIT = 6'd45;
    localparam S_BBOX = 6'd46;
    localparam S_BBOX_WAIT = 6'd47;
    localparam S_BIN_ROW = 6'd48;
    localparam S_BIN = 6'd49;
    localparam S_BIN_WAIT = 6'd50;
    localparam S_TRI_NEXT = 6'd51;
    reg [3:0] state_r;
    reg [5:0] backend_state_r;
    reg [31:0] geometry_r [0:31];
    reg [31:0] pixel_r;
    reg [11:0] width_r;
    reg [11:0] height_r;
    reg [4:0] columns_r;
    reg [31:0] vertex_address_r;
    reg [31:0] clip_address_r;
    reg [95:0] scale_r;
    reg [95:0] offset_r;
    reg [127:0] depth_temporary_r;
    reg [9:0] scan_pc_r;
    // Terminate PROGRAM RAM at eight data FF before mask decode and front start.
    reg [4:0] scan_opcode_r;
    reg [2:0] scan_index_r;
    reg [5:0] used_attributes_r;
    reg [6:0] output_mask_r;
    reg [2:0] kind_r;
    reg indexed_r;
    reg [31:0] first_r;
    reg [31:0] count_r;
    reg [31:0] index_base_r;
    reg [1:0] front_pointer_r;
    reg front_bank_r;
    reg [1:0] vertex_pointer_r;
    reg [1:0] backend_pointer_r;
    reg vertex_running_r;
    reg backend_running_r;
    reg original_done_r;
    reg [4:0] original_committed_r;
    reg [5:0] primitive_r;
    reg [1:0] size_r;
    reg [1:0] provoking_r;
    reg [5:0] slot0_r;
    reg [5:0] slot1_r;
    reg [5:0] slot2_r;
    reg [2:0] metadata_ready_r;
    reg [2:0] saved_r;
    reg [1:0] emit_vertex_r;
    reg all_inside_r;
    reg [2:0] field_r;
    reg [127:0] copy_data_r;
    reg [127:0] provoking_color_r;
    reg [127:0] provoking_back_r;
    reg clip_running_r;
    reg clipped_r;
    reg [3:0] final_count_r;
    reg final_bank_r;
    reg [3:0] final_vertex_r;
    reg [3:0] fan_r;
    reg [31:0] triangle_address_r [0:2];
    reg [31:0] triangle_x_r [0:2];
    reg [31:0] triangle_y_r [0:2];
    reg [4:0] tile_x_r;
    reg [4:0] tile_y_r;
    reg [4:0] tile_x0_r;
    reg [4:0] tile_y0_r;
    reg [4:0] tile_x1_r;
    reg [4:0] tile_y1_r;
    reg [7:0] row_base_r;
    reg [4:0] row_count_r;
    wire unit_rst_n_w;
    wire draw_start_w;
    wire frame_start_w;
    wire front_start_w;
    wire [2:0] batch_live_w;
    wire [2:0] batch_sealed_w;
    wire [2:0] batch_complete_w;
    wire [53:0] batch_words_w;
    wire [1:0] attribute_busy_w;
    reg [17:0] vertex_batch_w;
    reg [17:0] backend_batch_w;
    reg [5:0] vertex_batch_r;
    reg [17:0] backend_batch_r;
    wire [1:0] vertex_capture_pointer_w;
    wire [1:0] backend_capture_pointer_w;
    wire front_allocate_ready_w;
    wire front_allocate_valid_w;
    wire front_allocate_w;
    wire front_seal_valid_w;
    wire [1:0] front_seal_batch_w;
    wire [4:0] front_seal_vertices_w;
    wire [5:0] front_seal_primitives_w;
    wire [5:0] front_seal_first_slot_w;
    wire front_seal_bank_w;
    wire front_early_seal_w;
    wire front_finished_w;
    wire front_quiet_w;
    wire front_miss_w;
    wire front_seal_w;
    wire [2:0] release_w;
    wire saved_consumed_w;
    wire front_write_valid_w;
    wire front_write_ready_w;
    wire [8:0] front_write_addr_w;
    wire [127:0] front_write_data_w;
    wire front_read_valid_w;
    wire front_read_ready_w;
    wire [8:0] front_read_addr_w;
    wire front_map_write_w;
    wire [4:0] front_map_address_w;
    wire [5:0] front_map_slot_w;
    wire front_save_read_valid_w;
    wire front_save_read_ready_w;
    wire [5:0] front_save_slot_w;
    wire [2:0] front_save_field_w;
    wire front_save_write_valid_w;
    wire front_save_write_ready_w;
    wire front_save_vertex_w;
    wire [127:0] front_save_data_w;
    wire [191:0] attribute_bases_w;
    wire [47:0] attribute_strides_w;
    wire [17:0] attribute_components_w;
    wire vertex_start_valid_w;
    wire vertex_start_ready_w;
    wire vertex_launch_w;
    wire vertex_done_w;
    wire vertex_retire_w;
    wire vertex_skip_w;
    wire vertex_active_w;
    wire [3:0] vertex_attr_context_w;
    wire [3:0] attribute_context_w;
    wire [2:0] vertex_attr_index_w;
    wire vertex_attr_request_w;
    wire vertex_attr_hold_w;
    wire vertex_store_valid_w;
    wire [3:0] vertex_store_context_w;
    wire [2:0] vertex_store_index_w;
    wire [127:0] vertex_store_data_w;
    wire [15:0] map_data_w;
    wire [5:0] vertex_store_slot_w;
    wire vertex_store_w;
    wire [63:0] scan_data_w;
    wire vertex_math_valid_w;
    wire vertex_math_ready_w;
    wire vertex_math_capacity_w;
    wire vertex_math_native_w;
    wire vertex_native_selected_w;
    wire vertex_sfu_selected_w;
    wire vertex_math_grant_w;
    wire [4:0] vertex_math_op_w;
    wire vertex_math_sfu_w;
    wire [127:0] vertex_math_a_w;
    wire [127:0] vertex_math_b_w;
    wire [127:0] vertex_math_c_w;
    wire [13:0] vertex_math_tag_w;
    wire vertex_response_valid_w;
    wire [127:0] vertex_response_data_w;
    wire [13:0] vertex_response_tag_w;
    reg math_request_valid_w;
    reg [4:0] math_request_op_w;
    reg [4:0] math_native_op_w;
    wire math_native_valid_w;
    reg [13:0] math_native_tag_w;
    reg math_native_owner_w;
    reg [1:0] math_sfu_op_w;
    wire math_sfu_valid_w;
    reg [13:0] math_sfu_tag_w;
    reg math_sfu_owner_w;
    reg [31:0] math_sfu_data_w;
    reg [127:0] math_request_a_w;
    reg [127:0] math_request_b_w;
    reg [127:0] math_request_c_w;
    reg [13:0] math_request_tag_w;
    reg math_owner_w;
    wire math_ready_w;
    wire math_phase_ready_w;
    wire math_vector_ready_w;
    wire background_vec_valid_w;
    wire [127:0] background_vec_data_w;
    wire [13:0] background_vec_tag_w;
    wire background_rcp_valid_w;
    wire [31:0] background_rcp_data_w;
    wire [13:0] background_rcp_tag_w;
    wire slow_math_valid_w;
    wire [127:0] slow_math_data_w;
    wire post_start_w;
    wire post_original_start_w;
    wire post_ready_w;
    wire post_done_w;
    wire post_active_w;
    wire post_source_clip_w;
    wire post_read_valid_w;
    wire post_read_ready_w;
    wire [8:0] post_read_addr_w;
    wire post_stage_write_w;
    wire [8:0] post_stage_addr_w;
    wire [127:0] post_stage_data_w;
    wire post_raw_valid_w;
    wire post_raw_ready_w;
    wire post_raw_return_ready_w;
    wire [5:0] post_raw_slot_w;
    wire [2:0] post_raw_field_w;
    wire [127:0] post_raw_data_w;
    (* keep = "true" *) reg [127:0] clip_post_data_w;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] post_source_clip_mask_r;
    wire post_math_valid_w;
    wire post_math_ready_w;
    wire [4:0] post_math_op_w;
    wire [127:0] post_math_a_w;
    wire [127:0] post_math_b_w;
    wire [127:0] post_math_c_w;
    wire [13:0] post_math_tag_w;
    wire post_rcp_request_valid_w;
    wire post_rcp_request_ready_w;
    wire [31:0] post_rcp_request_data_w;
    wire [13:0] post_rcp_request_tag_w;
    wire post_rcp_request_grant_w;
    wire post_vector_grant_w;
    wire clip_math_capacity_w;
    wire post_record_valid_w;
    wire post_record_ready_w;
    wire [31:0] post_record_address_w;
    wire [255:0] post_record_data_w;
    wire post_record_last_w;
    wire post_metadata_valid_w;
    wire post_metadata_ready_w;
    wire [5:0] post_metadata_slot_w;
    wire [127:0] post_metadata_data_w;
    wire post_committed_w;
    wire post_allocated_w;
    wire record_done_w;
    wire write_quiet_w;
    wire stage_read_enable_w;
    reg [8:0] stage_read_addr_w;
    wire [127:0] stage_data_w;
    wire stage_write_w;
    wire [8:0] stage_write_addr_w;
    wire [127:0] stage_write_data_w;
    wire backend_queue_read_w;
    wire backend_queue_grant_w;
    wire [8:0] backend_queue_addr_w;
    wire backend_retire_w;
    wire [5:0] primitive_slot_w;
    wire primitive_saved_w;
    wire [5:0] primitive_delta_w;
    wire primitive_metadata_ready_w;
    wire backend_cache_request_w;
    wire backend_cache_grant_w;
    wire backend_read_w;
    reg [8:0] cache_read_addr_w;
    wire [127:0] cache_data_w;
    wire [127:0] cache_effective_w;
    wire cache_write_w;
    reg [8:0] cache_write_addr_w;
    reg [127:0] cache_write_data_w;
    wire cache_post_write_w;
    reg cache_read_phase_r;
    reg [1:0] cache_read_owner_r;
    reg [1:0] cache_read_client_w;
    wire cache_read_request_w;
    wire cache_backend_request_w;
    wire cache_front_request_w;
    wire cache_read_accept_w;
    wire cache_read_consumed_w;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] cache_read_mask_r;
    wire [127:0] primitive_metadata_w;
    wire [127:0] copy_source_w;
    wire clip_host_available_w;
    reg clip_host_write_w;
    reg [7:0] clip_host_write_addr_w;
    reg [127:0] clip_host_write_data_w;
    reg [7:0] clip_host_read_addr_w;
    wire [127:0] clip_host_data_w;
    wire clip_host_write_done_w;
    wire clip_host_read_accept_w;
    wire clip_host_read_valid_w;
    wire clip_host_read_ready_w;
    wire clip_host_read_request_w;
    wire clip_backend_read_request_w;
    wire clip_post_read_request_w;
    wire clip_backend_read_valid_w;
    reg clip_read_busy_r;
    reg clip_read_post_r;
    reg [2:0] clip_read_field_r;
    wire clip_read_post_w;
    reg clip_write_busy_r;
    reg [1:0] clip_write_owner_r;
    wire [1:0] clip_write_owner_w;
    wire clip_write_request_w;
    wire clip_ready_w;
    wire clip_done_w;
    wire [3:0] clip_count_w;
    wire clip_bank_w;
    wire clip_clipped_w;
    wire clip_math_valid_w;
    wire clip_math_ready_w;
    wire [4:0] clip_math_op_w;
    wire [127:0] clip_math_a_w;
    wire [127:0] clip_math_b_w;
    wire [3:0] fan_index_w;
    wire area_ready_w;
    wire area_valid_w;
    wire signed [36:0] area_value_w;
    wire area_discard_w;
    wire bbox_ready_w;
    wire bbox_valid_w;
    wire bbox_empty_w;
    wire [4:0] bbox_x0_w;
    wire [4:0] bbox_y0_w;
    wire [4:0] bbox_x1_w;
    wire [4:0] bbox_y1_w;
    wire [15:0] viewport_width_w;
    wire [15:0] viewport_height_w;
    wire signed [21:0] viewport_offset_x_w;
    wire signed [21:0] viewport_offset_y_w;
    wire [23:0] viewport_magnitude_x_w;
    wire [23:0] viewport_magnitude_y_w;
    wire [31:0] viewport_scale_x_fp_w;
    wire [31:0] viewport_scale_y_fp_w;
    wire [31:0] viewport_offset_x_fp_w;
    wire [31:0] viewport_offset_y_fp_w;
    assign unit_rst_n_w = rst_n_i && !gpu_stop_i;
    assign idle_o = state_r == G_IDLE;
    assign draw_ready_o = state_r == G_IDLE && !gpu_stop_i;
    assign draw_start_w = draw_valid_i && draw_ready_o;
    assign frame_start_w = frame_valid_i && !gpu_stop_i;
    assign front_start_w = state_r == G_START;
    always @(*) begin
        vertex_batch_w = batch_words_w[0 +: 18];
        case (vertex_capture_pointer_w)
            2'd0: vertex_batch_w = batch_words_w[0 +: 18];
            2'd1: vertex_batch_w = batch_words_w[18 +: 18];
            2'd2: vertex_batch_w = batch_words_w[36 +: 18];
            default: vertex_batch_w = batch_words_w[0 +: 18];
        endcase
    end
    always @(*) begin
        backend_batch_w = batch_words_w[0 +: 18];
        case (backend_capture_pointer_w)
            2'd0: backend_batch_w = batch_words_w[0 +: 18];
            2'd1: backend_batch_w = batch_words_w[18 +: 18];
            2'd2: backend_batch_w = batch_words_w[36 +: 18];
            default: backend_batch_w = batch_words_w[0 +: 18];
        endcase
    end
    assign front_allocate_valid_w = state_r == G_RUN && !batch_live_w[front_pointer_r]
        && !attribute_busy_w[front_bank_r] && !gpu_stop_i;
    assign front_allocate_w = front_allocate_valid_w && front_allocate_ready_w;
    assign front_seal_w = front_seal_valid_w && state_r == G_RUN;
    assign vertex_capture_pointer_w = vertex_retire_w
        ? (vertex_pointer_r == 2'd2 ? 2'd0 : vertex_pointer_r + 2'd1) : vertex_pointer_r;
    assign backend_capture_pointer_w = backend_retire_w
        ? (backend_pointer_r == 2'd2 ? 2'd0 : backend_pointer_r + 2'd1) : backend_pointer_r;
    assign vertex_skip_w = state_r == G_RUN && batch_sealed_w[vertex_pointer_r]
        && !batch_complete_w[vertex_pointer_r] && !vertex_running_r && vertex_batch_r[4:0] == 0;
    assign vertex_start_valid_w = state_r == G_RUN && batch_sealed_w[vertex_pointer_r]
        && !batch_complete_w[vertex_pointer_r] && !vertex_running_r && vertex_batch_r[4:0] != 0;
    assign vertex_launch_w = vertex_start_valid_w && vertex_start_ready_w;
    assign vertex_retire_w = vertex_skip_w || (vertex_running_r && vertex_done_w);
    assign attribute_context_w = {1'b0, vertex_attr_context_w} < vertex_batch_r[4:0]
        ? vertex_attr_context_w : 4'd0;
    assign vertex_store_w = vertex_store_valid_w
        && {1'b0, vertex_store_context_w} < vertex_batch_r[4:0];
    assign vertex_store_slot_w = map_data_w[5:0];
    assign post_original_start_w = state_r == G_RUN && batch_complete_w[backend_pointer_r]
        && batch_live_w[backend_pointer_r] && !backend_running_r;
    assign post_start_w = post_original_start_w || backend_state_r == B_SLOW_START;
    assign backend_retire_w = backend_running_r && backend_state_r == B_WAIT_DONE
        && original_done_r && !post_active_w;
    assign release_w = {backend_retire_w && backend_pointer_r == 2'd2,
        backend_retire_w && backend_pointer_r == 2'd1,
        backend_retire_w && backend_pointer_r == 2'd0};
    assign saved_consumed_w = backend_state_r == B_QNEXT && saved_r != 0;
    assign quiet_o = front_quiet_w && write_quiet_w;
    // Queue capture stores distance within the FIFO batch. Classification then
    // ends at three ready FF; no subtract/compare chain reaches cache arbitration.
    assign primitive_delta_w = emit_vertex_r == 0 ? slot0_r
        : emit_vertex_r == 1 ? slot1_r : slot2_r;
    assign primitive_slot_w = backend_batch_r[17:12] + primitive_delta_w;
    assign primitive_saved_w = saved_r[emit_vertex_r];
    assign primitive_metadata_ready_w = metadata_ready_r[emit_vertex_r];
    assign backend_queue_read_w = backend_state_r == B_QREAD;
    assign backend_queue_addr_w = 9'h130 + {2'b0, backend_pointer_r, primitive_r[4:0]};
    assign backend_cache_request_w = (backend_state_r == B_META
        && primitive_metadata_ready_w && !primitive_saved_w)
        || (backend_state_r == S_COPY_READ && !primitive_saved_w);
    assign backend_cache_grant_w = cache_read_phase_r && cache_read_owner_r == 2'd2;
    assign backend_read_w = backend_state_r == B_META
        ? primitive_metadata_ready_w
            && (primitive_saved_w ? clip_backend_read_valid_w : backend_cache_grant_w)
        : backend_state_r == S_COPY_READ
            && (primitive_saved_w ? clip_backend_read_valid_w : backend_cache_grant_w);
    assign primitive_metadata_w = primitive_saved_w ? clip_host_data_w : cache_effective_w;
    assign copy_source_w = primitive_saved_w ? clip_host_data_w : cache_effective_w;
    assign clip_host_available_w = !clip_running_r;
    assign clip_backend_read_request_w = (backend_state_r == B_META
            && primitive_metadata_ready_w && primitive_saved_w)
        || (backend_state_r == S_COPY_READ && primitive_saved_w)
        || backend_state_r == S_FINAL_META_READ || backend_state_r == S_TRI_META_READ;
    assign clip_post_read_request_w = post_raw_valid_w && post_source_clip_w;
    assign clip_read_post_w = clip_post_read_request_w;
    assign clip_host_read_request_w = clip_host_available_w && !clip_read_busy_r
        && (clip_backend_read_request_w || clip_post_read_request_w);
    assign clip_host_read_ready_w = clip_read_post_r ? post_raw_return_ready_w : 1'b1;
    assign clip_backend_read_valid_w = clip_host_read_valid_w && !clip_read_post_r;
    assign clip_write_owner_w = clip_write_busy_r ? clip_write_owner_r
        : backend_state_r == S_COPY_WRITE ? 2'd1
        : post_metadata_valid_w && post_source_clip_w ? 2'd2 : 2'd0;
    assign clip_write_request_w = backend_state_r == S_COPY_WRITE
        || (post_metadata_valid_w && post_source_clip_w) || front_save_write_valid_w;
    always @(posedge clk_i or negedge unit_rst_n_w) begin
        if (!unit_rst_n_w) begin
            clip_read_busy_r <= 1'b0;
            clip_write_busy_r <= 1'b0;
        end else begin
            if (clip_host_read_accept_w) clip_read_busy_r <= 1'b1;
            if (clip_host_read_valid_w && clip_host_read_ready_w) clip_read_busy_r <= 1'b0;
            if (clip_host_write_w && !clip_write_busy_r) clip_write_busy_r <= 1'b1;
            if (clip_host_write_done_w) clip_write_busy_r <= 1'b0;
        end
    end
    always @(posedge clk_i) begin
        if (clip_host_read_accept_w) begin
            clip_read_post_r <= clip_read_post_w;
            clip_read_field_r <= clip_host_read_addr_w[2:0];
        end
        if (clip_host_write_w && !clip_write_busy_r) clip_write_owner_r <= clip_write_owner_w;
    end
    assign fan_index_w = emit_vertex_r == 0 ? 4'd0
        : size_r == 3 ? fan_r + {2'b0, emit_vertex_r} - 4'd1 : {2'b0, emit_vertex_r};
    assign post_raw_ready_w = post_source_clip_w ? clip_host_read_valid_w && clip_read_post_r
        : cache_read_phase_r && cache_read_owner_r == 2'd1;
    assign front_save_read_ready_w = cache_read_phase_r && cache_read_owner_r == 2'd0;
    assign cache_backend_request_w = backend_cache_request_w
        && !(cache_read_phase_r && cache_read_owner_r == 2'd2);
    assign cache_front_request_w = front_save_read_valid_w
        && !(cache_read_phase_r && cache_read_owner_r == 2'd0);
    assign cache_read_request_w = cache_backend_request_w || cache_front_request_w
        || (post_raw_valid_w && !post_source_clip_w);
    assign cache_read_accept_w = (!cache_read_phase_r || cache_read_consumed_w)
        && cache_read_request_w;
    assign cache_read_consumed_w = cache_read_owner_r == 2'd2 ? backend_cache_request_w
        : cache_read_owner_r == 2'd1 ? post_raw_return_ready_w
        : front_save_read_valid_w;
    assign front_save_write_ready_w = clip_host_write_done_w && clip_write_owner_r == 0;
    assign cache_post_write_w = post_metadata_valid_w && !post_source_clip_w && !vertex_store_w;
    assign cache_write_w = !gpu_stop_i && (vertex_store_w || cache_post_write_w);
    assign post_metadata_ready_w = !gpu_stop_i && (post_source_clip_w
        ? clip_host_write_done_w && clip_write_owner_r == 2 : !vertex_store_w);
    assign stage_write_w = !gpu_stop_i && (post_stage_write_w || front_write_valid_w);
    assign stage_write_addr_w = post_stage_write_w ? post_stage_addr_w : front_write_addr_w;
    assign stage_write_data_w = post_stage_write_w ? post_stage_data_w : front_write_data_w;
    assign front_write_ready_w = !post_stage_write_w && state_r == G_RUN && !gpu_stop_i;
    assign backend_queue_grant_w = backend_queue_read_w && !vertex_attr_request_w
        && !vertex_attr_hold_w && !gpu_stop_i;
    assign post_read_ready_w = !vertex_attr_request_w && !vertex_attr_hold_w
        && !backend_queue_read_w && !gpu_stop_i;
    assign front_read_ready_w = !vertex_attr_request_w && !vertex_attr_hold_w
        && !backend_queue_read_w && !post_read_valid_w && !gpu_stop_i;
    assign stage_read_enable_w = !gpu_stop_i && (vertex_attr_request_w
        || (!vertex_attr_hold_w
            && (backend_queue_read_w || post_read_valid_w || front_read_valid_w)));
    assign slow_math_valid_w = (background_vec_valid_w && background_vec_tag_w[13])
        || (background_rcp_valid_w && background_rcp_tag_w[13]);
    assign slow_math_data_w = background_vec_valid_w && background_vec_tag_w[13]
        ? background_vec_data_w : {4{background_rcp_data_w}};
    assign vertex_math_native_w = vertex_math_op_w == 2 || vertex_math_op_w == 3
        || vertex_math_op_w == 4 || vertex_math_op_w == 8 || vertex_math_op_w == 9;
    assign vertex_native_selected_w = vertex_math_valid_w && vertex_math_native_w;
    assign vertex_sfu_selected_w = vertex_math_valid_w && vertex_math_sfu_w;
    assign vertex_math_capacity_w = vertex_math_sfu_w ? math_phase_ready_w
        : vertex_math_native_w ? math_vector_ready_w : 1'b1;
    assign vertex_math_ready_w = vertex_math_capacity_w;
    assign vertex_math_grant_w = vertex_math_valid_w && vertex_math_capacity_w;
    assign post_rcp_request_ready_w = math_phase_ready_w && !vertex_sfu_selected_w
        && state_r == G_RUN;
    assign post_rcp_request_grant_w = post_rcp_request_valid_w && post_rcp_request_ready_w;
    assign post_math_ready_w = math_vector_ready_w && !vertex_native_selected_w && state_r == G_RUN;
    assign post_vector_grant_w = post_math_valid_w && post_math_ready_w;
    assign clip_math_capacity_w = clip_math_op_w >= 10 && clip_math_op_w <= 13
        ? math_phase_ready_w : math_vector_ready_w;
    assign clip_math_ready_w = clip_math_capacity_w && state_r == G_RUN
        && (clip_math_op_w >= 10 && clip_math_op_w <= 13
            ? !vertex_sfu_selected_w && !post_rcp_request_valid_w
            : !vertex_native_selected_w && !post_math_valid_w);
    assign math_native_valid_w = state_r == G_CFG_ADD || state_r == G_CFG_MUL
        || (state_r == G_RUN && (vertex_native_selected_w || post_math_valid_w
            || (clip_math_valid_w && !(clip_math_op_w >= 10 && clip_math_op_w <= 13))));
    assign math_sfu_valid_w = state_r == G_RUN && (vertex_sfu_selected_w
        || post_rcp_request_valid_w || (clip_math_valid_w && clip_math_op_w >= 10
            && clip_math_op_w <= 13));
    assign bin_valid_o = backend_state_r == S_BIN && !gpu_stop_i;
    assign bin_tile_o = row_base_r + {3'b0, tile_x_r};
    assign bin_pixel_o = pixel_r;
    assign bin_item_o = {
        5'b0, size_r == 3 ? triangle_address_r[2][31:5] : 27'b0,
        5'b0, size_r != 1 ? triangle_address_r[1][31:5] : 27'b0,
        size_r == 3 ? (clipped_r ? 2'd2 : provoking_r) : 2'd0,
        size_r == 3 ? 3'd0 : size_r == 2 ? 3'd1 : 3'd2,
        triangle_address_r[0][31:5]};
    always @(*) begin
        stage_read_addr_w = front_read_addr_w;
        if (post_read_valid_w) stage_read_addr_w = post_read_addr_w;
        if (backend_queue_read_w) stage_read_addr_w = backend_queue_addr_w;
        if (vertex_attr_request_w)
            stage_read_addr_w = {1'b0, vertex_batch_r[5],
                attribute_context_w, vertex_attr_index_w};
        cache_read_addr_w = {front_save_slot_w, front_save_field_w};
        cache_read_client_w = 2'd0;
        if (post_raw_valid_w && !post_source_clip_w) begin
            cache_read_addr_w = {post_raw_slot_w, post_raw_field_w};
            cache_read_client_w = 2'd1;
        end
        if (cache_backend_request_w) begin
            cache_read_addr_w = {primitive_slot_w, backend_state_r == B_META ? 3'd7 : field_r};
            cache_read_client_w = 2'd2;
        end
        cache_write_addr_w = {post_metadata_slot_w, 3'd7};
        cache_write_data_w = post_metadata_data_w;
        if (vertex_store_w) begin
            cache_write_addr_w = {vertex_store_slot_w, vertex_store_index_w};
            cache_write_data_w = vertex_store_data_w;
        end
        clip_host_read_addr_w = {final_bank_r, final_vertex_r, 3'd7};
        if (backend_state_r == S_TRI_META_READ)
            clip_host_read_addr_w = {final_bank_r, fan_index_w, 3'd7};
        if ((backend_state_r == B_META || backend_state_r == S_COPY_READ) && primitive_saved_w)
            clip_host_read_addr_w = {1'b1, 3'b111, emit_vertex_r[0],
                backend_state_r == B_META ? 3'd7 : field_r};
        if (post_raw_valid_w && post_source_clip_w)
            clip_host_read_addr_w = {final_bank_r, final_vertex_r, post_raw_field_w};
        clip_host_write_w = clip_host_available_w
            && backend_state_r != S_CLIP_START && clip_write_request_w;
        clip_host_write_addr_w = {1'b1, 3'b111, front_save_vertex_w, front_save_field_w};
        clip_host_write_data_w = front_save_data_w;
        if (clip_write_owner_w == 1) begin
            clip_host_write_addr_w = {1'b0, 2'b0, emit_vertex_r, field_r};
            clip_host_write_data_w = copy_data_r;
        end
        if (clip_write_owner_w == 2) begin
            clip_host_write_addr_w = {final_bank_r, final_vertex_r, 3'd7};
            clip_host_write_data_w = post_metadata_data_w;
        end
        clip_post_data_w = clip_host_data_w;
        if (geometry_r[12][11] && clipped_r) begin
            if (clip_read_field_r == 1) clip_post_data_w = provoking_color_r;
            if (clip_read_field_r == 2) clip_post_data_w = provoking_back_r;
        end
        math_request_valid_w = clip_math_valid_w && clip_math_ready_w;
        math_request_op_w = clip_math_op_w;
        math_request_tag_w = 14'h2000;
        math_owner_w = 1'b1;
        if (post_vector_grant_w) begin
            math_request_valid_w = 1'b1;
            math_request_op_w = post_math_op_w;
            math_request_tag_w = post_math_tag_w;
        end
        if (post_rcp_request_grant_w) begin
            math_request_valid_w = 1'b1;
            math_request_op_w = 5'd10;
            math_request_tag_w = post_rcp_request_tag_w;
        end
        if (vertex_math_grant_w) begin
            math_request_valid_w = 1'b1;
            math_request_op_w = vertex_math_op_w;
            math_request_tag_w = vertex_math_tag_w;
            math_owner_w = 1'b0;
        end
        if (state_r == G_CFG_ADD) begin
            math_request_valid_w = 1'b1;
            math_request_op_w = 5'd2;
        end
        if (state_r == G_CFG_MUL) begin
            math_request_valid_w = 1'b1;
            math_request_op_w = 5'd3;
        end
        math_native_op_w = clip_math_op_w;
        math_native_tag_w = 14'h2000;
        math_native_owner_w = 1'b1;
        math_request_a_w = clip_math_a_w;
        math_request_b_w = clip_math_b_w;
        math_request_c_w = 128'b0;
        if (post_math_valid_w) begin
            math_native_op_w = post_math_op_w;
            math_native_tag_w = post_math_tag_w;
            math_request_a_w = post_math_a_w;
            math_request_b_w = post_math_b_w;
            math_request_c_w = post_math_c_w;
        end
        if (vertex_native_selected_w) begin
            math_native_op_w = vertex_math_op_w;
            math_native_tag_w = vertex_math_tag_w;
            math_native_owner_w = 1'b0;
            math_request_a_w = vertex_math_a_w;
            math_request_b_w = vertex_math_b_w;
            math_request_c_w = vertex_math_c_w;
        end
        math_sfu_op_w = clip_math_op_w[1:0] - 2'd2;
        math_sfu_tag_w = 14'h2000;
        math_sfu_owner_w = 1'b1;
        math_sfu_data_w = clip_math_b_w[31:0];
        if (post_rcp_request_valid_w) begin
            math_sfu_op_w = 2'd0;
            math_sfu_tag_w = post_rcp_request_tag_w;
            math_sfu_data_w = post_rcp_request_data_w;
        end
        if (vertex_sfu_selected_w) begin
            math_sfu_op_w = vertex_math_op_w[1:0] - 2'd2;
            math_sfu_tag_w = vertex_math_tag_w;
            math_sfu_owner_w = 1'b0;
            math_sfu_data_w = vertex_math_b_w[31:0];
        end
        if (state_r == G_CFG_ADD) begin
            math_native_op_w = 5'd2;
            math_request_a_w = {64'b0, geometry_r[16], geometry_r[16]};
            math_request_b_w = {64'b0, geometry_r[15], geometry_r[15] ^ 32'h80000000};
        end
        if (state_r == G_CFG_MUL) begin
            math_native_op_w = 5'd3;
            math_request_a_w = depth_temporary_r;
            math_request_b_w = {4{32'h3f000000}};
        end
    end
    genvar batch;
    genvar bank;
    genvar attribute;
    genvar raw_region;
    generate
        for (raw_region = 0; raw_region < 8; raw_region = raw_region + 1) begin : g_raw_source
            // Flat-color selection stays on the clip FF side. Each regional
            // source-select copy drives sixteen data muxes, without an added edge.
            assign post_raw_data_w[raw_region*16 +: 16] = post_source_clip_mask_r[raw_region]
                ? clip_post_data_w[raw_region*16 +: 16] : cache_effective_w[raw_region*16 +: 16];
        end
    endgenerate
    always @(posedge clk_i) begin
        if (post_start_w && post_ready_w)
            post_source_clip_mask_r <= {8{backend_state_r == B_SLOW_START}};
    end
    generate
        for (batch = 0; batch < 3; batch = batch + 1) begin : g_batch
            localparam [1:0] INDEX = batch;
            reg live_r;
            reg sealed_r;
            reg complete_r;
            reg [17:0] descriptor_r;
            assign batch_live_w[batch] = live_r;
            assign batch_sealed_w[batch] = sealed_r;
            assign batch_complete_w[batch] = complete_r;
            assign batch_words_w[batch*18 +: 18] = descriptor_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    live_r <= 1'b0;
                    sealed_r <= 1'b0;
                    complete_r <= 1'b0;
                end else if (gpu_stop_i) begin
                    live_r <= 1'b0;
                    sealed_r <= 1'b0;
                    complete_r <= 1'b0;
                end else begin
                    if (front_allocate_w && front_pointer_r == INDEX) begin
                        live_r <= 1'b1;
                        sealed_r <= 1'b0;
                        complete_r <= 1'b0;
                    end
                    if (front_seal_w && front_seal_batch_w == INDEX) sealed_r <= 1'b1;
                    if (vertex_retire_w && vertex_pointer_r == INDEX) complete_r <= 1'b1;
                    if (backend_retire_w && backend_pointer_r == INDEX) begin
                        live_r <= 1'b0;
                        sealed_r <= 1'b0;
                        complete_r <= 1'b0;
                    end
                end
            end
            always @(posedge clk_i) begin
                if (front_seal_w && front_seal_batch_w == INDEX)
                    descriptor_r <= {front_seal_first_slot_w, front_seal_bank_w,
                        front_seal_primitives_w, front_seal_vertices_w};
            end
        end
        for (bank = 0; bank < 2; bank = bank + 1) begin : g_attribute_bank
            localparam [0:0] BANK = bank;
            reg busy_r;
            assign attribute_busy_w[bank] = busy_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) busy_r <= 1'b0;
                else if (gpu_stop_i) busy_r <= 1'b0;
                else begin
                    if (front_allocate_w && front_bank_r == BANK) busy_r <= 1'b1;
                    if (vertex_retire_w && vertex_batch_r[5] == BANK) busy_r <= 1'b0;
                end
            end
        end
        for (attribute = 0; attribute < 6; attribute = attribute + 1) begin : g_attribute
            assign attribute_bases_w[attribute*32 +: 32] = geometry_r[attribute*2];
            assign attribute_strides_w[attribute*8 +: 8] = geometry_r[attribute*2+1][7:0];
            assign attribute_components_w[attribute*3 +: 3] =
                {1'b0, geometry_r[attribute*2+1][9:8]} + 3'd1;
        end
    endgenerate
    edrv32_gpu2_geom_front u_front (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .gpu_stop_i(gpu_stop_i),
        .start_i(front_start_w),
        .kind_i(kind_r),
        .indexed_i(indexed_r),
        .first_i(first_r),
        .count_i(count_r),
        .index_base_i(index_base_r),
        .attribute_base_i(attribute_bases_w),
        .attribute_stride_i(attribute_strides_w),
        .attribute_components_i(attribute_components_w),
        .used_attributes_i(used_attributes_r),
        .allocate_ready_o(front_allocate_ready_w),
        .allocate_valid_i(front_allocate_valid_w),
        .allocate_batch_i(front_pointer_r),
        .allocate_bank_i(front_bank_r),
        .seal_valid_o(front_seal_valid_w),
        .seal_ready_i(state_r == G_RUN),
        .seal_batch_o(front_seal_batch_w),
        .seal_vertices_o(front_seal_vertices_w),
        .seal_primitives_o(front_seal_primitives_w),
        .seal_first_slot_o(front_seal_first_slot_w),
        .seal_bank_o(front_seal_bank_w),
        .early_seal_o(front_early_seal_w),
        .release_i(release_w),
        .saved_consumed_i(saved_consumed_w),
        .finished_o(front_finished_w),
        .quiet_o(front_quiet_w),
        .miss_o(front_miss_w),
        .stage_write_valid_o(front_write_valid_w),
        .stage_write_ready_i(front_write_ready_w),
        .stage_write_addr_o(front_write_addr_w),
        .stage_write_data_o(front_write_data_w),
        .stage_read_request_o(front_read_valid_w),
        .stage_read_grant_i(front_read_ready_w),
        .stage_read_addr_o(front_read_addr_w),
        .stage_read_data_i(stage_data_w),
        .map_write_o(front_map_write_w),
        .map_address_o(front_map_address_w),
        .map_slot_o(front_map_slot_w),
        .save_read_valid_o(front_save_read_valid_w),
        .save_read_ready_i(front_save_read_ready_w),
        .save_read_slot_o(front_save_slot_w),
        .save_field_o(front_save_field_w),
        .save_read_data_i(cache_effective_w),
        .save_write_valid_o(front_save_write_valid_w),
        .save_write_ready_i(front_save_write_ready_w),
        .save_vertex_o(front_save_vertex_w),
        .save_write_data_o(front_save_data_w),
        .grd_arvalid_o(grd_arvalid_o),
        .grd_arready_i(grd_arready_i),
        .grd_araddr_o(grd_araddr_o),
        .grd_arlen_o(grd_arlen_o),
        .grd_rvalid_i(grd_rvalid_i),
        .grd_rready_o(grd_rready_o),
        .grd_rdata_i(grd_rdata_i),
        .grd_rlast_i(grd_rlast_i)
    );
    edrv32_ram_gpu2_sfu_word16 u_slot_map (
        .clk_i(clk_i),
        .wr_en_i(front_map_write_w),
        .wr_addr_i(front_map_address_w),
        .wr_data_i({10'b0, front_map_slot_w}),
        .rd_addr_i({vertex_batch_r[5], vertex_store_context_w}),
        .rd_data_o(map_data_w)
    );
    wire [143:0] stage_full_w;
    genvar column;
    generate
        for (column = 0; column < 2; column = column + 1) begin : g_stage
            edrv32_ram_gpu2_sdp72 u_memory (
                .clk_i(clk_i),
                .wr_en_i(stage_write_w),
                .wr_addr_i(stage_write_addr_w),
                .wr_data_i({8'b0, stage_write_data_w[column*64 +: 64]}),
                .rd_en_i(stage_read_enable_w),
                .rd_addr_i(stage_read_addr_w),
                .rd_data_o(stage_full_w[column*72 +: 72])
            );
            assign stage_data_w[column*64 +: 64] = stage_full_w[column*72 +: 64];
        end
    endgenerate
    genvar cache_region;
    generate
        for (cache_region = 0; cache_region < 8; cache_region = cache_region+1)
            begin : g_cache_mask
            assign cache_effective_w[cache_region*16 +: 16] = cache_read_mask_r[cache_region]
                ? cache_data_w[cache_region*16 +: 16] : 16'b0;
        end
    endgenerate
    always @(posedge clk_i or negedge unit_rst_n_w) begin
        if (!unit_rst_n_w) cache_read_phase_r <= 1'b0;
        else begin
            if (cache_read_phase_r && cache_read_consumed_w) cache_read_phase_r <= 1'b0;
            if (cache_read_accept_w) cache_read_phase_r <= 1'b1;
        end
    end
    always @(posedge clk_i) begin
        if (cache_read_accept_w) begin
            cache_read_owner_r <= cache_read_client_w;
            cache_read_mask_r <= {8{cache_read_addr_w[2:0] == 7
                || output_mask_r[cache_read_addr_w[2:0]]}};
        end
    end
    edrv32_gpu2_geom_fields u_cache (
        .clk_i(clk_i),
        .wr_en_i(cache_write_w),
        .wr_addr_i(cache_write_addr_w),
        .wr_data_i(cache_write_data_w),
        .rd_addr_i(cache_read_addr_w),
        .rd_enable_i(cache_read_accept_w),
        .rd_data_o(cache_data_w)
    );
    edrv32_gpu2_geom_vertex u_vertex (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .program_write_i(program_write_i),
        .program_addr_i(program_addr_i),
        .program_data_i(program_data_i),
        .program_scan_enable_i(state_r == G_SCAN_ADDR),
        .program_scan_addr_i(scan_pc_r),
        .program_scan_data_o(scan_data_w),
        .constant_write_i(constant_write_i),
        .constant_addr_i(constant_addr_i),
        .constant_data_i(constant_data_i),
        .start_valid_i(vertex_start_valid_w),
        .start_ready_o(vertex_start_ready_w),
        .start_entry_i(geometry_r[12][9:0]),
        .phase_ready_i(math_phase_ready_w),
        .done_valid_o(vertex_done_w),
        .done_ready_i(1'b1),
        .attr_context_o(vertex_attr_context_w),
        .attr_index_o(vertex_attr_index_w),
        .attr_request_o(vertex_attr_request_w),
        .attr_hold_o(vertex_attr_hold_w),
        .attr_valid_i(1'b1),
        .attr_data_i(stage_data_w),
        .store_valid_o(vertex_store_valid_w),
        .store_context_o(vertex_store_context_w),
        .store_index_o(vertex_store_index_w),
        .store_data_o(vertex_store_data_w),
        .math_valid_o(vertex_math_valid_w),
        .math_ready_i(vertex_math_ready_w),
        .math_op_o(vertex_math_op_w),
        .math_sfu_o(vertex_math_sfu_w),
        .math_a_o(vertex_math_a_w),
        .math_b_o(vertex_math_b_w),
        .math_c_o(vertex_math_c_w),
        .math_tag_o(vertex_math_tag_w),
        .math_valid_i(vertex_response_valid_w),
        .math_data_i(vertex_response_data_w),
        .math_tag_i(vertex_response_tag_w),
        .active_o(vertex_active_w)
    );
    edrv32_gpu2_geom_math u_math (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .req_valid_i(math_request_valid_w && !gpu_stop_i),
        .req_ready_o(math_ready_w),
        .req_op_i(math_request_op_w),
        .native_op_i(math_native_op_w),
        .native_valid_i(math_native_valid_w && !gpu_stop_i),
        .native_a_i(math_request_a_w),
        .native_b_i(math_request_b_w),
        .native_c_i(math_request_c_w),
        .native_tag_i(math_native_tag_w),
        .native_owner_i(math_native_owner_w),
        .sfu_op_i(math_sfu_op_w),
        .sfu_data_i(math_sfu_data_w),
        .sfu_valid_i(math_sfu_valid_w && !gpu_stop_i),
        .sfu_tag_i(math_sfu_tag_w),
        .sfu_owner_i(math_sfu_owner_w),
        .req_a_i(vertex_math_a_w),
        .req_b_i(vertex_math_b_w),
        .req_c_i(vertex_math_c_w),
        .req_tag_i(math_request_tag_w),
        .req_owner_i(math_owner_w),
        .resp_valid_o(vertex_response_valid_w),
        .resp_data_o(vertex_response_data_w),
        .resp_tag_o(vertex_response_tag_w),
        .phase_ready_o(math_phase_ready_w),
        .vector_ready_o(math_vector_ready_w),
        .background_vec_valid_o(background_vec_valid_w),
        .background_vec_data_o(background_vec_data_w),
        .background_vec_tag_o(background_vec_tag_w),
        .background_rcp_valid_o(background_rcp_valid_w),
        .background_rcp_data_o(background_rcp_data_w),
        .background_rcp_tag_o(background_rcp_tag_w)
    );
    edrv32_gpu2_geom_post u_post (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .start_i(post_start_w),
        .ready_o(post_ready_w),
        .count_i(backend_state_r == B_SLOW_START ? 5'd1 : backend_batch_r[4:0]),
        .first_slot_i(backend_state_r == B_SLOW_START ? 6'b0 : backend_batch_r[17:12]),
        .slow_i(backend_state_r == B_SLOW_START),
        .extended_i(geometry_r[12][10]),
        .user_plane_i(geometry_r[12][12]),
        .tex_enable_i(output_mask_r[4:3]),
        .scale_i(scale_r),
        .offset_i(offset_r),
        .done_o(post_done_w),
        .active_o(post_active_w),
        .source_clip_o(post_source_clip_w),
        .stage_read_request_o(post_read_valid_w),
        .stage_read_grant_i(post_read_ready_w),
        .stage_read_addr_o(post_read_addr_w),
        .stage_read_data_i(stage_data_w),
        .stage_write_o(post_stage_write_w),
        .stage_write_addr_o(post_stage_addr_w),
        .stage_write_data_o(post_stage_data_w),
        .raw_request_o(post_raw_valid_w),
        .raw_grant_i(post_raw_ready_w),
        .raw_capture_i((cache_read_accept_w && cache_read_client_w == 2'd1)
            || (clip_host_read_accept_w && clip_read_post_w)),
        .raw_return_ready_o(post_raw_return_ready_w),
        .raw_slot_o(post_raw_slot_w),
        .raw_field_o(post_raw_field_w),
        .raw_data_i(post_raw_data_w),
        .math_valid_o(post_math_valid_w),
        .math_ready_i(post_math_ready_w),
        .math_op_o(post_math_op_w),
        .math_a_o(post_math_a_w),
        .math_b_o(post_math_b_w),
        .math_c_o(post_math_c_w),
        .math_tag_o(post_math_tag_w),
        .rcp_request_valid_o(post_rcp_request_valid_w),
        .rcp_request_ready_i(post_rcp_request_ready_w),
        .rcp_request_data_o(post_rcp_request_data_w),
        .rcp_request_tag_o(post_rcp_request_tag_w),
        .vec_valid_i(background_vec_valid_w && !background_vec_tag_w[13]),
        .vec_data_i(background_vec_data_w),
        .vec_tag_i(background_vec_tag_w),
        .rcp_valid_i(background_rcp_valid_w && !background_rcp_tag_w[13]),
        .rcp_data_i(background_rcp_data_w),
        .rcp_tag_i(background_rcp_tag_w),
        .next_address_i(backend_state_r == B_SLOW_START || post_source_clip_w
            ? clip_address_r : vertex_address_r),
        .record_valid_o(post_record_valid_w),
        .record_ready_i(post_record_ready_w),
        .record_address_o(post_record_address_w),
        .record_data_o(post_record_data_w),
        .record_last_o(post_record_last_w),
        .record_done_i(record_done_w),
        .metadata_valid_o(post_metadata_valid_w),
        .metadata_ready_i(post_metadata_ready_w),
        .metadata_slot_o(post_metadata_slot_w),
        .metadata_data_o(post_metadata_data_w),
        .committed_o(post_committed_w),
        .allocated_o(post_allocated_w)
    );
    edrv32_gpu2_geom_clip u_clip (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .host_write_i(clip_host_write_w),
        .host_write_done_o(clip_host_write_done_w),
        .host_write_addr_i(clip_host_write_addr_w),
        .host_write_data_i(clip_host_write_data_w),
        .host_read_addr_i(clip_host_read_addr_w),
        .host_read_valid_i(clip_host_read_request_w),
        .host_read_accept_o(clip_host_read_accept_w),
        .host_read_valid_o(clip_host_read_valid_w),
        .host_read_ready_i(clip_host_read_ready_w),
        .host_read_data_o(clip_host_data_w),
        .start_valid_i(backend_state_r == S_CLIP_START),
        .start_ready_o(clip_ready_w),
        .start_size_i(size_r),
        .start_user_i(geometry_r[12][12]),
        .done_valid_o(clip_done_w),
        .done_ready_i(backend_state_r == B_QNEXT),
        .done_count_o(clip_count_w),
        .done_bank_o(clip_bank_w),
        .done_clipped_o(clip_clipped_w),
        .math_valid_o(clip_math_valid_w),
        .math_ready_i(clip_math_ready_w),
        .math_op_o(clip_math_op_w),
        .math_a_o(clip_math_a_w),
        .math_b_o(clip_math_b_w),
        .math_valid_i(slow_math_valid_w && clip_running_r),
        .math_data_i(slow_math_data_w)
    );
    edrv32_gpu2_geom_write u_write (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .in_valid_i(post_record_valid_w && !gpu_stop_i),
        .in_ready_o(post_record_ready_w),
        .in_addr_i(post_record_address_w),
        .in_data_i(post_record_data_w),
        .in_last_i(post_record_last_w),
        .done_o(record_done_w),
        .active_o(write_active_o),
        .gwr_awvalid_o(gwr_awvalid_o),
        .gwr_awready_i(gwr_awready_i),
        .gwr_awaddr_o(gwr_awaddr_o),
        .gwr_awlen_o(gwr_awlen_o),
        .gwr_wvalid_o(gwr_wvalid_o),
        .gwr_wready_i(gwr_wready_i),
        .gwr_wdata_o(gwr_wdata_o),
        .gwr_wstrb_o(gwr_wstrb_o),
        .gwr_wlast_o(gwr_wlast_o),
        .gwr_bvalid_i(gwr_bvalid_i),
        .gwr_bready_o(gwr_bready_o),
        .gwr_bresp_i(gwr_bresp_i),
        .gpu_stop_i(gpu_stop_i),
        .quiet_o(write_quiet_w)
    );
    assign viewport_width_w = geometry_r[14][15:0];
    assign viewport_height_w = geometry_r[14][31:16];
    assign viewport_offset_x_w = $signed({{2{geometry_r[13][15]}}, geometry_r[13][15:0],
        4'b0}) + $signed({3'b0, viewport_width_w, 3'b0});
    assign viewport_offset_y_w = $signed({{2{geometry_r[13][31]}}, geometry_r[13][31:16],
        4'b0}) + $signed({3'b0, viewport_height_w, 3'b0});
    assign viewport_magnitude_x_w = {2'b0, viewport_offset_x_w[21]
        ? -viewport_offset_x_w : viewport_offset_x_w};
    assign viewport_magnitude_y_w = {2'b0, viewport_offset_y_w[21]
        ? -viewport_offset_y_w : viewport_offset_y_w};
    edrv32_gpu2_sfu_integer u_scale_x (
        .sign_i(1'b0),
        .magnitude_i({5'b0, viewport_width_w, 3'b0}),
        .exponent_i(8'sd0),
        .data_o(viewport_scale_x_fp_w)
    );
    edrv32_gpu2_sfu_integer u_scale_y (
        .sign_i(1'b1),
        .magnitude_i({5'b0, viewport_height_w, 3'b0}),
        .exponent_i(8'sd0),
        .data_o(viewport_scale_y_fp_w)
    );
    edrv32_gpu2_sfu_integer u_offset_x (
        .sign_i(viewport_offset_x_w[21]),
        .magnitude_i(viewport_magnitude_x_w),
        .exponent_i(8'sd0),
        .data_o(viewport_offset_x_fp_w)
    );
    edrv32_gpu2_sfu_integer u_offset_y (
        .sign_i(viewport_offset_y_w[21]),
        .magnitude_i(viewport_magnitude_y_w),
        .exponent_i(8'sd0),
        .data_o(viewport_offset_y_fp_w)
    );
    edrv32_gpu2_geom_area u_area (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .req_valid_i(backend_state_r == S_AREA),
        .req_ready_o(area_ready_w),
        .req_x0_i(triangle_x_r[0]),
        .req_y0_i(triangle_y_r[0]),
        .req_x1_i(triangle_x_r[1]),
        .req_y1_i(triangle_y_r[1]),
        .req_x2_i(triangle_x_r[2]),
        .req_y2_i(triangle_y_r[2]),
        .req_cull_enable_i(geometry_r[12][13]),
        .req_cull_face_i(geometry_r[12][15:14]),
        .req_front_cw_i(geometry_r[12][16]),
        .resp_valid_o(area_valid_w),
        .resp_ready_i(backend_state_r == S_AREA_WAIT),
        .resp_area_o(area_value_w),
        .resp_discard_o(area_discard_w)
    );
    edrv32_gpu2_geom_bbox u_bbox (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .req_valid_i(backend_state_r == S_BBOX),
        .req_ready_o(bbox_ready_w),
        .req_size_i(size_r),
        .req_point_smooth_i(geometry_r[12][17]),
        .req_x0_i(triangle_x_r[0]),
        .req_y0_i(triangle_y_r[0]),
        .req_x1_i(triangle_x_r[1]),
        .req_y1_i(triangle_y_r[1]),
        .req_x2_i(triangle_x_r[2]),
        .req_y2_i(triangle_y_r[2]),
        .target_width_i(width_r),
        .target_height_i(height_r),
        .scissor_enable_i(geometry_r[17][24]),
        .scissor_x_i(geometry_r[17][11:0]),
        .scissor_y_i(geometry_r[17][23:12]),
        .scissor_width_i(geometry_r[18][11:0]),
        .scissor_height_i(geometry_r[18][23:12]),
        .resp_valid_o(bbox_valid_w),
        .resp_ready_i(backend_state_r == S_BBOX_WAIT),
        .resp_empty_o(bbox_empty_w),
        .resp_x0_o(bbox_x0_w),
        .resp_y0_o(bbox_y0_w),
        .resp_x1_o(bbox_x1_w),
        .resp_y1_o(bbox_y1_w)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= G_IDLE;
            backend_state_r <= B_WAIT;
            front_pointer_r <= 2'd0;
            front_bank_r <= 1'b0;
            vertex_pointer_r <= 2'd0;
            backend_pointer_r <= 2'd0;
            vertex_running_r <= 1'b0;
            backend_running_r <= 1'b0;
            original_done_r <= 1'b0;
            original_committed_r <= 5'd0;
            primitive_r <= 6'd0;
            emit_vertex_r <= 2'd0;
            all_inside_r <= 1'b1;
            field_r <= 3'd0;
            clip_running_r <= 1'b0;
            clipped_r <= 1'b0;
            final_count_r <= 4'd0;
            final_bank_r <= 1'b0;
            final_vertex_r <= 4'd0;
            fan_r <= 4'd1;
            used_attributes_r <= 6'b0;
            output_mask_r <= 7'b0;
            scan_pc_r <= 10'd0;
            tile_x_r <= 5'd0;
            tile_y_r <= 5'd0;
            row_base_r <= 8'd0;
            row_count_r <= 5'd0;
            cfg_done_o <= 1'b0;
            done_o <= 1'b0;
            perf_o <= 20'b0;
        end else begin
            cfg_done_o <= 1'b0;
            done_o <= 1'b0;
            perf_o <= {3'b0, front_miss_w, 3'b0, vertex_active_w, 12'b0};
            if (vertex_retire_w && !vertex_skip_w) perf_o[3:0] <= vertex_batch_r[3:0];
            if (backend_state_r == S_AREA_WAIT && area_valid_w && area_value_w != 0)
                perf_o[7:4] <= 4'd1;
            if (gpu_stop_i) begin
                if (quiet_o) state_r <= G_IDLE;
                vertex_running_r <= 1'b0;
                backend_running_r <= 1'b0;
                backend_state_r <= B_WAIT;
                clip_running_r <= 1'b0;
            end else begin
                if (front_seal_w) begin
                    front_pointer_r <= front_pointer_r == 2'd2 ? 2'd0 : front_pointer_r + 2'd1;
                    front_bank_r <= !front_bank_r;
                end
                if (vertex_launch_w) vertex_running_r <= 1'b1;
                if (vertex_retire_w) begin
                    vertex_running_r <= 1'b0;
                    vertex_pointer_r <= vertex_pointer_r == 2'd2 ? 2'd0 : vertex_pointer_r + 2'd1;
                end
                if (post_done_w && !post_source_clip_w) original_done_r <= 1'b1;
                if (post_committed_w && !post_source_clip_w)
                    original_committed_r <= original_committed_r + 5'd1;
                if (post_original_start_w && post_ready_w) begin
                    backend_running_r <= 1'b1;
                    original_done_r <= 1'b0;
                    original_committed_r <= 5'd0;
                    primitive_r <= 6'd0;
                    backend_state_r <= backend_batch_r[10:5] == 0 ? B_WAIT_DONE : B_QREAD;
                end
                if (backend_retire_w) begin
                    backend_running_r <= 1'b0;
                    backend_state_r <= B_WAIT;
                    backend_pointer_r <= backend_pointer_r == 2'd2
                        ? 2'd0 : backend_pointer_r + 2'd1;
                end
                case (state_r)
                    G_IDLE: begin
                        if (cfg_valid_i && cfg_beat_i == 3) state_r <= G_CFG_ADD;
                        if (draw_start_w) begin
                            used_attributes_r <= 6'b0;
                            output_mask_r <= 7'b0;
                            scan_pc_r <= geometry_r[12][9:0];
                            front_pointer_r <= 2'd0;
                            front_bank_r <= 1'b0;
                            vertex_pointer_r <= 2'd0;
                            backend_pointer_r <= 2'd0;
                            backend_state_r <= B_WAIT;
                            state_r <= G_SCAN_ADDR;
                        end
                    end
                    G_CFG_ADD: if (math_ready_w) state_r <= G_CFG_ADD_WAIT;
                    G_CFG_ADD_WAIT: if (slow_math_valid_w) state_r <= G_CFG_MUL;
                    G_CFG_MUL: if (math_ready_w) state_r <= G_CFG_MUL_WAIT;
                    G_CFG_MUL_WAIT: if (slow_math_valid_w) begin
                        cfg_done_o <= 1'b1;
                        state_r <= G_IDLE;
                    end
                    G_SCAN_ADDR: state_r <= G_SCAN_CAPTURE;
                    G_SCAN_CAPTURE: state_r <= G_SCAN_DECODE;
                    G_SCAN_DECODE: begin
                        if (scan_opcode_r == 14) used_attributes_r[scan_index_r] <= 1'b1;
                        if (scan_opcode_r == 15) output_mask_r[scan_index_r] <= 1'b1;
                        scan_pc_r <= scan_pc_r + 10'd1;
                        if (scan_opcode_r == 0) state_r <= G_START;
                        else state_r <= G_SCAN_ADDR;
                    end
                    G_START: state_r <= G_RUN;
                    G_RUN: if (front_finished_w && batch_live_w == 0 && !vertex_running_r
                        && !post_active_w && !write_active_o) begin
                        state_r <= G_IDLE;
                        done_o <= 1'b1;
                    end
                    default: state_r <= G_IDLE;
                endcase
                perf_o[11:8] <= {3'b0, backend_state_r == S_BIN_WAIT && bin_done_i};
                case (backend_state_r)
                    B_QREAD: if (backend_queue_grant_w) backend_state_r <= B_QWAIT;
                    B_QWAIT: begin
                        emit_vertex_r <= 2'd0;
                        all_inside_r <= 1'b1;
                        clipped_r <= 1'b0;
                        fan_r <= 4'd1;
                        backend_state_r <= B_QCLASS;
                    end
                    B_QCLASS: backend_state_r <= B_META;
                    B_META: if (backend_read_w) begin
                        all_inside_r <= all_inside_r && primitive_metadata_w[96];
                        emit_vertex_r <= emit_vertex_r + 2'd1;
                        if (emit_vertex_r + 2'd1 == size_r) begin
                            emit_vertex_r <= 2'd0;
                            field_r <= 3'd0;
                            final_count_r <= {2'b0, size_r};
                            backend_state_r <= B_META_DECIDE;
                        end
                    end
                    B_META_DECIDE: begin
                        if (all_inside_r) backend_state_r <= size_r == 3 ? S_AREA : S_BBOX;
                        else backend_state_r <= original_done_r ? S_COPY_READ : B_WAIT_ORIGINAL;
                    end
                    B_WAIT_ORIGINAL: if (original_done_r) backend_state_r <= S_COPY_READ;
                    S_COPY_READ: if (backend_read_w) backend_state_r <= S_COPY_WRITE;
                    S_COPY_WRITE: if (clip_host_write_done_w && clip_write_owner_r == 1) begin
                        field_r <= field_r + 3'd1;
                        if (field_r == 7) begin
                            emit_vertex_r <= emit_vertex_r + 2'd1;
                            if (emit_vertex_r + 2'd1 == size_r) backend_state_r <= S_CLIP_START;
                            else backend_state_r <= S_COPY_READ;
                        end else backend_state_r <= S_COPY_READ;
                    end
                    S_CLIP_START: if (clip_ready_w) begin
                        clip_running_r <= 1'b1;
                        backend_state_r <= S_CLIP_WAIT;
                    end
                    S_CLIP_WAIT: if (clip_done_w) begin
                        clip_running_r <= 1'b0;
                        final_count_r <= clip_count_w;
                        final_bank_r <= clip_bank_w;
                        clipped_r <= clip_clipped_w;
                        final_vertex_r <= 4'd0;
                        backend_state_r <= clip_count_w < {2'b0, size_r}
                            ? B_QNEXT : S_FINAL_META_READ;
                    end
                    S_FINAL_META_READ: if (clip_backend_read_valid_w) begin
                        if (clip_host_data_w[96] && !(geometry_r[12][11] && clipped_r))
                            backend_state_r <= S_FINAL_NEXT;
                        else backend_state_r <= B_SLOW_START;
                    end
                    B_SLOW_START: if (post_ready_w) backend_state_r <= B_SLOW_WAIT;
                    B_SLOW_WAIT: if (post_done_w) backend_state_r <= S_FINAL_NEXT;
                    S_FINAL_NEXT: begin
                        final_vertex_r <= final_vertex_r + 4'd1;
                        if (final_vertex_r + 4'd1 == final_count_r) begin
                            emit_vertex_r <= 2'd0;
                            backend_state_r <= S_TRI_META_READ;
                        end else backend_state_r <= S_FINAL_META_READ;
                    end
                    S_TRI_META_READ: if (clip_backend_read_valid_w) begin
                        emit_vertex_r <= emit_vertex_r + 2'd1;
                        if (emit_vertex_r + 2'd1 == size_r)
                            backend_state_r <= size_r == 3 ? S_AREA : S_BBOX;
                    end
                    S_AREA: if (area_ready_w) backend_state_r <= S_AREA_WAIT;
                    S_AREA_WAIT: if (area_valid_w)
                        backend_state_r <= area_discard_w ? S_TRI_NEXT : S_BBOX;
                    S_BBOX: if (bbox_ready_w) backend_state_r <= S_BBOX_WAIT;
                    S_BBOX_WAIT: if (bbox_valid_w) begin
                        tile_x_r <= bbox_x0_w;
                        tile_y_r <= bbox_y0_w;
                        row_count_r <= 5'd0;
                        row_base_r <= 8'd0;
                        backend_state_r <= bbox_empty_w ? S_TRI_NEXT : S_BIN_ROW;
                    end
                    S_BIN_ROW: begin
                        if (row_count_r == tile_y0_r) backend_state_r <= S_BIN;
                        else begin
                            row_count_r <= row_count_r + 5'd1;
                            row_base_r <= row_base_r + {3'b0, columns_r};
                        end
                    end
                    S_BIN: if (bin_ready_i) backend_state_r <= S_BIN_WAIT;
                    S_BIN_WAIT: if (bin_done_i) begin
                        if (tile_x_r == tile_x1_r) begin
                            tile_x_r <= tile_x0_r;
                            tile_y_r <= tile_y_r + 5'd1;
                            row_base_r <= row_base_r + {3'b0, columns_r};
                            backend_state_r <= tile_y_r == tile_y1_r ? S_TRI_NEXT : S_BIN;
                        end else begin
                            tile_x_r <= tile_x_r + 5'd1;
                            backend_state_r <= S_BIN;
                        end
                    end
                    S_TRI_NEXT: begin
                        fan_r <= fan_r + 4'd1;
                        emit_vertex_r <= 2'd0;
                        if (!clipped_r || size_r != 3 || fan_r + 4'd2 >= final_count_r)
                            backend_state_r <= B_QNEXT;
                        else backend_state_r <= S_TRI_META_READ;
                    end
                    B_QNEXT: begin
                        primitive_r <= primitive_r + 6'd1;
                        backend_state_r <= primitive_r + 6'd1 == backend_batch_r[10:5]
                            ? B_WAIT_DONE : B_QREAD;
                    end
                    default: begin
                    end
                endcase
            end
        end
    end
    integer cfg_word;
    always @(posedge clk_i) begin
        if (state_r == G_SCAN_CAPTURE) begin
            scan_opcode_r <= scan_data_w[4:0];
            scan_index_r <= scan_data_w[4:0] == 14 ? scan_data_w[32:30] : scan_data_w[7:5];
        end
        if (cfg_valid_i) begin
            for (cfg_word = 0; cfg_word < 8; cfg_word = cfg_word + 1)
                geometry_r[{cfg_beat_i, cfg_word[2:0]}] <= cfg_data_i[cfg_word*32 +: 32];
            if (cfg_beat_i == 0) pixel_r <= cfg_pixel_i;
        end
        if (frame_start_w) begin
            width_r <= frame_width_i;
            height_r <= frame_height_i;
            columns_r <= frame_columns_i;
        end
        if (frame_start_w) vertex_address_r <= frame_vertex_i;
        else if (draw_start_w && geometry_r[12][10])
            vertex_address_r <= (vertex_address_r + 32'd127) & 32'hffffff80;
        else if (post_allocated_w && !post_source_clip_w)
            vertex_address_r <= vertex_address_r + (geometry_r[12][10] ? 32'd128 : 32'd64);
        if (frame_start_w) clip_address_r <= frame_clip_i;
        else if (draw_start_w && geometry_r[12][10])
            clip_address_r <= (clip_address_r + 32'd127) & 32'hffffff80;
        else if (post_allocated_w && post_source_clip_w)
            clip_address_r <= clip_address_r + (geometry_r[12][10] ? 32'd128 : 32'd64);
        if (draw_start_w) begin
            kind_r <= draw_kind_i;
            indexed_r <= draw_indexed_i;
            first_r <= draw_first_i;
            count_r <= draw_count_i;
            index_base_r <= draw_index_base_i;
        end
        if (state_r == G_CFG_ADD_WAIT && slow_math_valid_w)
            depth_temporary_r <= slow_math_data_w;
        if (state_r == G_CFG_MUL_WAIT && slow_math_valid_w) begin
            scale_r <= {slow_math_data_w[31:0], viewport_scale_y_fp_w, viewport_scale_x_fp_w};
            offset_r <= {slow_math_data_w[63:32], viewport_offset_y_fp_w, viewport_offset_x_fp_w};
        end
        if (backend_state_r == B_QWAIT) begin
            slot0_r <= stage_data_w[5:0] - backend_batch_r[17:12];
            slot1_r <= stage_data_w[11:6] - backend_batch_r[17:12];
            slot2_r <= stage_data_w[17:12] - backend_batch_r[17:12];
            size_r <= stage_data_w[19:18];
            provoking_r <= stage_data_w[21:20];
            saved_r <= stage_data_w[24:22];
        end
        if (backend_state_r == B_META && backend_read_w) begin
            triangle_address_r[emit_vertex_r] <= primitive_metadata_w[31:0];
            triangle_x_r[emit_vertex_r] <= primitive_metadata_w[63:32];
            triangle_y_r[emit_vertex_r] <= primitive_metadata_w[95:64];
        end
        if (backend_state_r == S_COPY_READ && backend_read_w) begin
            copy_data_r <= copy_source_w;
            if (emit_vertex_r == provoking_r && field_r == 1) provoking_color_r <= copy_source_w;
            if (emit_vertex_r == provoking_r && field_r == 2) provoking_back_r <= copy_source_w;
        end
        if (backend_state_r == S_TRI_META_READ && clip_backend_read_valid_w) begin
            triangle_address_r[emit_vertex_r] <= clip_host_data_w[31:0];
            triangle_x_r[emit_vertex_r] <= clip_host_data_w[63:32];
            triangle_y_r[emit_vertex_r] <= clip_host_data_w[95:64];
        end
        if (backend_state_r == S_BBOX_WAIT && bbox_valid_w) begin
            tile_x0_r <= bbox_x0_w;
            tile_y0_r <= bbox_y0_w;
            tile_x1_r <= bbox_x1_w;
            tile_y1_r <= bbox_y1_w;
        end
    end
    wire unused_ports_w;
    // Batch payload is stable for the complete V/B transaction. Only the roots
    // see the three-way descriptor mux; attribute and post paths use these FF.
    always @(posedge clk_i) begin
        if (!vertex_running_r || vertex_retire_w) begin
            vertex_batch_r <= {vertex_batch_w[11], vertex_batch_w[4:0]};
            if (front_seal_w && front_seal_batch_w == vertex_capture_pointer_w)
                vertex_batch_r <= {front_seal_bank_w, front_seal_vertices_w};
        end
        if (!backend_running_r || backend_retire_w) backend_batch_r <= backend_batch_w;
        metadata_ready_r[0] <= saved_r[0] || {1'b0, slot0_r} >= {2'b0, backend_batch_r[4:0]}
            || {1'b0, slot0_r} < {2'b0, original_committed_r};
        metadata_ready_r[1] <= saved_r[1] || {1'b0, slot1_r} >= {2'b0, backend_batch_r[4:0]}
            || {1'b0, slot1_r} < {2'b0, original_committed_r};
        metadata_ready_r[2] <= saved_r[2] || {1'b0, slot2_r} >= {2'b0, backend_batch_r[4:0]}
            || {1'b0, slot2_r} < {2'b0, original_committed_r};
    end
    assign unused_ports_w = ^{grd_rresp_i, map_data_w[15:6], front_early_seal_w,
        front_save_read_valid_w, scan_data_w[63:33], scan_data_w[29:8],
        primitive_metadata_w[127:97],
        vertex_batch_w[17:12], vertex_batch_w[10:5], backend_batch_r[11],
        clip_host_data_w[127:105], clip_host_data_w[103],
        stage_full_w[143:136], stage_full_w[71:64]};
endmodule
