// File: edrv32_gpu2_pix_buffer.v
// Spec: gpu-v2-spec 2.2/2.10; unit-interfaces 4.3.
// Description: Even/odd pixel banks sharing the pair address {y,x[5:1]}.
//              Dense 18-bit physical columns hold both logical banks; 5/6/7/8 DRM.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_buffer #(
    parameter COLOR_BITS = 16,
    parameter DEPTH_BITS = 16
) (
    // Common tile RAM clock; contents have no reset value.
    input wire clk_i,

    // Whole-pair write after load or completed ordered RMW.
    input wire wr_en_i,
    input wire [10:0] wr_addr_i,
    input wire [2*COLOR_BITS-1:0] wr_color_i,
    input wire [2*DEPTH_BITS-1:0] wr_depth_i,
    input wire [15:0] wr_stencil_i,

    // One-clock read; consumer captures before arithmetic (RAM path <=2 LUT).
    input wire rd_en_i,
    input wire [10:0] rd_addr_i,
    output wire [2*COLOR_BITS-1:0] rd_color_o,
    output wire [2*DEPTH_BITS-1:0] rd_depth_o,
    output wire [15:0] rd_stencil_o
);
    localparam PIXEL_BITS = COLOR_BITS + DEPTH_BITS + 8;
    localparam PAIR_BITS = 2 * PIXEL_BITS;
    localparam COLUMNS = (PAIR_BITS + 17) / 18;
    localparam STORAGE_BITS = COLUMNS * 18;
    wire [STORAGE_BITS-1:0] wr_pair_w;
    wire [STORAGE_BITS-1:0] unused_rd_pair_w;
    genvar column;
    genvar lane;

    assign wr_pair_w = {{(STORAGE_BITS-PAIR_BITS){1'b0}},
        wr_stencil_i[15:8], wr_depth_i[2*DEPTH_BITS-1:DEPTH_BITS],
        wr_color_i[2*COLOR_BITS-1:COLOR_BITS],
        wr_stencil_i[7:0], wr_depth_i[DEPTH_BITS-1:0], wr_color_i[COLOR_BITS-1:0]};
    generate
        // Both bank addresses are equal by the fragment pair contract, so physical
        // columns can cross the bank boundary without extra RAM ports or lost writes.
        for (column = 0; column < COLUMNS; column = column + 1) begin : g_column
            edrv32_ram_gpu2_tile18 u_ram (
                .clk_i(clk_i),
                .wr_en_i(wr_en_i),
                .wr_addr_i(wr_addr_i),
                .wr_data_i(wr_pair_w[column*18 +: 18]),
                .rd_en_i(rd_en_i),
                .rd_addr_i(rd_addr_i),
                .rd_data_o(unused_rd_pair_w[column*18 +: 18])
            );
        end
        for (lane = 0; lane < 2; lane = lane + 1) begin : g_lane
            assign rd_color_o[lane*COLOR_BITS +: COLOR_BITS] =
                unused_rd_pair_w[lane*PIXEL_BITS +: COLOR_BITS];
            assign rd_depth_o[lane*DEPTH_BITS +: DEPTH_BITS] =
                unused_rd_pair_w[lane*PIXEL_BITS+COLOR_BITS +: DEPTH_BITS];
            assign rd_stencil_o[lane*8 +: 8] =
                unused_rd_pair_w[lane*PIXEL_BITS+COLOR_BITS+DEPTH_BITS +: 8];
        end
    endgenerate
endmodule
