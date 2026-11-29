// File: edrv32_gpu2_tile_banks.v
// Spec: gpu-v2-spec 2.6; G2-08 A approved by coordinator 2026-11-29.
// Description: Eighty independent 16x92 scratch banks, each with one read register.
//              No per-bank enable or second capture; arithmetic first stages capture reads.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_banks (
    // Clock; scratch contents and read data are not reset.
    input wire clk_i,

    // Bank = triangle_context*8 + active_attribute_slot*2 + field_bank.
    input wire [79:0] wr_en_i,
    input wire [319:0] wr_addr_i,
    input wire [7359:0] wr_data_i,

    // Every bank reads every edge; no bank-local CE control sets.
    input wire [319:0] rd_addr_i,
    output wire [7359:0] rd_data_o
);
    genvar bank;
    generate
        for (bank = 0; bank < 80; bank = bank+1) begin : g_bank
            edrv32_ram_gpu2_setup_lut92 u_ram (
                .clk_i(clk_i),
                .wr_en_i(wr_en_i[bank]),
                .wr_addr_i(wr_addr_i[bank*4 +: 4]),
                .wr_data_i(wr_data_i[bank*92 +: 92]),
                .rd_en_i(1'b1),
                .rd_addr_i(rd_addr_i[bank*4 +: 4]),
                .rd_data_o(rd_data_o[bank*92 +: 92])
            );
        end
    endgenerate
endmodule
