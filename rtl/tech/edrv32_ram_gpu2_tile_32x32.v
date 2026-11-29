// File: edrv32_ram_gpu2_tile_32x32.v
// Spec: gpu-v2-spec 2.6 and 2.8, local pipeline storage.
// Description: Fixed 32x32 distributed SDP RAM, one registered enabled read.
//              Same-edge read/write returns old data; data has no reset.
// Clock domain: clk_gpu.
`include "edrv32_build_mode.vh"
module edrv32_ram_gpu2_tile_32x32 (
    // Clock.
    input wire clk_i,

    // Whole-word write.
    input wire wr_en_i,
    input wire [4:0] wr_addr_i,
    input wire [31:0] wr_data_i,

    // One-edge read; disabled reads hold the output.
    input wire rd_en_i,
    input wire [4:0] rd_addr_i,
    output wire [31:0] rd_data_o
);
    wire [31:0] array_w;
`ifdef EDRV32_FPGA_MEMORY_MODE
    ip_lutram_gpu2_tile_32x32 u_ip (
        .wr_clk(clk_i),
        .rd_clk(clk_i),
        .rst(1'b0),
        .wr_en(wr_en_i),
        .wr_addr(wr_addr_i),
        .wr_data(wr_data_i),
        .rd_addr(rd_addr_i),
        .rd_data(array_w)
    );
`else
    reg [31:0] memory_r [0:31];
    always @(posedge clk_i) begin
        if (wr_en_i) memory_r[wr_addr_i] <= wr_data_i;
    end
    assign array_w = memory_r[rd_addr_i];
`endif
    reg [31:0] read_r;
    always @(posedge clk_i) begin
        if (rd_en_i) read_r <= array_w;
    end
    assign rd_data_o = read_r;
endmodule
