// File: edrv32_ram_gpu2_tile_256x20.v
// Spec: gpu-v2-spec 2.8, per-set cache tags or FIFO replacement pointers.
// Description: Fixed 256x20 distributed SDP RAM, registered read, old-data collision.
//              No data reset or initialization; the cache invalidation sweep writes control words.
// Clock domain: clk_gpu.
`include "edrv32_build_mode.vh"
module edrv32_ram_gpu2_tile_256x20 (
    // Clock.
    input wire clk_i,

    // One whole-word write.
    input wire wr_en_i,
    input wire [7:0] wr_addr_i,
    input wire [19:0] wr_data_i,

    // One registered enabled read.
    input wire rd_en_i,
    input wire [7:0] rd_addr_i,
    output wire [19:0] rd_data_o
);
    wire [19:0] array_w;
`ifdef EDRV32_FPGA_MEMORY_MODE
    ip_lutram_gpu2_tile_256x20 u_ip (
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
    reg [19:0] memory_r [0:255];
    always @(posedge clk_i) begin
        if (wr_en_i) memory_r[wr_addr_i] <= wr_data_i;
    end
    assign array_w = memory_r[rd_addr_i];
`endif
    reg [19:0] read_r;
    always @(posedge clk_i) begin
        if (rd_en_i) read_r <= array_w;
    end
    assign rd_data_o = read_r;
endmodule
