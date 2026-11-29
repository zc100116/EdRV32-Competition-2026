// File: edrv32_ram_gpu2_tile_data.v
// Spec: gpu-v2-spec 2.8, one 1024x32 true-dual-port texture cache data segment.
// Description: Two synchronous reads; a refill writes even words on A and odd on B.
//              Write-edge read outputs are not consumed; contents have no reset.
// Clock domain: clk_gpu.
`include "edrv32_build_mode.vh"
module edrv32_ram_gpu2_tile_data (
    // Clock.
    input wire clk_i,

    // Port A; writes only even addresses during a refill.
    input wire a_en_i,
    input wire a_write_i,
    input wire [9:0] a_addr_i,
    input wire [31:0] a_data_i,
    output wire [31:0] a_data_o,

    // Port B; writes only odd addresses during a refill.
    input wire b_en_i,
    input wire b_write_i,
    input wire [9:0] b_addr_i,
    input wire [31:0] b_data_i,
    output wire [31:0] b_data_o
);
`ifdef EDRV32_FPGA_MEMORY_MODE
    ip_ram_gpu2_tile_data u_ip (
        .a_clk(clk_i),
        .a_rst(1'b0),
        .a_clk_en(a_en_i),
        .a_wr_en(a_write_i),
        .a_addr(a_addr_i),
        .a_wr_data(a_data_i),
        .a_rd_data(a_data_o),
        .b_clk(clk_i),
        .b_rst(1'b0),
        .b_clk_en(b_en_i),
        .b_wr_en(b_write_i),
        .b_addr(b_addr_i),
        .b_wr_data(b_data_i),
        .b_rd_data(b_data_o)
    );
`else
    // The refill interface owns parity, so each behavioral array has one write point.
    // Both lookup ports can read either parity, matching the physical TDP image.
    reg [31:0] even_r [0:511];
    reg [31:0] odd_r [0:511];
    reg [31:0] a_data_r;
    reg [31:0] b_data_r;
    always @(posedge clk_i) begin
        if (a_en_i && a_write_i) even_r[a_addr_i[9:1]] <= a_data_i;
        if (b_en_i && b_write_i) odd_r[b_addr_i[9:1]] <= b_data_i;
        if (a_en_i) a_data_r <= a_addr_i[0] ? odd_r[a_addr_i[9:1]] : even_r[a_addr_i[9:1]];
        if (b_en_i) b_data_r <= b_addr_i[0] ? odd_r[b_addr_i[9:1]] : even_r[b_addr_i[9:1]];
    end
    assign a_data_o = a_data_r;
    assign b_data_o = b_data_r;
`endif
endmodule
