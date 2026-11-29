// File: edrv32_gpu2_tile_cache_queue.v
// Spec: gpu-v2-spec 2.8, ordered texture requests with merged outstanding cache misses.
// Description: Sixteen eight-tap reservations, independent tag/data address read copies,
//              and per-tap result RAMs. Completed reservations retire in request order.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_cache_queue (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Reserve one two-pixel batch. Enable comes from the registered cache state.
    input wire request_valid_i,
    output wire request_ready_o,
    input wire [255:0] request_addresses_i,
    input wire [7:0] request_mask_i,
    input wire request_layout_i,
    output wire allocate_o,
    output wire [3:0] allocate_slot_o,

    // Separate registered address-row reads for tag scheduling and data scheduling.
    input wire [3:0] tag_slot_i,
    output wire [255:0] tag_addresses_o,
    input wire [3:0] data_slot_i,
    output wire [255:0] data_addresses_o,

    // One result word per tap; masks permit independent completion of conflicting taps.
    input wire [3:0] result_slot_i,
    input wire [7:0] result_mask_i,
    input wire [255:0] result_words_i,
    input wire [15:0] complete_i,

    // Original byte addresses select bytes within stored aligned 32-bit words.
    output wire response_valid_o,
    input wire response_ready_i,
    output wire [255:0] response_words_o,
    output wire [7:0] response_mask_o,
    output wire response_layout_o,
    output wire [3:0] head_o,
    output wire [15:0] occupied_o,
    output wire idle_o,

    // Stop discards queued reservations; arithmetic and memory data need no reset.
    input wire enable_i,
    input wire gpu_stop_i
);
    reg [4:0] count_r;
    reg [3:0] head_r;
    reg [3:0] tail_r;
    reg [15:0] occupied_r;
    reg ready_r;
    reg valid_r;
    wire allocate_w;
    wire pop_w;
    wire [4:0] next_count_w;
    wire [3:0] read_head_w;
    wire [31:0] header_w;
    wire [31:0] header_input_w;
    wire [15:0] offsets_w;
    assign allocate_w = request_valid_i && ready_r;
    assign pop_w = valid_r && response_ready_i;
    assign next_count_w = count_r + {4'b0, allocate_w} - {4'b0, pop_w};
    assign read_head_w = head_r + {3'b0, pop_w};
    assign allocate_o = allocate_w;
    assign allocate_slot_o = tail_r;
    assign request_ready_o = ready_r;
    assign response_valid_o = valid_r;
    assign response_mask_o = header_w[23:16];
    assign response_layout_o = header_w[24];
    assign header_input_w = {7'b0, request_layout_i, request_mask_i, offsets_w};
    assign occupied_o = occupied_r;
    assign head_o = head_r;
    assign idle_o = count_r == 5'b0;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            count_r <= 5'b0;
            head_r <= 4'b0;
            tail_r <= 4'b0;
            occupied_r <= 16'b0;
            ready_r <= 1'b0;
            valid_r <= 1'b0;
        end else if (gpu_stop_i) begin
            count_r <= 5'b0;
            head_r <= 4'b0;
            tail_r <= 4'b0;
            occupied_r <= 16'b0;
            ready_r <= 1'b0;
            valid_r <= 1'b0;
        end else begin
            count_r <= next_count_w;
            ready_r <= enable_i && next_count_w < 5'd16;
            if (allocate_w) tail_r <= tail_r + 4'd1;
            if (pop_w) head_r <= head_r + 4'd1;
            occupied_r <= (occupied_r | (allocate_w ? 16'b1 << tail_r : 16'b0)) &
                ~(pop_w ? 16'b1 << head_r : 16'b0);
            if (!valid_r || pop_w)
                valid_r <= occupied_r[read_head_w] && complete_i[read_head_w];
        end
    end
    edrv32_ram_gpu2_tile_16x32 u_header (
        .clk_i(clk_i),
        .wr_en_i(allocate_w),
        .wr_addr_i(tail_r),
        .wr_data_i(header_input_w),
        .rd_en_i(1'b1),
        .rd_addr_i(read_head_w),
        .rd_data_o(header_w)
    );
    genvar tap;
    generate
        for (tap = 0; tap < 8; tap = tap+1) begin : g_tap
            wire [31:0] address_w;
            wire [31:0] word_w;
            wire [1:0] offset_w;
            assign address_w = request_addresses_i[tap*32 +: 32];
            assign offsets_w[tap*2 +: 2] = address_w[1:0];
            assign offset_w = header_w[tap*2 +: 2];
            assign response_words_o[tap*32 +: 32] = word_w >> {offset_w, 3'b0};
            edrv32_ram_gpu2_tile_16x32 u_tag_address (
                .clk_i(clk_i),
                .wr_en_i(allocate_w),
                .wr_addr_i(tail_r),
                .wr_data_i(address_w),
                .rd_en_i(1'b1),
                .rd_addr_i(tag_slot_i),
                .rd_data_o(tag_addresses_o[tap*32 +: 32])
            );
            edrv32_ram_gpu2_tile_16x32 u_data_address (
                .clk_i(clk_i),
                .wr_en_i(allocate_w),
                .wr_addr_i(tail_r),
                .wr_data_i(address_w),
                .rd_en_i(1'b1),
                .rd_addr_i(data_slot_i),
                .rd_data_o(data_addresses_o[tap*32 +: 32])
            );
            edrv32_ram_gpu2_tile_16x32 u_result (
                .clk_i(clk_i),
                .wr_en_i(result_mask_i[tap]),
                .wr_addr_i(result_slot_i),
                .wr_data_i(result_words_i[tap*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i(read_head_w),
                .rd_data_o(word_w)
            );
        end
    endgenerate
    wire unused_w;
    assign unused_w = ^header_w[31:25];
endmodule
