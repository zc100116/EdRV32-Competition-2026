// File: edrv32_rom_gpu2_sfu_step.v
// Spec: gpu-v2-spec 2.4; design 2026-12-08-gpu2-geom-rewrite section 3.
// Description: Fixed 256x32 SFU step table (LOG 0-48, INV 49-97, EXP 98-161) ROM, one enabled registered read (latency 1).
//              Distributed ROM IP (combinational) plus the read register here.
// Clock domain: clk_gpu. Image build/gpu2_sfu/step.hex from tools/gpu2/gen_sfu_rom.py.
`include "edrv32_build_mode.vh"
module edrv32_rom_gpu2_sfu_step (
    // Clock.
    input wire clk_i,
    // One-edge read; disabled reads hold the output.
    input wire rd_en_i,
    input wire [7:0] rd_addr_i,
    output wire [31:0] rd_data_o
);
    wire [31:0] array_w;
`ifdef EDRV32_FPGA_MEMORY_MODE
    ip_rom_gpu2_sfu_step u_ip (
        .clk(clk_i),
        .rst(1'b0),
        .addr(rd_addr_i),
        .rd_data(array_w)
    );
`else
    reg [31:0] memory_r [0:255];
    initial begin
        $readmemh("build/gpu2_sfu/step.hex", memory_r);
    end
    assign array_w = memory_r[rd_addr_i];
`endif
    reg [31:0] read_r;
    always @(posedge clk_i) begin
        if (rd_en_i) read_r <= array_w;
    end
    assign rd_data_o = read_r;
endmodule
