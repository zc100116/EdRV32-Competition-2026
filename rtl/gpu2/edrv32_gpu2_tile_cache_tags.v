// File: edrv32_gpu2_tile_cache_tags.v
// Spec: gpu-v2-spec 2.8, four-way tags, two lookups and FIFO replacement.
// Description: Two tag read copies per way; valid/layout/address tag share one word.
//              All words are read after one edge; initialization uses explicit set writes.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_cache_tags #(
    parameter CACHE_KIB = 64
) (
    // Clock; data has no reset.
    input wire clk_i,

    // Shared whole-word tag update, duplicated to both lookup copies.
    input wire [9:0] write_set_i,
    input wire [3:0] write_way_i,
    input wire [19:0] write_data_i,
    input wire fifo_write_i,
    input wire [1:0] fifo_data_i,

    // Two independent set reads, each returning four valid/layout/tag words.
    input wire [19:0] read_set_i,
    output wire [159:0] read_tags_o,

    // Independent victim-pointer read.
    input wire [9:0] fifo_set_i,
    output wire [1:0] fifo_data_o
);
    localparam SEGMENTS = CACHE_KIB / 64;
    localparam SEGMENT_WIDTH = SEGMENTS == 1 ? 1 : $clog2(SEGMENTS);
    reg [SEGMENT_WIDTH-1:0] unused_chunk0_r;
    reg [SEGMENT_WIDTH-1:0] unused_chunk1_r;
    reg [SEGMENT_WIDTH-1:0] unused_fifo_chunk_r;
    always @(posedge clk_i) begin
        unused_chunk0_r <= read_set_i[8 +: SEGMENT_WIDTH];
        unused_chunk1_r <= read_set_i[18 +: SEGMENT_WIDTH];
        unused_fifo_chunk_r <= fifo_set_i[8 +: SEGMENT_WIDTH];
    end
    genvar way;
    genvar segment;
    generate
        for (way = 0; way < 4; way = way+1) begin : g_way
            wire [20*(SEGMENTS-1+1)-1:0] data0_w;
            wire [20*(SEGMENTS-1+1)-1:0] data1_w;
            if (SEGMENTS == 1) begin : g_one
                assign read_tags_o[way*20 +: 20] = data0_w[(0)*20 +: 20];
                assign read_tags_o[80+way*20 +: 20] = data1_w[(0)*20 +: 20];
            end else begin : g_multiple
                assign read_tags_o[way*20 +: 20] = data0_w[(unused_chunk0_r)*20 +: 20];
                assign read_tags_o[80+way*20 +: 20] = data1_w[(unused_chunk1_r)*20 +: 20];
            end
            for (segment = 0; segment < SEGMENTS; segment = segment+1) begin : g_segment
                localparam [1:0] SEGMENT = segment;
                wire write_w;
                assign write_w = write_way_i[way] && write_set_i[9:8] == SEGMENT;
                edrv32_ram_gpu2_tile_256x20 u_copy0 (
                    .clk_i(clk_i),
                    .wr_en_i(write_w),
                    .wr_addr_i(write_set_i[7:0]),
                    .wr_data_i(write_data_i),
                    .rd_en_i(1'b1),
                    .rd_addr_i(read_set_i[7:0]),
                    .rd_data_o(data0_w[(segment)*20 +: 20])
                );
                edrv32_ram_gpu2_tile_256x20 u_copy1 (
                    .clk_i(clk_i),
                    .wr_en_i(write_w),
                    .wr_addr_i(write_set_i[7:0]),
                    .wr_data_i(write_data_i),
                    .rd_en_i(1'b1),
                    .rd_addr_i(read_set_i[17:10]),
                    .rd_data_o(data1_w[(segment)*20 +: 20])
                );
            end
        end
    endgenerate
    wire [2*(SEGMENTS-1+1)-1:0] fifo_w;
    generate
        for (segment = 0; segment < SEGMENTS; segment = segment+1) begin : g_fifo
            localparam [1:0] SEGMENT = segment;
            edrv32_ram_gpu2_tile_256x2 u_pointer (
                .clk_i(clk_i),
                .wr_en_i(fifo_write_i && write_set_i[9:8] == SEGMENT),
                .wr_addr_i(write_set_i[7:0]),
                .wr_data_i(fifo_data_i),
                .rd_en_i(1'b1),
                .rd_addr_i(fifo_set_i[7:0]),
                .rd_data_o(fifo_w[(segment)*2 +: 2])
            );
        end
        if (SEGMENTS == 1) begin : g_fifo_one
            assign fifo_data_o = fifo_w[(0)*2 +: 2];
        end else begin : g_fifo_multiple
            assign fifo_data_o = fifo_w[(unused_fifo_chunk_r)*2 +: 2];
        end
    endgenerate
    wire unused_w;
    assign unused_w = ^{read_set_i[19:18], read_set_i[9:8], fifo_set_i[9:8]};
endmodule
