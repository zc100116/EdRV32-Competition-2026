// File: edrv32_gpu2_tile_setup.v
// Spec: gpu-v2-spec 2.6; G2-08 B1 fixed setup, ten ordered contexts.
// Description: Fixed common frontend and II2 source48 pipeline, seven shared SDP72 DRMs.
//              Cached FP32 rows decouple vertex reads; compact head/next raster headers.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_setup (
    input wire clk_i,
    input wire rst_n_i,
    input wire reference_valid_i,
    output wire reference_ready_o,
    input wire [15:0] reference_attributes_i,
    output wire [3:0] reference_context_o,
    input wire header_valid_i,
    output wire header_ready_o,
    input wire [3:0] header_context_i,
    input wire [17:0] header_dx1_i,
    input wire [17:0] header_dy1_i,
    input wire [17:0] header_dx2_i,
    input wire [17:0] header_dy2_i,
    input wire [17:0] header_offset_x_i,
    input wire [17:0] header_offset_y_i,
    input wire [6:0] header_tile_x_i,
    input wire [6:0] header_tile_y_i,
    input wire header_clockwise_i,
    input wire offset_valid_i,
    output wire offset_ready_o,
    input wire [3:0] offset_context_i,
    input wire [48:0] offset_a_i,
    input wire [32:0] offset_b_i,
    output wire offset_result_valid_o,
    output wire [81:0] offset_product_o,
    output wire request_valid_o,
    input wire request_ready_i,
    output wire [5:0] request_slot_o,
    output wire [3:0] request_attribute_o,
    output wire request_last_o,
    input wire source_valid_i,
    input wire source_last_i,
    input wire [5:0] source_slot_i,
    input wire [3:0] source_attribute_i,
    input wire [95:0] source_values_i,
    output wire orientation_valid_o,
    output wire [3:0] orientation_context_o,
    output wire orientation_back_o,
    output wire orientation_degenerate_o,
    output wire head_valid_o,
    output wire head_ready_o,
    output wire head_degenerate_o,
    output wire [3:0] head_context_o,
    output wire [13:0] head_tile_relative_o,
    input wire head_retire_i,
    output wire [36:0] edge0_o,
    output wire [21:0] step_x0_o,
    output wire [21:0] step_y0_o,
    output wire [36:0] edge1_o,
    output wire [21:0] step_x1_o,
    output wire [21:0] step_y1_o,
    output wire [36:0] edge2_o,
    output wire [21:0] step_x2_o,
    output wire [21:0] step_y2_o,
    output wire [2:0] top_left_o,
    input wire plane_read_valid_i,
    input wire [3:0] plane_read_attribute_i,
    output wire plane_read_valid_o,
    output wire [3:0] plane_read_attribute_o,
    output wire [47:0] plane_read_start_o,
    output wire [47:0] plane_read_gx_o,
    output wire [47:0] plane_read_gy_o,
    output wire [9:0] plane_read_exponent_o,
    output wire busy_o,
    input wire gpu_stop_i
);
    function [3:0] next_context;
        input [3:0] context_i;
        begin next_context = context_i == 4'd9 ? 4'b0 : context_i+4'd1; end
    endfunction
    function [2:0] first_eight;
        input [7:0] bits_i;
        begin
            first_eight = bits_i[0] ? 3'd0 : bits_i[1] ? 3'd1 :
                bits_i[2] ? 3'd2 : bits_i[3] ? 3'd3 : bits_i[4] ? 3'd4 :
                bits_i[5] ? 3'd5 : bits_i[6] ? 3'd6 : bits_i[7] ? 3'd7 : 3'd0;
        end
    endfunction
    function [3:0] first_attribute;
        input [15:0] mask_i;
        begin first_attribute = (|mask_i[7:0]) ? {1'b0,first_eight(mask_i[7:0])} :
            {1'b1,first_eight(mask_i[15:8])}; end
    endfunction
    reg [3:0] head_r;
    reg [3:0] tail_r;
    reg [3:0] count_r;
    reg [3:0] fetch_r;
    reg request_valid_r;
    reg [5:0] request_slot_r;
    reg [3:0] request_attribute_r;
    reg request_last_r;
    reg [15:0] fetch_work_r;
    reg [3:0] dispatch_r;
    reg dispatch_loaded_r;
    reg next_loaded_r;
    reg dispatch_started_r;
    reg [15:0] dispatch_work_r;
    reg [15:0] next_work_r;
    reg [4:0] cooldown_r;
    reg row_valid_r;
    reg [7:0] row_tag_r;
    reg row_last_r;
    reg metadata_pending_r;
    reg [1:0] metadata_owner_r;
    wire [9:0] context_valid_w;
    wire [9:0] oriented_w;
    wire [9:0] degenerate_w;
    wire [9:0] swapped_w;
    wire [9:0] wide_w;
    wire [9:0] source_ready_w;
    wire [9:0] geometry_ready_w;
    wire [9:0] inverse_ready_w;
    wire [9:0] planes_ready_w;
    wire [9:0] fetched_w;
    wire [9:0] dispatched_w;
    wire reference_fire_w;
    wire request_fire_w;
    wire [15:0] fetch_after_w;
    wire fetch_eligible_w;
    wire fetch_skip_w;
    wire fetch_empty_w;
    wire fetch_advance_w;
    wire fetch_need_w;
    wire dispatch_eligible_w;
    wire next_eligible_w;
    wire dispatch_need_w;
    wire next_need_w;
    wire dispatch_skip_w;
    wire dispatch_advance_w;
    wire [3:0] dispatch_next_w;
    wire [3:0] dispatch_attribute_w;
    wire [15:0] dispatch_after_w;
    wire read_source_w;
    wire read_last_w;
    wire metadata_grant_w;
    wire [1:0] metadata_owner_w;
    wire [3:0] metadata_context_w;
    wire [15:0] metadata_w;
    wire [95:0] source_values_w;
    wire [95:0] row_values_w;
    wire plane_row_ready_w;
    wire plane_busy_w;
    wire plane_valid_w;
    wire [7:0] plane_tag_w;
    wire plane_last_w;
    wire [47:0] plane_start_w;
    wire [47:0] plane_gx_w;
    wire [47:0] plane_gy_w;
    wire [9:0] plane_exponent_w;
    wire geometry_valid_w;
    wire [3:0] geometry_context_w;
    wire geometry_degenerate_w;
    wire inverse_valid_w;
    wire [3:0] inverse_context_w;
    wire orientation_swapped_w;
    wire [17:0] geometry_dx1_w;
    wire [17:0] geometry_dy1_w;
    wire [17:0] geometry_dx2_w;
    wire [17:0] geometry_dy2_w;
    wire [17:0] geometry_offset_x_w;
    wire [17:0] geometry_offset_y_w;
    wire [13:0] geometry_tile_w;
    wire [31:0] geometry_inverse_w;
    wire [9:0] geometry_inverse_exponent_w;
    wire [36:0] geometry_edge0_w;
    wire [36:0] geometry_edge1_w;
    wire [36:0] geometry_edge2_w;
    wire [21:0] unused_geometry_step_x0_w;
    wire [21:0] unused_geometry_step_y0_w;
    wire [21:0] unused_geometry_step_x1_w;
    wire [21:0] unused_geometry_step_y1_w;
    wire [21:0] unused_geometry_step_x2_w;
    wire [21:0] unused_geometry_step_y2_w;
    wire [2:0] unused_geometry_top_left_w;
    wire front_busy_w;
    wire headers_busy_w;
    wire head_cached_w;
    wire [196:0] header_w;
    wire [3:0] head_next_w;
    wire [17:0] head_dx1_w;
    wire [17:0] head_dy1_w;
    wire [17:0] head_dx2_w;
    wire [17:0] head_dy2_w;
    assign reference_ready_o = count_r != 4'd10 && !gpu_stop_i;
    assign reference_context_o = tail_r;
    assign reference_fire_w = reference_valid_i && reference_ready_o;
    assign request_valid_o = request_valid_r && !gpu_stop_i;
    assign request_slot_o = request_slot_r;
    assign request_attribute_o = request_attribute_r;
    assign request_last_o = request_last_r;
    assign request_fire_w = request_valid_o && request_ready_i;
    assign fetch_after_w = fetch_work_r & ~(16'b1 << request_attribute_r);
    assign fetch_eligible_w = context_valid_w[fetch_r] && oriented_w[fetch_r] &&
        !fetched_w[fetch_r] && !request_valid_r;
    assign fetch_skip_w = fetch_eligible_w && degenerate_w[fetch_r] && !gpu_stop_i;
    assign fetch_need_w = fetch_eligible_w && !degenerate_w[fetch_r];
    assign fetch_empty_w = metadata_pending_r && metadata_owner_r == 2'd0 &&
        metadata_w == 16'b0;
    assign fetch_advance_w = fetch_skip_w || fetch_empty_w ||
        (request_fire_w && request_last_r);
    assign dispatch_next_w = next_context(dispatch_r);
    assign dispatch_eligible_w = context_valid_w[dispatch_r] && !dispatched_w[dispatch_r];
    assign next_eligible_w = context_valid_w[dispatch_next_w] && !dispatched_w[dispatch_next_w];
    assign dispatch_need_w = dispatch_eligible_w && !dispatch_loaded_r;
    assign next_need_w = dispatch_loaded_r && !next_loaded_r && !dispatch_started_r &&
        (dispatch_work_r & (dispatch_work_r-16'd1)) != 16'b0 && next_eligible_w &&
        !read_source_w;
    assign dispatch_attribute_w = first_attribute(dispatch_work_r);
    assign dispatch_after_w = dispatch_work_r & ~(16'b1 << dispatch_attribute_w);
    assign dispatch_skip_w = dispatch_loaded_r && dispatch_eligible_w &&
        oriented_w[dispatch_r] && (degenerate_w[dispatch_r] || dispatch_work_r == 16'b0) &&
        !(metadata_pending_r && metadata_owner_r == 2'd2) && !gpu_stop_i;
    assign read_source_w = dispatch_loaded_r && dispatch_eligible_w &&
        dispatch_work_r != 16'b0 && !degenerate_w[dispatch_r] &&
        source_ready_w[dispatch_r] && geometry_ready_w[dispatch_r] &&
        inverse_ready_w[dispatch_r] && !plane_row_ready_w &&
        (dispatch_started_r || cooldown_r == 5'b0) && !gpu_stop_i;
    assign read_last_w = dispatch_after_w == 16'b0;
    assign dispatch_advance_w = dispatch_skip_w || (read_source_w && read_last_w);
    assign metadata_grant_w = !metadata_pending_r &&
        (fetch_need_w || dispatch_need_w || next_need_w) && !gpu_stop_i;
    assign metadata_owner_w = fetch_need_w ? 2'd0 : dispatch_need_w ? 2'd1 : 2'd2;
    assign metadata_context_w = fetch_need_w ? fetch_r :
        dispatch_need_w ? dispatch_r : dispatch_next_w;
    assign source_values_w = {swapped_w[source_slot_i[5:2]] ? source_values_i[63:32] :
        source_values_i[95:64],swapped_w[source_slot_i[5:2]] ? source_values_i[95:64] :
        source_values_i[63:32],source_values_i[31:0]};
    assign head_next_w = next_context(head_r);
    assign head_valid_o = count_r != 4'b0 && !gpu_stop_i;
    assign head_ready_o = head_cached_w && geometry_ready_w[head_r] &&
        inverse_ready_w[head_r] && (degenerate_w[head_r] || planes_ready_w[head_r]);
    assign head_degenerate_o = degenerate_w[head_r];
    assign head_context_o = head_r;
    assign head_tile_relative_o = header_w[196:183];
    assign edge0_o = header_w[36:0];
    assign edge1_o = header_w[73:37];
    assign edge2_o = header_w[110:74];
    assign head_dx1_w = header_w[128:111];
    assign head_dy1_w = header_w[146:129];
    assign head_dx2_w = header_w[164:147];
    assign head_dy2_w = header_w[182:165];
    assign busy_o = count_r != 4'b0 || front_busy_w || plane_busy_w || headers_busy_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin head_r <= 4'b0; tail_r <= 4'b0; count_r <= 4'b0; end
        else if (gpu_stop_i) begin head_r <= 4'b0; tail_r <= 4'b0; count_r <= 4'b0; end
        else begin
            if (reference_fire_w) tail_r <= next_context(tail_r);
            if (head_retire_i) head_r <= next_context(head_r);
            count_r <= count_r+{3'b0,reference_fire_w}-{3'b0,head_retire_i};
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin metadata_pending_r <= 1'b0; metadata_owner_r <= 2'b0; end
        else if (gpu_stop_i) begin metadata_pending_r <= 1'b0; metadata_owner_r <= 2'b0; end
        else begin
            metadata_pending_r <= metadata_grant_w;
            if (metadata_grant_w) metadata_owner_r <= metadata_owner_w;
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin fetch_r <= 4'b0; request_valid_r <= 1'b0; end
        else if (gpu_stop_i) begin fetch_r <= 4'b0; request_valid_r <= 1'b0; end
        else begin
            if (fetch_advance_w) fetch_r <= next_context(fetch_r);
            if (metadata_pending_r && metadata_owner_r == 2'd0)
                request_valid_r <= |metadata_w;
            else if (request_fire_w && request_last_r) request_valid_r <= 1'b0;
        end
    end
    always @(posedge clk_i) begin
        if (metadata_pending_r && metadata_owner_r == 2'd0) begin
            fetch_work_r <= metadata_w;
            request_slot_r <= {fetch_r,2'b0};
            request_attribute_r <= first_attribute(metadata_w);
            request_last_r <= (metadata_w & (metadata_w-16'd1)) == 16'b0;
        end else if (request_fire_w) begin
            fetch_work_r <= fetch_after_w;
            if (!request_last_r) begin
                request_attribute_r <= first_attribute(fetch_after_w);
                request_last_r <= (fetch_after_w & (fetch_after_w-16'd1)) == 16'b0;
            end
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            dispatch_r <= 4'b0; dispatch_loaded_r <= 1'b0; next_loaded_r <= 1'b0;
            dispatch_started_r <= 1'b0; cooldown_r <= 5'b0; row_valid_r <= 1'b0;
        end else if (gpu_stop_i) begin
            dispatch_r <= 4'b0; dispatch_loaded_r <= 1'b0; next_loaded_r <= 1'b0;
            dispatch_started_r <= 1'b0; cooldown_r <= 5'b0; row_valid_r <= 1'b0;
        end else begin
            if (read_source_w && !dispatch_started_r)
                cooldown_r <= wide_w[dispatch_r] ? 5'd31 : 5'd29;
            else if (cooldown_r != 5'b0) cooldown_r <= cooldown_r-5'd1;
            if (read_source_w) row_valid_r <= 1'b1;
            else if (row_valid_r && plane_row_ready_w) row_valid_r <= 1'b0;
            if (dispatch_advance_w) begin
                dispatch_r <= dispatch_next_w;
                dispatch_loaded_r <= next_loaded_r;
                next_loaded_r <= 1'b0;
                dispatch_started_r <= 1'b0;
            end else begin
                if (read_source_w) dispatch_started_r <= 1'b1;
                if (metadata_pending_r && metadata_owner_r == 2'd1)
                    dispatch_loaded_r <= 1'b1;
                if (metadata_pending_r && metadata_owner_r == 2'd2)
                    next_loaded_r <= 1'b1;
            end
        end
    end
    always @(posedge clk_i) begin
        if (dispatch_advance_w) dispatch_work_r <= next_work_r;
        else if (read_source_w) dispatch_work_r <= dispatch_after_w;
        else if (metadata_pending_r && metadata_owner_r == 2'd1) dispatch_work_r <= metadata_w;
        if (metadata_pending_r && metadata_owner_r == 2'd2) next_work_r <= metadata_w;
        if (read_source_w) begin
            row_tag_r <= {dispatch_r,dispatch_attribute_w}; row_last_r <= read_last_w;
        end
    end
    genvar context_index;
    generate for (context_index = 0; context_index < 10; context_index = context_index+1) begin
        : g_context
        localparam [3:0] CONTEXT = context_index;
        reg valid_r;
        reg oriented_r;
        reg degenerate_r;
        reg swapped_r;
        reg wide_r;
        reg source_r;
        reg geometry_r;
        reg inverse_r;
        reg planes_r;
        reg fetched_r;
        reg dispatched_r;
        wire allocate_w;
        assign allocate_w = reference_fire_w && tail_r == CONTEXT;
        assign context_valid_w[context_index] = valid_r;
        assign oriented_w[context_index] = oriented_r;
        assign degenerate_w[context_index] = degenerate_r;
        assign swapped_w[context_index] = swapped_r;
        assign wide_w[context_index] = wide_r;
        assign source_ready_w[context_index] = source_r;
        assign geometry_ready_w[context_index] = geometry_r;
        assign inverse_ready_w[context_index] = inverse_r;
        assign planes_ready_w[context_index] = planes_r;
        assign fetched_w[context_index] = fetched_r;
        assign dispatched_w[context_index] = dispatched_r;
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) begin
                valid_r <= 1'b0; oriented_r <= 1'b0; degenerate_r <= 1'b0;
                source_r <= 1'b0; geometry_r <= 1'b0; inverse_r <= 1'b0; planes_r <= 1'b0;
                fetched_r <= 1'b0; dispatched_r <= 1'b0;
            end else if (gpu_stop_i) begin
                valid_r <= 1'b0; oriented_r <= 1'b0; degenerate_r <= 1'b0;
                source_r <= 1'b0; geometry_r <= 1'b0; inverse_r <= 1'b0; planes_r <= 1'b0;
                fetched_r <= 1'b0; dispatched_r <= 1'b0;
            end else if (allocate_w) begin
                valid_r <= 1'b1; oriented_r <= 1'b0; degenerate_r <= 1'b0;
                source_r <= 1'b0; geometry_r <= 1'b0; inverse_r <= 1'b0; planes_r <= 1'b0;
                fetched_r <= 1'b0; dispatched_r <= 1'b0;
            end else begin
                if (head_retire_i && head_r == CONTEXT) valid_r <= 1'b0;
                if (orientation_valid_o && orientation_context_o == CONTEXT) begin
                    oriented_r <= 1'b1; degenerate_r <= orientation_degenerate_o;
                end
                if ((source_valid_i && source_last_i && source_slot_i[5:2] == CONTEXT) ||
                    ((fetch_skip_w || fetch_empty_w) && fetch_r == CONTEXT)) source_r <= 1'b1;
                if (geometry_valid_w && geometry_context_w == CONTEXT) geometry_r <= 1'b1;
                if (inverse_valid_w && inverse_context_w == CONTEXT) inverse_r <= 1'b1;
                if ((plane_valid_w && plane_last_w && plane_tag_w[7:4] == CONTEXT) ||
                    (dispatch_skip_w && dispatch_r == CONTEXT)) planes_r <= 1'b1;
                if (fetch_advance_w && fetch_r == CONTEXT) fetched_r <= 1'b1;
                if (dispatch_advance_w && dispatch_r == CONTEXT) dispatched_r <= 1'b1;
            end
        end
        always @(posedge clk_i) begin
            if (allocate_w) wide_r <= &reference_attributes_i;
            if (orientation_valid_o && orientation_context_o == CONTEXT)
                swapped_r <= orientation_swapped_w;
        end
    end endgenerate
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(16),
        .ROWS(16)) u_attributes (
        .clk_i(clk_i),
        .write_i(reference_fire_w),
        .write_row_i({2'b0,tail_r}),
        .data_i(reference_attributes_i),
        .read_row_i({2'b0,metadata_context_w}),
        .data_o(metadata_w)
    );
    edrv32_gpu2_tile_fixed_front u_front (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .header_valid_i(header_valid_i),
        .header_ready_o(header_ready_o),
        .header_context_i(header_context_i),
        .header_frame_i(wide_w[header_context_i] ? 6'd32 : 6'd30),
        .header_dx1_i(header_dx1_i),
        .header_dy1_i(header_dy1_i),
        .header_dx2_i(header_dx2_i),
        .header_dy2_i(header_dy2_i),
        .header_offset_x_i(header_offset_x_i),
        .header_offset_y_i(header_offset_y_i),
        .header_tile_x_i(header_tile_x_i),
        .header_tile_y_i(header_tile_y_i),
        .header_clockwise_i(header_clockwise_i),
        .orientation_valid_o(orientation_valid_o),
        .orientation_context_o(orientation_context_o),
        .orientation_back_o(orientation_back_o),
        .orientation_degenerate_o(orientation_degenerate_o),
        .orientation_swapped_o(orientation_swapped_w),
        .geometry_valid_o(geometry_valid_w),
        .geometry_context_o(geometry_context_w),
        .geometry_degenerate_o(geometry_degenerate_w),
        .inverse_valid_o(inverse_valid_w),
        .inverse_context_o(inverse_context_w),
        .dx1_o(geometry_dx1_w),
        .dy1_o(geometry_dy1_w),
        .dx2_o(geometry_dx2_w),
        .dy2_o(geometry_dy2_w),
        .offset_x_o(geometry_offset_x_w),
        .offset_y_o(geometry_offset_y_w),
        .tile_relative_o(geometry_tile_w),
        .inverse_o(geometry_inverse_w),
        .inverse_exponent_o(geometry_inverse_exponent_w),
        .edge0_o(geometry_edge0_w),
        .edge1_o(geometry_edge1_w),
        .edge2_o(geometry_edge2_w),
        .step_x0_o(unused_geometry_step_x0_w),
        .step_y0_o(unused_geometry_step_y0_w),
        .step_x1_o(unused_geometry_step_x1_w),
        .step_y1_o(unused_geometry_step_y1_w),
        .step_x2_o(unused_geometry_step_x2_w),
        .step_y2_o(unused_geometry_step_y2_w),
        .top_left_o(unused_geometry_top_left_w),
        .offset_valid_i(offset_valid_i),
        .offset_ready_o(offset_ready_o),
        .offset_a_i(offset_a_i),
        .offset_b_i(offset_b_i),
        .offset_result_valid_o(offset_result_valid_o),
        .offset_product_o(offset_product_o),
        .busy_o(front_busy_w),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_fixed_sources u_sources (
        .clk_i(clk_i),
        .write_i(source_valid_i && !gpu_stop_i),
        .write_context_i(source_slot_i[5:2]),
        .write_attribute_i(source_attribute_i),
        .values_i(source_values_w),
        .read_i(read_source_w),
        .read_context_i(dispatch_r),
        .read_attribute_i(dispatch_attribute_w),
        .values_o(row_values_w)
    );
    edrv32_gpu2_tile_fixed_plane u_plane (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .row_valid_i(row_valid_r),
        .row_ready_o(plane_row_ready_w),
        .row_tag_i(row_tag_r),
        .row_last_i(row_last_r),
        .row_values_i(row_values_w),
        .geometry_valid_i(geometry_valid_w),
        .geometry_context_i(geometry_context_w),
        .inverse_valid_i(inverse_valid_w),
        .inverse_context_i(inverse_context_w),
        .dx1_i(geometry_dx1_w),
        .dy1_i(geometry_dy1_w),
        .dx2_i(geometry_dx2_w),
        .dy2_i(geometry_dy2_w),
        .offset_x_i(geometry_offset_x_w),
        .offset_y_i(geometry_offset_y_w),
        .inverse_i(geometry_inverse_w),
        .inverse_exponent_i(geometry_inverse_exponent_w),
        .plane_valid_o(plane_valid_w),
        .plane_tag_o(plane_tag_w),
        .plane_last_o(plane_last_w),
        .plane_start_o(plane_start_w),
        .plane_gx_o(plane_gx_w),
        .plane_gy_o(plane_gy_w),
        .plane_exponent_o(plane_exponent_w),
        .busy_o(plane_busy_w),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_planes u_planes (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .write_valid_i(plane_valid_w),
        .write_context_i(plane_tag_w[7:4]),
        .write_attribute_i(plane_tag_w[3:0]),
        .write_start_i(plane_start_w),
        .write_gx_i(plane_gx_w),
        .write_gy_i(plane_gy_w),
        .write_exponent_i(plane_exponent_w),
        .read_valid_i(plane_read_valid_i && !gpu_stop_i),
        .read_context_i(head_r),
        .read_attribute_i(plane_read_attribute_i),
        .read_valid_o(plane_read_valid_o),
        .read_attribute_o(plane_read_attribute_o),
        .read_start_o(plane_read_start_o),
        .read_gx_o(plane_read_gx_o),
        .read_gy_o(plane_read_gy_o),
        .read_exponent_o(plane_read_exponent_o)
    );
    edrv32_gpu2_tile_fixed_headers u_headers (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .write_i(geometry_valid_w),
        .write_context_i(geometry_context_w),
        .header_i({geometry_tile_w,geometry_dy2_w,geometry_dx2_w,geometry_dy1_w,geometry_dx1_w,
            geometry_edge2_w,geometry_edge1_w,geometry_edge0_w}),
        .head_context_i(head_r),
        .head_available_i(context_valid_w[head_r] && inverse_ready_w[head_r]),
        .next_available_i(context_valid_w[head_next_w] && inverse_ready_w[head_next_w]),
        .head_retire_i(head_retire_i),
        .head_cached_o(head_cached_w),
        .header_o(header_w),
        .busy_o(headers_busy_w),
        .gpu_stop_i(gpu_stop_i)
    );
    wire [17:0] edge_dx0_w;
    wire [17:0] edge_dy0_w;
    assign edge_dx0_w = head_dx1_w;
    assign edge_dy0_w = head_dy1_w;
    assign step_x0_o = -{edge_dy0_w,4'b0};
    assign step_y0_o = {edge_dx0_w,4'b0};
    assign top_left_o[0] = edge_dy0_w[17] ||
        (edge_dy0_w == 18'b0 && !edge_dx0_w[17] && edge_dx0_w != 18'b0);
    wire [17:0] edge_dx1_w;
    wire [17:0] edge_dy1_w;
    assign edge_dx1_w = head_dx2_w-head_dx1_w;
    assign edge_dy1_w = head_dy2_w-head_dy1_w;
    assign step_x1_o = -{edge_dy1_w,4'b0};
    assign step_y1_o = {edge_dx1_w,4'b0};
    assign top_left_o[1] = edge_dy1_w[17] ||
        (edge_dy1_w == 18'b0 && !edge_dx1_w[17] && edge_dx1_w != 18'b0);
    wire [17:0] edge_dx2_w;
    wire [17:0] edge_dy2_w;
    assign edge_dx2_w = -head_dx2_w;
    assign edge_dy2_w = -head_dy2_w;
    assign step_x2_o = -{edge_dy2_w,4'b0};
    assign step_y2_o = {edge_dx2_w,4'b0};
    assign top_left_o[2] = edge_dy2_w[17] ||
        (edge_dy2_w == 18'b0 && !edge_dx2_w[17] && edge_dx2_w != 18'b0);
    wire unused_w;
    assign unused_w = ^{offset_context_i,source_slot_i[1:0],geometry_degenerate_w};
endmodule
