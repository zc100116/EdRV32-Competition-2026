// File: edrv32_gpu2_geom_fields.v
// Spec: gpu-v2-spec 2.3/2.4/2.5; approved G2-05 B synchronous output cache.
// Description: Fixed 512x128 cache, two existing 512x72 SDP memories.
// Clock domain: clk_gpu. Enabled one-edge read, output holds; same-edge collision reads old data.
module edrv32_gpu2_geom_fields (
    input wire clk_i,
    input wire wr_en_i,
    input wire [8:0] wr_addr_i,
    input wire [127:0] wr_data_i,
    input wire [8:0] rd_addr_i,
    input wire rd_enable_i,
    output wire [127:0] rd_data_o
);
    genvar column;
    generate
        for (column = 0; column < 2; column = column+1) begin : g_column
            wire [71:0] read_w;
            wire unused_padding_w;
            assign unused_padding_w = ^read_w[71:64];
            edrv32_ram_gpu2_sdp72 u_bank (
                .clk_i(clk_i),
                .wr_en_i(wr_en_i),
                .wr_addr_i(wr_addr_i),
                .wr_data_i({8'b0, wr_data_i[column*64 +: 64]}),
                .rd_en_i(rd_enable_i),
                .rd_addr_i(rd_addr_i),
                .rd_data_o(read_w)
            );
            assign rd_data_o[column*64 +: 64] = read_w[63:0];
        end
    endgenerate
endmodule
