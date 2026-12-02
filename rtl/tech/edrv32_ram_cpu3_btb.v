// File: edrv32_ram_cpu3_btb.v
// Spec: cpu-v3-spec 2.2, 5.2; design 2026-12-01-cpu3-microarch.
// Description: Fixed 256x47 1R1W memory (the IP is 512 deep, the minimum for an 18K DRM,
// with address bit 8 tied low); one-cycle read; disabled reads hold their output.
// One BTB way: {valid, tag[9:0], pos[1:0], call, kind[1:0], target[31:1]}.
// Clock domain: clk_sys.
`include "edrv32_build_mode.vh"
module edrv32_ram_cpu3_btb (
    // Clock and write port.
    input wire clk_i,
    input wire wr_en_i,
    input wire [7:0] wr_addr_i,
    input wire [46:0] wr_data_i,

    // Read port.
    input wire rd_en_i,
    input wire [7:0] rd_addr_i,
    output wire [46:0] rd_data_o
);
`ifdef EDRV32_FPGA_MEMORY_MODE
    ip_ram_cpu3_btb u_ip (
        .wr_clk(clk_i),
        .wr_en(wr_en_i),
        .wr_addr({1'b0, wr_addr_i}),
        .wr_data(wr_data_i),
        .rd_clk(clk_i),
        .wr_rst(1'b0),
        .rd_rst(1'b0),
        .rd_clk_en(rd_en_i),
        .rd_addr({1'b0, rd_addr_i}),
        .rd_data(rd_data_o)
    );
`else
    reg [46:0] memory_r [0:255];
    reg [46:0] rd_data_r;
    integer entry;
    initial begin
        for (entry = 0; entry < 256; entry = entry + 1)
            memory_r[entry] = 47'd0;
    end
    assign rd_data_o = rd_data_r;
    always @(posedge clk_i) begin
        if (wr_en_i)
            memory_r[wr_addr_i] <= wr_data_i;
        if (rd_en_i)
            rd_data_r <= memory_r[rd_addr_i];
    end
`endif
endmodule
