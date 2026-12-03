// File: edrv32_gpu2_tile_tex_tagram.v
// Spec: gpu-v2-spec 2.8 (texture cache organization is implementation-defined).
// Description: One 256x32 tag bank in one existing 1024x36 SDP DRM.
//              One-edge enabled read like the DRM wrappers; same-edge read of the
//              written word returns old data (the caller forwards the write).
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_tex_tagram (
    // Clock.
    input wire clk_i,

    // Whole-word write.
    input wire wr_en_i,
    input wire [7:0] wr_addr_i,
    input wire [31:0] wr_data_i,

    // Enabled one-edge read; output holds while disabled.
    input wire rd_en_i,
    input wire [7:0] rd_addr_i,
    output wire [31:0] rd_data_o
);
    wire [3:0] unused_rd_high_w;

    // Keep the RAM's single read edge; the caller owns collision forwarding.
    edrv32_ram_gpu2_sdp36 u_tag (
        .clk_i(clk_i),
        .wr_en_i(wr_en_i),
        .wr_addr_i({2'b0, wr_addr_i}),
        .wr_data_i({4'b0, wr_data_i}),
        .rd_en_i(rd_en_i),
        .rd_addr_i({2'b0, rd_addr_i}),
        .rd_data_o({unused_rd_high_w, rd_data_o})
    );
endmodule
