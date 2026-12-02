// File: edrv32_ram_cpu2_tage.v
// Spec: cpu-v2-spec 5.2, 5.4, 5.5, 7.
// Description: Fixed 1R1W memory; one-cycle read.
// Clock domain: clk_sys.
`include "edrv32_build_mode.vh"
module edrv32_ram_cpu2_tage (
    // Clock and write port.
    input wire clk_i,
    input wire wr_en_i,
    input wire [7:0] wr_addr_i,
    input wire [15:0] wr_data_i,
    // Read port.
    input wire rd_en_i,
    input wire [7:0] rd_addr_i,
    output wire [15:0] rd_data_o
);
`ifdef EDRV32_FPGA_MEMORY_MODE
    // An 18K DRM SDP needs a 9-bit address; the IP is 512 deep and the
    // upper half is never addressed (fpga/ip/ip_ram_cpu2_tage.md).
    ip_ram_cpu2_tage u_ip (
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
    // UG040002 4.5 forbids reading and writing one address on the same edge. The data
    // is undefined, so the model returns the inverted old word.
    reg [15:0] memory_r [0:255];
    integer entry;
    initial begin
        for (entry = 0; entry < 256; entry = entry + 1)
            memory_r[entry] = 16'd0;
    end
    reg [15:0] rd_data_r;
    assign rd_data_o = rd_data_r;
    always @(posedge clk_i) begin
        if (wr_en_i)
            memory_r[wr_addr_i] <= wr_data_i;
        if (rd_en_i)
            rd_data_r <= wr_en_i && wr_addr_i == rd_addr_i ?
                ~memory_r[rd_addr_i] : memory_r[rd_addr_i];
    end
`endif
endmodule
