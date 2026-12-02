// File: edrv32_cpu3_prf.v
// Spec: cpu-v3-spec 2.2, 5.4.5; design 2026-12-01-cpu3-microarch section 3 and
// 2026-12-02-cpu3-3wide section 1.
// Description: 160 physical registers in five banks of 32: ALU0, ALU1, ALU2 and two
// load banks. Every bank has one write port and one copy per read port, eight in all. A
// read in the cycle of the write returns the old value; RR takes WB values by bypass.
// Clock domain: clk_sys.
module edrv32_cpu3_prf (
    // Clock.
    input wire clk_i,

    // Writes of ALU0, ALU1, ALU2 (register in the group) and the loads.
    input wire [2:0] wr_en_i,
    input wire [14:0] wr_reg_i,
    input wire [95:0] wr_data_i,
    input wire wrl_en_i,
    input wire [5:0] wrl_reg_i,
    input wire [31:0] wrl_data_i,

    // Eight reads: ALU0, ALU1 and ALU2 sources 1 and 2, memory address, store data.
    input wire [63:0] rd_reg_i,
    output wire [255:0] rd_data_o
);
    genvar b;
    genvar r;
    generate
        for (r = 0; r < 8; r = r + 1) begin : g_port
            wire [159:0] bank_w;
            wire [7:0] reg_w;
            wire [2:0] sel_w;
            assign reg_w = rd_reg_i[r*8 +: 8];
            assign sel_w = reg_w[7:6] == 2'd3 ? (reg_w[5] ? 3'd4 : 3'd3) :
                {1'b0, reg_w[7:6]};
            for (b = 0; b < 5; b = b + 1) begin : g_bank
                if (b < 3) begin : g_alu
                    edrv32_ram_cpu2_rf u_ram (
                        .clk_i(clk_i),
                        .wr_en_i(wr_en_i[b]),
                        .wr_addr_i(wr_reg_i[b*5 +: 5]),
                        .wr_data_i(wr_data_i[b*32 +: 32]),
                        .rd_addr_i(reg_w[4:0]),
                        .rd_data_o(bank_w[b*32 +: 32])
                    );
                end else begin : g_load
                    edrv32_ram_cpu2_rf u_ram (
                        .clk_i(clk_i),
                        .wr_en_i(wrl_en_i && wrl_reg_i[5] == (b == 4)),
                        .wr_addr_i(wrl_reg_i[4:0]),
                        .wr_data_i(wrl_data_i),
                        .rd_addr_i(reg_w[4:0]),
                        .rd_data_o(bank_w[b*32 +: 32])
                    );
                end
            end
            assign rd_data_o[r*32 +: 32] = bank_w[sel_w*32 +: 32];
        end
    endgenerate
endmodule
