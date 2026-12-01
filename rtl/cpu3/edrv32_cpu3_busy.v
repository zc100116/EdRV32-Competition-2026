// File: edrv32_cpu3_busy.v
// Spec: cpu-v3-spec 5.4.2, 5.4.5; design 2026-12-01-cpu3-microarch section 2.
// Description: Busy bits of the 128 physical registers. A bit is the XOR of three RAMs,
// written by the two dispatch slots and by the only writer of its group: each writer
// makes the XOR equal to its value. Slots never write the same register.
// Clock domain: clk_sys.
module edrv32_cpu3_busy (
    // Clock.
    input wire clk_i,

    // Dispatched destinations become busy.
    input wire [1:0] set_i,
    input wire [6:0] set0_reg_i,
    input wire [6:0] set1_reg_i,

    // Results in the register file: ALU0, ALU1 and load. A cleared bit is seen in the
    // next cycle.
    input wire [2:0] clr_i,
    input wire [4:0] clr0_reg_i,
    input wire [4:0] clr1_reg_i,
    input wire [5:0] clr2_reg_i,

    // Registers read by the four DP sources.
    input wire [27:0] src_reg_i,
    output wire [3:0] src_busy_o,

    // Any register, for store data.
    input wire [6:0] sd_reg_i,
    output wire sd_busy_o
);
    // Four banks of 32 registers: ALU0, ALU1 and two load banks.
    wire [3:0] we0_w;
    wire [3:0] we1_w;
    wire [3:0] we2_w;
    wire [3:0] wd0_w;
    wire [3:0] wd1_w;
    wire [3:0] wd2_w;
    wire [3:0] sd_w;
    wire [19:0] clr_w;
    wire [15:0] src_w;
    genvar b;
    genvar s;
    assign we2_w = {clr_i[2] && clr2_reg_i[5], clr_i[2] && !clr2_reg_i[5], clr_i[1:0]};
    generate
        for (b = 0; b < 4; b = b + 1) begin : g_bank
            wire [2:0] sd_bits_w;
            wire set0_b_w;
            wire set0_c_w;
            wire set1_a_w;
            wire set1_c_w;
            wire clr_a_w;
            wire clr_b_w;
            assign we0_w[b] = set_i[0] && set0_reg_i[6:5] == b;
            assign we1_w[b] = set_i[1] && set1_reg_i[6:5] == b;
            assign clr_w[b*5 +: 5] = b == 0 ? clr0_reg_i : b == 1 ? clr1_reg_i : clr2_reg_i[4:0];
            assign wd0_w[b] = !(set0_b_w ^ set0_c_w);
            assign wd1_w[b] = !(set1_a_w ^ set1_c_w);
            assign wd2_w[b] = clr_a_w ^ clr_b_w;
            // Reads for the writers.
            edrv32_ram_cpu3_flag u_b_set0 (
                .clk_i(clk_i),
                .wr_en_i(we1_w[b]),
                .wr_addr_i(set1_reg_i[4:0]),
                .wr_data_i(wd1_w[b]),
                .rd_addr_i(set0_reg_i[4:0]),
                .rd_data_o(set0_b_w)
            );
            edrv32_ram_cpu3_flag u_c_set0 (
                .clk_i(clk_i),
                .wr_en_i(we2_w[b]),
                .wr_addr_i(clr_w[b*5 +: 5]),
                .wr_data_i(wd2_w[b]),
                .rd_addr_i(set0_reg_i[4:0]),
                .rd_data_o(set0_c_w)
            );
            edrv32_ram_cpu3_flag u_a_set1 (
                .clk_i(clk_i),
                .wr_en_i(we0_w[b]),
                .wr_addr_i(set0_reg_i[4:0]),
                .wr_data_i(wd0_w[b]),
                .rd_addr_i(set1_reg_i[4:0]),
                .rd_data_o(set1_a_w)
            );
            edrv32_ram_cpu3_flag u_c_set1 (
                .clk_i(clk_i),
                .wr_en_i(we2_w[b]),
                .wr_addr_i(clr_w[b*5 +: 5]),
                .wr_data_i(wd2_w[b]),
                .rd_addr_i(set1_reg_i[4:0]),
                .rd_data_o(set1_c_w)
            );
            edrv32_ram_cpu3_flag u_a_clr (
                .clk_i(clk_i),
                .wr_en_i(we0_w[b]),
                .wr_addr_i(set0_reg_i[4:0]),
                .wr_data_i(wd0_w[b]),
                .rd_addr_i(clr_w[b*5 +: 5]),
                .rd_data_o(clr_a_w)
            );
            edrv32_ram_cpu3_flag u_b_clr (
                .clk_i(clk_i),
                .wr_en_i(we1_w[b]),
                .wr_addr_i(set1_reg_i[4:0]),
                .wr_data_i(wd1_w[b]),
                .rd_addr_i(clr_w[b*5 +: 5]),
                .rd_data_o(clr_b_w)
            );
            edrv32_ram_cpu3_flag u_a_sd (
                .clk_i(clk_i),
                .wr_en_i(we0_w[b]),
                .wr_addr_i(set0_reg_i[4:0]),
                .wr_data_i(wd0_w[b]),
                .rd_addr_i(sd_reg_i[4:0]),
                .rd_data_o(sd_bits_w[0])
            );
            edrv32_ram_cpu3_flag u_b_sd (
                .clk_i(clk_i),
                .wr_en_i(we1_w[b]),
                .wr_addr_i(set1_reg_i[4:0]),
                .wr_data_i(wd1_w[b]),
                .rd_addr_i(sd_reg_i[4:0]),
                .rd_data_o(sd_bits_w[1])
            );
            edrv32_ram_cpu3_flag u_c_sd (
                .clk_i(clk_i),
                .wr_en_i(we2_w[b]),
                .wr_addr_i(clr_w[b*5 +: 5]),
                .wr_data_i(wd2_w[b]),
                .rd_addr_i(sd_reg_i[4:0]),
                .rd_data_o(sd_bits_w[2])
            );
            assign sd_w[b] = ^sd_bits_w;
        end
        for (s = 0; s < 16; s = s + 1) begin : g_src
            wire [2:0] bits_w;
            edrv32_ram_cpu3_flag u_a (
                .clk_i(clk_i),
                .wr_en_i(we0_w[s/4]),
                .wr_addr_i(set0_reg_i[4:0]),
                .wr_data_i(wd0_w[s/4]),
                .rd_addr_i(src_reg_i[(s%4)*7 +: 5]),
                .rd_data_o(bits_w[0])
            );
            edrv32_ram_cpu3_flag u_b (
                .clk_i(clk_i),
                .wr_en_i(we1_w[s/4]),
                .wr_addr_i(set1_reg_i[4:0]),
                .wr_data_i(wd1_w[s/4]),
                .rd_addr_i(src_reg_i[(s%4)*7 +: 5]),
                .rd_data_o(bits_w[1])
            );
            edrv32_ram_cpu3_flag u_c (
                .clk_i(clk_i),
                .wr_en_i(we2_w[s/4]),
                .wr_addr_i(clr_w[(s/4)*5 +: 5]),
                .wr_data_i(wd2_w[s/4]),
                .rd_addr_i(src_reg_i[(s%4)*7 +: 5]),
                .rd_data_o(bits_w[2])
            );
            assign src_w[s] = ^bits_w;
        end
        for (s = 0; s < 4; s = s + 1) begin : g_out
            wire [3:0] bits_w;
            assign bits_w = {src_w[12+s], src_w[8+s], src_w[4+s], src_w[s]};
            assign src_busy_o[s] = bits_w[src_reg_i[s*7+5 +: 2]];
        end
    endgenerate
    assign sd_busy_o = sd_w[sd_reg_i[6:5]];
endmodule
