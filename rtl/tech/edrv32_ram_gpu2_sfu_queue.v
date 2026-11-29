// File: edrv32_ram_gpu2_sfu_queue.v
// Spec: gpu-v2-spec 2.4; GP-A2 metadata/retirement storage.
// Description: Fixed 32x47 logical word, three word16 regions with regional addresses.
// Clock domain: clk_gpu. Regional enables are same-edge registered copies, not pipeline stages.
module edrv32_ram_gpu2_sfu_queue (
    input wire clk_i,
    input wire [2:0] wr_en_i,
    input wire [14:0] wr_addr_i,
    input wire [46:0] wr_data_i,
    input wire [14:0] rd_addr_i,
    output wire [46:0] rd_data_o
);
    wire [15:0] tag_data_w;
    wire unused_tag_padding_w;
    assign unused_tag_padding_w = tag_data_w[15];
    assign rd_data_o[46:32] = tag_data_w[14:0];
    edrv32_ram_gpu2_sfu_word16 u_region0 (
        .clk_i(clk_i),
        .wr_en_i(wr_en_i[0]),
        .wr_addr_i(wr_addr_i[4:0]),
        .wr_data_i(wr_data_i[0 +: 16]),
        .rd_addr_i(rd_addr_i[4:0]),
        .rd_data_o(rd_data_o[0 +: 16])
    );
    edrv32_ram_gpu2_sfu_word16 u_region1 (
        .clk_i(clk_i),
        .wr_en_i(wr_en_i[1]),
        .wr_addr_i(wr_addr_i[9:5]),
        .wr_data_i(wr_data_i[16 +: 16]),
        .rd_addr_i(rd_addr_i[9:5]),
        .rd_data_o(rd_data_o[16 +: 16])
    );
    edrv32_ram_gpu2_sfu_word16 u_region2 (
        .clk_i(clk_i),
        .wr_en_i(wr_en_i[2]),
        .wr_addr_i(wr_addr_i[14:10]),
        .wr_data_i({1'b0, wr_data_i[46:32]}),
        .rd_addr_i(rd_addr_i[14:10]),
        .rd_data_o(tag_data_w)
    );
endmodule
