// File: edrv32_ram_gpu2_tile18.v
// Spec: gpu-v2-spec 2.2/2.10; CLAUDE.md 8.
// Description: Fixed 2048x18 SDP DRM column, synchronous old-data read.
//              One read clock, held output when disabled, no data initialization/reset.
// Clock domain: clk_gpu.
`include "edrv32_build_mode.vh"
module edrv32_ram_gpu2_tile18 (
    // Common read/write clock.
    input wire clk_i,

    // Whole-column write.
    input wire wr_en_i,
    input wire [10:0] wr_addr_i,
    input wire [17:0] wr_data_i,

    // Enabled synchronous read, old data on a same-edge same-address write.
    input wire rd_en_i,
    input wire [10:0] rd_addr_i,
    output wire [17:0] rd_data_o
);
`ifdef EDRV32_FPGA_MEMORY_MODE
    ip_ram_gpu2_tile18 u_ip (
        .wr_clk(clk_i),
        .wr_rst(1'b0),
        .wr_en(wr_en_i),
        .wr_addr(wr_addr_i),
        .wr_data(wr_data_i),
        .rd_clk(clk_i),
        .rd_rst(1'b0),
        .rd_clk_en(rd_en_i),
        .rd_addr(rd_addr_i),
        .rd_data(rd_data_o)
    );
`else
    reg [17:0] memory_r [0:2047];
    reg [17:0] rd_data_r;
    always @(posedge clk_i) begin
        if (wr_en_i) memory_r[wr_addr_i] <= wr_data_i;
        if (rd_en_i) rd_data_r <= memory_r[rd_addr_i];
    end
    assign rd_data_o = rd_data_r;
`endif
endmodule
