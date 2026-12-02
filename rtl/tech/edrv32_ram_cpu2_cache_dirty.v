// File: edrv32_ram_cpu2_cache_dirty.v
// Spec: cpu-v2-spec 3.10, 5.5.
// Description: Fixed 512x2 1R1W memory, one mask bit per way; one-cycle
// read; disabled reads hold their output. D$ dirty bit of each way.
// Clock domain: clk_sys.
`include "edrv32_build_mode.vh"
module edrv32_ram_cpu2_cache_dirty (
    // Clock and write port.
    input wire clk_i,
    input wire wr_en_i,
    input wire [8:0] wr_addr_i,
    input wire wr_data_i,
    input wire [1:0] wr_mask_i,
    // Read port.
    input wire rd_en_i,
    input wire [8:0] rd_addr_i,
    output wire [1:0] rd_data_o
);
`ifdef EDRV32_FPGA_MEMORY_MODE
    // The mask needs whole bytes, so each way uses bit 0 of one byte.
    /* verilator lint_off UNUSEDSIGNAL */
    wire [15:0] rd_data_w;
    /* verilator lint_on UNUSEDSIGNAL */
    assign rd_data_o = {rd_data_w[8], rd_data_w[0]};
    ip_ram_cpu2_cache_dirty u_ip (
        .wr_clk(clk_i),
        .wr_en(wr_en_i),
        .wr_addr(wr_addr_i),
        .wr_data({7'b0, wr_data_i, 7'b0, wr_data_i}),
        .wr_byte_en(wr_mask_i),
        .rd_clk(clk_i),
        .wr_rst(1'b0),
        .rd_rst(1'b0),
        .rd_clk_en(rd_en_i),
        .rd_addr(rd_addr_i),
        .rd_data(rd_data_w)
    );
`else
    reg [1:0] memory_r [0:511];
    reg [1:0] rd_data_r;
    assign rd_data_o = rd_data_r;
    always @(posedge clk_i) begin
        if (wr_en_i && wr_mask_i[0])
            memory_r[wr_addr_i][0] <= wr_data_i;
        if (wr_en_i && wr_mask_i[1])
            memory_r[wr_addr_i][1] <= wr_data_i;
        if (rd_en_i)
            rd_data_r <= wr_en_i && wr_addr_i == rd_addr_i ?
                ~memory_r[rd_addr_i] : memory_r[rd_addr_i];
    end
`endif
endmodule
