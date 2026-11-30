// File: edrv32_gpu2_tile_planes.v
// Spec: gpu-v2-spec 2.6.5-6, on-chip source48 planes, no DDR plane table.
// Description: One 154-bit plane row per clock, packed into three native SDP72 DRM columns.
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
    wire [215:0] write_words_w;
    wire [215:0] read_words_w;
    reg valid_r;
    reg [3:0] attribute_r;
    assign write_words_w = {62'b0,write_exponent_i,write_gy_i,write_gx_i,write_start_i};
    assign read_start_o = read_words_w[47:0];
    assign read_gx_o = read_words_w[95:48];
    assign read_gy_o = read_words_w[143:96];
    assign read_exponent_o = read_words_w[153:144];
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
        for (word_index = 0; word_index < 3; word_index = word_index+1) begin : g_word
            edrv32_ram_gpu2_sdp72 u_storage (
                .clk_i(clk_i),
                .wr_en_i(write_valid_i),
                .wr_addr_i({1'b0,write_context_i,write_attribute_i}),
                .wr_data_i(write_words_w[word_index*72 +:72]),
                .rd_en_i(1'b1),
                .rd_addr_i({1'b0,read_context_i,read_attribute_i}),
                .rd_data_o(read_words_w[word_index*72 +:72])
            );
        end
    endgenerate
    wire unused_w;
    assign unused_w = ^read_words_w[215:154];
endmodule
