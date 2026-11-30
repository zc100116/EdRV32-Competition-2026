// Test adapter: exercise the production post engine with one clipped vertex.
module projection_adapter (
    input wire clk_i, rst_n_i,
    input wire req_valid_i,
    output wire req_ready_o,
    input wire [127:0] req_position_i, req_color_i, req_back_color_i,
    input wire [127:0] req_tex0_i, req_tex1_i,
    input wire [31:0] req_fog_i,
    input wire req_extended_i,
    input wire [1:0] req_tex_enable_i,
    input wire [95:0] req_scale_i, req_offset_i,
    output wire resp_valid_o,
    input wire resp_ready_i,
    output wire [255:0] resp_data_o,
    output wire resp_last_o,
    output wire signed [31:0] resp_x_o, resp_y_o,
    output wire math_valid_o,
    input wire math_ready_i,
    output wire [4:0] math_op_o,
    output wire [127:0] math_a_o, math_b_o, math_c_o,
    output wire [13:0] math_tag_o,
    input wire math_valid_i,
    input wire [127:0] math_data_i,
    input wire [13:0] math_tag_i
);
    reg [127:0] memory [0:511];
    wire read_request;
    wire [8:0] read_address;
    reg [127:0] read_data;
    wire write_enable;
    wire [8:0] write_address;
    wire [127:0] write_data;
    wire [2:0] raw_field;
    reg [127:0] raw_data;
    wire vec_request, rcp_request;
    wire [4:0] vec_op;
    wire [127:0] vec_a, vec_b, vec_c;
    wire [13:0] vec_tag, rcp_tag;
    wire [31:0] rcp_data;
    wire [127:0] metadata;
    reg record_done;
    assign math_valid_o = rcp_request || vec_request;
    assign math_op_o = rcp_request ? 5'd10 : vec_op;
    assign math_a_o = rcp_request ? 128'b0 : vec_a;
    assign math_b_o = rcp_request ? {96'b0, rcp_data} : vec_b;
    assign math_c_o = vec_c;
    assign math_tag_o = rcp_request ? rcp_tag : vec_tag;
    assign resp_x_o = metadata[63:32];
    assign resp_y_o = metadata[95:64];
    always @(posedge clk_i) begin
        if (read_request) read_data <= memory[read_address];
        if (write_enable) memory[write_address] <= write_data;
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) record_done <= 0;
        else record_done <= resp_valid_o && resp_ready_i && resp_last_o;
    end
    always @(*) begin
        case (raw_field)
            0: raw_data = req_position_i;
            1: raw_data = req_color_i;
            2: raw_data = req_back_color_i;
            3: raw_data = req_tex0_i;
            4: raw_data = req_tex1_i;
            5: raw_data = {96'b0, req_fog_i};
            default: raw_data = 0;
        endcase
    end
    edrv32_gpu2_geom_post u_post (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .start_i(req_valid_i),
        .ready_o(req_ready_o),
        .count_i(5'd1),
        .first_slot_i(6'b0),
        .slow_i(1'b1),
        .extended_i(req_extended_i),
        .user_plane_i(1'b0),
        .tex_enable_i(req_tex_enable_i),
        .scale_i(req_scale_i),
        .offset_i(req_offset_i),
        .done_o(),
        .active_o(),
        .source_clip_o(),
        .stage_read_request_o(read_request),
        .stage_read_grant_i(1'b1),
        .stage_read_addr_o(read_address),
        .stage_read_data_i(read_data),
        .stage_write_o(write_enable),
        .stage_write_addr_o(write_address),
        .stage_write_data_o(write_data),
        .raw_request_o(),
        .raw_grant_i(1'b1),
        .raw_capture_i(1'b0),
        .raw_return_ready_o(),
        .raw_slot_o(),
        .raw_field_o(raw_field),
        .raw_data_i(raw_data),
        .raw_cache_data_i(128'b0),
        .raw_clip_data_i(raw_data),
        .raw_cache_mask_i(8'b0),
        .raw_source_clip_i(8'hff),
        .math_valid_o(vec_request),
        .math_ready_i(math_ready_i && !rcp_request),
        .math_op_o(vec_op),
        .math_a_o(vec_a),
        .math_b_o(vec_b),
        .math_c_o(vec_c),
        .math_tag_o(vec_tag),
        .rcp_request_valid_o(rcp_request),
        .rcp_request_ready_i(math_ready_i),
        .rcp_request_data_o(rcp_data),
        .rcp_request_tag_o(rcp_tag),
        .vec_valid_i(math_valid_i && math_tag_i[6:4] != 2),
        .vec_data_i(math_data_i),
        .vec_tag_i(math_tag_i),
        .rcp_valid_i(math_valid_i && math_tag_i[6:4] == 2),
        .rcp_data_i(math_data_i[31:0]),
        .rcp_tag_i(math_tag_i),
        .next_address_i(32'h1000),
        .record_valid_o(resp_valid_o),
        .record_ready_i(resp_ready_i),
        .record_address_o(),
        .record_data_o(resp_data_o),
        .record_last_o(resp_last_o),
        .record_done_i(record_done),
        .metadata_valid_o(),
        .metadata_ready_i(1'b1),
        .metadata_slot_o(),
        .metadata_data_o(metadata),
        .committed_o(),
        .allocated_o()
    );
endmodule
