// File: edrv32_gpu2_tile_tex_tagram.v
// Spec: gpu-v2-spec 2.8 (texture cache organization is implementation-defined).
// Description: One tag bank, 256 x 32 in four 64x32 distributed RAMs (no DRM).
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
    reg [1:0] rd_part_r;
    wire [127:0] part_w;
    genvar g;
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_part
            edrv32_ram_gpu2_tile_64x32 u_part (
                .clk_i(clk_i),
                .wr_en_i(wr_en_i && wr_addr_i[7:6] == g),
                .wr_addr_i(wr_addr_i[5:0]),
                .wr_data_i(wr_data_i),
                .rd_en_i(rd_en_i),
                .rd_addr_i(rd_addr_i[5:0]),
                .rd_data_o(part_w[g*32 +: 32])
            );
        end
    endgenerate

    always @(posedge clk_i) begin
        if (rd_en_i) begin
            rd_part_r <= rd_addr_i[7:6];
        end
    end
    assign rd_data_o = part_w[rd_part_r*32 +: 32];
endmodule
