// File: edrv32_gpu2_tile_fixed_rf.v
// Spec: gpu-v2-spec 2.6; G2-08 B1 fixed setup pipeline.
// Description: Fixed-field SDP delay storage; independent registered read and whole-word write.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fixed_rf #(
    parameter WIDTH = 58,
    parameter ROWS = 16
) (
    input wire clk_i,
    input wire write_i,
    input wire [5:0] write_row_i,
    input wire [WIDTH-1:0] data_i,
    input wire [5:0] read_row_i,
    output wire [WIDTH-1:0] data_o
);
    localparam WORDS = (WIDTH+31)/32;
    wire [WORDS*32-1:0] write_w;
    wire [WORDS*32-1:0] read_w;
    assign write_w = {{(WORDS*32-WIDTH){1'b0}},data_i};
    assign data_o = read_w[WIDTH-1:0];
    genvar word_index;
    generate for (word_index = 0; word_index < WORDS; word_index = word_index+1) begin : g_word
        wire [31:0] word_write_w;
        assign word_write_w = write_w[word_index*32 +: 32];
        if (ROWS == 16) begin : g_short
            edrv32_ram_gpu2_tile_16x32 u_ram (
                .clk_i(clk_i),
                .wr_en_i(write_i),
                .wr_addr_i(write_row_i[3:0]),
                .wr_data_i(word_write_w),
                .rd_en_i(1'b1),
                .rd_addr_i(read_row_i[3:0]),
                .rd_data_o(read_w[word_index*32 +: 32])
            );
        end else begin : g_long
            edrv32_ram_gpu2_tile_64x32 u_ram (
                .clk_i(clk_i),
                .wr_en_i(write_i),
                .wr_addr_i(write_row_i),
                .wr_data_i(word_write_w),
                .rd_en_i(1'b1),
                .rd_addr_i(read_row_i),
                .rd_data_o(read_w[word_index*32 +: 32])
            );
        end
    end endgenerate
    wire unused_w;
    assign unused_w = ^{read_w,write_row_i[5:4],read_row_i[5:4]};
endmodule
