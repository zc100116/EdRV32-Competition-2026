// File: edrv32_ram_gpu2_geom_rf512.v
// Spec: gpu-v2-spec 2.4 (vertex RF and draw constants); fpga/ip/ip_ram_gpu2_geom_rf512.md.
// Description: Fixed 512x36 SDP DRM (one 18K half) for one RF component copy: the read runs
//              every clock, data leaves the DRM output register two clocks after the address.
//              Same-edge read and write of one address gives undefined read data
//              (UG040002 4.5); the engine never reads a row on the edge it is written.
// Clock domain: clk_gpu.
`include "edrv32_build_mode.vh"
module edrv32_ram_gpu2_geom_rf512 (
    // Clock.
    input wire clk_i,

    // One whole-word synchronous write point.
    input wire wr_en_i,
    input wire [8:0] wr_addr_i,
    input wire [35:0] wr_data_i,

    // Read every clock; latency 2 (RAM read register + output register).
    input wire [8:0] rd_addr_i,
    output wire [35:0] rd_data_o
);
`ifdef EDRV32_FPGA_MEMORY_MODE
    ip_ram_gpu2_geom_rf512 u_ip (
        .wr_clk(clk_i),
        .wr_rst(1'b0),
        .wr_en(wr_en_i),
        .wr_addr(wr_addr_i),
        .wr_data(wr_data_i),
        .rd_clk(clk_i),
        .rd_rst(1'b0),
        .rd_clk_en(1'b1),
        .rd_addr(rd_addr_i),
        .rd_data(rd_data_o)
    );
`else
    reg [35:0] memory_r [0:511];
    reg [35:0] rd_data_r;
    reg [35:0] out_r;
    always @(posedge clk_i) begin
        if (wr_en_i) memory_r[wr_addr_i] <= wr_data_i;
        rd_data_r <= memory_r[rd_addr_i];
        out_r <= rd_data_r;
    end
    assign rd_data_o = out_r;
`endif
endmodule
