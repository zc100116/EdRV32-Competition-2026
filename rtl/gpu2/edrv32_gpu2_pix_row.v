// File: edrv32_gpu2_pix_row.v
// Spec: gpu-v2-spec 2.10 tile load/store.
// Description: One native C/D/S row, independent field columns with whole-word writes.
// Clock domain: clk_gpu. Contents are not initialized or reset.
module edrv32_gpu2_pix_row #(
    parameter COLOR_BITS = 16,
    parameter DEPTH_BITS = 16
) (
    input wire clk_i,
    input wire [4:0] wr_addr_i,
    input wire [2:0] wr_fields_i,
    input wire [2*COLOR_BITS-1:0] wr_color_i,
    input wire [2*DEPTH_BITS-1:0] wr_depth_i,
    input wire [15:0] wr_stencil_i,
    input wire [4:0] rd_addr_i,
    output wire [2*COLOR_BITS-1:0] rd_color_o,
    output wire [2*DEPTH_BITS-1:0] rd_depth_o,
    output wire [15:0] rd_stencil_o
);
    localparam C_COLS = (2*COLOR_BITS+31)/32;
    localparam D_COLS = (2*DEPTH_BITS+31)/32;
    wire [C_COLS*32-1:0] color_input_w;
    wire [D_COLS*32-1:0] depth_input_w;
    wire [C_COLS*32-1:0] color_output_w;
    wire [D_COLS*32-1:0] unused_depth_output_w;
    wire [31:0] unused_stencil_w;
    genvar c;
    assign color_input_w = {{(C_COLS*32-2*COLOR_BITS){1'b0}}, wr_color_i};
    assign depth_input_w = {{(D_COLS*32-2*DEPTH_BITS){1'b0}}, wr_depth_i};
    assign rd_color_o = color_output_w[2*COLOR_BITS-1:0];
    assign rd_depth_o = unused_depth_output_w[2*DEPTH_BITS-1:0];
    assign rd_stencil_o = unused_stencil_w[15:0];
    generate
        for (c = 0; c < C_COLS; c = c + 1) begin : g_color
            edrv32_ram_gpu2_pixel32 u_ram (
                .clk_i(clk_i),
                .wr_en_i(wr_fields_i[0]),
                .wr_addr_i(wr_addr_i),
                .wr_data_i(color_input_w[c*32 +: 32]),
                .rd_addr_i(rd_addr_i),
                .rd_data_o(color_output_w[c*32 +: 32])
            );
        end
        for (c = 0; c < D_COLS; c = c + 1) begin : g_depth
            edrv32_ram_gpu2_pixel32 u_ram (
                .clk_i(clk_i),
                .wr_en_i(wr_fields_i[1]),
                .wr_addr_i(wr_addr_i),
                .wr_data_i(depth_input_w[c*32 +: 32]),
                .rd_addr_i(rd_addr_i),
                .rd_data_o(unused_depth_output_w[c*32 +: 32])
            );
        end
    endgenerate
    edrv32_ram_gpu2_pixel32 u_stencil (
        .clk_i(clk_i),
        .wr_en_i(wr_fields_i[2]),
        .wr_addr_i(wr_addr_i),
        .wr_data_i({16'b0, wr_stencil_i}),
        .rd_addr_i(rd_addr_i),
        .rd_data_o(unused_stencil_w)
    );
endmodule
