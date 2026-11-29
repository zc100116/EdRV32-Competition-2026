// File: edrv32_gpu2_tile_vertex_rows.v
// Spec: gpu-v2-spec 2.3 and 2.6, FP32 attribute rows from pinned vertex records.
// Description: Four ordered row credits, duplicate-word coalescing and two reads per bank.
//              Flat provoking and back colors select record words before physical reads.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_vertex_rows (
    input wire clk_i,
    input wire rst_n_i,
    input wire request_valid_i,
    output wire request_ready_o,
    input wire [5:0] request_slot_i,
    input wire [3:0] request_attribute_i,
    input wire request_last_i,
    input wire [59:0] handles0_i,
    input wire [59:0] handles1_i,
    input wire [59:0] handles2_i,
    input wire [19:0] provoking_i,
    input wire [9:0] back_i,
    input wire flat_i,
    input wire double_i,
    input wire [1:0] bank_available_i,
    output wire [1:0] issue_bank_o,
    output wire [3:0] read_valid_o,
    output wire [39:0] read_address_o,
    input wire [127:0] read_data_i,
    output wire source_valid_o,
    output wire [5:0] source_slot_o,
    output wire [3:0] source_attribute_o,
    output wire [95:0] source_values_o,
    output wire source_last_o,
    input wire gpu_stop_i
);
    reg [1:0] input_ptr_r;
    reg [1:0] issue_ptr_r;
    reg [1:0] output_ptr_r;
    reg [2:0] count_r;
    reg source_valid_r;
    wire accept_w;
    wire emit_w;
    wire advance_issue_w;
    wire [3:0] occupied_w;
    wire [3*(3+1)-1:0] pending_w;
    wire [3*(3+1)-1:0] complete_w;
    wire [2:0] current_pending_w;
    wire [2:0] granted_w;
    wire [10:0] request_key_w [0:2];
    wire [10:0] current_key_w [0:2];
    wire [5:0] handles_w [0:2];
    wire [6*(9+1)-1:0] handle0_w;
    wire [6*(9+1)-1:0] handle1_w;
    wire [6*(9+1)-1:0] handle2_w;
    wire [2*(9+1)-1:0] provoking_w;
    wire [3:0] request_context_w;
    wire color_w;
    wire [4:0] record_word_w;
    wire [5:0] provoking_handle_w;
    wire [2:0] unique_w;
    wire [2:0] masks_w [0:3];
    wire [10:0] selected_key_w [0:3];
    wire [31:0] return_data_w [0:3];
    reg [3:0] command_valid_r;
    reg [1:0] command_row_r;
    reg [11:0] command_masks_r;
    reg [3:0] return_valid_r;
    reg [1:0] return_row_r;
    reg [11:0] return_masks_r;
    wire [2:0] completed_now_w;
    wire [31:0] metadata_w;
    wire [31:0] tuple_w [0:2];
    assign request_context_w = request_slot_i[5:2];
    assign color_w = request_attribute_i >= 4'd10 && request_attribute_i <= 4'd13;
    assign record_word_w = color_w && double_i && back_i[request_context_w] ?
        {1'b0,request_attribute_i} + 5'd6 : {1'b0,request_attribute_i};
    assign provoking_handle_w = provoking_w[(request_context_w)*2 +: 2] == 2'd0 ?
        handle0_w[(request_context_w)*6 +: 6] : provoking_w[(request_context_w)*2 +: 2] == 2'd1 ?
        handle1_w[(request_context_w)*6 +: 6] : handle2_w[(request_context_w)*6 +: 6];
    assign handles_w[0] = flat_i && color_w ? provoking_handle_w : handle0_w[(request_context_w)*6
        +: 6];
    assign handles_w[1] = flat_i && color_w ? provoking_handle_w : handle1_w[(request_context_w)*6
        +: 6];
    assign handles_w[2] = flat_i && color_w ? provoking_handle_w : handle2_w[(request_context_w)*6
        +: 6];
    assign request_ready_o = count_r < 3'd4;
    assign accept_w = request_valid_i && request_ready_o && !gpu_stop_i;
    assign emit_w = occupied_w[output_ptr_r] && (&complete_w[(output_ptr_r)*3 +: 3]) && !gpu_stop_i;
    assign source_valid_o = source_valid_r;
    assign source_slot_o = metadata_w[13:8];
    assign source_attribute_o = metadata_w[7:4];
    assign source_last_o = metadata_w[0];
    assign source_values_o = {tuple_w[2],tuple_w[1],tuple_w[0]};
    assign current_pending_w = occupied_w[issue_ptr_r] ? pending_w[(issue_ptr_r)*3 +: 3] : 3'b0;
    assign advance_issue_w = |granted_w && (current_pending_w & ~granted_w) == 3'b0;
    assign granted_w = masks_w[0] | masks_w[1] | masks_w[2] | masks_w[3];
    assign issue_bank_o[0] = |read_valid_o[1:0];
    assign issue_bank_o[1] = |read_valid_o[3:2];
    assign completed_now_w = ({3{return_valid_r[0]}} & return_masks_r[2:0]) |
        ({3{return_valid_r[1]}} & return_masks_r[5:3]) |
        ({3{return_valid_r[2]}} & return_masks_r[8:6]) |
        ({3{return_valid_r[3]}} & return_masks_r[11:9]);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            input_ptr_r <= 2'b0; issue_ptr_r <= 2'b0; output_ptr_r <= 2'b0;
            count_r <= 3'b0; source_valid_r <= 1'b0;
            command_valid_r <= 4'b0; return_valid_r <= 4'b0;
        end else if (gpu_stop_i) begin
            input_ptr_r <= 2'b0; issue_ptr_r <= 2'b0; output_ptr_r <= 2'b0;
            count_r <= 3'b0; source_valid_r <= 1'b0;
            command_valid_r <= 4'b0; return_valid_r <= 4'b0;
        end else begin
            if (accept_w) input_ptr_r <= input_ptr_r + 2'd1;
            if (advance_issue_w) issue_ptr_r <= issue_ptr_r + 2'd1;
            if (emit_w) output_ptr_r <= output_ptr_r + 2'd1;
            count_r <= count_r + {2'b0,accept_w} - {2'b0,emit_w};
            source_valid_r <= emit_w;
            command_valid_r <= read_valid_o;
            return_valid_r <= command_valid_r;
        end
    end
    always @(posedge clk_i) begin
        command_row_r <= issue_ptr_r;
        command_masks_r <= {masks_w[3],masks_w[2],masks_w[1],masks_w[0]};
        return_row_r <= command_row_r;
        return_masks_r <= command_masks_r;
    end
    edrv32_ram_gpu2_tile_16x32 u_metadata (
        .clk_i(clk_i),
        .wr_en_i(accept_w),
        .wr_addr_i({2'b0,input_ptr_r}),
        .wr_data_i({18'b0,request_slot_i,request_attribute_i,3'b0,request_last_i}),
        .rd_en_i(1'b1),
        .rd_addr_i({2'b0,output_ptr_r}),
        .rd_data_o(metadata_w)
    );
    genvar context_index;
    genvar vertex;
    genvar row;
    genvar bank;
    genvar port;
    generate
        for (context_index = 0; context_index < 10; context_index = context_index+1) begin
            : g_context
            assign handle0_w[(context_index)*6 +: 6] = handles0_i[context_index*6 +: 6];
            assign handle1_w[(context_index)*6 +: 6] = handles1_i[context_index*6 +: 6];
            assign handle2_w[(context_index)*6 +: 6] = handles2_i[context_index*6 +: 6];
            assign provoking_w[(context_index)*2 +: 2] = provoking_i[context_index*2 +: 2];
        end
        for (vertex = 0; vertex < 3; vertex = vertex+1) begin : g_vertex
            reg [10:0] keys_r [0:3];
            // Packed read aliases avoid PDS wire-array RAM inference.
            wire [43:0] keys_r_mux_w;
            assign keys_r_mux_w[0 +: 11] = keys_r[0];
            assign keys_r_mux_w[11 +: 11] = keys_r[1];
            assign keys_r_mux_w[22 +: 11] = keys_r[2];
            assign keys_r_mux_w[33 +: 11] = keys_r[3];
            wire [5:0] handle_w;
            wire [2:0] earlier_w;
            wire [31:0] selected_data_w;
            wire [3:0] write_select_w;
            assign handle_w = handles_w[vertex];
            assign request_key_w[vertex] = {handle_w[0]^handle_w[2],handle_w[5:1],record_word_w};
            assign current_key_w[vertex] = keys_r_mux_w[(issue_ptr_r)*11 +: 11];
            always @(posedge clk_i) begin
                if (accept_w) keys_r[input_ptr_r] <= request_key_w[vertex];
            end
            for (row = 0; row < 3; row = row+1) begin : g_duplicate
                localparam PREVIOUS = row;
                if (PREVIOUS < vertex) begin : g_earlier
                    assign earlier_w[row] = current_pending_w[row] &&
                        current_key_w[row] == current_key_w[vertex];
                end else begin : g_later
                    assign earlier_w[row] = 1'b0;
                end
            end
            assign unique_w[vertex] = current_pending_w[vertex] && !(|earlier_w);
            for (port = 0; port < 4; port = port+1) begin : g_write_source
                assign write_select_w[port] = return_valid_r[port] &&
                    return_masks_r[port*3+vertex];
            end
            assign selected_data_w = ({32{write_select_w[0]}} & return_data_w[0]) |
                ({32{write_select_w[1]}} & return_data_w[1]) |
                ({32{write_select_w[2]}} & return_data_w[2]) |
                ({32{write_select_w[3]}} & return_data_w[3]);
            edrv32_ram_gpu2_tile_16x32 u_result (
                .clk_i(clk_i),
                .wr_en_i(|write_select_w),
                .wr_addr_i({2'b0,return_row_r}),
                .wr_data_i(selected_data_w),
                .rd_en_i(1'b1),
                .rd_addr_i({2'b0,output_ptr_r}),
                .rd_data_o(tuple_w[vertex])
            );
        end
        for (row = 0; row < 4; row = row+1) begin : g_row
            reg occupied_r;
            reg [2:0] pending_r;
            reg [2:0] complete_r;
            assign occupied_w[row] = occupied_r;
            assign pending_w[(row)*3 +: 3] = pending_r;
            assign complete_w[(row)*3 +: 3] = complete_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) occupied_r <= 1'b0;
                else if (gpu_stop_i) occupied_r <= 1'b0;
                else if (accept_w && input_ptr_r == row) occupied_r <= 1'b1;
                else if (emit_w && output_ptr_r == row) occupied_r <= 1'b0;
            end
            always @(posedge clk_i) begin
                if (accept_w && input_ptr_r == row) pending_r <= 3'b111;
                else if (issue_ptr_r == row) pending_r <= pending_r & ~granted_w;
            end
            always @(posedge clk_i) begin
                if (accept_w && input_ptr_r == row) complete_r <= 3'b0;
                else if (return_row_r == row) complete_r <= complete_r | completed_now_w;
            end
        end
        for (bank = 0; bank < 2; bank = bank+1) begin : g_bank
            localparam BANK = bank;
            wire [2:0] candidate_w;
            wire [2:0] select_a_w;
            wire [2:0] select_b_w;
            for (vertex = 0; vertex < 3; vertex = vertex+1) begin : g_candidate
                wire [10:0] key_w;
                wire [2:0] before_w;
                assign key_w = current_key_w[vertex];
                wire unused_w;
                assign unused_w = ^key_w[9:0];
                assign candidate_w[vertex] = unique_w[vertex] && key_w[10] == BANK;
                assign before_w = candidate_w & (3'b111 >> (3-vertex));
                assign select_a_w[vertex] = candidate_w[vertex] && !(|before_w);
                assign select_b_w[vertex] = candidate_w[vertex] &&
                    (before_w == 3'b001 || before_w == 3'b010);
            end
            assign selected_key_w[bank*2] =
                ({11{select_a_w[0]}} & current_key_w[0]) |
                ({11{select_a_w[1]}} & current_key_w[1]) |
                ({11{select_a_w[2]}} & current_key_w[2]);
            assign selected_key_w[bank*2+1] =
                ({11{select_b_w[0]}} & current_key_w[0]) |
                ({11{select_b_w[1]}} & current_key_w[1]) |
                ({11{select_b_w[2]}} & current_key_w[2]);
            assign read_valid_o[bank*2] = bank_available_i[bank] && |candidate_w;
            assign read_valid_o[bank*2+1] = bank_available_i[bank] && |select_b_w;
            for (port = 0; port < 2; port = port+1) begin : g_port
                wire [10:0] key_w;
                assign key_w = selected_key_w[bank*2+port];
                assign read_address_o[(bank*2+port)*10 +: 10] = key_w[9:0];
                for (vertex = 0; vertex < 3; vertex = vertex+1) begin : g_mask
                    assign masks_w[bank*2+port][vertex] = read_valid_o[bank*2+port] &&
                        current_pending_w[vertex] && current_key_w[vertex] == key_w;
                end
            end
        end
        for (port = 0; port < 4; port = port+1) begin : g_return
            assign return_data_w[port] = read_data_i[port*32 +: 32];
        end
    endgenerate
    wire unused_w;
    assign unused_w = ^metadata_w[31:14] ^ ^metadata_w[3:1] ^
        selected_key_w[0][10] ^ selected_key_w[1][10] ^
        selected_key_w[2][10] ^ selected_key_w[3][10];
endmodule
