// File: edrv32_cpu3_busy.v
// Spec: cpu-v3-spec 5.4.2, 5.4.5; design 2026-12-01-cpu3-microarch section 2 and
// 2026-12-02-cpu3-3wide section 6.
// Description: Busy bits of the 160 physical registers. A bit is the XOR of four RAMs,
// written by the three dispatch slots and by the only writer of its group: each writer
// makes the XOR equal to its value. Slots never write the same register.
// Clock domain: clk_sys.
module edrv32_cpu3_busy (
    // Clock.
    input wire clk_i,

    // Dispatched destinations become busy; slot k uses set_reg_i[k*8 +: 8].
    input wire [2:0] set_i,
    input wire [23:0] set_reg_i,

    // Results in the register file: ALU0, ALU1, ALU2 and load. A cleared bit is seen in
    // the next cycle.
    input wire [3:0] clr_i,
    input wire [14:0] clr_alu_reg_i,
    input wire [5:0] clr_load_reg_i,

    // Registers read by the six DP sources.
    input wire [47:0] src_reg_i,
    output wire [5:0] src_busy_o,

    // Any register, for store data.
    input wire [7:0] sd_reg_i,
    output wire sd_busy_o
);
    // Five banks of 32 registers: ALU0, ALU1, ALU2 and two load banks. Writer w of a
    // bank: 0-2 the dispatch slots, 3 the result of the group.
    /* verilator lint_off UNUSEDSIGNAL */
    function [2:0] bank;
        input [7:0] reg_i;
        bank = reg_i[7:6] == 2'd3 ? (reg_i[5] ? 3'd4 : 3'd3) :
            {1'b0, reg_i[7:6]};
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */

    wire [19:0] we_w;
    wire [19:0] wd_w;
    wire [24:0] clr_idx_w;
    wire [4:0] clr_we_w;
    // Reads: 0-5 sources, 6 store data.
    wire [34:0] rd_w;
    wire [39:0] rd_a_w;
    genvar b;
    genvar w;
    genvar r;
    assign clr_we_w = {clr_i[3] && clr_load_reg_i[5], clr_i[3] && !clr_load_reg_i[5],
        clr_i[2:0]};
    assign clr_idx_w = {clr_load_reg_i[4:0], clr_load_reg_i[4:0], clr_alu_reg_i};
    generate
        for (r = 0; r < 6; r = r + 1) begin : g_rd_a
            assign rd_a_w[r*5 +: 5] = src_reg_i[r*8 +: 5];
        end
    endgenerate
    assign rd_a_w[34:30] = sd_reg_i[4:0];
    assign rd_a_w[39:35] = 5'd0;
    generate
        for (b = 0; b < 5; b = b + 1) begin : g_bank
            // Write address of each writer.
            wire [19:0] waddr_w;
            for (w = 0; w < 4; w = w + 1) begin : g_wr
                if (w < 3) begin : g_set
                    assign we_w[b*4+w] = set_i[w] && bank(set_reg_i[w*8 +: 8]) == b;
                    assign waddr_w[w*5 +: 5] = set_reg_i[w*8 +: 5];
                end else begin : g_clr
                    assign we_w[b*4+w] = clr_we_w[b];
                    assign waddr_w[w*5 +: 5] = clr_idx_w[b*5 +: 5];
                end
            end
            for (w = 0; w < 4; w = w + 1) begin : g_val
                wire [3:0] other_w;
                // Copies of the other writers' RAMs read at this writer's address.
                for (r = 0; r < 4; r = r + 1) begin : g_copy
                    if (r == w) begin : g_self
                        assign other_w[r] = 1'b0;
                    end else begin : g_other
                        edrv32_ram_cpu3_flag u_ram (
                            .clk_i(clk_i),
                            .wr_en_i(we_w[b*4+r]),
                            .wr_addr_i(waddr_w[r*5 +: 5]),
                            .wr_data_i(wd_w[b*4+r]),
                            .rd_addr_i(waddr_w[w*5 +: 5]),
                            .rd_data_o(other_w[r])
                        );
                    end
                end
                // Set writes 1, clear writes 0.
                assign wd_w[b*4+w] = (w < 3 ? 1'b1 : 1'b0) ^ (^other_w);
            end
            // Reads: the XOR of all four writers' RAMs.
            for (r = 0; r < 7; r = r + 1) begin : g_read
                wire [3:0] bits_w;
                for (w = 0; w < 4; w = w + 1) begin : g_copy
                    edrv32_ram_cpu3_flag u_ram (
                        .clk_i(clk_i),
                        .wr_en_i(we_w[b*4+w]),
                        .wr_addr_i(waddr_w[w*5 +: 5]),
                        .wr_data_i(wd_w[b*4+w]),
                        .rd_addr_i(rd_a_w[r*5 +: 5]),
                        .rd_data_o(bits_w[w])
                    );
                end
                assign rd_w[b*7+r] = ^bits_w;
            end
        end
        for (r = 0; r < 6; r = r + 1) begin : g_out
            wire [4:0] bits_w;
            assign bits_w = {rd_w[28+r], rd_w[21+r], rd_w[14+r], rd_w[7+r], rd_w[r]};
            assign src_busy_o[r] = bits_w[bank(src_reg_i[r*8 +: 8])];
        end
    endgenerate
    wire [4:0] sd_bits_w;
    assign sd_bits_w = {rd_w[34], rd_w[27], rd_w[20], rd_w[13], rd_w[6]};
    assign sd_busy_o = sd_bits_w[bank(sd_reg_i)];

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^rd_a_w[39:35];
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
