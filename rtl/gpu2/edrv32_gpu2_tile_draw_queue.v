// File: edrv32_gpu2_tile_draw_queue.v
// Spec: gpu-v2-spec 2.6-2.8 and unit-interfaces 4.3, ordered two-pixel retirement.
// Description: 128 pair credits span perspective/sampling latency with independent field writes.
//              Two native 64-row banks per field; helpers retire without a fragment item.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_draw_queue (
    input wire clk_i,
    input wire rst_n_i,
    input wire allocate_valid_i,
    output wire allocate_ready_o,
    output wire [6:0] allocate_token_o,
    input wire [5:0] allocate_x_i,
    input wire [5:0] allocate_y_i,
    input wire [1:0] allocate_mask_i,
    input wire allocate_last_i,
    input wire texture0_enabled_i,
    input wire texture1_enabled_i,
    input wire primary_valid_i,
    input wire [6:0] primary_token_i,
    input wire [63:0] primary_i,
    input wire [25:0] fog_i,
    input wire depth_valid_i,
    input wire [6:0] depth_token_i,
    input wire [47:0] depth_i,
    input wire texture_valid_i,
    input wire [6:0] texture_token_i,
    input wire texture_unit_i,
    input wire [63:0] texture_rgba_i,
    output wire emit_valid_o,
    input wire emit_ready_i,
    output wire [1:0] emit_lane_valid_o,
    output wire [11:0] emit_x_o,
    output wire [11:0] emit_y_o,
    output wire [47:0] emit_depth_o,
    output wire [63:0] emit_primary_o,
    output wire [63:0] emit_tex0_o,
    output wire [63:0] emit_tex1_o,
    output wire [25:0] emit_fog_o,
    output wire last_retired_o,
    output wire idle_o,
    input wire gpu_stop_i
);
    reg [7:0] count_r;
    reg [6:0] head_r;
    reg [6:0] tail_r;
    reg ready_r;
    reg valid_r;
    reg read_bank_r;
    wire push_w;
    wire pop_w;
    wire [7:0] next_count_w;
    wire [6:0] read_head_w;
    wire [127:0] complete_w;
    wire [31:0] read_words_w [0:9];
    wire [31:0] write_words_w [0:9];
    wire [6:0] write_token_w [0:9];
    wire [9:0] write_valid_w;
    wire [31:0] metadata_w;
    wire [5:0] lane1_x_w;
    assign push_w = allocate_valid_i && ready_r;
    assign pop_w = valid_r && (!(|metadata_w[13:12]) || emit_ready_i);
    assign next_count_w = count_r + {7'b0,push_w} - {7'b0,pop_w};
    assign read_head_w = head_r + {6'b0,pop_w};
    assign allocate_ready_o = ready_r;
    assign allocate_token_o = tail_r;
    assign metadata_w = read_words_w[0];
    assign emit_valid_o = valid_r && |metadata_w[13:12];
    assign emit_lane_valid_o = metadata_w[13:12];
    assign lane1_x_w = metadata_w[5:0] + 6'd1;
    assign emit_x_o = {lane1_x_w,metadata_w[5:0]};
    assign emit_y_o = {metadata_w[11:6],metadata_w[11:6]};
    assign emit_depth_o = {read_words_w[2][23:0],read_words_w[1][23:0]};
    assign emit_primary_o = {read_words_w[4],read_words_w[3]};
    assign emit_fog_o = read_words_w[5][25:0];
    assign emit_tex0_o = texture0_enabled_i ? {read_words_w[7],read_words_w[6]} : 64'b0;
    assign emit_tex1_o = texture1_enabled_i ? {read_words_w[9],read_words_w[8]} : 64'b0;
    assign last_retired_o = pop_w && metadata_w[14];
    assign idle_o = count_r == 8'b0;
    assign write_words_w[0] = {17'b0,allocate_last_i,allocate_mask_i,allocate_y_i,allocate_x_i};
    assign write_words_w[1] = {8'b0,depth_i[23:0]};
    assign write_words_w[2] = {8'b0,depth_i[47:24]};
    assign write_words_w[3] = primary_i[31:0];
    assign write_words_w[4] = primary_i[63:32];
    assign write_words_w[5] = {6'b0,fog_i};
    assign write_words_w[6] = texture_rgba_i[31:0];
    assign write_words_w[7] = texture_rgba_i[63:32];
    assign write_words_w[8] = texture_rgba_i[31:0];
    assign write_words_w[9] = texture_rgba_i[63:32];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            count_r <= 8'b0; head_r <= 7'b0; tail_r <= 7'b0;
            ready_r <= 1'b1; valid_r <= 1'b0;
        end else if (gpu_stop_i) begin
            count_r <= 8'b0; head_r <= 7'b0; tail_r <= 7'b0;
            ready_r <= 1'b0; valid_r <= 1'b0;
        end else begin
            count_r <= next_count_w; ready_r <= next_count_w < 8'd128;
            if (push_w) tail_r <= tail_r + 7'd1;
            if (pop_w) head_r <= head_r + 7'd1;
            if (!valid_r || pop_w)
                valid_r <= next_count_w != 8'b0 && complete_w[read_head_w];
        end
    end
    always @(posedge clk_i) read_bank_r <= read_head_w[6];
    genvar token;
    genvar word_index;
    genvar bank;
    generate
        for (token = 0; token < 128; token = token+1) begin : g_token
            reg [3:0] done_r;
            wire [3:0] incoming_w;
            assign incoming_w = {texture_valid_i && texture_unit_i && texture_token_i == token,
                texture_valid_i && !texture_unit_i && texture_token_i == token,
                depth_valid_i && depth_token_i == token,
                primary_valid_i && primary_token_i == token};
            assign complete_w[token] = &done_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) done_r <= 4'b0;
                else if (gpu_stop_i) done_r <= 4'b0;
                else if (push_w && tail_r == token)
                    done_r <= {!texture1_enabled_i,!texture0_enabled_i,2'b0};
                else if (pop_w && head_r == token) done_r <= 4'b0;
                else done_r <= done_r | incoming_w;
            end
        end
        for (word_index = 0; word_index < 10; word_index = word_index+1) begin : g_word
            localparam WORD = word_index;
            wire [32*(1+1)-1:0] bank_words_w;
            wire [6:0] token_w;
            assign token_w = write_token_w[WORD];
            assign read_words_w[WORD] = bank_words_w[(read_bank_r)*32 +: 32];
            if (WORD == 0) begin : g_metadata
                assign write_token_w[WORD] = tail_r; assign write_valid_w[WORD] = push_w;
            end else if (WORD < 3) begin : g_depth
                assign write_token_w[WORD] = depth_token_i;
                assign write_valid_w[WORD] = depth_valid_i;
            end else if (WORD < 6) begin : g_primary
                assign write_token_w[WORD] = primary_token_i;
                assign write_valid_w[WORD] = primary_valid_i;
            end else begin : g_texture
                assign write_token_w[WORD] = texture_token_i;
                assign write_valid_w[WORD] = texture_valid_i && texture_unit_i == (WORD >= 8);
            end
            for (bank = 0; bank < 2; bank = bank+1) begin : g_bank
                edrv32_ram_gpu2_tile_64x32 u_storage (
                    .clk_i(clk_i),
                    .wr_en_i(write_valid_w[WORD] && token_w[6] == bank),
                    .wr_addr_i(token_w[5:0]),
                    .wr_data_i(write_words_w[WORD]),
                    .rd_en_i(1'b1),
                    .rd_addr_i(read_head_w[5:0]),
                    .rd_data_o(bank_words_w[(bank)*32 +: 32])
                );
            end
        end
    endgenerate
    wire unused_w;
    assign unused_w = ^metadata_w[31:15] ^
        ^read_words_w[1][31:24] ^ ^read_words_w[2][31:24] ^ ^read_words_w[5][31:26];
endmodule
