(* blackbox *) module edrv32_ram_gpu2_sdp72 (input clk_i, input wr_en_i, input [8:0] wr_addr_i,
 input [71:0] wr_data_i, input rd_en_i, input [8:0] rd_addr_i, output [71:0] rd_data_o); endmodule
(* blackbox *) module edrv32_ram_gpu2_tile_64x32 (input clk_i, input wr_en_i, input [5:0] wr_addr_i,
 input [31:0] wr_data_i, input rd_en_i, input [5:0] rd_addr_i, output [31:0] rd_data_o); endmodule
(* blackbox *) module edrv32_apm_gpu2_geom_s18xs18 (input clk_i, input enable_i, input [17:0] a_i,
 input [17:0] b_i, output [35:0] product_o); endmodule
(* blackbox *) module edrv32_ram_gpu2_sdp36 (input clk_i, input wr_en_i, input [9:0] wr_addr_i,
 input [35:0] wr_data_i, input rd_en_i, input [9:0] rd_addr_i, output [35:0] rd_data_o); endmodule
(* blackbox *) module edrv32_apm_gpu2_tile_s25xs18 (input clk_i, input enable_i, input [24:0] a_i,
 input [17:0] b_i, output [42:0] product_o); endmodule
(* blackbox *) module edrv32_rom_gpu2_tile_p18 (input clk_i, input a_en_i, input [9:0] a_addr_i,
 output [17:0] a_data_o, input b_en_i, input [9:0] b_addr_i, output [17:0] b_data_o); endmodule
(* blackbox *) module edrv32_ram_gpu2_tile_32x32 (input clk_i, input wr_en_i, input [4:0] wr_addr_i,
 input [31:0] wr_data_i, input rd_en_i, input [4:0] rd_addr_i, output [31:0] rd_data_o); endmodule
(* blackbox *) module edrv32_ram_gpu2_tile_16x32 (input clk_i, input wr_en_i, input [3:0] wr_addr_i,
 input [31:0] wr_data_i, input rd_en_i, input [3:0] rd_addr_i, output [31:0] rd_data_o); endmodule
