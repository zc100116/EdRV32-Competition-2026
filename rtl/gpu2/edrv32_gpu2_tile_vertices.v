// File: edrv32_gpu2_tile_vertices.v
// Spec: gpu-v2-spec 2.3, 2.6 and G2-05, sixty-four cached immutable vertex records.
// Description: Four ways/sixteen sets, FIFO among unpinned records; native two-bank data.
//              Context pins remain until the last FP32 row is consumed or zero-area discard.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_vertices (
    input wire clk_i,
    input wire rst_n_i,
    input wire tile_begin_i,
    input wire [4:0] tile_x_i,
    input wire [4:0] tile_y_i,
    input wire reference_valid_i,
    output wire reference_ready_o,
    input wire [3:0] reference_context_i,
    input wire [1:0] reference_provoking_i,
    input wire [31:0] reference_addr0_i,
    input wire [31:0] reference_addr1_i,
    input wire [31:0] reference_addr2_i,
    input wire flat_i,
    input wire double_i,
    input wire clockwise_i,
    input wire orientation_valid_i,
    input wire [3:0] orientation_context_i,
    input wire orientation_back_i,
    input wire orientation_degenerate_i,
    output wire header_valid_o,
    input wire header_ready_i,
    output wire [3:0] header_context_o,
    output wire [17:0] header_dx1_o,
    output wire [17:0] header_dy1_o,
    output wire [17:0] header_dx2_o,
    output wire [17:0] header_dy2_o,
    output wire [17:0] header_offset_x_o,
    output wire [17:0] header_offset_y_o,
    output wire [6:0] header_tile_x_o,
    output wire [6:0] header_tile_y_o,
    output wire header_clockwise_o,
    input wire request_valid_i,
    output wire request_ready_o,
    input wire [5:0] request_slot_i,
    input wire [3:0] request_attribute_i,
    input wire request_last_i,
    output wire source_valid_o,
    output wire source_last_o,
    output wire [5:0] source_slot_o,
    output wire [3:0] source_attribute_o,
    output wire [95:0] source_values_o,
    output wire arvalid_o,
    input wire arready_i,
    output wire [31:0] araddr_o,
    output wire [3:0] arlen_o,
    input wire rvalid_i,
    output wire rready_o,
    input wire [255:0] rdata_i,
    input wire [1:0] rresp_i,
    input wire rlast_i,
    output wire miss_o,
    input wire gpu_stop_i,
    output wire quiet_o
);
    function [1:0] first_four;
        input [3:0] mask_i;
        begin
            first_four = mask_i[0] ? 2'd0 : mask_i[1] ? 2'd1 :
                mask_i[2] ? 2'd2 : mask_i[3] ? 2'd3 : 2'd0;
        end
    endfunction
    function [1:0] fifo_victim;
        input [3:0] free_i;
        input [1:0] fifo_i;
        reg [3:0] rotated_w;
        begin
            rotated_w = 4'b0;
            case (fifo_i)
                2'd0: rotated_w = free_i;
                2'd1: rotated_w = {free_i[0],free_i[3:1]};
                2'd2: rotated_w = {free_i[1:0],free_i[3:2]};
                2'd3: rotated_w = {free_i[2:0],free_i[3]};
                default: begin end
            endcase
            fifo_victim = fifo_i + first_four(rotated_w);
        end
    endfunction
    localparam [3:0] S_IDLE = 4'd0;
    localparam [3:0] S_TAG_READ = 4'd1;
    localparam [3:0] S_TAG_COMPARE = 4'd2;
    localparam [3:0] S_SELECT = 4'd3;
    localparam [3:0] S_AR = 4'd4;
    localparam [3:0] S_RWAIT = 4'd5;
    localparam [3:0] S_FILL = 4'd6;
    localparam [3:0] S_CLAIM = 4'd7;
    localparam [3:0] S_POS = 4'd8;
    localparam [3:0] S_HEADER = 4'd9;
    localparam [3:0] S_STOP = 4'd10;
    reg [3:0] state_r;
    reg [3:0] context_r;
    reg [1:0] vertex_r;
    reg [31:0] address_r;
    reg [31:0] address1_r;
    reg [31:0] address2_r;
    reg [3:0] set_r;
    reg [21:0] tag_r;
    wire [3:0] tag_hit_w;
    reg [1:0] way_r;
    reg [1:0] beat_r;
    reg [1:0] pair_r;
    reg [255:0] beat_data_r;
    reg beat_last_r;
    reg outstanding_r;
    reg quiet_r;
    reg [1:0] position_vertex_r;
    wire [63:0] valid_w;
    wire [4*(15+1)-1:0] valid_sets_w;
    wire [20*(15+1)-1:0] pin_sets_w;
    wire [2*(15+1)-1:0] fifo_w;
    wire [31:0] tags_w [0:3];
    wire [3:0] hits_w;
    wire [3:0] current_valid_w;
    wire [19:0] current_pins_w;
    wire [3:0] free_ways_w;
    wire [1:0] victim_w;
    wire allocate_w;
    wire publish_w;
    wire claim_w;
    wire [5:0] claim_handle_w;
    wire [5:0] allocate_handle_w;
    wire fill_busy_w;
    wire fill_bank_w;
    wire [1:0] bank_available_w;
    wire [1:0] row_issue_bank_w;
    wire [3:0] row_read_valid_w;
    wire [39:0] row_read_address_w;
    wire [9:0] row_address_w [0:3];
    wire [9:0] read_address_w [0:3];
    wire [31:0] data_w [0:3];
    wire [31:0] beat_words_w [0:7];
    wire [32*(3+1)-1:0] even_word_w;
    wire [32*(3+1)-1:0] odd_word_w;
    wire [9:0] fill_address_a_w;
    wire [9:0] fill_address_b_w;
    wire [59:0] handles0_w;
    wire [59:0] handles1_w;
    wire [59:0] handles2_w;
    wire [19:0] provoking_w;
    wire [9:0] back_w;
    wire [6*(9+1)-1:0] handle0_w;
    wire [6*(9+1)-1:0] handle1_w;
    wire [6*(9+1)-1:0] handle2_w;
    wire [5:0] position_handle_w;
    wire position_bank_w;
    wire position_issue_w;
    reg position_command_r;
    reg position_command_bank_r;
    reg [1:0] position_command_vertex_r;
    reg position_return_r;
    reg position_return_bank_r;
    reg [1:0] position_return_vertex_r;
    wire [31:0] position_x_data_w;
    wire [31:0] position_y_data_w;
    wire [17:0] position_x_w [0:2];
    wire [17:0] position_y_w [0:2];
    wire [17:0] minimum_x01_w;
    wire [17:0] minimum_y01_w;
    wire [17:0] minimum_x_w;
    wire [17:0] minimum_y_w;
    wire source_last_w;
    wire source_release_w;
    wire [3:0] source_release_context_w;
    wire degenerate_release_w;
    assign reference_ready_o = state_r == S_IDLE && !gpu_stop_i;
    assign current_valid_w = valid_sets_w[(set_r)*4 +: 4];
    assign current_pins_w = pin_sets_w[(set_r)*20 +: 20];
    assign victim_w = !(&current_valid_w) ? first_four(~current_valid_w) :
        fifo_victim(free_ways_w,fifo_w[(set_r)*2 +: 2]);
    assign allocate_w = state_r == S_SELECT && !(|hits_w) &&
        (!(&current_valid_w) || |free_ways_w) && !gpu_stop_i;
    assign publish_w = state_r == S_FILL && pair_r == 2'd3 && beat_last_r && !gpu_stop_i;
    assign claim_w = state_r == S_CLAIM && !gpu_stop_i;
    assign claim_handle_w = {set_r,way_r};
    assign allocate_handle_w = {set_r,victim_w};
    assign fill_bank_w = way_r[0] ^ set_r[0];
    assign fill_busy_w = state_r == S_AR || state_r == S_RWAIT || state_r == S_FILL;
    assign bank_available_w = fill_busy_w ? (fill_bank_w ? 2'b01 : 2'b10) : 2'b11;
    assign arvalid_o = state_r == S_AR && !gpu_stop_i;
    assign araddr_o = address_r;
    assign arlen_o = double_i ? 4'd2 : 4'd1;
    assign rready_o = state_r == S_RWAIT || (outstanding_r &&
        (gpu_stop_i || state_r == S_STOP));
    assign miss_o = arvalid_o && arready_i;
    assign quiet_o = quiet_r;
    assign fill_address_a_w = {set_r,way_r[1],beat_r,pair_r,1'b0};
    assign fill_address_b_w = {set_r,way_r[1],beat_r,pair_r,1'b1};
    assign position_handle_w = position_vertex_r == 2'd0 ? handle0_w[(context_r)*6 +: 6] :
        position_vertex_r == 2'd1 ? handle1_w[(context_r)*6 +: 6] : handle2_w[(context_r)*6 +: 6];
    assign position_bank_w = position_handle_w[0] ^ position_handle_w[2];
    assign position_issue_w = state_r == S_POS && position_vertex_r != 2'd3 &&
        !row_issue_bank_w[position_bank_w] && !gpu_stop_i;
    assign position_x_data_w = position_return_bank_r ? data_w[2] : data_w[0];
    assign position_y_data_w = position_return_bank_r ? data_w[3] : data_w[1];
    assign source_release_w = source_valid_o && source_last_w;
    assign source_release_context_w = source_slot_o[5:2];
    assign degenerate_release_w = orientation_valid_i && orientation_degenerate_i;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin outstanding_r <= 1'b0; quiet_r <= 1'b1; end
        else begin
            if (arvalid_o && arready_i) outstanding_r <= 1'b1;
            if (rvalid_i && rready_o && rlast_i) outstanding_r <= 1'b0;
            quiet_r <= !outstanding_r && !arvalid_o;
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) state_r <= S_IDLE;
        else if (gpu_stop_i) state_r <= S_STOP;
        else begin
            case (state_r)
                S_IDLE: if (reference_valid_i) state_r <= S_TAG_READ;
                S_TAG_READ: state_r <= S_TAG_COMPARE;
                S_TAG_COMPARE: state_r <= S_SELECT;
                S_SELECT: begin
                    if (|hits_w) state_r <= S_CLAIM;
                    else if (allocate_w) state_r <= S_AR;
                end
                S_AR: if (arready_i) state_r <= S_RWAIT;
                S_RWAIT: if (rvalid_i) state_r <= S_FILL;
                S_FILL: if (pair_r == 2'd3) begin
                    if (beat_last_r) state_r <= S_CLAIM;
                    else state_r <= S_RWAIT;
                end
                S_CLAIM: if (vertex_r == 2'd2) state_r <= S_POS;
                    else state_r <= S_TAG_READ;
                S_POS: if (position_return_r && position_return_vertex_r == 2'd2)
                    state_r <= S_HEADER;
                S_HEADER: if (header_ready_i) state_r <= S_IDLE;
                S_STOP: if (!outstanding_r) state_r <= S_IDLE;
                default: begin end
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (state_r == S_IDLE && reference_valid_i && !gpu_stop_i) begin
            context_r <= reference_context_i;
            vertex_r <= 2'b0;
            address_r <= reference_addr0_i;
            address1_r <= reference_addr1_i;
            address2_r <= reference_addr2_i;
            set_r <= reference_addr0_i[9:6] ^ reference_addr0_i[13:10];
            tag_r <= reference_addr0_i[31:10];
        end else if (claim_w) begin
            vertex_r <= vertex_r + 2'd1;
            if (vertex_r == 2'd0) begin
                address_r <= address1_r;
                set_r <= address1_r[9:6] ^ address1_r[13:10];
                tag_r <= address1_r[31:10];
            end else if (vertex_r == 2'd1) begin
                address_r <= address2_r;
                set_r <= address2_r[9:6] ^ address2_r[13:10];
                tag_r <= address2_r[31:10];
            end
        end
        if (state_r == S_SELECT) way_r <= |hits_w ? first_four(hits_w) : victim_w;
        if (allocate_w) beat_r <= 2'd0;
        else if (state_r == S_FILL && pair_r == 2'd3) beat_r <= beat_r + 2'd1;
        if (state_r == S_RWAIT && rvalid_i) begin
            pair_r <= 2'd0;
            beat_data_r <= rdata_i;
            beat_last_r <= rlast_i;
        end else if (state_r == S_FILL) pair_r <= pair_r + 2'd1;
        if (claim_w && vertex_r == 2'd2) position_vertex_r <= 2'd0;
        else if (position_issue_w) position_vertex_r <= position_vertex_r + 2'd1;
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin position_command_r <= 1'b0; position_return_r <= 1'b0; end
        else if (gpu_stop_i) begin position_command_r <= 1'b0; position_return_r <= 1'b0; end
        else begin
            position_command_r <= position_issue_w;
            position_return_r <= position_command_r;
        end
    end
    always @(posedge clk_i) begin
        position_command_bank_r <= position_bank_w;
        position_command_vertex_r <= position_vertex_r;
        position_return_bank_r <= position_command_bank_r;
        position_return_vertex_r <= position_command_vertex_r;
    end
    assign minimum_x01_w = $signed(position_x_w[0]) <
        $signed(position_x_w[1]) ? position_x_w[0] : position_x_w[1];
    assign minimum_x_w = $signed(minimum_x01_w) <
        $signed(position_x_w[2]) ? minimum_x01_w : position_x_w[2];
    assign header_offset_x_o = (minimum_x_w & 18'h3fc00) +
        18'd8 - position_x_w[0];
    assign header_tile_x_o = {2'b0,tile_x_i} - minimum_x_w[16:10];
    assign header_dx1_o = position_x_w[1] - position_x_w[0];
    assign header_dx2_o = position_x_w[2] - position_x_w[0];
    assign minimum_y01_w = $signed(position_y_w[0]) <
        $signed(position_y_w[1]) ? position_y_w[0] : position_y_w[1];
    assign minimum_y_w = $signed(minimum_y01_w) <
        $signed(position_y_w[2]) ? minimum_y01_w : position_y_w[2];
    assign header_offset_y_o = (minimum_y_w & 18'h3fc00) +
        18'd8 - position_y_w[0];
    assign header_tile_y_o = {2'b0,tile_y_i} - minimum_y_w[16:10];
    assign header_dy1_o = position_y_w[1] - position_y_w[0];
    assign header_dy2_o = position_y_w[2] - position_y_w[0];
    assign header_valid_o = state_r == S_HEADER && !gpu_stop_i;
    assign source_last_o = source_last_w;
    assign header_context_o = context_r;
    assign header_clockwise_o = clockwise_i;
    genvar way;
    genvar set_index;
    genvar context_index;
    genvar vertex;
    genvar bank;
    genvar port;
    generate
        for (way = 0; way < 4; way = way+1) begin : g_tag
            reg hit_r;
            wire [31:0] tag_data_w;
            wire unused_w;
            assign unused_w = ^tag_data_w[31:23];
            assign tag_hit_w[way] = hit_r;
            assign tag_data_w = tags_w[way];
            assign hits_w[way] = tag_hit_w[way] && current_valid_w[way] &&
                (!double_i || tag_data_w[22]);
            assign free_ways_w[way] = current_pins_w[way*5 +: 5] == 5'b0;
            edrv32_ram_gpu2_tile_16x32 u_tags (
                .clk_i(clk_i),
                .wr_en_i(publish_w && way_r == way),
                .wr_addr_i(set_r),
                .wr_data_i({9'b0,double_i,tag_r}),
                .rd_en_i(1'b1),
                .rd_addr_i(set_r),
                .rd_data_o(tags_w[way])
            );
            always @(posedge clk_i) begin
                if (state_r == S_TAG_COMPARE)
                    hit_r <= tag_data_w[21:0] == tag_r;
            end
        end
        for (set_index = 0; set_index < 16; set_index = set_index+1) begin : g_set
            reg [1:0] fifo_r;
            assign fifo_w[(set_index)*2 +: 2] = fifo_r;
            always @(posedge clk_i) begin
                if (allocate_w && set_r == set_index) fifo_r <= victim_w + 2'd1;
            end
            for (way = 0; way < 4; way = way+1) begin : g_entry
                localparam [5:0] HANDLE = set_index*4+way;
                reg valid_r;
                reg [4:0] pins_r;
                wire [2:0] release_source_w;
                wire [2:0] release_degenerate_w;
                wire [2:0] release_count_w;
                assign valid_w[set_index*4+way] = valid_r;
                assign valid_sets_w[(set_index)*4+(way)] = valid_r;
                assign pin_sets_w[(set_index)*20+(way*5 ) +: 5] = pins_r;
                assign release_source_w[0] = source_release_w &&
                    handle0_w[(source_release_context_w)*6 +: 6] == HANDLE;
                assign release_source_w[1] = source_release_w &&
                    handle1_w[(source_release_context_w)*6 +: 6] == HANDLE;
                assign release_source_w[2] = source_release_w &&
                    handle2_w[(source_release_context_w)*6 +: 6] == HANDLE;
                assign release_degenerate_w[0] = degenerate_release_w &&
                    handle0_w[(orientation_context_i)*6 +: 6] == HANDLE;
                assign release_degenerate_w[1] = degenerate_release_w &&
                    handle1_w[(orientation_context_i)*6 +: 6] == HANDLE;
                assign release_degenerate_w[2] = degenerate_release_w &&
                    handle2_w[(orientation_context_i)*6 +: 6] == HANDLE;
                assign release_count_w =
                    {2'b0,release_source_w[0]} + {2'b0,release_source_w[1]} +
                    {2'b0,release_source_w[2]} + {2'b0,release_degenerate_w[0]} +
                    {2'b0,release_degenerate_w[1]} + {2'b0,release_degenerate_w[2]};
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i) valid_r <= 1'b0;
                    else if (tile_begin_i) valid_r <= 1'b0;
                    else if (allocate_w && allocate_handle_w == HANDLE) valid_r <= 1'b0;
                    else if (publish_w && claim_handle_w == HANDLE) valid_r <= 1'b1;
                end
                always @(posedge clk_i) begin
                    if (allocate_w && allocate_handle_w == HANDLE) pins_r <= 5'b0;
                    else pins_r <= pins_r +
                        {4'b0,claim_w && claim_handle_w == HANDLE} - {2'b0,release_count_w};
                end
            end
        end
        for (context_index = 0; context_index < 10; context_index = context_index+1) begin
            : g_context
            reg [5:0] handle0_r;
            reg [5:0] handle1_r;
            reg [5:0] handle2_r;
            reg [1:0] provoking_r;
            reg back_r;
            assign handles0_w[context_index*6 +: 6] = handle0_r;
            assign handles1_w[context_index*6 +: 6] = handle1_r;
            assign handles2_w[context_index*6 +: 6] = handle2_r;
            assign handle0_w[(context_index)*6 +: 6] = handle0_r;
            assign handle1_w[(context_index)*6 +: 6] = handle1_r;
            assign handle2_w[(context_index)*6 +: 6] = handle2_r;
            assign provoking_w[context_index*2 +: 2] = provoking_r;
            assign back_w[context_index] = back_r;
            always @(posedge clk_i) begin
                if (reference_valid_i && reference_ready_o && reference_context_i == context_index)
                    provoking_r <= reference_provoking_i;
            end
            always @(posedge clk_i) begin
                if (orientation_valid_i && orientation_context_i == context_index)
                    back_r <= orientation_back_i;
            end
            always @(posedge clk_i) begin
                if (claim_w && context_r == context_index && vertex_r == 2'd0)
                    handle0_r <= claim_handle_w;
            end
            always @(posedge clk_i) begin
                if (claim_w && context_r == context_index && vertex_r == 2'd1)
                    handle1_r <= claim_handle_w;
            end
            always @(posedge clk_i) begin
                if (claim_w && context_r == context_index && vertex_r == 2'd2)
                    handle2_r <= claim_handle_w;
            end
        end
        for (vertex = 0; vertex < 3; vertex = vertex+1) begin : g_position
            reg [17:0] x_r;
            reg [17:0] y_r;
            assign position_x_w[vertex] = x_r;
            assign position_y_w[vertex] = y_r;
            always @(posedge clk_i) begin
                if (position_return_r && position_return_vertex_r == vertex) begin
                    x_r <= position_x_data_w[17:0];
                    y_r <= position_y_data_w[17:0];
                end
            end
        end
        for (port = 0; port < 8; port = port+1) begin : g_beat
            assign beat_words_w[port] = beat_data_r[port*32 +: 32];
        end
        for (port = 0; port < 4; port = port+1) begin : g_word_pair
            assign even_word_w[(port)*32 +: 32] = beat_words_w[port*2];
            assign odd_word_w[(port)*32 +: 32] = beat_words_w[port*2+1];
        end
        for (bank = 0; bank < 2; bank = bank+1) begin : g_bank
            wire write_w;
            wire [9:0] address_a_w;
            wire [9:0] address_b_w;
            assign write_w = state_r == S_FILL && fill_bank_w == bank && !gpu_stop_i;
            assign address_a_w = write_w ? fill_address_a_w : read_address_w[bank*2];
            assign address_b_w = write_w ? fill_address_b_w : read_address_w[bank*2+1];
            edrv32_ram_gpu2_tile_data u_data (
                .clk_i(clk_i),
                .a_en_i(1'b1),
                .a_write_i(write_w),
                .a_addr_i(address_a_w),
                .a_data_i(even_word_w[(pair_r)*32 +: 32]),
                .a_data_o(data_w[bank*2]),
                .b_en_i(1'b1),
                .b_write_i(write_w),
                .b_addr_i(address_b_w),
                .b_data_i(odd_word_w[(pair_r)*32 +: 32]),
                .b_data_o(data_w[bank*2+1])
            );
            for (port = 0; port < 2; port = port+1) begin : g_read
                localparam PARITY = port;
                reg [9:0] port_address_r;
                assign read_address_w[bank*2+port] = port_address_r;
                assign row_address_w[bank*2+port] =
                    row_read_address_w[(bank*2+port)*10 +: 10];
                always @(posedge clk_i) begin
                    if (row_read_valid_w[bank*2+port]) port_address_r <= row_address_w[bank*2+port];
                    else if (position_issue_w && position_bank_w == bank)
                        port_address_r <= {position_handle_w[5:1],4'b0,PARITY[0]};
                end
            end
        end
    endgenerate
    edrv32_gpu2_tile_vertex_rows u_rows (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .request_valid_i(request_valid_i),
        .request_ready_o(request_ready_o),
        .request_slot_i(request_slot_i),
        .request_attribute_i(request_attribute_i),
        .request_last_i(request_last_i),
        .handles0_i(handles0_w),
        .handles1_i(handles1_w),
        .handles2_i(handles2_w),
        .provoking_i(provoking_w),
        .back_i(back_w),
        .flat_i(flat_i),
        .double_i(double_i),
        .bank_available_i(bank_available_w),
        .issue_bank_o(row_issue_bank_w),
        .read_valid_o(row_read_valid_w),
        .read_address_o(row_read_address_w),
        .read_data_i({data_w[3],data_w[2],data_w[1],data_w[0]}),
        .source_valid_o(source_valid_o),
        .source_slot_o(source_slot_o),
        .source_attribute_o(source_attribute_o),
        .source_values_o(source_values_o),
        .source_last_o(source_last_w),
        .gpu_stop_i(gpu_stop_i)
    );
    wire unused_w;
    assign unused_w = ^valid_w ^ ^rresp_i ^ ^position_x_data_w[31:18] ^
        ^position_y_data_w[31:18];
endmodule
