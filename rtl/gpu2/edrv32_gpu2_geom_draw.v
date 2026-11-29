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
    localparam S_IDLE = 7'd0;
    localparam S_CFG_ADD = 7'd1;
    localparam S_CFG_ADD_WAIT = 7'd2;
    localparam S_CFG_MUL = 7'd3;
    localparam S_CFG_MUL_WAIT = 7'd4;
    localparam S_SCAN_ADDR = 7'd5;
    localparam S_SCAN_CAPTURE = 7'd6;
    localparam S_PRIMITIVE = 7'd7;
    localparam S_INDEX = 7'd8;
    localparam S_INDEX_AR = 7'd9;
    localparam S_INDEX_R = 7'd10;
    localparam S_LOOKUP = 7'd11;
    localparam S_LOOKUP_WAIT = 7'd12;
    localparam S_ZERO = 7'd13;
    localparam S_ATTR_NEXT = 7'd14;
    localparam S_ATTR_SETUP = 7'd15;
    localparam S_ATTR_ADDR = 7'd16;
    localparam S_ATTR_AR = 7'd17;
    localparam S_ATTR_R = 7'd18;
    localparam S_ATTR_STORE = 7'd19;
    localparam S_VERTEX_START = 7'd20;
    localparam S_VERTEX_WAIT = 7'd21;
    localparam S_LOAD_READ = 7'd22;
    localparam S_LOAD_CAPTURE = 7'd23;
    localparam S_INSIDE_XY = 7'd24;
    localparam S_INSIDE_XY_WAIT = 7'd25;
    localparam S_INSIDE_Z = 7'd26;
    localparam S_INSIDE_Z_WAIT = 7'd27;
    localparam S_PROJECT_START = 7'd28;
    localparam S_PROJECT_DATA = 7'd29;
    localparam S_PROJECT_WRITE = 7'd30;
    localparam S_CACHE_META = 7'd31;
    localparam S_WRITEBACK_NEXT = 7'd32;
    localparam S_FRONT_NEXT = 7'd33;
    localparam S_COPY_READ = 7'd34;
    localparam S_COPY_WRITE = 7'd35;
    localparam S_CLIP_START = 7'd36;
    localparam S_CLIP_WAIT = 7'd37;
    localparam S_FINAL_META_READ = 7'd38;
    localparam S_FINAL_META_CHECK = 7'd39;
    localparam S_FINAL_META_WRITE = 7'd40;
    localparam S_FINAL_NEXT = 7'd41;
    localparam S_TRI_META_READ = 7'd42;
    localparam S_TRI_META_CAPTURE = 7'd43;
    localparam S_AREA = 7'd44;
    localparam S_AREA_WAIT = 7'd45;
    localparam S_BBOX = 7'd46;
    localparam S_BBOX_WAIT = 7'd47;
    localparam S_BIN_ROW = 7'd48;
    localparam S_BIN = 7'd49;
    localparam S_BIN_WAIT = 7'd50;
    localparam S_TRI_NEXT = 7'd51;
    localparam S_VICTIM = 7'd52;
    localparam S_RESERVE = 7'd53;
    localparam S_QUEUE_PUSH = 7'd54;
    localparam S_FLUSH = 7'd55;
    localparam S_SAVE_READ = 7'd56;
    localparam S_SAVE_WRITE = 7'd57;
    localparam S_QUEUE_READ = 7'd58;
    localparam S_QUEUE_CAPTURE = 7'd59;
    localparam S_QUEUE_NEXT = 7'd60;
    localparam S_FLUSH_END = 7'd61;
    localparam S_FINISH = 7'd62;
    reg [6:0] state_r;
    reg [31:0] geometry_r [0:31];
    reg [31:0] pixel_r;
    reg [11:0] width_r;
    reg [11:0] height_r;
    reg [4:0] columns_r;
    reg [31:0] vertex_address_r;
    reg [31:0] clip_address_r;
    reg [31:0] record_address_r;
    reg [31:0] record_meta_address_r;
    reg [31:0] record_x_r;
    reg [31:0] record_y_r;
    reg record_present_r;
    reg [95:0] scale_r;
    reg [95:0] offset_r;
    reg [127:0] depth_temporary_r;
    reg indexed_r;
    reg [31:0] index_base_r;
    reg [31:0] first_r;
    reg [31:0] read_address_r;
    reg [31:0] input_index_r;
    reg [31:0] position_r [0:2];
    reg [5:0] slot_r [0:2];
    reg [1:0] vertex_r;
    reg [1:0] front_size_r;
    reg [1:0] front_provoking_r;
    reg front_valid_r;
    reg [2:0] front_saved_r;
    reg [5:0] front_miss_slot_r;
    reg [4:0] batch_count_r;
    reg [4:0] queue_count_r;
    reg [3:0] queue_read_r;
    reg [3:0] input_context_r;
    reg [3:0] writeback_context_r;
    wire [83:0] context_slots_w;
    wire [5:0] store_slot_w;
    wire [5:0] writeback_slot_w;
    wire [3:0] writeback_index_w;
    reg [1:0] emit_vertex_r;
    reg [5:0] emit_slot_r [0:2];
    reg [2:0] emit_saved_r;
    reg [1:0] save_vertex_r;
    reg save_partial_r;
    reg [6:0] resume_r;
    reg [1:0] size_r;
    reg [1:0] provoking_r;
    reg [5:0] miss_slot_r;
    reg [2:0] field_r;
    reg [127:0] attributes_r [0:6];
    reg [127:0] provoking_color_r;
    reg [127:0] provoking_back_r;
    reg [1:0] tex_enable_r;
    reg [5:0] used_attributes_r;
    reg [5:0] fetched_attributes_r;
    reg [9:0] scan_pc_r;
    reg [2:0] attribute_r;
    reg [2:0] component_count_r;
    reg [1:0] component_r;
    reg [127:0] attribute_data_r;
    reg [31:0] address_accumulator_r;
    reg [31:0] address_multiplicand_r;
    reg [7:0] address_stride_r;
    reg [2:0] address_step_r;
    wire [31:0] address_sum_w;
    reg [2:0] next_attribute_w;
    wire [5:0] missing_attributes_w;
    wire [63:0] scan_data_w;
    reg [15:0] selected_index_w;
    reg [31:0] selected_word_w;
    wire [31:0] primitive_position_w;
    wire [5:0] primitive_slot_w;
    wire [5:0] save_slot_w;
    wire [3:0] save_address_w;
    wire [3:0] emit_saved_address_w;
    wire [3:0] attr_context_w;
    wire queue_victim_w;
    wire partial_victim_w;
    wire [5:0] queue_slot0_w;
    wire [5:0] queue_slot1_w;
    wire [5:0] queue_slot2_w;
    wire [1:0] queue_size_w;
    wire [1:0] queue_provoking_w;
    wire [2:0] queue_saved_w;
    wire [1:0] save_count_w;
    reg inside_r;
    reg clipped_r;
    reg final_bank_r;
    reg [3:0] final_count_r;
    reg [3:0] final_vertex_r;
    reg [3:0] fan_r;
    reg [1:0] triangle_vertex_r;
    reg [31:0] triangle_address_r [0:2];
    reg [31:0] triangle_x_r [0:2];
    reg [31:0] triangle_y_r [0:2];
    reg [4:0] tile_x0_r;
    reg [4:0] tile_y0_r;
    reg [4:0] tile_x1_r;
    reg [4:0] tile_y1_r;
    reg [4:0] tile_x_r;
    reg [4:0] tile_y_r;
    reg [4:0] row_count_r;
    reg [7:0] row_base_r;
    wire unit_rst_n_w;
    wire frame_start_w;
    wire draw_start_w;
    wire assembler_ready_w;
    wire assembler_valid_w;
    wire assembler_idle_w;
    wire [1:0] assembler_size_w;
    wire [1:0] assembler_provoking_w;
    wire [31:0] assembler_position0_w;
    wire [31:0] assembler_position1_w;
    wire [31:0] assembler_position2_w;
    wire index_ready_w;
    wire index_result_valid_w;
    wire index_hit_w;
    wire [5:0] index_slot_w;
    wire [5:0] index_insert_slot_w;
    wire vertex_ready_w;
    wire vertex_done_w;
    wire vertex_active_w;
    wire [3:0] vertex_attr_context_w;
    wire [2:0] vertex_attr_index_w;
    wire vertex_attr_request_w;
    wire vertex_store_valid_w;
    wire [3:0] vertex_store_context_w;
    wire [2:0] vertex_store_index_w;
    wire [127:0] vertex_store_data_w;
    wire vertex_math_valid_w;
    wire [4:0] vertex_math_op_w;
    wire [127:0] vertex_math_a_w;
    wire [127:0] vertex_math_b_w;
    wire [127:0] vertex_math_c_w;
    wire [13:0] vertex_math_tag_w;
    wire [127:0] attr_read_w;
    wire [127:0] cache_read_w;
    reg cache_write_w;
    reg [8:0] cache_write_addr_w;
    reg [127:0] cache_write_data_w;
    wire [8:0] cache_read_addr_w;
    wire [3:0] clip_count_w;
    wire clip_bank_w;
    wire clip_clipped_w;
    wire clip_ready_w;
    wire clip_done_w;
    wire clip_math_valid_w;
    wire [4:0] clip_math_op_w;
    wire [127:0] clip_math_a_w;
    wire [127:0] clip_math_b_w;
    reg [7:0] clip_read_addr_w;
    wire [127:0] clip_read_w;
    reg clip_write_w;
    reg [7:0] clip_write_addr_w;
    reg [127:0] clip_write_data_w;
    wire [127:0] metadata_w;
    wire [3:0] triangle_index_w;
    wire project_ready_w;
    wire project_valid_w;
    wire [255:0] project_data_w;
    wire project_last_w;
    wire [31:0] project_x_w;
    wire [31:0] project_y_w;
    wire project_math_valid_w;
    wire [4:0] project_math_op_w;
    wire [127:0] project_math_a_w;
    wire [127:0] project_math_b_w;
    wire [127:0] project_math_c_w;
    wire project_owner_w;
    wire clip_owner_w;
    wire math_ready_w;
    wire math_valid_w;
    wire [127:0] math_data_w;
    wire [13:0] math_tag_w;
    wire math_phase_ready_w;
    reg math_req_valid_w;
    reg [4:0] math_req_op_w;
    reg [127:0] math_req_a_w;
    reg [127:0] math_req_b_w;
    reg [127:0] math_req_c_w;
    reg [13:0] math_req_tag_w;
    wire write_ready_w;
    wire write_done_w;
    wire write_quiet_w;
    reg read_pending_r;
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
    assign idle_o = state_r == S_IDLE;
    assign draw_ready_o = state_r == S_IDLE && !gpu_stop_i;
    assign frame_start_w = frame_valid_i && !gpu_stop_i;
    assign draw_start_w = draw_valid_i && draw_ready_o;
    assign primitive_position_w = position_r[vertex_r];
    assign primitive_slot_w = emit_slot_r[emit_vertex_r];
    assign save_slot_w = slot_r[save_vertex_r];
    assign save_address_w = 4'd14 + {2'b0, save_vertex_r};
    assign emit_saved_address_w = 4'd14 + {2'b0, emit_vertex_r};
    assign attr_context_w = {1'b0, vertex_attr_context_w} < batch_count_r
        ? vertex_attr_context_w : 4'd0;
    assign save_count_w = vertex_r;
    assign store_slot_w = select_context(vertex_store_context_w);
    assign writeback_index_w = state_r == S_WRITEBACK_NEXT
        ? writeback_context_r + 4'd1 : 4'd0;
    assign writeback_slot_w = select_context(writeback_index_w);
    assign partial_victim_w = (vertex_r != 0 && !front_saved_r[0]
        && slot_r[0] == front_miss_slot_r)
        || (vertex_r == 2'd2 && !front_saved_r[1] && slot_r[1] == front_miss_slot_r);
    // Counts are required batch/FIFO occupancy, not cache-reference counters.
    assign missing_attributes_w = used_attributes_r & ~fetched_attributes_r;
    assign address_sum_w = address_accumulator_r
        + (address_stride_r[0] ? address_multiplicand_r : 32'b0);
    assign grd_arvalid_o = (state_r == S_INDEX_AR || state_r == S_ATTR_AR) && !gpu_stop_i;
    assign grd_araddr_o = {read_address_r[31:5], 5'b0};
    assign grd_arlen_o = 4'b0;
    assign grd_rready_o = 1'b1;
    assign quiet_o = !read_pending_r && write_quiet_w;
    assign bin_valid_o = state_r == S_BIN && !gpu_stop_i;
    assign bin_tile_o = row_base_r + {3'b0, tile_x_r};
    assign bin_pixel_o = pixel_r;
    assign bin_item_o = {
        5'b0, size_r == 2'd3 ? triangle_address_r[2][31:5] : 27'b0,
        5'b0, size_r != 2'd1 ? triangle_address_r[1][31:5] : 27'b0,
        size_r == 2'd3 ? (clipped_r ? 2'd2 : provoking_r) : 2'd0,
        size_r == 2'd3 ? 3'd0 : size_r == 2'd2 ? 3'd1 : 3'd2,
        triangle_address_r[0][31:5]};
    assign cache_read_addr_w = {
        state_r == S_COPY_READ || state_r == S_COPY_WRITE ? primitive_slot_w
        : state_r == S_SAVE_READ || state_r == S_SAVE_WRITE ? save_slot_w : miss_slot_r,
        field_r};
    assign metadata_w = {31'b0, record_present_r, record_y_r, record_x_r,
        record_meta_address_r};
    assign triangle_index_w = triangle_vertex_r == 0 ? 4'd0
        : size_r == 2'd3 ? fan_r + {2'b0, triangle_vertex_r} - 4'd1
        : {2'b0, triangle_vertex_r};
    assign project_owner_w = state_r == S_PROJECT_START || state_r == S_PROJECT_DATA;
    assign clip_owner_w = state_r == S_CLIP_START || state_r == S_CLIP_WAIT;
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
    always @(*) begin
        next_attribute_w = 3'd0;
        if (missing_attributes_w[0]) next_attribute_w = 3'd0;
        else if (missing_attributes_w[1]) next_attribute_w = 3'd1;
        else if (missing_attributes_w[2]) next_attribute_w = 3'd2;
        else if (missing_attributes_w[3]) next_attribute_w = 3'd3;
        else if (missing_attributes_w[4]) next_attribute_w = 3'd4;
        else if (missing_attributes_w[5]) next_attribute_w = 3'd5;
        selected_word_w = grd_rdata_i[31:0];
        case (read_address_r[4:2])
            3'd0: selected_word_w = grd_rdata_i[31:0];
            3'd1: selected_word_w = grd_rdata_i[63:32];
            3'd2: selected_word_w = grd_rdata_i[95:64];
            3'd3: selected_word_w = grd_rdata_i[127:96];
            3'd4: selected_word_w = grd_rdata_i[159:128];
            3'd5: selected_word_w = grd_rdata_i[191:160];
            3'd6: selected_word_w = grd_rdata_i[223:192];
            3'd7: selected_word_w = grd_rdata_i[255:224];
            default: selected_word_w = grd_rdata_i[31:0];
        endcase
        selected_index_w = read_address_r[1] ? selected_word_w[31:16] : selected_word_w[15:0];
        clip_read_addr_w = {final_bank_r, final_vertex_r, 3'd7};
        // Attribute staging and clipping share this storage in disjoint execution phases.
        if (vertex_active_w) clip_read_addr_w = {1'b0, attr_context_w, vertex_attr_index_w};
        if (state_r == S_LOAD_READ || state_r == S_LOAD_CAPTURE)
            clip_read_addr_w = {final_bank_r, final_vertex_r, field_r};
        if (state_r == S_TRI_META_READ || state_r == S_TRI_META_CAPTURE)
            clip_read_addr_w = {final_bank_r, triangle_index_w, 3'd7};
        if (state_r == S_COPY_READ || state_r == S_COPY_WRITE)
            clip_read_addr_w = {1'b1, emit_saved_address_w, field_r};
        clip_write_w = 1'b0;
        clip_write_addr_w = 8'b0;
        clip_write_data_w = 128'b0;
        case (state_r)
            S_ATTR_STORE: begin
                clip_write_w = 1'b1;
                clip_write_addr_w = {1'b0, input_context_r, attribute_r};
                clip_write_data_w = attribute_data_r;
            end
            S_SAVE_WRITE: begin
                clip_write_w = 1'b1;
                clip_write_addr_w = {1'b1, save_address_w, field_r};
                clip_write_data_w = cache_read_w;
            end
            S_COPY_WRITE: begin
                clip_write_w = 1'b1;
                clip_write_addr_w = {1'b0, 2'b0, emit_vertex_r, field_r};
                clip_write_data_w = emit_saved_r[emit_vertex_r] ? clip_read_w : cache_read_w;
            end
            S_FINAL_META_WRITE: begin
                clip_write_w = 1'b1;
                clip_write_addr_w = {final_bank_r, final_vertex_r, 3'd7};
                clip_write_data_w = metadata_w;
            end
            default: clip_write_w = 1'b0;
        endcase
        cache_write_w = (vertex_store_valid_w
            && {1'b0, vertex_store_context_w} < batch_count_r)
            || state_r == S_ZERO || state_r == S_CACHE_META;
        cache_write_addr_w = {store_slot_w, vertex_store_index_w};
        cache_write_data_w = vertex_store_data_w;
        if (state_r == S_ZERO) begin
            cache_write_addr_w = {front_miss_slot_r, field_r};
            cache_write_data_w = 128'b0;
        end
        if (state_r == S_CACHE_META) begin
            cache_write_addr_w = {miss_slot_r, 3'd7};
            cache_write_data_w = metadata_w;
        end
    end
    always @(*) begin
        math_req_valid_w = 1'b0;
        math_req_op_w = 5'd2;
        math_req_a_w = 128'b0;
        math_req_b_w = 128'b0;
        math_req_c_w = 128'b0;
        math_req_tag_w = 14'b0;
        if (vertex_active_w) begin
            math_req_valid_w = vertex_math_valid_w;
            math_req_op_w = vertex_math_op_w;
            math_req_a_w = vertex_math_a_w;
            math_req_b_w = vertex_math_b_w;
            math_req_c_w = vertex_math_c_w;
            math_req_tag_w = vertex_math_tag_w;
        end else if (clip_owner_w) begin
            math_req_valid_w = clip_math_valid_w;
            math_req_op_w = clip_math_op_w;
            math_req_a_w = clip_math_a_w;
            math_req_b_w = clip_math_b_w;
        end else if (project_owner_w) begin
            math_req_valid_w = project_math_valid_w;
            math_req_op_w = project_math_op_w;
            math_req_a_w = project_math_a_w;
            math_req_b_w = project_math_b_w;
            math_req_c_w = project_math_c_w;
        end else begin
            case (state_r)
                S_CFG_ADD: begin
                    math_req_valid_w = 1'b1;
                    math_req_a_w = {64'b0, geometry_r[16], geometry_r[16]};
                    math_req_b_w = {64'b0, geometry_r[15], geometry_r[15] ^ 32'h80000000};
                end
                S_CFG_MUL: begin
                    math_req_valid_w = 1'b1;
                    math_req_op_w = 5'd3;
                    math_req_a_w = depth_temporary_r;
                    math_req_b_w = {4{32'h3f000000}};
                end
                S_INSIDE_XY: begin
                    math_req_valid_w = 1'b1;
                    math_req_a_w = {4{attributes_r[0][127:96]}};
                    math_req_b_w = {attributes_r[0][63:32] ^ 32'h80000000,
                        attributes_r[0][63:32], attributes_r[0][31:0] ^ 32'h80000000,
                        attributes_r[0][31:0]};
                end
                S_INSIDE_Z: begin
                    math_req_valid_w = 1'b1;
                    math_req_a_w = {4{attributes_r[0][127:96]}};
                    math_req_b_w = {64'b0, attributes_r[0][95:64] ^ 32'h80000000,
                        attributes_r[0][95:64]};
                end
                default: math_req_valid_w = 1'b0;
            endcase
        end
    end
    edrv32_gpu2_geom_math u_math (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .req_valid_i(math_req_valid_w && !gpu_stop_i),
        .req_ready_o(math_ready_w),
        .req_op_i(math_req_op_w),
        .req_a_i(math_req_a_w),
        .req_b_i(math_req_b_w),
        .req_c_i(math_req_c_w),
        .req_tag_i(math_req_tag_w),
        .resp_valid_o(math_valid_w),
        .resp_data_o(math_data_w),
        .resp_tag_o(math_tag_w),
        .phase_ready_o(math_phase_ready_w)
    );
    edrv32_gpu2_geom_assemble u_assemble (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .draw_valid_i(draw_start_w),
        .draw_ready_o(assembler_ready_w),
        .draw_kind_i(draw_kind_i),
        .draw_count_i(draw_count_i),
        .prim_valid_o(assembler_valid_w),
        .prim_ready_i(state_r == S_PRIMITIVE),
        .prim_size_o(assembler_size_w),
        .prim_provoking_o(assembler_provoking_w),
        .prim_pos0_o(assembler_position0_w),
        .prim_pos1_o(assembler_position1_w),
        .prim_pos2_o(assembler_position2_w),
        .idle_o(assembler_idle_w)
    );
    edrv32_gpu2_geom_index u_index (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .clear_i(draw_start_w),
        .lookup_valid_i(state_r == S_LOOKUP),
        .lookup_ready_o(index_ready_w),
        .lookup_index_i(input_index_r),
        .result_valid_o(index_result_valid_w),
        .result_ready_i(state_r == S_LOOKUP_WAIT),
        .result_hit_o(index_hit_w),
        .result_slot_o(index_slot_w),
        .insert_i(state_r == S_RESERVE),
        .insert_index_i(input_index_r),
        .insert_slot_o(index_insert_slot_w)
    );
    assign attr_read_w = clip_read_w;
    edrv32_gpu2_geom_pending u_pending (
        .clk_i(clk_i),
        .write_i(state_r == S_QUEUE_PUSH),
        .write_index_i(queue_count_r[3:0]),
        .write_slot0_i(slot_r[0]),
        .write_slot1_i(slot_r[1]),
        .write_slot2_i(slot_r[2]),
        .write_size_i(front_size_r),
        .write_provoking_i(front_provoking_r),
        .write_saved_i(front_saved_r),
        .read_index_i(queue_read_r),
        .read_slot0_o(queue_slot0_w),
        .read_slot1_o(queue_slot1_w),
        .read_slot2_o(queue_slot2_w),
        .read_size_o(queue_size_w),
        .read_provoking_o(queue_provoking_w),
        .read_saved_o(queue_saved_w),
        .count_i(queue_count_r),
        .victim_i(index_insert_slot_w),
        .victim_busy_o(queue_victim_w)
    );
    // Two 14:1 six-bit selectors. Each context_idx owns one six-bit register word.
    function [5:0] select_context;
        input [3:0] index_i;
        begin
            select_context = context_slots_w[0 +: 6];
            case (index_i)
                4'd0: select_context = context_slots_w[0 +: 6];
                4'd1: select_context = context_slots_w[6 +: 6];
                4'd2: select_context = context_slots_w[12 +: 6];
                4'd3: select_context = context_slots_w[18 +: 6];
                4'd4: select_context = context_slots_w[24 +: 6];
                4'd5: select_context = context_slots_w[30 +: 6];
                4'd6: select_context = context_slots_w[36 +: 6];
                4'd7: select_context = context_slots_w[42 +: 6];
                4'd8: select_context = context_slots_w[48 +: 6];
                4'd9: select_context = context_slots_w[54 +: 6];
                4'd10: select_context = context_slots_w[60 +: 6];
                4'd11: select_context = context_slots_w[66 +: 6];
                4'd12: select_context = context_slots_w[72 +: 6];
                4'd13: select_context = context_slots_w[78 +: 6];
                default: select_context = context_slots_w[0 +: 6];
            endcase
        end
    endfunction
    genvar context_idx;
    generate
        for (context_idx = 0; context_idx < 14; context_idx = context_idx + 1) begin : g_context
            localparam [3:0] CONTEXT = context_idx;
            reg [5:0] context_slot_r;
            always @(posedge clk_i) begin
                if (state_r == S_RESERVE && batch_count_r[3:0] == CONTEXT)
                    context_slot_r <= front_miss_slot_r;
            end
            assign context_slots_w[context_idx*6 +: 6] = context_slot_r;
        end
    endgenerate
    edrv32_gpu2_geom_fields u_cache (
        .clk_i(clk_i),
        .wr_en_i(cache_write_w),
        .wr_addr_i(cache_write_addr_w),
        .wr_data_i(cache_write_data_w),
        .rd_addr_i(cache_read_addr_w),
        .rd_data_o(cache_read_w)
    );
    edrv32_gpu2_geom_vertex u_vertex (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .program_write_i(program_write_i),
        .program_addr_i(program_addr_i),
        .program_data_i(program_data_i),
        .program_scan_enable_i(state_r == S_SCAN_ADDR),
        .program_scan_addr_i(scan_pc_r),
        .program_scan_data_o(scan_data_w),
        .constant_write_i(constant_write_i),
        .constant_addr_i(constant_addr_i),
        .constant_data_i(constant_data_i),
        .start_valid_i(state_r == S_VERTEX_START),
        .start_ready_o(vertex_ready_w),
        .start_entry_i(geometry_r[12][9:0]),
        .phase_ready_i(math_phase_ready_w),
        .done_valid_o(vertex_done_w),
        .done_ready_i(state_r == S_VERTEX_WAIT),
        .attr_context_o(vertex_attr_context_w),
        .attr_index_o(vertex_attr_index_w),
        .attr_request_o(vertex_attr_request_w),
        .attr_valid_i(1'b1),
        .attr_data_i(attr_read_w),
        .store_valid_o(vertex_store_valid_w),
        .store_context_o(vertex_store_context_w),
        .store_index_o(vertex_store_index_w),
        .store_data_o(vertex_store_data_w),
        .math_valid_o(vertex_math_valid_w),
        .math_ready_i(math_ready_w),
        .math_op_o(vertex_math_op_w),
        .math_a_o(vertex_math_a_w),
        .math_b_o(vertex_math_b_w),
        .math_c_o(vertex_math_c_w),
        .math_tag_o(vertex_math_tag_w),
        .math_valid_i(math_valid_w && vertex_active_w),
        .math_data_i(math_data_w),
        .math_tag_i(math_tag_w),
        .active_o(vertex_active_w)
    );
    edrv32_gpu2_geom_clip u_clip (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .host_write_i(clip_write_w),
        .host_write_addr_i(clip_write_addr_w),
        .host_write_data_i(clip_write_data_w),
        .host_read_addr_i(clip_read_addr_w),
        .host_read_data_o(clip_read_w),
        .start_valid_i(state_r == S_CLIP_START),
        .start_ready_o(clip_ready_w),
        .start_size_i(size_r),
        .start_user_i(geometry_r[12][12]),
        .done_valid_o(clip_done_w),
        .done_ready_i(state_r == S_TRI_NEXT && (size_r != 2'd3
            || fan_r + 4'd2 >= final_count_r)),
        .done_count_o(clip_count_w),
        .done_bank_o(clip_bank_w),
        .done_clipped_o(clip_clipped_w),
        .math_valid_o(clip_math_valid_w),
        .math_ready_i(math_ready_w),
        .math_op_o(clip_math_op_w),
        .math_a_o(clip_math_a_w),
        .math_b_o(clip_math_b_w),
        .math_valid_i(math_valid_w && clip_owner_w),
        .math_data_i(math_data_w)
    );
    edrv32_gpu2_geom_project u_project (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .req_valid_i(state_r == S_PROJECT_START),
        .req_ready_o(project_ready_w),
        .req_position_i(attributes_r[0]),
        .req_color_i(geometry_r[12][11] && clipped_r ? provoking_color_r : attributes_r[1]),
        .req_back_color_i(geometry_r[12][11] && clipped_r ? provoking_back_r : attributes_r[2]),
        .req_tex0_i(attributes_r[3]),
        .req_tex1_i(attributes_r[4]),
        .req_fog_i(attributes_r[5][31:0]),
        .req_extended_i(geometry_r[12][10]),
        .req_tex_enable_i(tex_enable_r),
        .req_scale_i(scale_r),
        .req_offset_i(offset_r),
        .resp_valid_o(project_valid_w),
        .resp_ready_i(write_ready_w && state_r == S_PROJECT_DATA),
        .resp_data_o(project_data_w),
        .resp_last_o(project_last_w),
        .resp_x_o(project_x_w),
        .resp_y_o(project_y_w),
        .math_valid_o(project_math_valid_w),
        .math_ready_i(math_ready_w),
        .math_op_o(project_math_op_w),
        .math_a_o(project_math_a_w),
        .math_b_o(project_math_b_w),
        .math_c_o(project_math_c_w),
        .math_valid_i(math_valid_w && project_owner_w),
        .math_data_i(math_data_w)
    );
    edrv32_gpu2_geom_write u_write (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .in_valid_i(project_valid_w && state_r == S_PROJECT_DATA),
        .in_ready_o(write_ready_w),
        .in_addr_i(record_address_r),
        .in_data_i(project_data_w),
        .in_last_i(project_last_w),
        .done_o(write_done_w),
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
    edrv32_gpu2_geom_area u_area (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .req_valid_i(state_r == S_AREA),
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
        .resp_ready_i(state_r == S_AREA_WAIT),
        .resp_area_o(area_value_w),
        .resp_discard_o(area_discard_w)
    );
    edrv32_gpu2_geom_bbox u_bbox (
        .clk_i(clk_i),
        .rst_n_i(unit_rst_n_w),
        .req_valid_i(state_r == S_BBOX),
        .req_ready_o(bbox_ready_w),
        .req_size_i(size_r),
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
        .resp_ready_i(state_r == S_BBOX_WAIT),
        .resp_empty_o(bbox_empty_w),
        .resp_x0_o(bbox_x0_w),
        .resp_y0_o(bbox_y0_w),
        .resp_x1_o(bbox_x1_w),
        .resp_y1_o(bbox_y1_w)
    );
    wire [3:0] nonnegative_w;
    genvar lane;
    generate
        for (lane = 0; lane < 4; lane = lane + 1) begin : g_distance_sign
            wire [31:0] distance_w;
            assign distance_w = math_data_w[lane*32 +: 32];
            assign nonnegative_w[lane] = !distance_w[31] || distance_w[30:0] == 0;
        end
    endgenerate
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            vertex_r <= 2'b0;
            front_valid_r <= 1'b0;
            front_saved_r <= 3'b0;
            batch_count_r <= 5'b0;
            queue_count_r <= 5'b0;
            queue_read_r <= 4'b0;
            input_context_r <= 4'b0;
            writeback_context_r <= 4'b0;
            emit_vertex_r <= 2'b0;
            emit_saved_r <= 3'b0;
            save_vertex_r <= 2'b0;
            save_partial_r <= 1'b0;
            resume_r <= S_PRIMITIVE;
            field_r <= 3'b0;
            used_attributes_r <= 6'b0;
            fetched_attributes_r <= 6'b0;
            tex_enable_r <= 2'b0;
            attribute_r <= 3'b0;
            component_r <= 2'b0;
            address_step_r <= 3'b0;
            scan_pc_r <= 10'b0;
            inside_r <= 1'b0;
            clipped_r <= 1'b0;
            final_bank_r <= 1'b0;
            final_count_r <= 4'b0;
            final_vertex_r <= 4'b0;
            fan_r <= 4'd1;
            triangle_vertex_r <= 2'b0;
            record_present_r <= 1'b0;
            tile_x_r <= 5'b0;
            tile_y_r <= 5'b0;
            row_base_r <= 8'b0;
            row_count_r <= 5'b0;
            read_pending_r <= 1'b0;
            cfg_done_o <= 1'b0;
            done_o <= 1'b0;
            perf_o <= 20'b0;
        end else begin
            cfg_done_o <= 1'b0;
            done_o <= 1'b0;
            perf_o <= {4'b0, 3'b0, vertex_active_w, 12'b0};
            if (grd_arvalid_o && grd_arready_i) read_pending_r <= 1'b1;
            if (grd_rvalid_i && grd_rlast_i) read_pending_r <= 1'b0;
            if (vertex_store_valid_w && {1'b0, vertex_store_context_w} < batch_count_r) begin
                if (vertex_store_index_w == 3'd3) tex_enable_r[0] <= 1'b1;
                if (vertex_store_index_w == 3'd4) tex_enable_r[1] <= 1'b1;
            end
            if (gpu_stop_i) begin
                if (quiet_o) state_r <= S_IDLE;
            end else begin
                case (state_r)
                    S_IDLE: begin
                        if (cfg_valid_i && cfg_beat_i == 2'd3) state_r <= S_CFG_ADD;
                        if (draw_start_w) begin
                            scan_pc_r <= geometry_r[12][9:0];
                            used_attributes_r <= 6'b0;
                            front_valid_r <= 1'b0;
                            front_saved_r <= 3'b0;
                            batch_count_r <= 5'b0;
                            queue_count_r <= 5'b0;
                            queue_read_r <= 4'b0;
                            state_r <= S_SCAN_ADDR;
                        end
                    end
                    S_CFG_ADD: if (math_ready_w) state_r <= S_CFG_ADD_WAIT;
                    S_CFG_ADD_WAIT: if (math_valid_w) state_r <= S_CFG_MUL;
                    S_CFG_MUL: if (math_ready_w) state_r <= S_CFG_MUL_WAIT;
                    S_CFG_MUL_WAIT: begin
                        if (math_valid_w) begin
                            cfg_done_o <= 1'b1;
                            state_r <= S_IDLE;
                        end
                    end
                    S_SCAN_ADDR: state_r <= S_SCAN_CAPTURE;
                    S_SCAN_CAPTURE: begin
                        if (scan_data_w[4:0] == 5'd14)
                            used_attributes_r[scan_data_w[32:30]] <= 1'b1;
                        scan_pc_r <= scan_pc_r + 10'd1;
                        state_r <= scan_data_w[4:0] == 0 ? S_PRIMITIVE : S_SCAN_ADDR;
                    end
                    S_PRIMITIVE: begin
                        vertex_r <= 2'd0;
                        if (assembler_valid_w) begin
                            front_valid_r <= 1'b1;
                            front_saved_r <= 3'b0;
                            state_r <= S_INDEX;
                        end
                        else if (assembler_idle_w) begin
                            resume_r <= S_FINISH;
                            save_partial_r <= 1'b0;
                            state_r <= S_FLUSH;
                        end
                    end
                    S_INDEX: state_r <= indexed_r ? S_INDEX_AR : S_LOOKUP;
                    S_INDEX_AR: if (grd_arready_i) state_r <= S_INDEX_R;
                    S_INDEX_R: if (grd_rvalid_i) state_r <= S_LOOKUP;
                    S_LOOKUP: if (index_ready_w) state_r <= S_LOOKUP_WAIT;
                    S_LOOKUP_WAIT: begin
                        if (index_result_valid_w) begin
                            if (index_hit_w) state_r <= S_FRONT_NEXT;
                            else begin
                                front_miss_slot_r <= index_insert_slot_w;
                                perf_o[19:16] <= 4'd1;
                                state_r <= S_VICTIM;
                            end
                        end
                    end
                    S_VICTIM: begin
                        if (queue_victim_w || partial_victim_w) begin
                            resume_r <= S_RESERVE;
                            save_partial_r <= vertex_r != 0;
                            state_r <= S_FLUSH;
                        end else state_r <= S_RESERVE;
                    end
                    S_RESERVE: begin
                        input_context_r <= batch_count_r[3:0];
                        batch_count_r <= batch_count_r + 5'd1;
                        field_r <= 3'd0;
                        fetched_attributes_r <= 6'b0;
                        state_r <= S_ZERO;
                    end
                    S_ZERO: begin
                        field_r <= field_r + 3'd1;
                        if (field_r == 3'd6) state_r <= S_ATTR_NEXT;
                    end
                    S_ATTR_NEXT: begin
                        attribute_r <= next_attribute_w;
                        state_r <= missing_attributes_w == 0 ? S_FRONT_NEXT : S_ATTR_SETUP;
                    end
                    S_ATTR_SETUP: begin
                        address_step_r <= 3'd0;
                        component_r <= 2'd0;
                        state_r <= S_ATTR_ADDR;
                    end
                    S_ATTR_ADDR: begin
                        address_step_r <= address_step_r + 3'd1;
                        if (address_step_r == 3'd7) state_r <= S_ATTR_AR;
                    end
                    S_ATTR_AR: if (grd_arready_i) state_r <= S_ATTR_R;
                    S_ATTR_R: begin
                        if (grd_rvalid_i) begin
                            component_r <= component_r + 2'd1;
                            state_r <= {1'b0, component_r} + 3'd1 == component_count_r
                                ? S_ATTR_STORE : S_ATTR_AR;
                        end
                    end
                    S_ATTR_STORE: begin
                        fetched_attributes_r[attribute_r] <= 1'b1;
                        state_r <= S_ATTR_NEXT;
                    end
                    S_VERTEX_START: if (vertex_ready_w) state_r <= S_VERTEX_WAIT;
                    S_VERTEX_WAIT: begin
                        if (vertex_done_w) begin
                            field_r <= 3'd0;
                            perf_o[3:0] <= batch_count_r[3:0];
                            inside_r <= 1'b1;
                            state_r <= S_LOAD_READ;
                        end
                    end
                    S_LOAD_READ: state_r <= S_LOAD_CAPTURE;
                    S_LOAD_CAPTURE: begin
                        field_r <= field_r + 3'd1;
                        if (field_r == 3'd6) state_r <= clipped_r
                            ? S_PROJECT_START : S_INSIDE_XY;
                    end
                    S_INSIDE_XY: if (math_ready_w) state_r <= S_INSIDE_XY_WAIT;
                    S_INSIDE_XY_WAIT: begin
                        if (math_valid_w) begin
                            inside_r <= &nonnegative_w;
                            state_r <= S_INSIDE_Z;
                        end
                    end
                    S_INSIDE_Z: if (math_ready_w) state_r <= S_INSIDE_Z_WAIT;
                    S_INSIDE_Z_WAIT: begin
                        if (math_valid_w) begin
                            record_present_r <= inside_r && (&nonnegative_w[1:0])
                                && !attributes_r[0][127] && attributes_r[0][126:96] != 0
                                && (!geometry_r[12][12] || !attributes_r[6][31]
                                    || attributes_r[6][30:0] == 0);
                            state_r <= inside_r && (&nonnegative_w[1:0])
                                && !attributes_r[0][127] && attributes_r[0][126:96] != 0
                                && (!geometry_r[12][12] || !attributes_r[6][31]
                                    || attributes_r[6][30:0] == 0)
                                ? S_PROJECT_START : S_CACHE_META;
                        end
                    end
                    S_PROJECT_START: if (project_ready_w) state_r <= S_PROJECT_DATA;
                    S_PROJECT_DATA: begin
                        if (project_valid_w && write_ready_w && project_last_w)
                            state_r <= S_PROJECT_WRITE;
                    end
                    S_PROJECT_WRITE: begin
                        if (write_done_w) begin
                            record_present_r <= 1'b1;
                            state_r <= clipped_r ? S_FINAL_META_WRITE : S_CACHE_META;
                        end
                    end
                    S_CACHE_META: state_r <= S_WRITEBACK_NEXT;
                    S_WRITEBACK_NEXT: begin
                        field_r <= 3'd0;
                        inside_r <= 1'b1;
                        writeback_context_r <= writeback_context_r + 4'd1;
                        if ({1'b0, writeback_context_r} + 5'd1 < batch_count_r)
                            state_r <= S_LOAD_READ;
                        else if (save_partial_r) begin
                            save_vertex_r <= 2'd0;
                            state_r <= S_SAVE_READ;
                        end else if (queue_count_r != 0) begin
                            queue_read_r <= 4'd0;
                            state_r <= S_QUEUE_READ;
                        end else state_r <= S_FLUSH_END;
                    end
                    S_FRONT_NEXT: begin
                        vertex_r <= vertex_r + 2'd1;
                        if (vertex_r + 2'd1 == front_size_r) state_r <= S_QUEUE_PUSH;
                        else if (batch_count_r == 5'd14) begin
                            resume_r <= S_INDEX;
                            save_partial_r <= 1'b0;
                            state_r <= S_FLUSH;
                        end else state_r <= S_INDEX;
                    end
                    S_QUEUE_PUSH: begin
                        queue_count_r <= queue_count_r + 5'd1;
                        front_valid_r <= 1'b0;
                        if (batch_count_r == 5'd14 || queue_count_r == 5'd13
                            || front_saved_r != 0) begin
                            resume_r <= S_PRIMITIVE;
                            save_partial_r <= 1'b0;
                            state_r <= S_FLUSH;
                        end else state_r <= S_PRIMITIVE;
                    end
                    S_FLUSH: begin
                        clipped_r <= 1'b0;
                        field_r <= 3'd0;
                        writeback_context_r <= 4'd0;
                        inside_r <= 1'b1;
                        if (batch_count_r != 0) begin
                            tex_enable_r <= 2'b0;
                            state_r <= S_VERTEX_START;
                        end else if (save_partial_r) begin
                            save_vertex_r <= 2'd0;
                            state_r <= S_SAVE_READ;
                        end else if (queue_count_r != 0) begin
                            queue_read_r <= 4'd0;
                            state_r <= S_QUEUE_READ;
                        end else state_r <= S_FLUSH_END;
                    end
                    S_SAVE_READ: state_r <= S_SAVE_WRITE;
                    S_SAVE_WRITE: begin
                        field_r <= field_r + 3'd1;
                        if (field_r == 3'd7) begin
                            front_saved_r[save_vertex_r] <= 1'b1;
                            save_vertex_r <= save_vertex_r + 2'd1;
                            if (save_vertex_r + 2'd1 == save_count_w) begin
                                save_partial_r <= 1'b0;
                                queue_read_r <= 4'd0;
                                state_r <= queue_count_r != 0 ? S_QUEUE_READ : S_FLUSH_END;
                            end else state_r <= S_SAVE_READ;
                        end else state_r <= S_SAVE_READ;
                    end
                    S_QUEUE_READ: state_r <= S_QUEUE_CAPTURE;
                    S_QUEUE_CAPTURE: begin
                        emit_vertex_r <= 2'd0;
                        emit_saved_r <= queue_saved_w;
                        field_r <= 3'd0;
                        clipped_r <= 1'b0;
                        state_r <= S_COPY_READ;
                    end
                    S_COPY_READ: state_r <= S_COPY_WRITE;
                    S_COPY_WRITE: begin
                        field_r <= field_r + 3'd1;
                        if (field_r == 3'd7) begin
                            emit_vertex_r <= emit_vertex_r + 2'd1;
                            if (emit_vertex_r + 2'd1 == size_r) state_r <= S_CLIP_START;
                            else state_r <= S_COPY_READ;
                        end else state_r <= S_COPY_READ;
                    end
                    S_CLIP_START: if (clip_ready_w) state_r <= S_CLIP_WAIT;
                    S_CLIP_WAIT: begin
                        if (clip_done_w) begin
                            final_count_r <= clip_count_w;
                            final_bank_r <= clip_bank_w;
                            clipped_r <= clip_clipped_w;
                            final_vertex_r <= 4'd0;
                            fan_r <= 4'd1;
                            state_r <= clip_count_w < {2'b0, size_r}
                                ? S_TRI_NEXT : S_FINAL_META_READ;
                        end
                    end
                    S_FINAL_META_READ: state_r <= S_FINAL_META_CHECK;
                    S_FINAL_META_CHECK: begin
                        field_r <= 3'd0;
                        state_r <= clip_read_w[96] && !(geometry_r[12][11] && clipped_r)
                            ? S_FINAL_NEXT : S_LOAD_READ;
                    end
                    S_FINAL_META_WRITE: state_r <= S_FINAL_NEXT;
                    S_FINAL_NEXT: begin
                        final_vertex_r <= final_vertex_r + 4'd1;
                        if (final_vertex_r == final_count_r - 4'd1) begin
                            triangle_vertex_r <= 2'd0;
                            state_r <= S_TRI_META_READ;
                        end else state_r <= S_FINAL_META_READ;
                    end
                    S_TRI_META_READ: state_r <= S_TRI_META_CAPTURE;
                    S_TRI_META_CAPTURE: begin
                        triangle_vertex_r <= triangle_vertex_r + 2'd1;
                        if (triangle_vertex_r + 2'd1 == size_r)
                            state_r <= size_r == 2'd3 ? S_AREA : S_BBOX;
                        else state_r <= S_TRI_META_READ;
                    end
                    S_AREA: if (area_ready_w) state_r <= S_AREA_WAIT;
                    S_AREA_WAIT: begin
                        if (area_valid_w) begin
                            if (area_value_w != 0) perf_o[7:4] <= 4'd1;
                            state_r <= area_discard_w ? S_TRI_NEXT : S_BBOX;
                        end
                    end
                    S_BBOX: if (bbox_ready_w) state_r <= S_BBOX_WAIT;
                    S_BBOX_WAIT: begin
                        if (bbox_valid_w) begin
                            tile_x_r <= bbox_x0_w;
                            tile_y_r <= bbox_y0_w;
                            row_count_r <= 5'd0;
                            row_base_r <= 8'd0;
                            state_r <= bbox_empty_w ? S_TRI_NEXT : S_BIN_ROW;
                        end
                    end
                    S_BIN_ROW: begin
                        if (row_count_r == tile_y0_r) state_r <= S_BIN;
                        else begin
                            row_count_r <= row_count_r + 5'd1;
                            row_base_r <= row_base_r + {3'b0, columns_r};
                        end
                    end
                    S_BIN: if (bin_ready_i) state_r <= S_BIN_WAIT;
                    S_BIN_WAIT: begin
                        if (bin_done_i) begin
                            perf_o[11:8] <= 4'd1;
                            if (tile_x_r == tile_x1_r) begin
                                tile_x_r <= tile_x0_r;
                                tile_y_r <= tile_y_r + 5'd1;
                                row_base_r <= row_base_r + {3'b0, columns_r};
                                state_r <= tile_y_r == tile_y1_r ? S_TRI_NEXT : S_BIN;
                            end else begin
                                tile_x_r <= tile_x_r + 5'd1;
                                state_r <= S_BIN;
                            end
                        end
                    end
                    S_TRI_NEXT: begin
                        fan_r <= fan_r + 4'd1;
                        triangle_vertex_r <= 2'd0;
                        if (size_r != 2'd3 || fan_r + 4'd2 >= final_count_r)
                            state_r <= S_QUEUE_NEXT;
                        else state_r <= S_TRI_META_READ;
                    end
                    S_QUEUE_NEXT: begin
                        queue_read_r <= queue_read_r + 4'd1;
                        state_r <= {1'b0, queue_read_r} + 5'd1 == queue_count_r
                            ? S_FLUSH_END : S_QUEUE_READ;
                    end
                    S_FLUSH_END: begin
                        batch_count_r <= 5'd0;
                        queue_count_r <= 5'd0;
                        queue_read_r <= 4'd0;
                        save_partial_r <= 1'b0;
                        if (!front_valid_r) front_saved_r <= 3'b0;
                        state_r <= resume_r;
                    end
                    S_FINISH: begin
                        done_o <= 1'b1;
                        state_r <= S_IDLE;
                    end
                    default: state_r <= S_IDLE;
                endcase
            end
        end
    end
    integer cfg_word;
    always @(posedge clk_i) begin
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
        else if (state_r == S_PROJECT_START && project_ready_w && !clipped_r)
            vertex_address_r <= vertex_address_r + (geometry_r[12][10] ? 32'd128 : 32'd64);
        if (frame_start_w) clip_address_r <= frame_clip_i;
        else if (draw_start_w && geometry_r[12][10])
            clip_address_r <= (clip_address_r + 32'd127) & 32'hffffff80;
        else if (state_r == S_PROJECT_START && project_ready_w && clipped_r)
            clip_address_r <= clip_address_r + (geometry_r[12][10] ? 32'd128 : 32'd64);
        if (draw_start_w) begin
            indexed_r <= draw_indexed_i;
            index_base_r <= draw_index_base_i;
            first_r <= draw_first_i;
        end
        if (state_r == S_CFG_ADD_WAIT && math_valid_w) depth_temporary_r <= math_data_w;
        if (state_r == S_CFG_MUL_WAIT && math_valid_w) begin
            scale_r <= {math_data_w[31:0], viewport_scale_y_fp_w, viewport_scale_x_fp_w};
            offset_r <= {math_data_w[63:32], viewport_offset_y_fp_w, viewport_offset_x_fp_w};
        end
        if (state_r == S_PRIMITIVE && assembler_valid_w) begin
            position_r[0] <= assembler_position0_w;
            position_r[1] <= assembler_position1_w;
            position_r[2] <= assembler_position2_w;
            front_size_r <= assembler_size_w;
            front_provoking_r <= assembler_provoking_w;
        end
        if (state_r == S_QUEUE_CAPTURE) begin
            emit_slot_r[0] <= queue_slot0_w;
            emit_slot_r[1] <= queue_slot1_w;
            emit_slot_r[2] <= queue_slot2_w;
            size_r <= queue_size_w;
            provoking_r <= queue_provoking_w;
        end
        if (state_r == S_INDEX) begin
            input_index_r <= first_r + primitive_position_w;
            read_address_r <= index_base_r + {primitive_position_w[30:0], 1'b0};
        end else if (state_r == S_ATTR_ADDR && address_step_r == 3'd7)
            read_address_r <= address_sum_w;
        else if (state_r == S_ATTR_R && grd_rvalid_i) read_address_r <= read_address_r + 32'd4;
        if (state_r == S_INDEX_R && grd_rvalid_i) input_index_r <= {16'b0, selected_index_w};
        if (state_r == S_LOOKUP_WAIT && index_result_valid_w && index_hit_w)
            slot_r[vertex_r] <= index_slot_w;
        else if (state_r == S_RESERVE) slot_r[vertex_r] <= front_miss_slot_r;
        if (state_r == S_FLUSH || state_r == S_WRITEBACK_NEXT)
            miss_slot_r <= writeback_slot_w;
        if (state_r == S_ATTR_SETUP) begin
            address_accumulator_r <= geometry_r[{1'b0, attribute_r, 1'b0}];
            address_stride_r <= geometry_r[{1'b0, attribute_r, 1'b1}][7:0];
            address_multiplicand_r <= input_index_r;
            component_count_r <= {1'b0, geometry_r[{1'b0, attribute_r, 1'b1}][9:8]} + 3'd1;
            attribute_data_r <= {32'h3f800000, 96'b0};
        end else if (state_r == S_ATTR_ADDR) begin
            address_accumulator_r <= address_sum_w;
            address_multiplicand_r <= {address_multiplicand_r[30:0], 1'b0};
            address_stride_r <= {1'b0, address_stride_r[7:1]};
        end
        if (state_r == S_ATTR_R && grd_rvalid_i) begin
            case (component_r)
                2'd0: attribute_data_r[31:0] <= selected_word_w;
                2'd1: attribute_data_r[63:32] <= selected_word_w;
                2'd2: attribute_data_r[95:64] <= selected_word_w;
                2'd3: attribute_data_r[127:96] <= selected_word_w;
                default: attribute_data_r[31:0] <= selected_word_w;
            endcase
        end
        if (state_r == S_LOAD_CAPTURE) attributes_r[field_r] <= clipped_r
            ? clip_read_w : cache_read_w;
        if (state_r == S_COPY_READ) begin
            if (emit_vertex_r == provoking_r && field_r == 3'd1)
                provoking_color_r <= emit_saved_r[emit_vertex_r] ? clip_read_w : cache_read_w;
            if (emit_vertex_r == provoking_r && field_r == 3'd2)
                provoking_back_r <= emit_saved_r[emit_vertex_r] ? clip_read_w : cache_read_w;
        end
        if (state_r == S_PROJECT_START) record_address_r <= clipped_r
            ? clip_address_r : vertex_address_r;
        if (state_r == S_INSIDE_Z_WAIT && math_valid_w) begin
            record_meta_address_r <= 32'b0;
            record_x_r <= 32'b0;
            record_y_r <= 32'b0;
        end else if (state_r == S_PROJECT_WRITE && write_done_w) begin
            record_meta_address_r <= record_address_r;
            record_x_r <= project_x_w;
            record_y_r <= project_y_w;
        end
        if (state_r == S_TRI_META_CAPTURE) begin
            triangle_address_r[triangle_vertex_r] <= clip_read_w[31:0];
            triangle_x_r[triangle_vertex_r] <= clip_read_w[63:32];
            triangle_y_r[triangle_vertex_r] <= clip_read_w[95:64];
        end
        if (state_r == S_BBOX_WAIT && bbox_valid_w) begin
            tile_x0_r <= bbox_x0_w;
            tile_y0_r <= bbox_y0_w;
            tile_x1_r <= bbox_x1_w;
            tile_y1_r <= bbox_y1_w;
        end
    end
    wire unused_ports_w;
    assign unused_ports_w = ^{assembler_ready_w, vertex_attr_context_w,
        vertex_attr_request_w, vertex_store_context_w, grd_rresp_i, clip_read_w[127:97],
        scan_data_w[63:33], scan_data_w[29:5]};
endmodule
