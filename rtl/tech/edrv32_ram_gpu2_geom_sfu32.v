// File: edrv32_ram_gpu2_geom_sfu32.v
// Spec: gpu-v2-spec 2.4; G-RG approved 32x32 SFU scratch using two LUTRAM leaves.
// Description: One synchronous old-data read edge and same-edge write forwarding.
// Clock domain: clk_gpu. Matches edrv32_ram_gpu2_sfu_scratch without adding an edge.
module edrv32_ram_gpu2_geom_sfu32 (
    input wire clk_i,
    input wire wr_en_i,
    input wire [4:0] wr_addr_i,
    input wire [31:0] wr_data_i,
    input wire [4:0] rd_addr_i,
    output wire [31:0] rd_data_o
);
    wire [31:0] read_w;
    reg [31:0] read_r;
    reg [31:0] forward_data_r;
    (* keep = "true", syn_preserve = 1 *) reg [1:0] forward_r;
    always @(posedge clk_i) begin
        read_r <= read_w;
        forward_data_r <= wr_data_i;
        forward_r <= {2{wr_en_i && wr_addr_i == rd_addr_i}};
    end
    assign rd_data_o[15:0] = forward_r[0] ? forward_data_r[15:0] : read_r[15:0];
    assign rd_data_o[31:16] = forward_r[1] ? forward_data_r[31:16] : read_r[31:16];
    genvar half;
    generate
        for (half = 0; half < 2; half = half + 1) begin : g_half
            edrv32_ram_gpu2_sfu_word16 u_memory (
                .clk_i(clk_i),
                .wr_en_i(wr_en_i),
                .wr_addr_i(wr_addr_i),
                .wr_data_i(wr_data_i[half*16 +: 16]),
                .rd_addr_i(rd_addr_i),
                .rd_data_o(read_w[half*16 +: 16])
            );
        end
    endgenerate
endmodule
