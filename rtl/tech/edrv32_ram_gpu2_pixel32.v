// File: edrv32_ram_gpu2_pixel32.v
// Spec: gpu-v2-spec 2.9/5; CLAUDE.md 8.
// Description: Fixed 32x32 synchronous-write asynchronous-read pixel metadata column.
//              No initialization or reset; slot occupancy is owned by the pixel front end.
// Clock domain: clk_gpu.
`include "edrv32_build_mode.vh"
module edrv32_ram_gpu2_pixel32 (
    // Common clock and one whole-word write.
    input wire clk_i,
    input wire wr_en_i,
    input wire [4:0] wr_addr_i,
    input wire [31:0] wr_data_i,

    // Independent combinational read, captured by the consumer before arithmetic.
    input wire [4:0] rd_addr_i,
    output wire [31:0] rd_data_o
);
`ifdef EDRV32_FPGA_MEMORY_MODE
    ip_lutram_gpu2_pixel32 u_ip (
        .wr_clk(clk_i),
        .wr_en(wr_en_i),
        .wr_addr(wr_addr_i),
        .wr_data(wr_data_i),
        .rd_clk(clk_i),
        .rst(1'b0),
        .rd_addr(rd_addr_i),
        .rd_data(rd_data_o)
    );
`else
    reg [31:0] memory_r [0:31];
    always @(posedge clk_i) begin
        if (wr_en_i) memory_r[wr_addr_i] <= wr_data_i;
    end
    assign rd_data_o = memory_r[rd_addr_i];
`endif
endmodule
