// File: edrv32_gpu2_tile_geometry.v
// Spec: gpu-v2-spec 2.6-2.7; shared setup arithmetic and exact Q4 edges.
// Description: Ten geometry DAGs share multiplier pool3, wide0 and add0.
//              Two Newton iterations and four edge products reuse intermediate fields.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_geometry (
    input wire clk_i,
    input wire rst_n_i,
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
    input wire release_valid_i,
    input wire [3:0] release_context_i,
    input wire [3:0] head_context_i,
    input wire offset_valid_i,
    output wire offset_ready_o,
    input wire [3:0] offset_context_i,
    input wire [48:0] offset_a_i,
    input wire [32:0] offset_b_i,
    output wire offset_result_valid_o,
    output wire [81:0] offset_product_o,
    output wire reserve_mul_o,
    output wire geometry_mul_valid_o,
    output wire [3:0] geometry_mul_context_o,
    output wire [4:0] geometry_mul_operation_o,
    output wire reserve_add_o,
    output wire geometry_add_valid_o,
    output wire [3:0] geometry_add_context_o,
    output wire [4:0] geometry_add_operation_o,
    output wire reserve_area_o,
    output wire geometry_area_valid_o,
    output wire [3:0] geometry_area_context_o,
    output wire [4:0] geometry_area_operation_o,
    output wire [48:0] geometry_mul_a_o,
    output wire [32:0] geometry_mul_b_o,
    output wire [81:0] geometry_add_a_o,
    output wire [81:0] geometry_add_b_o,
    output wire geometry_add_subtract_o,
    output wire [36:0] geometry_area_value_o,
    input wire result_mul_valid_i,
    input wire [3:0] result_mul_context_i,
    input wire [4:0] result_mul_operation_i,
    input wire result_add_valid_i,
    input wire [3:0] result_add_context_i,
    input wire [4:0] result_add_operation_i,
    input wire result_area_valid_i,
    input wire [3:0] result_area_context_i,
    input wire [4:0] result_area_operation_i,
    input wire [81:0] result_mul_product_i,
    input wire [32:0] result_mul_q31_i,
    input wire [81:0] result_add_sum_i,
    input wire [31:0] result_area_mantissa_i,
    input wire [31:0] result_area_seed_i,
    input wire [9:0] result_area_exponent_i,
    output wire [9:0] inverse_ready_o,
    output wire [9:0] raster_ready_o,
    output wire [9:0] swapped_o,
    output wire [9:0] degenerate_o,
    output wire [319:0] inverse_o,
    output wire [99:0] inverse_exponent_o,
    output wire [139:0] tile_relative_o,
    output wire [179:0] dx1_o,
    output wire [179:0] dy1_o,
    output wire [179:0] dx2_o,
    output wire [179:0] dy2_o,
    output wire [179:0] offset_x_o,
    output wire [179:0] offset_y_o,
    output wire orientation_valid_o,
    output wire [3:0] orientation_context_o,
    output wire orientation_back_o,
    output wire orientation_degenerate_o,
    input wire [3:0] raster_context_i,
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
    wire [18*(9+1)-1:0] dx1_w;
    wire [18*(9+1)-1:0] dy1_w;
    wire [18*(9+1)-1:0] dx2_w;
    wire [18*(9+1)-1:0] dy2_w;
    wire [18*(9+1)-1:0] offset_x_w;
    wire [18*(9+1)-1:0] offset_y_w;
    wire [7*(9+1)-1:0] tile_x_w;
    wire [7*(9+1)-1:0] tile_y_w;
    wire [1*(9+1)-1:0] clockwise_w;
    wire [1*(9+1)-1:0] swapped_w;
    wire [36*(9+1)-1:0] p0_w;
    wire [36*(9+1)-1:0] p1_w;
    wire [37*(9+1)-1:0] area_w;
    wire [37*(9+1)-1:0] edge0_w;
    wire [37*(9+1)-1:0] edge02_w;
    wire [32*(9+1)-1:0] mantissa_w;
    wire [32*(9+1)-1:0] inverse_w;
    wire [33*(9+1)-1:0] term_w;
    reg offset_pending_r;
    reg offset_busy_r;
    reg [3:0] offset_context_r;
    reg [48:0] offset_a_r;
    reg [32:0] offset_b_r;
    wire choose_offset_w;
    wire offset_fire_w;
    assign offset_ready_o = !offset_busy_r;
    assign offset_fire_w = offset_valid_i && offset_ready_o && !gpu_stop_i;
    assign offset_result_valid_o = result_mul_valid_i && result_mul_operation_i == 5'd18;
    assign offset_product_o = result_mul_product_i;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin offset_pending_r <= 1'b0; offset_busy_r <= 1'b0; end
        else if (gpu_stop_i) begin offset_pending_r <= 1'b0; offset_busy_r <= 1'b0; end
        else begin
            if (offset_fire_w) begin
                offset_pending_r <= 1'b1; offset_busy_r <= 1'b1;
            end else if (choose_offset_w) offset_pending_r <= 1'b0;
            if (offset_result_valid_o) offset_busy_r <= 1'b0;
        end
    end
    always @(posedge clk_i) begin
        if (offset_fire_w) begin
            offset_context_r <= offset_context_i;
            offset_a_r <= offset_a_i; offset_b_r <= offset_b_i;
        end
    end
    wire [39:0] mul_eligible_w;
    wire [5*(9+1)-1:0] mul_operation_w;
    wire [23:0] mul_ranks_w;
    wire [3:0] mul_rank_valid_w;
    wire [3:0] mul_selected_context_w;
    reg mul_valid_r;
    reg [3:0] mul_context_r;
    reg [4:0] mul_operation_r;
    edrv32_gpu2_tile_setup_pick u_mul_pick (
        .eligible_i(mul_eligible_w),
        .head_i(head_context_i),
        .valid_o(mul_rank_valid_w),
        .slot_o(mul_ranks_w)
    );
    assign mul_selected_context_w = choose_offset_w ? offset_context_r :
        mul_ranks_w[5:2];
    assign reserve_mul_o = (mul_rank_valid_w[0] || choose_offset_w) && !gpu_stop_i;
    assign geometry_mul_valid_o = mul_valid_r;
    assign geometry_mul_context_o = mul_context_r;
    assign geometry_mul_operation_o = mul_operation_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) mul_valid_r <= 1'b0;
        else if (gpu_stop_i) mul_valid_r <= 1'b0;
        else mul_valid_r <= reserve_mul_o;
    end
    always @(posedge clk_i) begin
        mul_context_r <= mul_selected_context_w;
        mul_operation_r <= choose_offset_w ? 5'd18 :
            mul_operation_w[(mul_selected_context_w)*5 +: 5];
    end
    wire [39:0] add_eligible_w;
    wire [5*(9+1)-1:0] add_operation_w;
    wire [23:0] add_ranks_w;
    wire [3:0] add_rank_valid_w;
    wire [3:0] add_selected_context_w;
    reg add_valid_r;
    reg [3:0] add_context_r;
    reg [4:0] add_operation_r;
    edrv32_gpu2_tile_setup_pick u_add_pick (
        .eligible_i(add_eligible_w),
        .head_i(head_context_i),
        .valid_o(add_rank_valid_w),
        .slot_o(add_ranks_w)
    );
    assign add_selected_context_w = add_ranks_w[5:2];
    assign reserve_add_o = add_rank_valid_w[0] && !gpu_stop_i;
    assign geometry_add_valid_o = add_valid_r;
    assign geometry_add_context_o = add_context_r;
    assign geometry_add_operation_o = add_operation_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) add_valid_r <= 1'b0;
        else if (gpu_stop_i) add_valid_r <= 1'b0;
        else add_valid_r <= reserve_add_o;
    end
    always @(posedge clk_i) begin
        add_context_r <= add_selected_context_w;
        add_operation_r <= add_operation_w[(add_selected_context_w)*5 +: 5];
    end
    wire [39:0] area_eligible_w;
    wire [5*(9+1)-1:0] area_operation_w;
    wire [23:0] area_ranks_w;
    wire [3:0] area_rank_valid_w;
    wire [3:0] area_selected_context_w;
    reg area_valid_r;
    reg [3:0] area_context_r;
    reg [4:0] area_operation_r;
    edrv32_gpu2_tile_setup_pick u_area_pick (
        .eligible_i(area_eligible_w),
        .head_i(head_context_i),
        .valid_o(area_rank_valid_w),
        .slot_o(area_ranks_w)
    );
    assign area_selected_context_w = area_ranks_w[5:2];
    assign reserve_area_o = area_rank_valid_w[0] && !gpu_stop_i;
    assign geometry_area_valid_o = area_valid_r;
    assign geometry_area_context_o = area_context_r;
    assign geometry_area_operation_o = area_operation_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) area_valid_r <= 1'b0;
        else if (gpu_stop_i) area_valid_r <= 1'b0;
        else area_valid_r <= reserve_area_o;
    end
    always @(posedge clk_i) begin
        area_context_r <= area_selected_context_w;
        area_operation_r <= area_operation_w[(area_selected_context_w)*5 +: 5];
    end
    assign choose_offset_w = offset_pending_r && !mul_rank_valid_w[0] && !gpu_stop_i;
    genvar context_index;
    generate
        for (context_index = 0; context_index < 10; context_index = context_index+1) begin
            : g_context
            reg valid_r;
            reg [17:0] issued_r;
            reg [17:0] done_r;
            wire [17:0] completed_w;
            wire [17:0] selected_w;
            wire [17:0] ready_w;
            wire header_w;
            wire mul_result_w;
            wire add_result_w;
            wire area_result_w;
            assign header_w = header_valid_i &&
                header_context_i == context_index;
            assign mul_result_w = result_mul_valid_i &&
                result_mul_context_i == context_index;
            assign add_result_w = result_add_valid_i &&
                result_add_context_i == context_index;
            assign area_result_w = result_area_valid_i &&
                result_area_context_i == context_index;
            reg [17:0] dx1_r;
            assign dx1_w[(context_index)*18 +: 18] = dx1_r;
            reg [17:0] dy1_r;
            assign dy1_w[(context_index)*18 +: 18] = dy1_r;
            reg [17:0] dx2_r;
            assign dx2_w[(context_index)*18 +: 18] = dx2_r;
            reg [17:0] dy2_r;
            assign dy2_w[(context_index)*18 +: 18] = dy2_r;
            reg [17:0] offset_x_r;
            assign offset_x_w[(context_index)*18 +: 18] = offset_x_r;
            reg [17:0] offset_y_r;
            assign offset_y_w[(context_index)*18 +: 18] = offset_y_r;
            reg [6:0] tile_x_r;
            assign tile_x_w[(context_index)*7 +: 7] = tile_x_r;
            reg [6:0] tile_y_r;
            assign tile_y_w[(context_index)*7 +: 7] = tile_y_r;
            reg [0:0] clockwise_r;
            assign clockwise_w[(context_index)*1] = clockwise_r;
            reg [0:0] swapped_r;
            assign swapped_w[(context_index)*1] = swapped_r;
            reg [0:0] degenerate_r;
            reg [35:0] p0_r;
            assign p0_w[(context_index)*36 +: 36] = p0_r;
            reg [35:0] p1_r;
            assign p1_w[(context_index)*36 +: 36] = p1_r;
            reg [36:0] area_r;
            assign area_w[(context_index)*37 +: 37] = area_r;
            reg [36:0] edge0_r;
            assign edge0_w[(context_index)*37 +: 37] = edge0_r;
            reg [36:0] edge02_r;
            assign edge02_w[(context_index)*37 +: 37] = edge02_r;
            reg [31:0] mantissa_r;
            assign mantissa_w[(context_index)*32 +: 32] = mantissa_r;
            reg [31:0] inverse_r;
            assign inverse_w[(context_index)*32 +: 32] = inverse_r;
            reg [32:0] term_r;
            assign term_w[(context_index)*33 +: 33] = term_r;
            reg [9:0] inverse_exponent_r;
            assign completed_w[0] = mul_result_w &&
                result_mul_operation_i == 5'd0;
            assign selected_w[0] = reserve_mul_o &&
                !choose_offset_w &&
                mul_selected_context_w == context_index &&
                mul_operation_w[(context_index)*5 +: 5] == 5'd0;
            assign ready_w[0] = valid_r && !issued_r[0] &&
                1'b1;
            assign completed_w[1] = mul_result_w &&
                result_mul_operation_i == 5'd1;
            assign selected_w[1] = reserve_mul_o &&
                !choose_offset_w &&
                mul_selected_context_w == context_index &&
                mul_operation_w[(context_index)*5 +: 5] == 5'd1;
            assign ready_w[1] = valid_r && !issued_r[1] &&
                1'b1;
            assign completed_w[2] = add_result_w &&
                result_add_operation_i == 5'd2;
            assign selected_w[2] = reserve_add_o &&
                add_selected_context_w == context_index &&
                add_operation_w[(context_index)*5 +: 5] == 5'd2;
            assign ready_w[2] = valid_r && !issued_r[2] &&
                done_r[0] && done_r[1];
            assign completed_w[3] = area_result_w &&
                result_area_operation_i == 5'd3;
            assign selected_w[3] = reserve_area_o &&
                area_selected_context_w == context_index &&
                area_operation_w[(context_index)*5 +: 5] == 5'd3;
            assign ready_w[3] = valid_r && !issued_r[3] &&
                done_r[2] && !degenerate_r;
            assign completed_w[4] = mul_result_w &&
                result_mul_operation_i == 5'd4;
            assign selected_w[4] = reserve_mul_o &&
                !choose_offset_w &&
                mul_selected_context_w == context_index &&
                mul_operation_w[(context_index)*5 +: 5] == 5'd4;
            assign ready_w[4] = valid_r && !issued_r[4] &&
                done_r[3] && !degenerate_r;
            assign completed_w[5] = add_result_w &&
                result_add_operation_i == 5'd5;
            assign selected_w[5] = reserve_add_o &&
                add_selected_context_w == context_index &&
                add_operation_w[(context_index)*5 +: 5] == 5'd5;
            assign ready_w[5] = valid_r && !issued_r[5] &&
                done_r[4] && !degenerate_r;
            assign completed_w[6] = mul_result_w &&
                result_mul_operation_i == 5'd6;
            assign selected_w[6] = reserve_mul_o &&
                !choose_offset_w &&
                mul_selected_context_w == context_index &&
                mul_operation_w[(context_index)*5 +: 5] == 5'd6;
            assign ready_w[6] = valid_r && !issued_r[6] &&
                done_r[5] && !degenerate_r;
            assign completed_w[7] = mul_result_w &&
                result_mul_operation_i == 5'd7;
            assign selected_w[7] = reserve_mul_o &&
                !choose_offset_w &&
                mul_selected_context_w == context_index &&
                mul_operation_w[(context_index)*5 +: 5] == 5'd7;
            assign ready_w[7] = valid_r && !issued_r[7] &&
                done_r[6] && !degenerate_r;
            assign completed_w[8] = add_result_w &&
                result_add_operation_i == 5'd8;
            assign selected_w[8] = reserve_add_o &&
                add_selected_context_w == context_index &&
                add_operation_w[(context_index)*5 +: 5] == 5'd8;
            assign ready_w[8] = valid_r && !issued_r[8] &&
                done_r[7] && !degenerate_r;
            assign completed_w[9] = mul_result_w &&
                result_mul_operation_i == 5'd9;
            assign selected_w[9] = reserve_mul_o &&
                !choose_offset_w &&
                mul_selected_context_w == context_index &&
                mul_operation_w[(context_index)*5 +: 5] == 5'd9;
            assign ready_w[9] = valid_r && !issued_r[9] &&
                done_r[8] && !degenerate_r;
            assign completed_w[10] = mul_result_w &&
                result_mul_operation_i == 5'd10;
            assign selected_w[10] = reserve_mul_o &&
                !choose_offset_w &&
                mul_selected_context_w == context_index &&
                mul_operation_w[(context_index)*5 +: 5] == 5'd10;
            assign ready_w[10] = valid_r && !issued_r[10] &&
                done_r[2] && !degenerate_r;
            assign completed_w[11] = mul_result_w &&
                result_mul_operation_i == 5'd11;
            assign selected_w[11] = reserve_mul_o &&
                !choose_offset_w &&
                mul_selected_context_w == context_index &&
                mul_operation_w[(context_index)*5 +: 5] == 5'd11;
            assign ready_w[11] = valid_r && !issued_r[11] &&
                done_r[2] && !degenerate_r;
            assign completed_w[12] = mul_result_w &&
                result_mul_operation_i == 5'd12;
            assign selected_w[12] = reserve_mul_o &&
                !choose_offset_w &&
                mul_selected_context_w == context_index &&
                mul_operation_w[(context_index)*5 +: 5] == 5'd12;
            assign ready_w[12] = valid_r && !issued_r[12] &&
                done_r[14] && !degenerate_r;
            assign completed_w[13] = mul_result_w &&
                result_mul_operation_i == 5'd13;
            assign selected_w[13] = reserve_mul_o &&
                !choose_offset_w &&
                mul_selected_context_w == context_index &&
                mul_operation_w[(context_index)*5 +: 5] == 5'd13;
            assign ready_w[13] = valid_r && !issued_r[13] &&
                done_r[14] && !degenerate_r;
            assign completed_w[14] = add_result_w &&
                result_add_operation_i == 5'd14;
            assign selected_w[14] = reserve_add_o &&
                add_selected_context_w == context_index &&
                add_operation_w[(context_index)*5 +: 5] == 5'd14;
            assign ready_w[14] = valid_r && !issued_r[14] &&
                done_r[10] && done_r[11] && !degenerate_r;
            assign completed_w[15] = add_result_w &&
                result_add_operation_i == 5'd15;
            assign selected_w[15] = reserve_add_o &&
                add_selected_context_w == context_index &&
                add_operation_w[(context_index)*5 +: 5] == 5'd15;
            assign ready_w[15] = valid_r && !issued_r[15] &&
                done_r[12] && done_r[13] && !degenerate_r;
            assign completed_w[16] = add_result_w &&
                result_add_operation_i == 5'd16;
            assign selected_w[16] = reserve_add_o &&
                add_selected_context_w == context_index &&
                add_operation_w[(context_index)*5 +: 5] == 5'd16;
            assign ready_w[16] = valid_r && !issued_r[16] &&
                done_r[3] && done_r[14] && done_r[15] && !degenerate_r;
            assign completed_w[17] = add_result_w &&
                result_add_operation_i == 5'd17;
            assign selected_w[17] = reserve_add_o &&
                add_selected_context_w == context_index &&
                add_operation_w[(context_index)*5 +: 5] == 5'd17;
            assign ready_w[17] = valid_r && !issued_r[17] &&
                done_r[15] && done_r[16] && !degenerate_r;
            wire [9:0] mul_ready_w;
            assign mul_ready_w[0] = ready_w[0];
            assign mul_ready_w[1] = ready_w[1];
            assign mul_ready_w[2] = ready_w[4];
            assign mul_ready_w[3] = ready_w[6];
            assign mul_ready_w[4] = ready_w[7];
            assign mul_ready_w[5] = ready_w[9];
            assign mul_ready_w[6] = ready_w[10];
            assign mul_ready_w[7] = ready_w[11];
            assign mul_ready_w[8] = ready_w[12];
            assign mul_ready_w[9] = ready_w[13];
            assign mul_eligible_w[context_index*4 +: 4] =
                {3'b0,|mul_ready_w};
            wire [3:0] mul_pick_w;
            assign mul_pick_w = |mul_ready_w[7:0] ?
                {1'b0,first_eight(mul_ready_w[7:0])} :
                (mul_ready_w[8] ? 4'd8 : 4'd9);
            reg [4:0] mul_decision_r;
            always @(*) begin
                mul_decision_r = 5'd0;
                case (mul_pick_w)
                    4'd0: mul_decision_r = 5'd0;
                    4'd1: mul_decision_r = 5'd1;
                    4'd2: mul_decision_r = 5'd4;
                    4'd3: mul_decision_r = 5'd6;
                    4'd4: mul_decision_r = 5'd7;
                    4'd5: mul_decision_r = 5'd9;
                    4'd6: mul_decision_r = 5'd10;
                    4'd7: mul_decision_r = 5'd11;
                    4'd8: mul_decision_r = 5'd12;
                    4'd9: mul_decision_r = 5'd13;
                    default: begin end
                endcase
            end
            assign mul_operation_w[(context_index)*5 +: 5] = mul_decision_r;
            wire [6:0] add_ready_w;
            assign add_ready_w[0] = ready_w[2];
            assign add_ready_w[1] = ready_w[5];
            assign add_ready_w[2] = ready_w[8];
            assign add_ready_w[3] = ready_w[14];
            assign add_ready_w[4] = ready_w[15];
            assign add_ready_w[5] = ready_w[16];
            assign add_ready_w[6] = ready_w[17];
            assign add_eligible_w[context_index*4 +: 4] =
                {3'b0,|add_ready_w};
            wire [2:0] add_pick_w;
            assign add_pick_w = first_eight({1'b0,add_ready_w});
            reg [4:0] add_decision_r;
            always @(*) begin
                add_decision_r = 5'd2;
                case (add_pick_w)
                    3'd0: add_decision_r = 5'd2;
                    3'd1: add_decision_r = 5'd5;
                    3'd2: add_decision_r = 5'd8;
                    3'd3: add_decision_r = 5'd14;
                    3'd4: add_decision_r = 5'd15;
                    3'd5: add_decision_r = 5'd16;
                    3'd6: add_decision_r = 5'd17;
                    default: begin end
                endcase
            end
            assign add_operation_w[(context_index)*5 +: 5] = add_decision_r;
            wire [0:0] area_ready_w;
            assign area_ready_w[0] = ready_w[3];
            assign area_eligible_w[context_index*4 +: 4] =
                {3'b0,|area_ready_w};
            assign area_operation_w[(context_index)*5 +: 5] = 5'd3;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin valid_r <= 1'b0; issued_r <= 18'b0; end
                else if (gpu_stop_i) begin valid_r <= 1'b0; issued_r <= 18'b0; end
                else if (header_w) begin
                    valid_r <= 1'b1; issued_r <= 18'b0;
                end else begin
                    if (release_valid_i && release_context_i == context_index)
                        valid_r <= 1'b0;
                    issued_r <= issued_r | selected_w;
                end
            end
            always @(posedge clk_i) begin
                if (header_w) done_r <= 18'b0;
                else done_r <= done_r | completed_w;
            end
            always @(posedge clk_i) begin
                if (header_w) dx1_r <= header_dx1_i;
            end
            always @(posedge clk_i) begin
                if (header_w) dy1_r <= header_dy1_i;
            end
            always @(posedge clk_i) begin
                if (header_w) dx2_r <= header_dx2_i;
            end
            always @(posedge clk_i) begin
                if (header_w) dy2_r <= header_dy2_i;
            end
            always @(posedge clk_i) begin
                if (header_w) offset_x_r <= header_offset_x_i;
            end
            always @(posedge clk_i) begin
                if (header_w) offset_y_r <= header_offset_y_i;
            end
            always @(posedge clk_i) begin
                if (header_w) tile_x_r <= header_tile_x_i;
            end
            always @(posedge clk_i) begin
                if (header_w) tile_y_r <= header_tile_y_i;
            end
            always @(posedge clk_i) begin
                if (header_w) clockwise_r <= header_clockwise_i;
            end
            always @(posedge clk_i) begin
                if (header_w) swapped_r <= 1'b0;
                else if (completed_w[2]) swapped_r <= result_add_sum_i[36];
            end
            always @(posedge clk_i) begin
                if (header_w) degenerate_r <= 1'b0;
                else if (completed_w[2]) degenerate_r <= result_add_sum_i[36:0] == 37'b0;
            end
            always @(posedge clk_i) begin
                if (completed_w[0] || completed_w[10] || completed_w[12])
                    p0_r <= result_mul_product_i[35:0];
            end
            always @(posedge clk_i) begin
                if (completed_w[1] || completed_w[11] || completed_w[13])
                    p1_r <= result_mul_product_i[35:0];
            end
            always @(posedge clk_i) begin
                if (completed_w[2])
                    area_r <= result_add_sum_i[36] ?
                        -result_add_sum_i[36:0] : result_add_sum_i[36:0];
                else if (completed_w[16] || completed_w[17])
                    area_r <= result_add_sum_i[36:0];
            end
            always @(posedge clk_i) begin
                if (completed_w[14])
                    edge0_r <= result_add_sum_i[36:0];
            end
            always @(posedge clk_i) begin
                if (completed_w[15])
                    edge02_r <= result_add_sum_i[36:0];
            end
            always @(posedge clk_i) begin
                if (completed_w[3])
                    mantissa_r <= result_area_mantissa_i;
            end
            always @(posedge clk_i) begin
                if (completed_w[3])
                    inverse_exponent_r <= result_area_exponent_i;
            end
            always @(posedge clk_i) begin
                if (completed_w[3]) inverse_r <= result_area_seed_i;
                else if (completed_w[6] || completed_w[9])
                    inverse_r <= result_mul_q31_i[31:0];
            end
            always @(posedge clk_i) begin
                if (completed_w[4] || completed_w[7]) term_r <= result_mul_q31_i;
                else if (completed_w[5] || completed_w[8])
                    term_r <= result_add_sum_i[32:0];
            end
            assign inverse_ready_o[context_index] = valid_r && done_r[9];
            assign raster_ready_o[context_index] = valid_r && done_r[17];
            assign degenerate_o[context_index] = valid_r && done_r[2] && degenerate_r;
            assign swapped_o[context_index] = swapped_r;
            assign inverse_o[context_index*32 +: 32] = inverse_r;
            assign inverse_exponent_o[context_index*10 +: 10] = inverse_exponent_r;
            assign tile_relative_o[context_index*14 +: 14] = {tile_y_r,tile_x_r};
            assign dx1_o[context_index*18 +: 18] =
                swapped_r ? dx2_r : dx1_r;
            assign dy1_o[context_index*18 +: 18] =
                swapped_r ? dy2_r : dy1_r;
            assign dx2_o[context_index*18 +: 18] =
                swapped_r ? dx1_r : dx2_r;
            assign dy2_o[context_index*18 +: 18] =
                swapped_r ? dy1_r : dy2_r;
            assign offset_x_o[context_index*18 +: 18] = offset_x_r;
            assign offset_y_o[context_index*18 +: 18] = offset_y_r;
        end
    endgenerate
    wire [17:0] mul_px_w;
    wire [17:0] mul_py_w;
    assign mul_px_w = offset_x_w[(mul_context_r)*18 +: 18] +
        {1'b0,tile_x_w[(mul_context_r)*7 +: 7],10'b0};
    assign mul_py_w = offset_y_w[(mul_context_r)*18 +: 18] +
        {1'b0,tile_y_w[(mul_context_r)*7 +: 7],10'b0};
    reg [48:0] mul_a_w;
    reg [32:0] mul_b_w;
    assign geometry_mul_a_o = mul_a_w;
    assign geometry_mul_b_o = mul_b_w;
    always @(*) begin
        mul_a_w = 49'b0; mul_b_w = 33'b0;
        case (mul_operation_r)
            5'd0: begin
                mul_a_w = {{31{dx1_w[(mul_context_r)*18+(17)]}},dx1_w[(mul_context_r)*18 +: 18]};
                mul_b_w = {{15{dy2_w[(mul_context_r)*18+(17)]}},dy2_w[(mul_context_r)*18 +: 18]};
            end
            5'd1: begin
                mul_a_w = {{31{dx2_w[(mul_context_r)*18+(17)]}},dx2_w[(mul_context_r)*18 +: 18]};
                mul_b_w = {{15{dy1_w[(mul_context_r)*18+(17)]}},dy1_w[(mul_context_r)*18 +: 18]};
            end
            5'd10: begin
                mul_a_w = {{31{dx1_w[(mul_context_r)*18+(17)]}},dx1_w[(mul_context_r)*18 +: 18]};
                mul_b_w = {{15{mul_py_w[17]}},mul_py_w};
            end
            5'd11: begin
                mul_a_w = {{31{dy1_w[(mul_context_r)*18+(17)]}},dy1_w[(mul_context_r)*18 +: 18]};
                mul_b_w = {{15{mul_px_w[17]}},mul_px_w};
            end
            5'd12: begin
                mul_a_w = {{31{dx2_w[(mul_context_r)*18+(17)]}},dx2_w[(mul_context_r)*18 +: 18]};
                mul_b_w = {{15{mul_py_w[17]}},mul_py_w};
            end
            5'd13: begin
                mul_a_w = {{31{dy2_w[(mul_context_r)*18+(17)]}},dy2_w[(mul_context_r)*18 +: 18]};
                mul_b_w = {{15{mul_px_w[17]}},mul_px_w};
            end
            5'd4: begin
                mul_a_w = {17'b0,mantissa_w[(mul_context_r)*32 +: 32]};
                mul_b_w = {1'b0,inverse_w[(mul_context_r)*32 +: 32]};
            end
            5'd7: begin
                mul_a_w = {17'b0,mantissa_w[(mul_context_r)*32 +: 32]};
                mul_b_w = {1'b0,inverse_w[(mul_context_r)*32 +: 32]};
            end
            5'd6: begin
                mul_a_w = {17'b0,inverse_w[(mul_context_r)*32 +: 32]};
                mul_b_w = term_w[(mul_context_r)*33 +: 33];
            end
            5'd9: begin
                mul_a_w = {17'b0,inverse_w[(mul_context_r)*32 +: 32]};
                mul_b_w = term_w[(mul_context_r)*33 +: 33];
            end
            5'd18: begin mul_a_w = offset_a_r; mul_b_w = offset_b_r; end
            default: begin end
        endcase
    end
    reg [81:0] add_a_w;
    reg [81:0] add_b_w;
    reg add_subtract_w;
    assign geometry_add_a_o = add_a_w;
    assign geometry_add_b_o = add_b_w;
    assign geometry_add_subtract_o = add_subtract_w;
    always @(*) begin
        add_a_w = 82'b0; add_b_w = 82'b0; add_subtract_w = 1'b1;
        case (add_operation_r)
            5'd2: begin
                add_a_w = {{46{p0_w[(add_context_r)*36+(35)]}},p0_w[(add_context_r)*36 +: 36]};
                add_b_w = {{46{p1_w[(add_context_r)*36+(35)]}},p1_w[(add_context_r)*36 +: 36]};
            end
            5'd14: begin
                add_a_w = {{46{p0_w[(add_context_r)*36+(35)]}},p0_w[(add_context_r)*36 +: 36]};
                add_b_w = {{46{p1_w[(add_context_r)*36+(35)]}},p1_w[(add_context_r)*36 +: 36]};
            end
            5'd15: begin
                add_a_w = {{46{p0_w[(add_context_r)*36+(35)]}},p0_w[(add_context_r)*36 +: 36]};
                add_b_w = {{46{p1_w[(add_context_r)*36+(35)]}},p1_w[(add_context_r)*36 +: 36]};
            end
            5'd5: begin
                add_a_w = 82'd4294967296;
                add_b_w = {49'b0,term_w[(add_context_r)*33 +: 33]};
            end
            5'd8: begin
                add_a_w = 82'd4294967296;
                add_b_w = {49'b0,term_w[(add_context_r)*33 +: 33]};
            end
            5'd16: begin
                add_a_w = {{45{area_w[(add_context_r)*37+(36)]}},area_w[(add_context_r)*37 +: 37]};
                add_b_w = swapped_w[(add_context_r)*1] ?
                    {{45{edge02_w[(add_context_r)*37+(36)]}},edge02_w[(add_context_r)*37 +: 37]} :
                    {{45{edge0_w[(add_context_r)*37+(36)]}},edge0_w[(add_context_r)*37 +: 37]};
            end
            5'd17: begin
                add_a_w = {{45{area_w[(add_context_r)*37+(36)]}},area_w[(add_context_r)*37 +: 37]};
                add_b_w = swapped_w[(add_context_r)*1] ?
                    {{45{edge0_w[(add_context_r)*37+(36)]}},edge0_w[(add_context_r)*37 +: 37]} :
                    {{45{edge02_w[(add_context_r)*37+(36)]}},edge02_w[(add_context_r)*37 +: 37]};
                add_subtract_w = 1'b0;
            end
            default: begin end
        endcase
    end
    assign geometry_area_value_o = area_w[(area_context_r)*37 +: 37];
    assign orientation_valid_o = result_add_valid_i && result_add_operation_i == 5'd2;
    assign orientation_context_o = result_add_context_i;
    assign orientation_back_o = !result_add_sum_i[36] != clockwise_w[(result_add_context_i)*1];
    assign orientation_degenerate_o = result_add_sum_i[36:0] == 37'b0;
    wire [17:0] raster_dx1_w;
    assign raster_dx1_w = swapped_w[(raster_context_i)*1] ?
        dx2_w[(raster_context_i)*18 +: 18] : dx1_w[(raster_context_i)*18 +: 18];
    wire [17:0] raster_dy1_w;
    assign raster_dy1_w = swapped_w[(raster_context_i)*1] ?
        dy2_w[(raster_context_i)*18 +: 18] : dy1_w[(raster_context_i)*18 +: 18];
    wire [17:0] raster_dx2_w;
    assign raster_dx2_w = swapped_w[(raster_context_i)*1] ?
        dx1_w[(raster_context_i)*18 +: 18] : dx2_w[(raster_context_i)*18 +: 18];
    wire [17:0] raster_dy2_w;
    assign raster_dy2_w = swapped_w[(raster_context_i)*1] ?
        dy1_w[(raster_context_i)*18 +: 18] : dy2_w[(raster_context_i)*18 +: 18];
    assign edge0_o = swapped_w[(raster_context_i)*1] ?
        edge02_w[(raster_context_i)*37 +: 37] : edge0_w[(raster_context_i)*37 +: 37];
    assign edge1_o = area_w[(raster_context_i)*37 +: 37];
    assign edge2_o = swapped_w[(raster_context_i)*1] ?
        -edge0_w[(raster_context_i)*37 +: 37] : -edge02_w[(raster_context_i)*37 +: 37];
    wire [17:0] edge_dx0_w;
    wire [17:0] edge_dy0_w;
    wire [17:0] edge_dx1_w;
    wire [17:0] edge_dy1_w;
    wire [17:0] edge_dx2_w;
    wire [17:0] edge_dy2_w;
    assign edge_dx0_w = raster_dx1_w;
    assign edge_dy0_w = raster_dy1_w;
    assign edge_dx1_w = raster_dx2_w - raster_dx1_w;
    assign edge_dy1_w = raster_dy2_w - raster_dy1_w;
    assign edge_dx2_w = -raster_dx2_w;
    assign edge_dy2_w = -raster_dy2_w;
    assign step_x0_o = -{edge_dy0_w,4'b0};
    assign step_y0_o = {edge_dx0_w,4'b0};
    assign top_left_o[0] = edge_dy0_w[17] ||
        (edge_dy0_w == 18'b0 && !edge_dx0_w[17] && edge_dx0_w != 18'b0);
    assign step_x1_o = -{edge_dy1_w,4'b0};
    assign step_y1_o = {edge_dx1_w,4'b0};
    assign top_left_o[1] = edge_dy1_w[17] ||
        (edge_dy1_w == 18'b0 && !edge_dx1_w[17] && edge_dx1_w != 18'b0);
    assign step_x2_o = -{edge_dy2_w,4'b0};
    assign step_y2_o = {edge_dx2_w,4'b0};
    assign top_left_o[2] = edge_dy2_w[17] ||
        (edge_dy2_w == 18'b0 && !edge_dx2_w[17] && edge_dx2_w != 18'b0);
    wire unused_w;
    assign unused_w = ^mul_ranks_w[23:6] ^
        ^add_ranks_w[23:6] ^
        ^area_ranks_w[23:6] ^
        ^mul_rank_valid_w[3:1] ^
        ^add_rank_valid_w[3:1] ^
        ^area_rank_valid_w[3:1] ^
        ^mul_ranks_w[1:0] ^
        ^add_ranks_w[1:0] ^
        ^area_ranks_w[1:0] ^
        ^result_mul_product_i[81:36] ^
        ^result_add_sum_i[81:37];
endmodule
