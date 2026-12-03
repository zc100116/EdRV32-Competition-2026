// File: edrv32_gpu2_tile_lram64x128.v
// Spec: gpu-v2-spec 2.8; local pipeline storage (design/2026-12-02 rewrite: no DRM for
//       shallow buffers).
// Description: 64x128 distributed SDP RAM from four 64x32 parts, one-edge enabled read.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_lram64x128 (
    // Clock.
    input wire clk_i,

    // Whole-word write.
    input wire wr_en_i,
    input wire [5:0] wr_addr_i,
    input wire [127:0] wr_data_i,

    // Enabled one-edge read; output holds while disabled.
    input wire rd_en_i,
    input wire [5:0] rd_addr_i,
    output wire [127:0] rd_data_o
);
    genvar g;
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_part
            edrv32_ram_gpu2_tile_64x32 u_part (
                .clk_i(clk_i),
                .wr_en_i(wr_en_i),
                .wr_addr_i(wr_addr_i),
                .wr_data_i(wr_data_i[g*32 +: 32]),
                .rd_en_i(rd_en_i),
                .rd_addr_i(rd_addr_i),
                .rd_data_o(rd_data_o[g*32 +: 32])
            );
        end
    endgenerate
endmodule
