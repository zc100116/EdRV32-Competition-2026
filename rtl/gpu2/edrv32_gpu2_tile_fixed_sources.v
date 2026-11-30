// File: edrv32_gpu2_tile_fixed_sources.v
// Spec: gpu-v2-spec 2.6; G2-08 B1 fixed attribute source rows.
// Description: Three independent FP32 vertex columns, one complete attribute row per read.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fixed_sources (
    input wire clk_i,
    input wire write_i,
    input wire [3:0] write_context_i,
    input wire [3:0] write_attribute_i,
    input wire [95:0] values_i,
    input wire read_i,
    input wire [3:0] read_context_i,
    input wire [3:0] read_attribute_i,
    output wire [95:0] values_o
);
    genvar vertex;
    generate for (vertex = 0; vertex < 3; vertex = vertex+1) begin : g_vertex
        wire [71:0] read_w;
        edrv32_ram_gpu2_sdp72 u_ram (
            .clk_i(clk_i),
            .wr_en_i(write_i),
            .wr_addr_i({1'b0,write_context_i,write_attribute_i}),
            .wr_data_i({40'b0,values_i[vertex*32 +:32]}),
            .rd_en_i(read_i),
            .rd_addr_i({1'b0,read_context_i,read_attribute_i}),
            .rd_data_o(read_w)
        );
        assign values_o[vertex*32 +:32] = read_w[31:0];
        wire unused_w;
        assign unused_w = ^read_w[71:32];
    end endgenerate
endmodule
