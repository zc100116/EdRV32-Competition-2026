// File: edrv32_gpu2_tile_setup.v
// Spec: gpu-v2-spec 2.6; ten in-flight contexts and four active source48 rows.
// Description: Ordered context allocation, vertex-row requests and native-bank coefficient drain.
//              Eight source-plane RAM words capture finished rows before head relocation.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_setup (
    input wire clk_i,
    input wire rst_n_i,
    input wire reference_valid_i,
    output wire reference_ready_o,
    input wire [15:0] reference_attributes_i,
    output wire [3:0] reference_context_o,
    input wire header_valid_i,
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
    function [2:0] first_eight;
        input [7:0] bits_i;
        begin
            first_eight = bits_i[0] ? 3'd0 : bits_i[1] ? 3'd1 :
                bits_i[2] ? 3'd2 : bits_i[3] ? 3'd3 : bits_i[4] ? 3'd4 :
                bits_i[5] ? 3'd5 : bits_i[6] ? 3'd6 : bits_i[7] ? 3'd7 : 3'd0;
        end
    endfunction
    reg [3:0] head_r;
    reg [3:0] tail_r;
    reg [3:0] count_r;
    wire reference_fire_w;
    reg request_valid_r;
    reg [5:0] request_slot_r;
    reg [3:0] request_attribute_r;
    reg request_last_r;
    wire create_request_w;
    wire [39:0] request_eligible_w;
    wire [3:0] request_pick_valid_w;
    wire [23:0] request_pick_w;
    wire [5:0] request_selected_slot_w;
    wire [3:0] request_selected_context_w;
    wire [4*(9+1)-1:0] next_attribute_w;
    wire [16*(9+1)-1:0] work_w;
    wire [16*(9+1)-1:0] remaining_w;
    wire [9:0] record_ready_w;
    wire [9:0] context_valid_w;
    wire [39:0] pending_source_w;
    wire [39:0] packed_eligible_w;
    wire [3:0] packed_pick_valid_w;
    wire [23:0] packed_pick_w;
    wire [5:0] packed_selected_slot_w;
    wire start_drain_w;
    wire [39:0] reserved_w;
    reg [1:0] drain_phase_r;
    reg [5:0] drain_slot_r;
    reg finish_valid_r;
    reg [5:0] finish_slot_r;
    reg [3:0] finish_attribute_r;
    reg [47:0] finish_start_r;
    reg [47:0] finish_gy_r;
    reg [9:0] finish_exponent_r;
    wire [4*(39+1)-1:0] attribute_w;
    wire [14*(9+1)-1:0] tile_relative_w;
    wire reserve_mul_w;
    wire geometry_mul_valid_w;
    wire [3:0] geometry_mul_context_w;
    wire [4:0] geometry_mul_operation_w;
    wire reserve_add_w;
    wire geometry_add_valid_w;
    wire [3:0] geometry_add_context_w;
    wire [4:0] geometry_add_operation_w;
    wire reserve_area_w;
    wire geometry_area_valid_w;
    wire [3:0] geometry_area_context_w;
    wire [4:0] geometry_area_operation_w;
    wire [48:0] geometry_mul_a_w;
    wire [32:0] geometry_mul_b_w;
    wire [81:0] geometry_add_a_w;
    wire [81:0] geometry_add_b_w;
    wire geometry_add_subtract_w;
    wire [36:0] geometry_area_value_w;
    wire geometry_mul_result_valid_w;
    wire [3:0] geometry_mul_result_context_w;
    wire [4:0] geometry_mul_result_operation_w;
    wire geometry_add_result_valid_w;
    wire [3:0] geometry_add_result_context_w;
    wire [4:0] geometry_add_result_operation_w;
    wire geometry_area_result_valid_w;
    wire [3:0] geometry_area_result_context_w;
    wire [4:0] geometry_area_result_operation_w;
    wire [81:0] geometry_mul_product_w;
    wire [32:0] geometry_mul_q31_w;
    wire [81:0] geometry_add_sum_w;
    wire [31:0] geometry_area_mantissa_w;
    wire [31:0] geometry_area_seed_w;
    wire [9:0] geometry_area_exponent_w;
    wire [9:0] inverse_ready_w;
    wire [9:0] raster_ready_w;
    wire [9:0] swapped_w;
    wire [9:0] degenerate_w;
    wire [319:0] inverse_w;
    wire [99:0] inverse_exponent_w;
    wire [179:0] dx1_w;
    wire [179:0] dy1_w;
    wire [179:0] dx2_w;
    wire [179:0] dy2_w;
    wire [179:0] offset_x_w;
    wire [179:0] offset_y_w;
    wire [39:0] active_w;
    wire [39:0] packed_w;
    wire [91:0] capture_even_w;
    wire [91:0] capture_odd_w;
    wire [139:0] tile_relative_bus_w;
    wire [159:0] attribute_bus_w;
    edrv32_gpu2_tile_geometry u_geometry (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .header_valid_i(header_valid_i),
        .header_context_i(header_context_i),
        .header_dx1_i(header_dx1_i),
        .header_dy1_i(header_dy1_i),
        .header_dx2_i(header_dx2_i),
        .header_dy2_i(header_dy2_i),
        .header_offset_x_i(header_offset_x_i),
        .header_offset_y_i(header_offset_y_i),
        .header_tile_x_i(header_tile_x_i),
        .header_tile_y_i(header_tile_y_i),
        .header_clockwise_i(header_clockwise_i),
        .release_valid_i(head_retire_i),
        .release_context_i(head_r),
        .head_context_i(head_r),
        .offset_valid_i(offset_valid_i),
        .offset_ready_o(offset_ready_o),
        .offset_context_i(offset_context_i),
        .offset_a_i(offset_a_i),
        .offset_b_i(offset_b_i),
        .offset_result_valid_o(offset_result_valid_o),
        .offset_product_o(offset_product_o),
        .reserve_mul_o(reserve_mul_w),
        .geometry_mul_valid_o(geometry_mul_valid_w),
        .geometry_mul_context_o(geometry_mul_context_w),
        .geometry_mul_operation_o(geometry_mul_operation_w),
        .reserve_add_o(reserve_add_w),
        .geometry_add_valid_o(geometry_add_valid_w),
        .geometry_add_context_o(geometry_add_context_w),
        .geometry_add_operation_o(geometry_add_operation_w),
        .reserve_area_o(reserve_area_w),
        .geometry_area_valid_o(geometry_area_valid_w),
        .geometry_area_context_o(geometry_area_context_w),
        .geometry_area_operation_o(geometry_area_operation_w),
        .geometry_mul_a_o(geometry_mul_a_w),
        .geometry_mul_b_o(geometry_mul_b_w),
        .geometry_add_a_o(geometry_add_a_w),
        .geometry_add_b_o(geometry_add_b_w),
        .geometry_add_subtract_o(geometry_add_subtract_w),
        .geometry_area_value_o(geometry_area_value_w),
        .result_mul_valid_i(geometry_mul_result_valid_w),
        .result_mul_context_i(geometry_mul_result_context_w),
        .result_mul_operation_i(geometry_mul_result_operation_w),
        .result_add_valid_i(geometry_add_result_valid_w),
        .result_add_context_i(geometry_add_result_context_w),
        .result_add_operation_i(geometry_add_result_operation_w),
        .result_area_valid_i(geometry_area_result_valid_w),
        .result_area_context_i(geometry_area_result_context_w),
        .result_area_operation_i(geometry_area_result_operation_w),
        .result_mul_product_i(geometry_mul_product_w),
        .result_mul_q31_i(geometry_mul_q31_w),
        .result_add_sum_i(geometry_add_sum_w),
        .result_area_mantissa_i(geometry_area_mantissa_w),
        .result_area_seed_i(geometry_area_seed_w),
        .result_area_exponent_i(geometry_area_exponent_w),
        .inverse_ready_o(inverse_ready_w),
        .raster_ready_o(raster_ready_w),
        .swapped_o(swapped_w),
        .degenerate_o(degenerate_w),
        .inverse_o(inverse_w),
        .inverse_exponent_o(inverse_exponent_w),
        .tile_relative_o(tile_relative_bus_w),
        .dx1_o(dx1_w),
        .dy1_o(dy1_w),
        .dx2_o(dx2_w),
        .dy2_o(dy2_w),
        .offset_x_o(offset_x_w),
        .offset_y_o(offset_y_w),
        .orientation_valid_o(orientation_valid_o),
        .orientation_context_o(orientation_context_o),
        .orientation_back_o(orientation_back_o),
        .orientation_degenerate_o(orientation_degenerate_o),
        .raster_context_i(head_r),
        .edge0_o(edge0_o),
        .step_x0_o(step_x0_o),
        .step_y0_o(step_y0_o),
        .edge1_o(edge1_o),
        .step_x1_o(step_x1_o),
        .step_y1_o(step_y1_o),
        .edge2_o(edge2_o),
        .step_x2_o(step_x2_o),
        .step_y2_o(step_y2_o),
        .top_left_o(top_left_o),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_setup_math u_setup_math (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .row_valid_i(source_valid_i),
        .row_slot_i(source_slot_i),
        .row_attribute_i(source_attribute_i),
        .row_values_i(source_values_i),
        .release_valid_i(finish_valid_r),
        .release_slot_i(finish_slot_r),
        .cancel_context_i(degenerate_w),
        .record_ready_i(record_ready_w),
        .inverse_ready_i(inverse_ready_w),
        .swapped_i(swapped_w),
        .head_context_i(head_r),
        .active_o(active_w),
        .packed_o(packed_w),
        .attribute_o(attribute_bus_w),
        .reserve_wide_i(reserve_area_w),
        .reserve_mul_i(reserve_mul_w),
        .reserve_add_i(reserve_add_w),
        .inverse_i(inverse_w),
        .inverse_exponent_i(inverse_exponent_w),
        .dx1_i(dx1_w),
        .dy1_i(dy1_w),
        .dx2_i(dx2_w),
        .dy2_i(dy2_w),
        .offset_x_i(offset_x_w),
        .offset_y_i(offset_y_w),
        .geometry_mul_valid_i(geometry_mul_valid_w),
        .geometry_mul_context_i(geometry_mul_context_w),
        .geometry_mul_operation_i(geometry_mul_operation_w),
        .geometry_mul_a_i(geometry_mul_a_w),
        .geometry_mul_b_i(geometry_mul_b_w),
        .geometry_mul_valid_o(geometry_mul_result_valid_w),
        .geometry_mul_context_o(geometry_mul_result_context_w),
        .geometry_mul_operation_o(geometry_mul_result_operation_w),
        .geometry_add_valid_i(geometry_add_valid_w),
        .geometry_add_context_i(geometry_add_context_w),
        .geometry_add_operation_i(geometry_add_operation_w),
        .geometry_add_a_i(geometry_add_a_w),
        .geometry_add_b_i(geometry_add_b_w),
        .geometry_add_subtract_i(geometry_add_subtract_w),
        .geometry_add_valid_o(geometry_add_result_valid_w),
        .geometry_add_context_o(geometry_add_result_context_w),
        .geometry_add_operation_o(geometry_add_result_operation_w),
        .geometry_area_valid_i(geometry_area_valid_w),
        .geometry_area_context_i(geometry_area_context_w),
        .geometry_area_operation_i(geometry_area_operation_w),
        .geometry_area_value_i(geometry_area_value_w),
        .geometry_area_valid_o(geometry_area_result_valid_w),
        .geometry_area_context_o(geometry_area_result_context_w),
        .geometry_area_operation_o(geometry_area_result_operation_w),
        .geometry_mul_product_o(geometry_mul_product_w),
        .geometry_mul_q31_o(geometry_mul_q31_w),
        .geometry_add_sum_o(geometry_add_sum_w),
        .geometry_area_mantissa_o(geometry_area_mantissa_w),
        .geometry_area_seed_o(geometry_area_seed_w),
        .geometry_area_exponent_o(geometry_area_exponent_w),
        .read_valid_i(drain_phase_r != 2'd0),
        .read_slot_i(drain_slot_r),
        .read_gx_i(drain_phase_r == 2'd2),
        .capture_slot_i(finish_valid_r ? finish_slot_r : drain_slot_r),
        .capture_even_o(capture_even_w),
        .capture_odd_o(capture_odd_w),
        .gpu_stop_i(gpu_stop_i)
    );
    assign reference_ready_o = count_r < 4'd10 && !gpu_stop_i;
    assign reference_fire_w = reference_valid_i && reference_ready_o;
    assign reference_context_o = tail_r;
    assign head_context_o = head_r;
    assign head_valid_o = count_r != 4'b0;
    assign head_degenerate_o = degenerate_w[head_r];
    assign head_ready_o = head_valid_o && (degenerate_w[head_r] ||
        (remaining_w[(head_r)*16 +: 16] == 16'b0 && raster_ready_w[head_r]));
    assign head_tile_relative_o = tile_relative_w[(head_r)*14 +: 14];
    assign busy_o = |active_w || |pending_source_w ||
        |(context_valid_w & ~(inverse_ready_w | degenerate_w));
    assign request_valid_o = request_valid_r && !gpu_stop_i;
    assign request_slot_o = request_slot_r;
    assign request_attribute_o = request_attribute_r;
    assign request_last_o = request_last_r;
    assign request_selected_slot_w = request_pick_w[5:0];
    assign request_selected_context_w = request_selected_slot_w[5:2];
    assign create_request_w = (!request_valid_r || request_ready_i) &&
        request_pick_valid_w[0] && !gpu_stop_i;
    assign packed_eligible_w = packed_w & ~reserved_w;
    assign packed_selected_slot_w = packed_pick_w[5:0];
    assign start_drain_w = drain_phase_r != 2'd1 && packed_pick_valid_w[0] && !gpu_stop_i;
    edrv32_gpu2_tile_setup_pick u_request_pick (
        .eligible_i(request_eligible_w),
        .head_i(head_r),
        .valid_o(request_pick_valid_w),
        .slot_o(request_pick_w)
    );
    edrv32_gpu2_tile_setup_pick u_packed_pick (
        .eligible_i(packed_eligible_w),
        .head_i(head_r),
        .valid_o(packed_pick_valid_w),
        .slot_o(packed_pick_w)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin head_r <= 4'b0; tail_r <= 4'b0; count_r <= 4'b0; end
        else if (gpu_stop_i) begin head_r <= 4'b0; tail_r <= 4'b0; count_r <= 4'b0; end
        else begin
            count_r <= count_r + {3'b0,reference_fire_w} - {3'b0,head_retire_i};
            if (reference_fire_w) tail_r <= tail_r == 4'd9 ? 4'd0 : tail_r + 4'd1;
            if (head_retire_i) head_r <= head_r == 4'd9 ? 4'd0 : head_r + 4'd1;
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) request_valid_r <= 1'b0;
        else if (gpu_stop_i) request_valid_r <= 1'b0;
        else if (!request_valid_r || request_ready_i) request_valid_r <= create_request_w;
    end
    always @(posedge clk_i) begin
        if (create_request_w) begin
            request_slot_r <= request_selected_slot_w;
            request_attribute_r <= next_attribute_w[(request_selected_context_w)*4 +: 4];
            request_last_r <= work_w[(request_selected_context_w)*16 +: 16] ==
                (16'b1 << next_attribute_w[(request_selected_context_w)*4 +: 4]);
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin drain_phase_r <= 2'b0; finish_valid_r <= 1'b0; end
        else if (gpu_stop_i) begin drain_phase_r <= 2'b0; finish_valid_r <= 1'b0; end
        else begin
            finish_valid_r <= drain_phase_r == 2'd2;
            if (start_drain_w) drain_phase_r <= 2'd1;
            else if (drain_phase_r == 2'd1) drain_phase_r <= 2'd2;
            else drain_phase_r <= 2'd0;
        end
    end
    always @(posedge clk_i) begin
        if (start_drain_w) drain_slot_r <= packed_selected_slot_w;
        if (drain_phase_r == 2'd2) begin
            finish_slot_r <= drain_slot_r;
            finish_attribute_r <= attribute_w[(drain_slot_r)*4 +: 4];
            finish_start_r <= capture_even_w[47:0];
            finish_gy_r <= capture_odd_w[47:0];
            finish_exponent_r <= capture_even_w[91:82];
        end
    end
    genvar context_index;
    genvar slot;
    generate
        for (context_index = 0; context_index < 10; context_index = context_index+1) begin
            : g_context
            reg valid_r;
            reg orientation_r;
            reg [15:0] work_r;
            reg [15:0] remaining_r;
            wire allocate_w;
            wire request_w;
            wire finish_w;
            wire [3:0] next_attribute_local_w;
            assign allocate_w = reference_fire_w && tail_r == context_index;
            assign request_w = create_request_w && request_selected_context_w == context_index;
            assign finish_w = finish_valid_r && finish_slot_r[5:2] == context_index;
            assign next_attribute_local_w = |work_r[7:0] ?
                {1'b0,first_eight(work_r[7:0])} : {1'b1,first_eight(work_r[15:8])};
            assign next_attribute_w[(context_index)*4 +: 4] = next_attribute_local_w;
            assign work_w[(context_index)*16 +: 16] = work_r;
            assign remaining_w[(context_index)*16 +: 16] = remaining_r;
            assign record_ready_w[context_index] = valid_r && orientation_r;
            assign context_valid_w[context_index] = valid_r;
            assign tile_relative_w[(context_index)*14 +: 14] =
                tile_relative_bus_w[context_index*14 +: 14];
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin valid_r <= 1'b0; orientation_r <= 1'b0; end
                else if (gpu_stop_i) begin valid_r <= 1'b0; orientation_r <= 1'b0; end
                else if (allocate_w) begin
                    valid_r <= 1'b1; orientation_r <= 1'b0;
                end else begin
                    if (head_retire_i && head_r == context_index)
                        valid_r <= 1'b0;
                    if (orientation_valid_o && orientation_context_o == context_index)
                        orientation_r <= 1'b1;
                end
            end
            always @(posedge clk_i) begin
                if (allocate_w) work_r <= reference_attributes_i;
                else if (request_w)
                    work_r <= work_r & ~(16'b1 << next_attribute_local_w);
            end
            always @(posedge clk_i) begin
                if (allocate_w) remaining_r <= reference_attributes_i;
                else if (finish_w)
                    remaining_r <= remaining_r & ~(16'b1 << finish_attribute_r);
            end
        end
        for (slot = 0; slot < 40; slot = slot+1) begin : g_slot
            reg pending_r;
            reg reserved_r;
            assign pending_source_w[slot] = pending_r;
            assign reserved_w[slot] = reserved_r;
            assign attribute_w[(slot)*4 +: 4] = attribute_bus_w[slot*4 +: 4];
            assign request_eligible_w[slot] = context_valid_w[slot/4] &&
                record_ready_w[slot/4] && !degenerate_w[slot/4] && work_w[(slot/4)*16 +: 16] !=
                    16'b0 &&
                !active_w[slot] && !pending_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) pending_r <= 1'b0;
                else if (gpu_stop_i) pending_r <= 1'b0;
                else if (create_request_w && request_selected_slot_w == slot)
                    pending_r <= 1'b1;
                else if (source_valid_i && source_slot_i == slot)
                    pending_r <= 1'b0;
            end
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) reserved_r <= 1'b0;
                else if (gpu_stop_i) reserved_r <= 1'b0;
                else if (start_drain_w && packed_selected_slot_w == slot) reserved_r <= 1'b1;
                else if (finish_valid_r && finish_slot_r == slot) reserved_r <= 1'b0;
            end
        end
    endgenerate
    edrv32_gpu2_tile_planes u_planes (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .write_valid_i(finish_valid_r),
        .write_context_i(finish_slot_r[5:2]),
        .write_attribute_i(finish_attribute_r),
        .write_start_i(finish_start_r),
        .write_gx_i(capture_even_w[47:0]),
        .write_gy_i(finish_gy_r),
        .write_exponent_i(finish_exponent_r),
        .read_valid_i(plane_read_valid_i),
        .read_context_i(head_r),
        .read_attribute_i(plane_read_attribute_i),
        .read_valid_o(plane_read_valid_o),
        .read_attribute_o(plane_read_attribute_o),
        .read_start_o(plane_read_start_o),
        .read_gx_o(plane_read_gx_o),
        .read_gy_o(plane_read_gy_o),
        .read_exponent_o(plane_read_exponent_o)
    );
    wire unused_w;
    assign unused_w = ^request_pick_w[23:6] ^ ^request_pick_valid_w[3:1] ^
        ^packed_pick_w[23:6] ^ ^packed_pick_valid_w[3:1] ^
        ^capture_even_w[81:48] ^ ^capture_odd_w[91:48] ^ ^swapped_w;
endmodule
