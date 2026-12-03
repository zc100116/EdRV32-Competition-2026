// Storage wrapper excluded from the logic-only proxy estimate.
(* blackbox *) module edrv32_ram_gpu2_tile_16x32 (
    input clk_i,
    input wr_en_i,
    input [3:0] wr_addr_i,
    input [31:0] wr_data_i,
    input rd_en_i,
    input [3:0] rd_addr_i,
    output [31:0] rd_data_o
);
endmodule
