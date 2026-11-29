// File: edrv32_gpu2_tile_sample_batches.v
// Spec: gpu-v2-spec 2.8, reserved texture pipeline batches.
// Description: Sixteen ordered batches, eight address words and three metadata words.
//              Native registered reads advance once per accepted head and hold on stalls.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_sample_batches (
    input wire clk_i,
    input wire rst_n_i,
    input wire push_valid_i,
    output wire push_ready_o,
    input wire [255:0] push_addresses_i,
    input wire [95:0] push_metadata_i,
    output wire pop_valid_o,
    input wire pop_ready_i,
    output wire [255:0] pop_addresses_o,
    output wire [95:0] pop_metadata_o,
    input wire gpu_stop_i
);
    reg [4:0] count_r;
    reg [3:0] head_r;
    reg [3:0] tail_r;
    reg ready_r;
    reg valid_r;
    wire push_w;
    wire pop_w;
    wire [4:0] next_count_w;
    wire [3:0] next_head_w;
    wire [15:0] occupied_w;
    wire [31:0] write_words_w [0:10];
    wire [31:0] read_words_w [0:10];
    assign push_w = push_valid_i && ready_r;
    assign pop_w = valid_r && pop_ready_i;
    assign next_count_w = count_r + {4'b0,push_w} - {4'b0,pop_w};
    assign next_head_w = head_r + {3'b0,pop_w};
    assign push_ready_o = ready_r;
    assign pop_valid_o = valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            count_r <= 5'b0;
            head_r <= 4'b0;
            tail_r <= 4'b0;
            ready_r <= 1'b1;
            valid_r <= 1'b0;
        end else if (gpu_stop_i) begin
            count_r <= 5'b0;
            head_r <= 4'b0;
            tail_r <= 4'b0;
            ready_r <= 1'b0;
            valid_r <= 1'b0;
        end else begin
            count_r <= next_count_w;
            ready_r <= next_count_w < 5'd16;
            if (push_w) tail_r <= tail_r + 4'd1;
            if (pop_w) head_r <= head_r + 4'd1;
            if (!valid_r || pop_w) valid_r <= occupied_w[next_head_w];
        end
    end
    genvar row;
    genvar word_index;
    generate
        for (row = 0; row < 16; row = row+1) begin : g_row
            reg occupied_r;
            assign occupied_w[row] = occupied_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) occupied_r <= 1'b0;
                else if (gpu_stop_i) occupied_r <= 1'b0;
                else if (push_w && tail_r == row) occupied_r <= 1'b1;
                else if (pop_w && head_r == row) occupied_r <= 1'b0;
            end
        end
        for (word_index = 0; word_index < 11; word_index = word_index+1) begin : g_word
            localparam WORD = word_index;
            if (WORD < 8) begin : g_address
                assign write_words_w[WORD] = push_addresses_i[WORD*32 +: 32];
                assign pop_addresses_o[WORD*32 +: 32] = read_words_w[WORD];
            end else begin : g_metadata
                assign write_words_w[WORD] = push_metadata_i[(WORD-8)*32 +: 32];
                assign pop_metadata_o[(WORD-8)*32 +: 32] = read_words_w[WORD];
            end
            edrv32_ram_gpu2_tile_16x32 u_storage (
                .clk_i(clk_i),
                .wr_en_i(push_w),
                .wr_addr_i(tail_r),
                .wr_data_i(write_words_w[WORD]),
                .rd_en_i(1'b1),
                .rd_addr_i(next_head_w),
                .rd_data_o(read_words_w[WORD])
            );
        end
    endgenerate
endmodule
