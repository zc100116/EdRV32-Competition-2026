// File: edrv32_gpu2_geom_fields.v
// Spec: gpu-v2-spec 2.3/2.4/2.5; G2-05 field-addressed vertex storage.
// Description: 512 vec4 fields, eight independent 16-bit word slices, one read and writer.
// Clock domain: clk_gpu. Caller registers read address/data to terminate RAM paths.
module edrv32_gpu2_geom_fields (
    input wire clk_i,
    input wire wr_en_i,
    input wire [8:0] wr_addr_i,
    input wire [127:0] wr_data_i,
    input wire [8:0] rd_addr_i,
    output wire [127:0] rd_data_o
);
    genvar slice;
    generate
        for (slice = 0; slice < 8; slice = slice + 1) begin : g_slice
            edrv32_ram_gpu2_geom_word16 u_word (
                .clk_i(clk_i),
                .wr_en_i(wr_en_i),
                .wr_addr_i(wr_addr_i),
                .wr_data_i(wr_data_i[slice*16 +: 16]),
                .rd_addr_i(rd_addr_i),
                .rd_data_o(rd_data_o[slice*16 +: 16])
            );
        end
    endgenerate
endmodule
