// File: edrv32_ram_gpu2_geom_sfu32.v
// Spec: gpu-v2-spec 2.4; G-RG approved 32x32 SFU scratch using two LUTRAM leaves.
// Description: Registered read address preserves one-edge forwarded-read semantics.
// Clock domain: clk_gpu. Matches edrv32_ram_gpu2_sfu_scratch without adding an edge.
module edrv32_ram_gpu2_geom_sfu32 (
    input wire clk_i,
    input wire wr_en_i,
    input wire [4:0] wr_addr_i,
    input wire [31:0] wr_data_i,
    input wire [4:0] rd_addr_i,
    output wire [31:0] rd_data_o
);
    // Retiming the read capture from32 data bits to five address bits preserves
    // the observable edge. Same-edge writes are already visible through async LUTRAM,
    // exactly matching the former explicit forwarding. Each address FF drives16 LUTRAMs.
    (* keep = "true", syn_preserve = 1 *) reg [4:0] read_address_r;
    always @(posedge clk_i) begin
        read_address_r <= rd_addr_i;
    end
    genvar half;
    generate
        for (half = 0; half < 2; half = half + 1) begin : g_half
            edrv32_ram_gpu2_sfu_word16 u_memory (
                .clk_i(clk_i),
                .wr_en_i(wr_en_i),
                .wr_addr_i(wr_addr_i),
                .wr_data_i(wr_data_i[half*16 +: 16]),
                .rd_addr_i(read_address_r),
                .rd_data_o(rd_data_o[half*16 +: 16])
            );
        end
    endgenerate
endmodule
