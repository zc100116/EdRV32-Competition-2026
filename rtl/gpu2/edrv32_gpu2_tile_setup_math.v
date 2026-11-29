// File: edrv32_gpu2_tile_setup_math.v
// Spec: gpu-v2-spec 2.6; four pools, three wide/narrow/add ports, eighty banks.
// Description: Connect dependency issue, source FP32 rows, exact arithmetic and bank writes.
//              Result metadata owns validity; the arithmetic advances without local stalls.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_setup_math (
    input wire clk_i,
    input wire rst_n_i,
    input wire row_valid_i,
    input wire [5:0] row_slot_i,
    input wire [3:0] row_attribute_i,
    input wire [95:0] row_values_i,
    input wire release_valid_i,
    input wire [5:0] release_slot_i,
    input wire [9:0] cancel_context_i,
    input wire [9:0] record_ready_i,
    input wire [9:0] inverse_ready_i,
    input wire [9:0] swapped_i,
    input wire [3:0] head_context_i,
    output wire [39:0] active_o,
    output wire [39:0] packed_o,
    output wire [159:0] attribute_o,
    input wire reserve_wide_i,
    input wire reserve_mul_i,
    input wire reserve_add_i,
    input wire [319:0] inverse_i,
    input wire [99:0] inverse_exponent_i,
    input wire [179:0] dx1_i,
    input wire [179:0] dy1_i,
    input wire [179:0] dx2_i,
    input wire [179:0] dy2_i,
    input wire [179:0] offset_x_i,
    input wire [179:0] offset_y_i,
    input wire geometry_mul_valid_i,
    input wire [3:0] geometry_mul_context_i,
    input wire [4:0] geometry_mul_operation_i,
    input wire [48:0] geometry_mul_a_i,
    input wire [32:0] geometry_mul_b_i,
    output wire geometry_mul_valid_o,
    output wire [3:0] geometry_mul_context_o,
    output wire [4:0] geometry_mul_operation_o,
    input wire geometry_add_valid_i,
    input wire [3:0] geometry_add_context_i,
    input wire [4:0] geometry_add_operation_i,
    input wire [81:0] geometry_add_a_i,
    input wire [81:0] geometry_add_b_i,
    input wire geometry_add_subtract_i,
    output wire geometry_add_valid_o,
    output wire [3:0] geometry_add_context_o,
    output wire [4:0] geometry_add_operation_o,
    input wire geometry_area_valid_i,
    input wire [3:0] geometry_area_context_i,
    input wire [4:0] geometry_area_operation_i,
    input wire [36:0] geometry_area_value_i,
    output wire geometry_area_valid_o,
    output wire [3:0] geometry_area_context_o,
    output wire [4:0] geometry_area_operation_o,
    output wire [81:0] geometry_mul_product_o,
    output wire [32:0] geometry_mul_q31_o,
    output wire [81:0] geometry_add_sum_o,
    output wire [31:0] geometry_area_mantissa_o,
    output wire [31:0] geometry_area_seed_o,
    output wire [9:0] geometry_area_exponent_o,
    input wire read_valid_i,
    input wire [5:0] read_slot_i,
    input wire read_gx_i,
    input wire [5:0] capture_slot_i,
    output wire [91:0] capture_even_o,
    output wire [91:0] capture_odd_o,
    input wire gpu_stop_i
);
    function [3:0] bit_length_eight;
        input [7:0] bits_i;
        begin
            bit_length_eight = 4'd0;
            casez (bits_i)
                8'b1???????: bit_length_eight = 4'd8;
                8'b01??????: bit_length_eight = 4'd7;
                8'b001?????: bit_length_eight = 4'd6;
                8'b0001????: bit_length_eight = 4'd5;
                8'b00001???: bit_length_eight = 4'd4;
                8'b000001??: bit_length_eight = 4'd3;
                8'b0000001?: bit_length_eight = 4'd2;
                8'b00000001: bit_length_eight = 4'd1;
                default: begin end
            endcase
        end
    endfunction
    wire [12:0] issue_valid_w;
    wire [77:0] issue_slot_w;
    wire [64:0] issue_operation_w;
    wire [12:0] issue_bank_w;
    wire [51:0] issue_row_w;
    wire [159:0] read_even_w;
    wire [159:0] read_odd_w;
    wire [79:0] write_valid_w;
    wire [199:0] complete_even_w;
    wire [199:0] complete_odd_w;
    wire [319:0] read_address_w;
    wire [319:0] write_address_w;
    wire [7359:0] write_data_w;
    wire [7359:0] read_data_w;
    wire [12:0] result_valid_w;
    wire [2:0] add_passthrough_w;
    wire [92*(39+1)-1:0] even_w;
    wire [92*(39+1)-1:0] odd_w;
    wire [32*(9+1)-1:0] inverse_w;
    wire [10*(9+1)-1:0] inverse_exponent_w;
    wire [18*(9+1)-1:0] dx1_w;
    wire [18*(9+1)-1:0] dy1_w;
    wire [18*(9+1)-1:0] dx2_w;
    wire [18*(9+1)-1:0] dy2_w;
    wire [18*(9+1)-1:0] offset_x_w;
    wire [18*(9+1)-1:0] offset_y_w;
    wire [10*(39+1)-1:0] input_common_w;
    wire [10*(39+1)-1:0] source_common_w;
    wire [5:0] result_slot_w [0:12];
    wire [4:0] result_operation_w [0:12];
    wire [4:0] result_destination_w [0:12];
    wire [91:0] result_data_w [0:12];
    wire [9:0] result_key_w [0:12];
    wire [39:0] passthrough_w;
    wire [31:0] input_words_w [0:2];
    genvar slot;
    genvar triangle;
    genvar port;
    genvar bit_index;
    edrv32_gpu2_tile_setup_issue u_issue (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .activate_valid_i(row_valid_i),
        .activate_slot_i(row_slot_i),
        .activate_attribute_i(row_attribute_i),
        .release_valid_i(release_valid_i),
        .release_slot_i(release_slot_i),
        .cancel_context_i(cancel_context_i),
        .record_ready_i(record_ready_i),
        .inverse_ready_i(inverse_ready_i),
        .swapped_i(swapped_i),
        .record_port_ready_i(3'b111),
        .head_context_i(head_context_i),
        .geometry_wide_i(reserve_wide_i),
        .geometry_mul_i(reserve_mul_i),
        .geometry_add_i(reserve_add_i),
        .complete_valid_i(write_valid_w),
        .complete_even_i(complete_even_w),
        .complete_odd_i(complete_odd_w),
        .issue_valid_o(issue_valid_w),
        .issue_slot_o(issue_slot_w),
        .issue_operation_o(issue_operation_w),
        .issue_bank_o(issue_bank_w),
        .issue_row_o(issue_row_w),
        .read_even_o(read_even_w),
        .read_odd_o(read_odd_w),
        .active_o(active_o),
        .packed_o(packed_o),
        .attribute_o(attribute_o),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_banks u_banks (
        .clk_i(clk_i),
        .wr_en_i(write_valid_w),
        .wr_addr_i(write_address_w),
        .wr_data_i(write_data_w),
        .rd_addr_i(read_address_w),
        .rd_data_o(read_data_w)
    );
    assign capture_even_o = even_w[(capture_slot_i)*92 +: 92];
    assign capture_odd_o = odd_w[(capture_slot_i)*92 +: 92];
    generate
        for (triangle = 0; triangle < 10; triangle = triangle+1) begin : g_context
            assign inverse_w[(triangle)*32 +: 32] = inverse_i[triangle*32 +: 32];
            assign inverse_exponent_w[(triangle)*10 +: 10] = inverse_exponent_i[triangle*10 +: 10];
            assign dx1_w[(triangle)*18 +: 18] = dx1_i[triangle*18 +: 18];
            assign dy1_w[(triangle)*18 +: 18] = dy1_i[triangle*18 +: 18];
            assign dx2_w[(triangle)*18 +: 18] = dx2_i[triangle*18 +: 18];
            assign dy2_w[(triangle)*18 +: 18] = dy2_i[triangle*18 +: 18];
            assign offset_x_w[(triangle)*18 +: 18] = offset_x_i[triangle*18 +: 18];
            assign offset_y_w[(triangle)*18 +: 18] = offset_y_i[triangle*18 +: 18];
        end
        for (slot = 0; slot < 40; slot = slot+1) begin : g_read
            localparam [5:0] SLOT = slot;
            wire [3:0] even_address_w;
            wire [3:0] odd_address_w;
            assign even_address_w = read_valid_i && read_slot_i == SLOT ?
                (read_gx_i ? 4'd7 : 4'd12) : read_even_w[slot*4 +: 4];
            assign odd_address_w = read_valid_i && read_slot_i == SLOT ? 4'd8 :
                read_odd_w[slot*4 +: 4];
            assign read_address_w[slot*8 +: 4] = even_address_w;
            assign read_address_w[slot*8+4 +: 4] = odd_address_w;
            assign even_w[(slot)*92 +: 92] = read_data_w[slot*184 +: 92];
            assign odd_w[(slot)*92 +: 92] = read_data_w[slot*184+92 +: 92];
        end
        for (port = 0; port < 3; port = port+1) begin : g_input
            edrv32_ram_gpu2_tile_64x32 u_words (
                .clk_i(clk_i),
                .wr_en_i(row_valid_i),
                .wr_addr_i(row_slot_i),
                .wr_data_i(row_values_i[port*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i(issue_slot_w[(port+10)*6 +: 6]),
                .rd_data_o(input_words_w[port])
            );
        end
    endgenerate
    // wide0: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_wide0
        reg [3:0] valid_r;
        reg [16:0] metadata_r [0:3];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = geometry_area_valid_i;
        assign owner_w = geometry_w ? {geometry_area_context_i,2'd0} :
            issue_slot_w[0 +: 6];
        assign operation_w = geometry_w ? geometry_area_operation_i :
            issue_operation_w[0 +: 5];
        assign destination_w = {issue_bank_w[0],issue_row_w[0 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[3];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 4'b0;
            else if (gpu_stop_i) valid_r <= 4'b0;
            else valid_r <= {valid_r[2:0],issue_valid_w[0] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 4; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[0] = valid_r[3] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[0] = last_w[15:10];
        assign result_operation_w[0] = last_w[9:5];
        assign result_destination_w[0] = last_w[4:0];
        assign first_even_w = even_w[(first_slot_w)*92 +: 92];
        assign first_odd_w = odd_w[(first_slot_w)*92 +: 92];
        wire [91:0] source_w;
        wire [47:0] mantissa_w;
        wire [9:0] exponent_w;
        wire [9:0] key_w;
        wire unused_valid_w;
        assign source_w = first_operation_w == 5'd13 || first_operation_w == 5'd17 ||
            first_operation_w == 5'd21 ? first_odd_w : first_even_w;
        edrv32_gpu2_tile_normalize48 u_normalize (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .passthrough_i((first_operation_w == 5'd23 ||
                first_operation_w == 5'd25) && passthrough_w[first_slot_w]),
            .mantissa_i(source_w[81:0]),
            .exponent_i(source_w[91:82]),
            .write_valid_o(unused_valid_w),
            .write_mantissa_o(mantissa_w),
            .write_exponent_o(exponent_w),
            .write_key_o(key_w)
        );
        assign result_data_w[0] = {exponent_w,34'b0,mantissa_w};
        assign result_key_w[0] = key_w;

        reg [36:0] area_r;
        wire unused_area_valid_w;
        always @(posedge clk_i) area_r <= geometry_area_value_i;
        edrv32_gpu2_tile_setup_area u_area (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .area_i(area_r),
            .write_valid_o(unused_area_valid_w),
            .write_mantissa_o(geometry_area_mantissa_o),
            .write_seed_o(geometry_area_seed_o),
            .write_exponent_o(geometry_area_exponent_o)
        );
        assign geometry_area_valid_o = valid_r[3] && last_w[16] && !gpu_stop_i;
        assign geometry_area_context_o = last_w[15:12];
        assign geometry_area_operation_o = last_w[9:5];
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // wide1: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_wide1
        reg [3:0] valid_r;
        reg [16:0] metadata_r [0:3];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = 1'b0;
        assign owner_w = issue_slot_w[6 +: 6];
        assign operation_w = issue_operation_w[5 +: 5];
        assign destination_w = {issue_bank_w[1],issue_row_w[4 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[3];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 4'b0;
            else if (gpu_stop_i) valid_r <= 4'b0;
            else valid_r <= {valid_r[2:0],issue_valid_w[1] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 4; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[1] = valid_r[3] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[1] = last_w[15:10];
        assign result_operation_w[1] = last_w[9:5];
        assign result_destination_w[1] = last_w[4:0];
        assign first_even_w = even_w[(first_slot_w)*92 +: 92];
        assign first_odd_w = odd_w[(first_slot_w)*92 +: 92];
        wire [91:0] source_w;
        wire [47:0] mantissa_w;
        wire [9:0] exponent_w;
        wire [9:0] key_w;
        wire unused_valid_w;
        assign source_w = first_operation_w == 5'd13 || first_operation_w == 5'd17 ||
            first_operation_w == 5'd21 ? first_odd_w : first_even_w;
        edrv32_gpu2_tile_normalize48 u_normalize (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .passthrough_i((first_operation_w == 5'd23 ||
                first_operation_w == 5'd25) && passthrough_w[first_slot_w]),
            .mantissa_i(source_w[81:0]),
            .exponent_i(source_w[91:82]),
            .write_valid_o(unused_valid_w),
            .write_mantissa_o(mantissa_w),
            .write_exponent_o(exponent_w),
            .write_key_o(key_w)
        );
        assign result_data_w[1] = {exponent_w,34'b0,mantissa_w};
        assign result_key_w[1] = key_w;

        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // wide2: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_wide2
        reg [3:0] valid_r;
        reg [16:0] metadata_r [0:3];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = 1'b0;
        assign owner_w = issue_slot_w[12 +: 6];
        assign operation_w = issue_operation_w[10 +: 5];
        assign destination_w = {issue_bank_w[2],issue_row_w[8 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[3];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 4'b0;
            else if (gpu_stop_i) valid_r <= 4'b0;
            else valid_r <= {valid_r[2:0],issue_valid_w[2] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 4; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[2] = valid_r[3] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[2] = last_w[15:10];
        assign result_operation_w[2] = last_w[9:5];
        assign result_destination_w[2] = last_w[4:0];
        assign first_even_w = even_w[(first_slot_w)*92 +: 92];
        assign first_odd_w = odd_w[(first_slot_w)*92 +: 92];
        wire [91:0] source_w;
        wire [47:0] mantissa_w;
        wire [9:0] exponent_w;
        wire [9:0] key_w;
        wire unused_valid_w;
        assign source_w = first_operation_w == 5'd13 || first_operation_w == 5'd17 ||
            first_operation_w == 5'd21 ? first_odd_w : first_even_w;
        edrv32_gpu2_tile_normalize48 u_normalize (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .passthrough_i((first_operation_w == 5'd23 ||
                first_operation_w == 5'd25) && passthrough_w[first_slot_w]),
            .mantissa_i(source_w[81:0]),
            .exponent_i(source_w[91:82]),
            .write_valid_o(unused_valid_w),
            .write_mantissa_o(mantissa_w),
            .write_exponent_o(exponent_w),
            .write_key_o(key_w)
        );
        assign result_data_w[2] = {exponent_w,34'b0,mantissa_w};
        assign result_key_w[2] = key_w;

        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // mul0: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_mul0
        reg [5:0] valid_r;
        reg [16:0] metadata_r [0:5];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = 1'b0;
        assign owner_w = issue_slot_w[18 +: 6];
        assign operation_w = issue_operation_w[15 +: 5];
        assign destination_w = {issue_bank_w[3],issue_row_w[12 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[5];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 6'b0;
            else if (gpu_stop_i) valid_r <= 6'b0;
            else valid_r <= {valid_r[4:0],issue_valid_w[3] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 6; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[3] = valid_r[5] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[3] = last_w[15:10];
        assign result_operation_w[3] = last_w[9:5];
        assign result_destination_w[3] = last_w[4:0];
        wire [92*(9+1)-1:0] even_words_w;
        wire [92*(9+1)-1:0] odd_words_w;
        genvar record;
        for (record = 0; record < 10; record = record+1) begin : g_read
            assign even_words_w[(record)*92 +: 92] = even_w[(record*4+0)*92 +: 92];
            assign odd_words_w[(record)*92 +: 92] = odd_w[(record*4+0)*92 +: 92];
        end
        assign first_even_w = even_words_w[(first_context_w)*92 +: 92];
        assign first_odd_w = odd_words_w[(first_context_w)*92 +: 92];
        reg [48:0] a_w;
        reg [32:0] b_w;
        reg [9:0] ea_w;
        reg [9:0] eb_w;
        wire [81:0] product_w;
        wire [32:0] q31_w;
        wire [9:0] exponent_w;
        wire unused_valid_w;
        always @(*) begin
            a_w = {{1{first_even_w[47]}},first_even_w[47:0]};
            b_w = 33'b0;
            ea_w = first_even_w[91:82];
            eb_w = 10'b0;
            begin
            case (first_operation_w)
                5'd6: begin
                    a_w = first_even_w[48:0];
                    ea_w = first_even_w[91:82];
                    b_w = {{15{dy2_w[(first_context_w)*18+(17)]}},dy2_w[(first_context_w)*18 +:
                        18]};
                end
                5'd7: begin
                    a_w = first_odd_w[48:0];
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{dy1_w[(first_context_w)*18+(17)]}},dy1_w[(first_context_w)*18 +:
                        18]};
                end
                5'd8: begin
                    a_w = first_even_w[48:0];
                    ea_w = first_even_w[91:82];
                    b_w = {{15{dx2_w[(first_context_w)*18+(17)]}},dx2_w[(first_context_w)*18 +:
                        18]};
                end
                5'd9: begin
                    a_w = first_odd_w[48:0];
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{dx1_w[(first_context_w)*18+(17)]}},dx1_w[(first_context_w)*18 +:
                        18]};
                end
                5'd14: begin
                    a_w = {first_even_w[47],first_even_w[47:0]};
                    ea_w = first_even_w[91:82];
                    b_w = {1'b0,inverse_w[(first_context_w)*32 +: 32]};
                    eb_w = inverse_exponent_w[(first_context_w)*10 +: 10];
                end
                5'd15: begin
                    a_w = {first_odd_w[47],first_odd_w[47:0]};
                    ea_w = first_odd_w[91:82];
                    b_w = {1'b0,inverse_w[(first_context_w)*32 +: 32]};
                    eb_w = inverse_exponent_w[(first_context_w)*10 +: 10];
                end
                5'd18: begin
                    a_w = {first_even_w[47],first_even_w[47:0]};
                    ea_w = first_even_w[91:82];
                    b_w = {{15{offset_x_w[(first_context_w)*18+(17)]}},
                        offset_x_w[(first_context_w)*18 +: 18]};
                    eb_w = -10'd4;
                end
                5'd19: begin
                    a_w = {first_odd_w[47],first_odd_w[47:0]};
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{offset_y_w[(first_context_w)*18+(17)]}},
                        offset_y_w[(first_context_w)*18 +: 18]};
                    eb_w = -10'd4;
                end
                default: begin end
            endcase
            end
        end
        edrv32_gpu2_tile_multiply u_multiply (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .a_i(a_w),
            .b_i(b_w),
            .exponent_a_i(ea_w),
            .exponent_b_i(eb_w),
            .write_valid_o(unused_valid_w),
            .write_product_o(product_w),
            .write_exponent_o(exponent_w),
            .write_q31_o(q31_w)
        );
        assign result_data_w[3] = {exponent_w,product_w};
        assign result_key_w[3] = 10'b0;

        wire unused_q31_w;
        assign unused_q31_w = ^q31_w;
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // mul1: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_mul1
        reg [5:0] valid_r;
        reg [16:0] metadata_r [0:5];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = 1'b0;
        assign owner_w = issue_slot_w[24 +: 6];
        assign operation_w = issue_operation_w[20 +: 5];
        assign destination_w = {issue_bank_w[4],issue_row_w[16 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[5];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 6'b0;
            else if (gpu_stop_i) valid_r <= 6'b0;
            else valid_r <= {valid_r[4:0],issue_valid_w[4] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 6; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[4] = valid_r[5] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[4] = last_w[15:10];
        assign result_operation_w[4] = last_w[9:5];
        assign result_destination_w[4] = last_w[4:0];
        wire [92*(9+1)-1:0] even_words_w;
        wire [92*(9+1)-1:0] odd_words_w;
        genvar record;
        for (record = 0; record < 10; record = record+1) begin : g_read
            assign even_words_w[(record)*92 +: 92] = even_w[(record*4+1)*92 +: 92];
            assign odd_words_w[(record)*92 +: 92] = odd_w[(record*4+1)*92 +: 92];
        end
        assign first_even_w = even_words_w[(first_context_w)*92 +: 92];
        assign first_odd_w = odd_words_w[(first_context_w)*92 +: 92];
        reg [48:0] a_w;
        reg [32:0] b_w;
        reg [9:0] ea_w;
        reg [9:0] eb_w;
        wire [81:0] product_w;
        wire [32:0] q31_w;
        wire [9:0] exponent_w;
        wire unused_valid_w;
        always @(*) begin
            a_w = {{1{first_even_w[47]}},first_even_w[47:0]};
            b_w = 33'b0;
            ea_w = first_even_w[91:82];
            eb_w = 10'b0;
            begin
            case (first_operation_w)
                5'd6: begin
                    a_w = first_even_w[48:0];
                    ea_w = first_even_w[91:82];
                    b_w = {{15{dy2_w[(first_context_w)*18+(17)]}},dy2_w[(first_context_w)*18 +:
                        18]};
                end
                5'd7: begin
                    a_w = first_odd_w[48:0];
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{dy1_w[(first_context_w)*18+(17)]}},dy1_w[(first_context_w)*18 +:
                        18]};
                end
                5'd8: begin
                    a_w = first_even_w[48:0];
                    ea_w = first_even_w[91:82];
                    b_w = {{15{dx2_w[(first_context_w)*18+(17)]}},dx2_w[(first_context_w)*18 +:
                        18]};
                end
                5'd9: begin
                    a_w = first_odd_w[48:0];
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{dx1_w[(first_context_w)*18+(17)]}},dx1_w[(first_context_w)*18 +:
                        18]};
                end
                5'd14: begin
                    a_w = {first_even_w[47],first_even_w[47:0]};
                    ea_w = first_even_w[91:82];
                    b_w = {1'b0,inverse_w[(first_context_w)*32 +: 32]};
                    eb_w = inverse_exponent_w[(first_context_w)*10 +: 10];
                end
                5'd15: begin
                    a_w = {first_odd_w[47],first_odd_w[47:0]};
                    ea_w = first_odd_w[91:82];
                    b_w = {1'b0,inverse_w[(first_context_w)*32 +: 32]};
                    eb_w = inverse_exponent_w[(first_context_w)*10 +: 10];
                end
                5'd18: begin
                    a_w = {first_even_w[47],first_even_w[47:0]};
                    ea_w = first_even_w[91:82];
                    b_w = {{15{offset_x_w[(first_context_w)*18+(17)]}},
                        offset_x_w[(first_context_w)*18 +: 18]};
                    eb_w = -10'd4;
                end
                5'd19: begin
                    a_w = {first_odd_w[47],first_odd_w[47:0]};
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{offset_y_w[(first_context_w)*18+(17)]}},
                        offset_y_w[(first_context_w)*18 +: 18]};
                    eb_w = -10'd4;
                end
                default: begin end
            endcase
            end
        end
        edrv32_gpu2_tile_multiply u_multiply (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .a_i(a_w),
            .b_i(b_w),
            .exponent_a_i(ea_w),
            .exponent_b_i(eb_w),
            .write_valid_o(unused_valid_w),
            .write_product_o(product_w),
            .write_exponent_o(exponent_w),
            .write_q31_o(q31_w)
        );
        assign result_data_w[4] = {exponent_w,product_w};
        assign result_key_w[4] = 10'b0;

        wire unused_q31_w;
        assign unused_q31_w = ^q31_w;
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // mul2: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_mul2
        reg [5:0] valid_r;
        reg [16:0] metadata_r [0:5];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = 1'b0;
        assign owner_w = issue_slot_w[30 +: 6];
        assign operation_w = issue_operation_w[25 +: 5];
        assign destination_w = {issue_bank_w[5],issue_row_w[20 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[5];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 6'b0;
            else if (gpu_stop_i) valid_r <= 6'b0;
            else valid_r <= {valid_r[4:0],issue_valid_w[5] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 6; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[5] = valid_r[5] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[5] = last_w[15:10];
        assign result_operation_w[5] = last_w[9:5];
        assign result_destination_w[5] = last_w[4:0];
        wire [92*(9+1)-1:0] even_words_w;
        wire [92*(9+1)-1:0] odd_words_w;
        genvar record;
        for (record = 0; record < 10; record = record+1) begin : g_read
            assign even_words_w[(record)*92 +: 92] = even_w[(record*4+2)*92 +: 92];
            assign odd_words_w[(record)*92 +: 92] = odd_w[(record*4+2)*92 +: 92];
        end
        assign first_even_w = even_words_w[(first_context_w)*92 +: 92];
        assign first_odd_w = odd_words_w[(first_context_w)*92 +: 92];
        reg [48:0] a_w;
        reg [32:0] b_w;
        reg [9:0] ea_w;
        reg [9:0] eb_w;
        wire [81:0] product_w;
        wire [32:0] q31_w;
        wire [9:0] exponent_w;
        wire unused_valid_w;
        always @(*) begin
            a_w = {{1{first_even_w[47]}},first_even_w[47:0]};
            b_w = 33'b0;
            ea_w = first_even_w[91:82];
            eb_w = 10'b0;
            begin
            case (first_operation_w)
                5'd6: begin
                    a_w = first_even_w[48:0];
                    ea_w = first_even_w[91:82];
                    b_w = {{15{dy2_w[(first_context_w)*18+(17)]}},dy2_w[(first_context_w)*18 +:
                        18]};
                end
                5'd7: begin
                    a_w = first_odd_w[48:0];
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{dy1_w[(first_context_w)*18+(17)]}},dy1_w[(first_context_w)*18 +:
                        18]};
                end
                5'd8: begin
                    a_w = first_even_w[48:0];
                    ea_w = first_even_w[91:82];
                    b_w = {{15{dx2_w[(first_context_w)*18+(17)]}},dx2_w[(first_context_w)*18 +:
                        18]};
                end
                5'd9: begin
                    a_w = first_odd_w[48:0];
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{dx1_w[(first_context_w)*18+(17)]}},dx1_w[(first_context_w)*18 +:
                        18]};
                end
                5'd14: begin
                    a_w = {first_even_w[47],first_even_w[47:0]};
                    ea_w = first_even_w[91:82];
                    b_w = {1'b0,inverse_w[(first_context_w)*32 +: 32]};
                    eb_w = inverse_exponent_w[(first_context_w)*10 +: 10];
                end
                5'd15: begin
                    a_w = {first_odd_w[47],first_odd_w[47:0]};
                    ea_w = first_odd_w[91:82];
                    b_w = {1'b0,inverse_w[(first_context_w)*32 +: 32]};
                    eb_w = inverse_exponent_w[(first_context_w)*10 +: 10];
                end
                5'd18: begin
                    a_w = {first_even_w[47],first_even_w[47:0]};
                    ea_w = first_even_w[91:82];
                    b_w = {{15{offset_x_w[(first_context_w)*18+(17)]}},
                        offset_x_w[(first_context_w)*18 +: 18]};
                    eb_w = -10'd4;
                end
                5'd19: begin
                    a_w = {first_odd_w[47],first_odd_w[47:0]};
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{offset_y_w[(first_context_w)*18+(17)]}},
                        offset_y_w[(first_context_w)*18 +: 18]};
                    eb_w = -10'd4;
                end
                default: begin end
            endcase
            end
        end
        edrv32_gpu2_tile_multiply u_multiply (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .a_i(a_w),
            .b_i(b_w),
            .exponent_a_i(ea_w),
            .exponent_b_i(eb_w),
            .write_valid_o(unused_valid_w),
            .write_product_o(product_w),
            .write_exponent_o(exponent_w),
            .write_q31_o(q31_w)
        );
        assign result_data_w[5] = {exponent_w,product_w};
        assign result_key_w[5] = 10'b0;

        wire unused_q31_w;
        assign unused_q31_w = ^q31_w;
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // mul3: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_mul3
        reg [5:0] valid_r;
        reg [16:0] metadata_r [0:5];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = geometry_mul_valid_i;
        assign owner_w = geometry_w ? {geometry_mul_context_i,2'd3} :
            issue_slot_w[36 +: 6];
        assign operation_w = geometry_w ? geometry_mul_operation_i :
            issue_operation_w[30 +: 5];
        assign destination_w = {issue_bank_w[6],issue_row_w[24 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[5];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 6'b0;
            else if (gpu_stop_i) valid_r <= 6'b0;
            else valid_r <= {valid_r[4:0],issue_valid_w[6] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 6; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[6] = valid_r[5] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[6] = last_w[15:10];
        assign result_operation_w[6] = last_w[9:5];
        assign result_destination_w[6] = last_w[4:0];
        wire [92*(9+1)-1:0] even_words_w;
        wire [92*(9+1)-1:0] odd_words_w;
        genvar record;
        for (record = 0; record < 10; record = record+1) begin : g_read
            assign even_words_w[(record)*92 +: 92] = even_w[(record*4+3)*92 +: 92];
            assign odd_words_w[(record)*92 +: 92] = odd_w[(record*4+3)*92 +: 92];
        end
        assign first_even_w = even_words_w[(first_context_w)*92 +: 92];
        assign first_odd_w = odd_words_w[(first_context_w)*92 +: 92];
        reg [48:0] a_w;
        reg [32:0] b_w;
        reg [9:0] ea_w;
        reg [9:0] eb_w;
        wire [81:0] product_w;
        wire [32:0] q31_w;
        wire [9:0] exponent_w;
        wire unused_valid_w;
        reg [48:0] geometry_a_r;
        reg [32:0] geometry_b_r;
        always @(posedge clk_i) begin
            geometry_a_r <= geometry_mul_a_i;
            geometry_b_r <= geometry_mul_b_i;
        end
        always @(*) begin
            a_w = {{1{first_even_w[47]}},first_even_w[47:0]};
            b_w = 33'b0;
            ea_w = first_even_w[91:82];
            eb_w = 10'b0;
            begin
            case (first_operation_w)
                5'd6: begin
                    a_w = first_even_w[48:0];
                    ea_w = first_even_w[91:82];
                    b_w = {{15{dy2_w[(first_context_w)*18+(17)]}},dy2_w[(first_context_w)*18 +:
                        18]};
                end
                5'd7: begin
                    a_w = first_odd_w[48:0];
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{dy1_w[(first_context_w)*18+(17)]}},dy1_w[(first_context_w)*18 +:
                        18]};
                end
                5'd8: begin
                    a_w = first_even_w[48:0];
                    ea_w = first_even_w[91:82];
                    b_w = {{15{dx2_w[(first_context_w)*18+(17)]}},dx2_w[(first_context_w)*18 +:
                        18]};
                end
                5'd9: begin
                    a_w = first_odd_w[48:0];
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{dx1_w[(first_context_w)*18+(17)]}},dx1_w[(first_context_w)*18 +:
                        18]};
                end
                5'd14: begin
                    a_w = {first_even_w[47],first_even_w[47:0]};
                    ea_w = first_even_w[91:82];
                    b_w = {1'b0,inverse_w[(first_context_w)*32 +: 32]};
                    eb_w = inverse_exponent_w[(first_context_w)*10 +: 10];
                end
                5'd15: begin
                    a_w = {first_odd_w[47],first_odd_w[47:0]};
                    ea_w = first_odd_w[91:82];
                    b_w = {1'b0,inverse_w[(first_context_w)*32 +: 32]};
                    eb_w = inverse_exponent_w[(first_context_w)*10 +: 10];
                end
                5'd18: begin
                    a_w = {first_even_w[47],first_even_w[47:0]};
                    ea_w = first_even_w[91:82];
                    b_w = {{15{offset_x_w[(first_context_w)*18+(17)]}},
                        offset_x_w[(first_context_w)*18 +: 18]};
                    eb_w = -10'd4;
                end
                5'd19: begin
                    a_w = {first_odd_w[47],first_odd_w[47:0]};
                    ea_w = first_odd_w[91:82];
                    b_w = {{15{offset_y_w[(first_context_w)*18+(17)]}},
                        offset_y_w[(first_context_w)*18 +: 18]};
                    eb_w = -10'd4;
                end
                default: begin end
            endcase
            end
            if (first_w[16]) begin a_w = geometry_a_r; b_w = geometry_b_r;
                ea_w = 10'b0; eb_w = 10'b0; end
        end
        edrv32_gpu2_tile_multiply u_multiply (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .a_i(a_w),
            .b_i(b_w),
            .exponent_a_i(ea_w),
            .exponent_b_i(eb_w),
            .write_valid_o(unused_valid_w),
            .write_product_o(product_w),
            .write_exponent_o(exponent_w),
            .write_q31_o(q31_w)
        );
        assign result_data_w[6] = {exponent_w,product_w};
        assign result_key_w[6] = 10'b0;

        assign geometry_mul_valid_o = valid_r[5] && last_w[16] && !gpu_stop_i;
        assign geometry_mul_context_o = last_w[15:12];
        assign geometry_mul_operation_o = last_w[9:5];
        assign geometry_mul_product_o = product_w;
        assign geometry_mul_q31_o = q31_w;
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // add0: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_add0
        reg [1:0] valid_r;
        reg [16:0] metadata_r [0:1];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = geometry_add_valid_i;
        assign owner_w = geometry_w ? {geometry_add_context_i,2'd0} :
            issue_slot_w[42 +: 6];
        assign operation_w = geometry_w ? geometry_add_operation_i :
            issue_operation_w[35 +: 5];
        assign destination_w = {issue_bank_w[7],issue_row_w[28 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[1];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 2'b0;
            else if (gpu_stop_i) valid_r <= 2'b0;
            else valid_r <= {valid_r[0:0],issue_valid_w[7] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 2; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[7] = valid_r[1] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[7] = last_w[15:10];
        assign result_operation_w[7] = last_w[9:5];
        assign result_destination_w[7] = last_w[4:0];
        assign first_even_w = even_w[(first_slot_w)*92 +: 92];
        assign first_odd_w = odd_w[(first_slot_w)*92 +: 92];
        reg [81:0] a_w;
        reg [81:0] b_w;
        reg [9:0] ea_w;
        reg [9:0] eb_w;
        reg bf_w;
        reg difference_w;
        reg subtract_w;
        wire [81:0] sum_w;
        wire [9:0] exponent_w;
        wire pass_w;
        wire unused_valid_w;
        reg [81:0] geometry_a_r;
        reg [81:0] geometry_b_r;
        reg geometry_subtract_r;
        always @(posedge clk_i) begin
            geometry_a_r <= geometry_add_a_i;
            geometry_b_r <= geometry_add_b_i;
            geometry_subtract_r <= geometry_add_subtract_i;
        end
        always @(*) begin
            a_w = first_even_w[81:0];
            b_w = first_odd_w[81:0];
            ea_w = first_even_w[91:82] + 10'd4;
            eb_w = first_odd_w[91:82];
            bf_w = 1'b0; difference_w = 1'b0; subtract_w = 1'b1;
            begin
            case (first_operation_w)
                5'd4,5'd5: begin
                    a_w = first_odd_w[81:0]; b_w = first_even_w[81:0];
                    ea_w = first_odd_w[91:82]; eb_w = first_even_w[91:82];
                    bf_w = 1'b1; difference_w = 1'b1;
                end
                5'd22: begin
                    ea_w = first_even_w[91:82];
                    bf_w = 1'b1; subtract_w = 1'b0;
                end
                5'd24: begin
                    a_w = first_odd_w[81:0]; b_w = first_even_w[81:0];
                    ea_w = first_odd_w[91:82]; eb_w = first_even_w[91:82];
                    bf_w = 1'b1; subtract_w = 1'b0;
                end
                default: begin end
            endcase
            end
            if (first_w[16]) begin
                a_w = geometry_a_r; b_w = geometry_b_r;
                ea_w = 10'b0; eb_w = 10'b0; bf_w = 1'b0; difference_w = 1'b0;
                subtract_w = geometry_subtract_r;
            end
        end
        edrv32_gpu2_tile_add u_add (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .bf_i(bf_w),
            .difference_i(difference_w),
            .subtract_i(subtract_w),
            .a_i(a_w),
            .b_i(b_w),
            .exponent_a_i(ea_w),
            .exponent_b_i(eb_w),
            .common_exponent_i(input_common_w[(first_slot_w)*10 +: 10]),
            .write_valid_o(unused_valid_w),
            .write_sum_o(sum_w),
            .write_exponent_o(exponent_w),
            .write_passthrough_o(pass_w)
        );
        assign result_data_w[7] = {exponent_w,sum_w};
        assign result_key_w[7] = 10'b0;
        assign add_passthrough_w[0] = pass_w;
        assign geometry_add_valid_o = valid_r[1] && last_w[16] && !gpu_stop_i;
        assign geometry_add_context_o = last_w[15:12];
        assign geometry_add_operation_o = last_w[9:5];
        assign geometry_add_sum_o = sum_w;
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // add1: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_add1
        reg [1:0] valid_r;
        reg [16:0] metadata_r [0:1];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = 1'b0;
        assign owner_w = issue_slot_w[48 +: 6];
        assign operation_w = issue_operation_w[40 +: 5];
        assign destination_w = {issue_bank_w[8],issue_row_w[32 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[1];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 2'b0;
            else if (gpu_stop_i) valid_r <= 2'b0;
            else valid_r <= {valid_r[0:0],issue_valid_w[8] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 2; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[8] = valid_r[1] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[8] = last_w[15:10];
        assign result_operation_w[8] = last_w[9:5];
        assign result_destination_w[8] = last_w[4:0];
        assign first_even_w = even_w[(first_slot_w)*92 +: 92];
        assign first_odd_w = odd_w[(first_slot_w)*92 +: 92];
        reg [81:0] a_w;
        reg [81:0] b_w;
        reg [9:0] ea_w;
        reg [9:0] eb_w;
        reg bf_w;
        reg difference_w;
        reg subtract_w;
        wire [81:0] sum_w;
        wire [9:0] exponent_w;
        wire pass_w;
        wire unused_valid_w;
        always @(*) begin
            a_w = first_even_w[81:0];
            b_w = first_odd_w[81:0];
            ea_w = first_even_w[91:82] + 10'd4;
            eb_w = first_odd_w[91:82];
            bf_w = 1'b0; difference_w = 1'b0; subtract_w = 1'b1;
            begin
            case (first_operation_w)
                5'd4,5'd5: begin
                    a_w = first_odd_w[81:0]; b_w = first_even_w[81:0];
                    ea_w = first_odd_w[91:82]; eb_w = first_even_w[91:82];
                    bf_w = 1'b1; difference_w = 1'b1;
                end
                5'd22: begin
                    ea_w = first_even_w[91:82];
                    bf_w = 1'b1; subtract_w = 1'b0;
                end
                5'd24: begin
                    a_w = first_odd_w[81:0]; b_w = first_even_w[81:0];
                    ea_w = first_odd_w[91:82]; eb_w = first_even_w[91:82];
                    bf_w = 1'b1; subtract_w = 1'b0;
                end
                default: begin end
            endcase
            end
        end
        edrv32_gpu2_tile_add u_add (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .bf_i(bf_w),
            .difference_i(difference_w),
            .subtract_i(subtract_w),
            .a_i(a_w),
            .b_i(b_w),
            .exponent_a_i(ea_w),
            .exponent_b_i(eb_w),
            .common_exponent_i(input_common_w[(first_slot_w)*10 +: 10]),
            .write_valid_o(unused_valid_w),
            .write_sum_o(sum_w),
            .write_exponent_o(exponent_w),
            .write_passthrough_o(pass_w)
        );
        assign result_data_w[8] = {exponent_w,sum_w};
        assign result_key_w[8] = 10'b0;
        assign add_passthrough_w[1] = pass_w;
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // add2: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_add2
        reg [1:0] valid_r;
        reg [16:0] metadata_r [0:1];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = 1'b0;
        assign owner_w = issue_slot_w[54 +: 6];
        assign operation_w = issue_operation_w[45 +: 5];
        assign destination_w = {issue_bank_w[9],issue_row_w[36 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[1];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 2'b0;
            else if (gpu_stop_i) valid_r <= 2'b0;
            else valid_r <= {valid_r[0:0],issue_valid_w[9] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 2; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[9] = valid_r[1] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[9] = last_w[15:10];
        assign result_operation_w[9] = last_w[9:5];
        assign result_destination_w[9] = last_w[4:0];
        assign first_even_w = even_w[(first_slot_w)*92 +: 92];
        assign first_odd_w = odd_w[(first_slot_w)*92 +: 92];
        reg [81:0] a_w;
        reg [81:0] b_w;
        reg [9:0] ea_w;
        reg [9:0] eb_w;
        reg bf_w;
        reg difference_w;
        reg subtract_w;
        wire [81:0] sum_w;
        wire [9:0] exponent_w;
        wire pass_w;
        wire unused_valid_w;
        always @(*) begin
            a_w = first_even_w[81:0];
            b_w = first_odd_w[81:0];
            ea_w = first_even_w[91:82] + 10'd4;
            eb_w = first_odd_w[91:82];
            bf_w = 1'b0; difference_w = 1'b0; subtract_w = 1'b1;
            begin
            case (first_operation_w)
                5'd4,5'd5: begin
                    a_w = first_odd_w[81:0]; b_w = first_even_w[81:0];
                    ea_w = first_odd_w[91:82]; eb_w = first_even_w[91:82];
                    bf_w = 1'b1; difference_w = 1'b1;
                end
                5'd22: begin
                    ea_w = first_even_w[91:82];
                    bf_w = 1'b1; subtract_w = 1'b0;
                end
                5'd24: begin
                    a_w = first_odd_w[81:0]; b_w = first_even_w[81:0];
                    ea_w = first_odd_w[91:82]; eb_w = first_even_w[91:82];
                    bf_w = 1'b1; subtract_w = 1'b0;
                end
                default: begin end
            endcase
            end
        end
        edrv32_gpu2_tile_add u_add (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .bf_i(bf_w),
            .difference_i(difference_w),
            .subtract_i(subtract_w),
            .a_i(a_w),
            .b_i(b_w),
            .exponent_a_i(ea_w),
            .exponent_b_i(eb_w),
            .common_exponent_i(input_common_w[(first_slot_w)*10 +: 10]),
            .write_valid_o(unused_valid_w),
            .write_sum_o(sum_w),
            .write_exponent_o(exponent_w),
            .write_passthrough_o(pass_w)
        );
        assign result_data_w[9] = {exponent_w,sum_w};
        assign result_key_w[9] = 10'b0;
        assign add_passthrough_w[2] = pass_w;
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // narrow0: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_narrow0
        reg [3:0] valid_r;
        reg [16:0] metadata_r [0:3];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = 1'b0;
        assign owner_w = issue_slot_w[60 +: 6];
        assign operation_w = issue_operation_w[50 +: 5];
        assign destination_w = {issue_bank_w[10],issue_row_w[40 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[3];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 4'b0;
            else if (gpu_stop_i) valid_r <= 4'b0;
            else valid_r <= {valid_r[2:0],issue_valid_w[10] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 4; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[10] = valid_r[3] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[10] = last_w[15:10];
        assign result_operation_w[10] = last_w[9:5];
        assign result_destination_w[10] = last_w[4:0];
        assign first_even_w = even_w[(first_slot_w)*92 +: 92];
        assign first_odd_w = odd_w[(first_slot_w)*92 +: 92];
        wire [31:0] fp_w;
        wire [7:0] fp_exponent_w;
        wire [23:0] fp_magnitude_w;
        wire [3:0] low_w;
        wire [3:0] middle_w;
        wire [3:0] high_w;
        wire [4:0] length_w;
        wire [9:0] fp_physical_w;
        wire [9:0] fp_normal_w;
        wire [91:0] source_w;
        wire [47:0] source_mantissa_w;
        wire [9:0] source_exponent_w;
        wire [9:0] common_w;
        wire [47:0] mantissa_w;
        wire [9:0] exponent_w;
        wire unused_valid_w;
        assign fp_w = input_words_w[0];
        assign fp_exponent_w = fp_w[30:23];
        assign fp_magnitude_w = {(|fp_exponent_w),fp_w[22:0]};
        assign low_w = bit_length_eight(fp_magnitude_w[7:0]);
        assign middle_w = bit_length_eight(fp_magnitude_w[15:8]);
        assign high_w = bit_length_eight(fp_magnitude_w[23:16]);
        assign length_w = (|fp_magnitude_w[23:16]) ? 5'd16 + {1'b0,high_w} :
            (|fp_magnitude_w[15:8]) ? 5'd8 + {1'b0,middle_w} : {1'b0,low_w};
        assign fp_physical_w = ((|fp_exponent_w) ? {2'b0,fp_exponent_w} : 10'd1) - 10'd150;
        assign fp_normal_w = fp_magnitude_w == 24'b0 ? 10'b0 :
            (|fp_exponent_w) ? {2'b0,fp_exponent_w} - 10'd173 :
            {5'b0,length_w} - 10'd196;
        assign source_w = first_operation_w == 5'd28 ? first_odd_w : first_even_w;
        assign source_mantissa_w = first_operation_w < 5'd3 ?
            (fp_w[31] ? -{24'b0,fp_magnitude_w} : {24'b0,fp_magnitude_w}) : source_w[47:0];
        assign source_exponent_w = first_operation_w < 5'd3 ? fp_physical_w : source_w[91:82];
        assign common_w = first_operation_w < 5'd3 ? fp_normal_w :
            first_operation_w == 5'd3 ? input_common_w[(first_slot_w)*10 +: 10] :
                source_common_w[(first_slot_w)*10 +: 10];
        edrv32_gpu2_tile_pack48 u_pack (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .mantissa_i(source_mantissa_w),
            .exponent_i(source_exponent_w),
            .common_exponent_i(common_w),
            .write_valid_o(unused_valid_w),
            .write_mantissa_o(mantissa_w),
            .write_exponent_o(exponent_w)
        );
        assign result_data_w[10] = {exponent_w,34'b0,mantissa_w};
        assign result_key_w[10] = 10'b0;

        wire unused_source_w;
        assign unused_source_w = ^source_w[81:48];
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // narrow1: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_narrow1
        reg [3:0] valid_r;
        reg [16:0] metadata_r [0:3];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = 1'b0;
        assign owner_w = issue_slot_w[66 +: 6];
        assign operation_w = issue_operation_w[55 +: 5];
        assign destination_w = {issue_bank_w[11],issue_row_w[44 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[3];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 4'b0;
            else if (gpu_stop_i) valid_r <= 4'b0;
            else valid_r <= {valid_r[2:0],issue_valid_w[11] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 4; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[11] = valid_r[3] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[11] = last_w[15:10];
        assign result_operation_w[11] = last_w[9:5];
        assign result_destination_w[11] = last_w[4:0];
        assign first_even_w = even_w[(first_slot_w)*92 +: 92];
        assign first_odd_w = odd_w[(first_slot_w)*92 +: 92];
        wire [31:0] fp_w;
        wire [7:0] fp_exponent_w;
        wire [23:0] fp_magnitude_w;
        wire [3:0] low_w;
        wire [3:0] middle_w;
        wire [3:0] high_w;
        wire [4:0] length_w;
        wire [9:0] fp_physical_w;
        wire [9:0] fp_normal_w;
        wire [91:0] source_w;
        wire [47:0] source_mantissa_w;
        wire [9:0] source_exponent_w;
        wire [9:0] common_w;
        wire [47:0] mantissa_w;
        wire [9:0] exponent_w;
        wire unused_valid_w;
        assign fp_w = input_words_w[1];
        assign fp_exponent_w = fp_w[30:23];
        assign fp_magnitude_w = {(|fp_exponent_w),fp_w[22:0]};
        assign low_w = bit_length_eight(fp_magnitude_w[7:0]);
        assign middle_w = bit_length_eight(fp_magnitude_w[15:8]);
        assign high_w = bit_length_eight(fp_magnitude_w[23:16]);
        assign length_w = (|fp_magnitude_w[23:16]) ? 5'd16 + {1'b0,high_w} :
            (|fp_magnitude_w[15:8]) ? 5'd8 + {1'b0,middle_w} : {1'b0,low_w};
        assign fp_physical_w = ((|fp_exponent_w) ? {2'b0,fp_exponent_w} : 10'd1) - 10'd150;
        assign fp_normal_w = fp_magnitude_w == 24'b0 ? 10'b0 :
            (|fp_exponent_w) ? {2'b0,fp_exponent_w} - 10'd173 :
            {5'b0,length_w} - 10'd196;
        assign source_w = first_operation_w == 5'd28 ? first_odd_w : first_even_w;
        assign source_mantissa_w = first_operation_w < 5'd3 ?
            (fp_w[31] ? -{24'b0,fp_magnitude_w} : {24'b0,fp_magnitude_w}) : source_w[47:0];
        assign source_exponent_w = first_operation_w < 5'd3 ? fp_physical_w : source_w[91:82];
        assign common_w = first_operation_w < 5'd3 ? fp_normal_w :
            first_operation_w == 5'd3 ? input_common_w[(first_slot_w)*10 +: 10] :
                source_common_w[(first_slot_w)*10 +: 10];
        edrv32_gpu2_tile_pack48 u_pack (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .mantissa_i(source_mantissa_w),
            .exponent_i(source_exponent_w),
            .common_exponent_i(common_w),
            .write_valid_o(unused_valid_w),
            .write_mantissa_o(mantissa_w),
            .write_exponent_o(exponent_w)
        );
        assign result_data_w[11] = {exponent_w,34'b0,mantissa_w};
        assign result_key_w[11] = 10'b0;

        wire unused_source_w;
        assign unused_source_w = ^source_w[81:48];
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    // narrow2: stage0 reads scratch, arithmetic first stage captures it.
    generate begin : g_narrow2
        reg [3:0] valid_r;
        reg [16:0] metadata_r [0:3];
        integer stage;
        wire geometry_w;
        wire [5:0] owner_w;
        wire [4:0] operation_w;
        wire [4:0] destination_w;
        wire [16:0] first_w;
        wire [16:0] last_w;
        wire [5:0] first_slot_w;
        wire [3:0] first_context_w;
        wire [4:0] first_operation_w;
        wire [91:0] first_even_w;
        wire [91:0] first_odd_w;
        assign geometry_w = 1'b0;
        assign owner_w = issue_slot_w[72 +: 6];
        assign operation_w = issue_operation_w[60 +: 5];
        assign destination_w = {issue_bank_w[12],issue_row_w[48 +: 4]};
        assign first_w = metadata_r[0];
        assign last_w = metadata_r[3];
        assign first_slot_w = first_w[15:10];
        assign first_context_w = first_slot_w[5:2];
        assign first_operation_w = first_w[9:5];
        always @(posedge clk_i or negedge rst_n_i) begin
            if (!rst_n_i) valid_r <= 4'b0;
            else if (gpu_stop_i) valid_r <= 4'b0;
            else valid_r <= {valid_r[2:0],issue_valid_w[12] || geometry_w};
        end
        always @(posedge clk_i) begin
            metadata_r[0] <= {geometry_w,owner_w,operation_w,destination_w};
            for (stage = 1; stage < 4; stage = stage+1)
                metadata_r[stage] <= metadata_r[stage-1];
        end
        assign result_valid_w[12] = valid_r[3] && !last_w[16] && !gpu_stop_i;
        assign result_slot_w[12] = last_w[15:10];
        assign result_operation_w[12] = last_w[9:5];
        assign result_destination_w[12] = last_w[4:0];
        assign first_even_w = even_w[(first_slot_w)*92 +: 92];
        assign first_odd_w = odd_w[(first_slot_w)*92 +: 92];
        wire [31:0] fp_w;
        wire [7:0] fp_exponent_w;
        wire [23:0] fp_magnitude_w;
        wire [3:0] low_w;
        wire [3:0] middle_w;
        wire [3:0] high_w;
        wire [4:0] length_w;
        wire [9:0] fp_physical_w;
        wire [9:0] fp_normal_w;
        wire [91:0] source_w;
        wire [47:0] source_mantissa_w;
        wire [9:0] source_exponent_w;
        wire [9:0] common_w;
        wire [47:0] mantissa_w;
        wire [9:0] exponent_w;
        wire unused_valid_w;
        assign fp_w = input_words_w[2];
        assign fp_exponent_w = fp_w[30:23];
        assign fp_magnitude_w = {(|fp_exponent_w),fp_w[22:0]};
        assign low_w = bit_length_eight(fp_magnitude_w[7:0]);
        assign middle_w = bit_length_eight(fp_magnitude_w[15:8]);
        assign high_w = bit_length_eight(fp_magnitude_w[23:16]);
        assign length_w = (|fp_magnitude_w[23:16]) ? 5'd16 + {1'b0,high_w} :
            (|fp_magnitude_w[15:8]) ? 5'd8 + {1'b0,middle_w} : {1'b0,low_w};
        assign fp_physical_w = ((|fp_exponent_w) ? {2'b0,fp_exponent_w} : 10'd1) - 10'd150;
        assign fp_normal_w = fp_magnitude_w == 24'b0 ? 10'b0 :
            (|fp_exponent_w) ? {2'b0,fp_exponent_w} - 10'd173 :
            {5'b0,length_w} - 10'd196;
        assign source_w = first_operation_w == 5'd28 ? first_odd_w : first_even_w;
        assign source_mantissa_w = first_operation_w < 5'd3 ?
            (fp_w[31] ? -{24'b0,fp_magnitude_w} : {24'b0,fp_magnitude_w}) : source_w[47:0];
        assign source_exponent_w = first_operation_w < 5'd3 ? fp_physical_w : source_w[91:82];
        assign common_w = first_operation_w < 5'd3 ? fp_normal_w :
            first_operation_w == 5'd3 ? input_common_w[(first_slot_w)*10 +: 10] :
                source_common_w[(first_slot_w)*10 +: 10];
        edrv32_gpu2_tile_pack48 u_pack (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .valid_i(1'b1),
            .mantissa_i(source_mantissa_w),
            .exponent_i(source_exponent_w),
            .common_exponent_i(common_w),
            .write_valid_o(unused_valid_w),
            .write_mantissa_o(mantissa_w),
            .write_exponent_o(exponent_w)
        );
        assign result_data_w[12] = {exponent_w,34'b0,mantissa_w};
        assign result_key_w[12] = 10'b0;

        wire unused_source_w;
        assign unused_source_w = ^source_w[81:48];
        wire unused_metadata_w;
        assign unused_metadata_w = ^{first_w[16], first_w[4:0], first_context_w,
            first_slot_w[1:0], first_even_w[81:49], first_odd_w[81:49]};
    end endgenerate
    generate
        for (slot = 0; slot < 40; slot = slot+1) begin : g_write
            localparam [5:0] SLOT = slot;
            wire [12:0] even_select_w;
            wire [12:0] odd_select_w;
            wire [3:0] even_address_w;
            wire [3:0] odd_address_w;
            wire [4:0] even_operation_w;
            wire [4:0] odd_operation_w;
            wire [91:0] even_data_w;
            wire [91:0] odd_data_w;
            for (port = 0; port < 13; port = port+1) begin : g_select
                assign even_select_w[port] = result_valid_w[port] &&
                    result_slot_w[port] == SLOT && !result_destination_w[port][4];
                assign odd_select_w[port] = result_valid_w[port] &&
                    result_slot_w[port] == SLOT && result_destination_w[port][4];
            end
            assign write_valid_w[slot*2] = |even_select_w;
            assign write_valid_w[slot*2+1] = |odd_select_w;
            for (bit_index = 0; bit_index < 4; bit_index = bit_index+1) begin : g_address
                wire [12:0] even_bits_w;
                wire [12:0] odd_bits_w;
                for (port = 0; port < 13; port = port+1) begin : g_port
                    assign even_bits_w[port] = even_select_w[port] &&
                        result_destination_w[port][bit_index];
                    assign odd_bits_w[port] = odd_select_w[port] &&
                        result_destination_w[port][bit_index];
                end
                assign even_address_w[bit_index] = |even_bits_w;
                assign odd_address_w[bit_index] = |odd_bits_w;
            end
            for (bit_index = 0; bit_index < 5; bit_index = bit_index+1) begin : g_operation
                wire [12:0] even_bits_w;
                wire [12:0] odd_bits_w;
                for (port = 0; port < 13; port = port+1) begin : g_port
                    assign even_bits_w[port] = even_select_w[port] &&
                        result_operation_w[port][bit_index];
                    assign odd_bits_w[port] = odd_select_w[port] &&
                        result_operation_w[port][bit_index];
                end
                assign even_operation_w[bit_index] = |even_bits_w;
                assign odd_operation_w[bit_index] = |odd_bits_w;
            end
            wire [91:0] even_terms_w [0:12];
            wire [91:0] odd_terms_w [0:12];
            wire [91:0] even_pairs_w [0:6];
            wire [91:0] odd_pairs_w [0:6];
            wire [91:0] even_groups_w [0:3];
            wire [91:0] odd_groups_w [0:3];
            wire [91:0] even_tops_w [0:1];
            wire [91:0] odd_tops_w [0:1];
            // Whole-word source masks feed a balanced thirteen-way OR tree.
            for (port = 0; port < 13; port = port+1) begin : g_data_term
                assign even_terms_w[port] = {92{even_select_w[port]}} & result_data_w[port];
                assign odd_terms_w[port] = {92{odd_select_w[port]}} & result_data_w[port];
            end
            for (bit_index = 0; bit_index < 6; bit_index = bit_index+1) begin : g_data_pair
                assign even_pairs_w[bit_index] = even_terms_w[bit_index*2] |
                    even_terms_w[bit_index*2+1];
                assign odd_pairs_w[bit_index] = odd_terms_w[bit_index*2] |
                    odd_terms_w[bit_index*2+1];
            end
            assign even_pairs_w[6] = even_terms_w[12];
            assign odd_pairs_w[6] = odd_terms_w[12];
            for (bit_index = 0; bit_index < 3; bit_index = bit_index+1) begin : g_data_group
                assign even_groups_w[bit_index] = even_pairs_w[bit_index*2] |
                    even_pairs_w[bit_index*2+1];
                assign odd_groups_w[bit_index] = odd_pairs_w[bit_index*2] |
                    odd_pairs_w[bit_index*2+1];
            end
            assign even_groups_w[3] = even_pairs_w[6];
            assign odd_groups_w[3] = odd_pairs_w[6];
            for (bit_index = 0; bit_index < 2; bit_index = bit_index+1) begin : g_data_top
                assign even_tops_w[bit_index] = even_groups_w[bit_index*2] |
                    even_groups_w[bit_index*2+1];
                assign odd_tops_w[bit_index] = odd_groups_w[bit_index*2] |
                    odd_groups_w[bit_index*2+1];
            end
            assign even_data_w = even_tops_w[0] | even_tops_w[1];
            assign odd_data_w = odd_tops_w[0] | odd_tops_w[1];
            assign write_address_w[slot*8 +: 4] = even_address_w;
            assign write_address_w[slot*8+4 +: 4] = odd_address_w;
            assign write_data_w[slot*184 +: 92] = even_data_w;
            assign write_data_w[slot*184+92 +: 92] = odd_data_w;
            assign complete_even_w[slot*5 +: 5] = even_operation_w;
            assign complete_odd_w[slot*5 +: 5] = odd_operation_w;
        end
    endgenerate
    generate
        for (slot = 0; slot < 40; slot = slot+1) begin : g_representation
            localparam [5:0] SLOT = slot;
            reg input_nonzero_r;
            reg source_nonzero_r;
            reg [9:0] input_exponent_r;
            reg [9:0] source_key_r;
            reg passthrough_r;
            wire [2:0] input_select_w;
            wire [2:0] source_select_w;
            wire [2:0] pass_select_w;
            wire [9:0] incoming_exponent_w;
            wire [9:0] incoming_key_w;
            wire incoming_pass_w;
            for (port = 0; port < 3; port = port+1) begin : g_port
                wire [47:0] narrow_word_w;
                wire [91:0] wide_word_w;
                assign narrow_word_w = result_data_w[port+10][47:0];
                assign wide_word_w = result_data_w[port];
                assign input_select_w[port] = result_valid_w[port+10] &&
                    result_slot_w[port+10] == SLOT && result_operation_w[port+10] < 5'd3 &&
                    narrow_word_w[47:0] != 48'b0;
                assign source_select_w[port] = result_valid_w[port] &&
                    result_slot_w[port] == SLOT &&
                    (result_operation_w[port] == 5'd16 || result_operation_w[port] == 5'd17 ||
                    result_operation_w[port] == 5'd25) && wide_word_w[47:0] != 48'b0;
                assign pass_select_w[port] = result_valid_w[port+7] &&
                    result_slot_w[port+7] == SLOT &&
                    (result_operation_w[port+7] == 5'd22 || result_operation_w[port+7] == 5'd24);
                wire unused_w;
                assign unused_w = ^wide_word_w[91:48];
            end
            assign incoming_exponent_w = ({10{input_select_w[0]}} & result_data_w[0+10][91:82])
                | ({10{input_select_w[1]}} & result_data_w[1+10][91:82]) |
                ({10{input_select_w[2]}} & result_data_w[2+10][91:82]);
            assign incoming_key_w = ({10{source_select_w[0]}} & result_key_w[0]) |
                ({10{source_select_w[1]}} & result_key_w[1]) | ({10{source_select_w[2]}} &
                result_key_w[2]);
            assign incoming_pass_w = |(pass_select_w & add_passthrough_w);
            assign input_common_w[(slot)*10 +: 10] = input_exponent_r;
            assign source_common_w[(slot)*10 +: 10] = source_nonzero_r ? source_key_r - 10'd47 :
                10'b0;
            assign passthrough_w[slot] = passthrough_r;
            always @(posedge clk_i) begin
                if (row_valid_i && row_slot_i == SLOT) begin
                    input_nonzero_r <= 1'b0; source_nonzero_r <= 1'b0;
                    input_exponent_r <= 10'b0; source_key_r <= 10'b0; passthrough_r <= 1'b0;
                end else begin
                    if (|input_select_w) begin
                        input_nonzero_r <= 1'b1;
                        if (!input_nonzero_r ||
                            $signed(incoming_exponent_w) > $signed(input_exponent_r))
                            input_exponent_r <= incoming_exponent_w;
                    end
                    if (|source_select_w) begin
                        source_nonzero_r <= 1'b1;
                        if (!source_nonzero_r || $signed(incoming_key_w) > $signed(source_key_r))
                            source_key_r <= incoming_key_w;
                    end
                    if (|pass_select_w) passthrough_r <= incoming_pass_w;
                end
            end
        end
    endgenerate
endmodule
