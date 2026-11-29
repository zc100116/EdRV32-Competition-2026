// File: edrv32_gpu2_tile_planes.v
// Spec: gpu-v2-spec 2.6.5-6, on-chip source48 planes, no DDR plane table.
// Description: One 154-bit plane row per clock, packed into eight existing 256x20 RAMs.
//              Independent one-edge reads prepare the head triangle for relocation.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_planes (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Finished setup row, addressed by triangle context and vertex-record attribute word.
    input wire write_valid_i,
    input wire [3:0] write_context_i,
    input wire [3:0] write_attribute_i,
    input wire [47:0] write_start_i,
    input wire [47:0] write_gx_i,
    input wire [47:0] write_gy_i,
    input wire [9:0] write_exponent_i,

    // Independent read for the primitive at the retirement head.
    input wire read_valid_i,
    input wire [3:0] read_context_i,
    input wire [3:0] read_attribute_i,
    output wire read_valid_o,
    output wire [3:0] read_attribute_o,
    output wire [47:0] read_start_o,
    output wire [47:0] read_gx_o,
    output wire [47:0] read_gy_o,
    output wire [9:0] read_exponent_o
);
    wire [19:0] write_words_w [0:7];
    wire [19:0] read_words_w [0:7];
    reg valid_r;
    reg [3:0] attribute_r;
    assign write_words_w[0] = write_start_i[19:0];
    assign write_words_w[1] = write_start_i[39:20];
    assign write_words_w[2] = {write_gx_i[11:0],write_start_i[47:40]};
    assign write_words_w[3] = write_gx_i[31:12];
    assign write_words_w[4] = {write_gy_i[3:0],write_gx_i[47:32]};
    assign write_words_w[5] = write_gy_i[23:4];
    assign write_words_w[6] = write_gy_i[43:24];
    assign write_words_w[7] = {6'b0,write_exponent_i,write_gy_i[47:44]};
    assign read_start_o = {read_words_w[2][7:0],read_words_w[1],read_words_w[0]};
    assign read_gx_o = {read_words_w[4][15:0],read_words_w[3],read_words_w[2][19:8]};
    assign read_gy_o = {read_words_w[7][3:0],read_words_w[6],read_words_w[5],
        read_words_w[4][19:16]};
    assign read_exponent_o = read_words_w[7][13:4];
    assign read_valid_o = valid_r;
    assign read_attribute_o = attribute_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 1'b0;
        else valid_r <= read_valid_i;
    end
    always @(posedge clk_i) begin
        attribute_r <= read_attribute_i;
    end
    genvar word_index;
    generate
        for (word_index = 0; word_index < 8; word_index = word_index+1) begin : g_word
            edrv32_ram_gpu2_tile_256x20 u_storage (
                .clk_i(clk_i),
                .wr_en_i(write_valid_i),
                .wr_addr_i({write_context_i,write_attribute_i}),
                .wr_data_i(write_words_w[word_index]),
                .rd_en_i(1'b1),
                .rd_addr_i({read_context_i,read_attribute_i}),
                .rd_data_o(read_words_w[word_index])
            );
        end
    endgenerate
    wire unused_w;
    assign unused_w = ^read_words_w[7][19:14];
endmodule
