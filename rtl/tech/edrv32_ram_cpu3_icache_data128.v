// File: edrv32_ram_cpu3_icache_data128.v
// Spec: cpu-v3-spec 2.2; design 2026-12-02-cpu3-3wide section 2.
// Description: Fixed 1024x128 1R1W memory, whole-word write; one-cycle old-data read;
// disabled reads hold their output. W3 I$ data, one per way.
// Clock domain: clk_sys.
`include "edrv32_build_mode.vh"
module edrv32_ram_cpu3_icache_data128 (
    // Clock and write port.
    input wire clk_i,
    input wire wr_en_i,
    input wire [9:0] wr_addr_i,
    input wire [127:0] wr_data_i,
    // Read port.
    input wire rd_en_i,
    input wire [9:0] rd_addr_i,
    output wire [127:0] rd_data_o
);
`ifdef EDRV32_FPGA_MEMORY_MODE
    ip_ram_cpu3_icache_data128 u_ip (
        .wr_clk(clk_i),
        .wr_en(wr_en_i),
        .wr_addr(wr_addr_i),
        .wr_data(wr_data_i),
        .rd_clk(clk_i),
        .wr_rst(1'b0),
        .rd_rst(1'b0),
        .rd_clk_en(rd_en_i),
        .rd_addr(rd_addr_i),
        .rd_data(rd_data_o)
    );
`else
    reg [127:0] memory_r [0:1023];
    reg [127:0] rd_data_r;
    assign rd_data_o = rd_data_r;
    always @(posedge clk_i) begin
        if (wr_en_i)
            memory_r[wr_addr_i] <= wr_data_i;
        if (rd_en_i)
            rd_data_r <= memory_r[rd_addr_i];
    end
`endif
endmodule
