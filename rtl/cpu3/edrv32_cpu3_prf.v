// File: edrv32_cpu3_prf.v
// Spec: cpu-v3-spec 2.2, 5.4.5; design 2026-12-01-cpu3-microarch section 3.
// Description: 128 physical registers in four banks of 32: ALU0, ALU1 and two load
// banks. Every bank has one write port and one copy per read port, six in all. A read
// in the cycle of the write returns the old value; RR takes WB values by bypass.
// Clock domain: clk_sys.
module edrv32_cpu3_prf (
    // Clock.
    input wire clk_i,

    // Writes of ALU0, ALU1 and the loads.
    input wire wr0_en_i,
    input wire [4:0] wr0_reg_i,
    input wire [31:0] wr0_data_i,
    input wire wr1_en_i,
    input wire [4:0] wr1_reg_i,
    input wire [31:0] wr1_data_i,
    input wire wrl_en_i,
    input wire [5:0] wrl_reg_i,
    input wire [31:0] wrl_data_i,

    // Six reads: ALU0 sources 1 and 2, ALU1 sources 1 and 2, memory address, store data.
    input wire [41:0] rd_reg_i,
    output wire [191:0] rd_data_o
);
    genvar b;
    genvar r;
    generate
        for (r = 0; r < 6; r = r + 1) begin : g_port
            wire [127:0] bank_w;
            wire [6:0] reg_w;
            assign reg_w = rd_reg_i[r*7 +: 7];
            for (b = 0; b < 4; b = b + 1) begin : g_bank
                edrv32_ram_cpu2_rf u_ram (
                    .clk_i(clk_i),
                    .wr_en_i(b == 0 ? wr0_en_i : b == 1 ? wr1_en_i :
                        wrl_en_i && wrl_reg_i[5] == b[0]),
                    .wr_addr_i(b == 0 ? wr0_reg_i : b == 1 ? wr1_reg_i : wrl_reg_i[4:0]),
                    .wr_data_i(b == 0 ? wr0_data_i : b == 1 ? wr1_data_i : wrl_data_i),
                    .rd_addr_i(reg_w[4:0]),
                    .rd_data_o(bank_w[b*32 +: 32])
                );
            end
            assign rd_data_o[r*32 +: 32] = reg_w[6] ? (reg_w[5] ? bank_w[127:96] :
                bank_w[95:64]) : (reg_w[5] ? bank_w[63:32] : bank_w[31:0]);
        end
    endgenerate
endmodule
