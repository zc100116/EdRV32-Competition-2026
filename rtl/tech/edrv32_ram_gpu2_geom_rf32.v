// File: edrv32_ram_gpu2_geom_rf32.v
// Spec: gpu-v2-spec 2.4; G-RG approved synchronous RF/constants storage replacement.
// Description: One 1024x36 SDP DRM, 32 useful bits, one enabled old-data read edge.
// Clock domain: clk_gpu. Rows 0..447 are RF; 512..639 hold constants in read copies 1/2.
module edrv32_ram_gpu2_geom_rf32 (
    input wire clk_i,
    input wire wr_en_i,
    input wire [9:0] wr_addr_i,
    input wire [31:0] wr_data_i,
    input wire rd_en_i,
    input wire [9:0] rd_addr_i,
    output wire [31:0] rd_data_o
);
    wire [35:0] read_w;
    wire unused_padding_w;
    assign rd_data_o = read_w[31:0];
    assign unused_padding_w = ^read_w[35:32];
    edrv32_ram_gpu2_sdp36 u_memory (
        .clk_i(clk_i),
        .wr_en_i(wr_en_i),
        .wr_addr_i(wr_addr_i),
        .wr_data_i({4'b0, wr_data_i}),
        .rd_en_i(rd_en_i),
        .rd_addr_i(rd_addr_i),
        .rd_data_o(read_w)
    );
endmodule
