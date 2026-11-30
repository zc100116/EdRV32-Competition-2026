// File: edrv32_ram_cpu2_fast.v
// Spec: cpu-v2-spec 5.4.
// Description: Three read replicas of a 4096x2 gshare; four 1024x2 IP banks per replica.
// Clock domain: clk_sys.
`include "edrv32_build_mode.vh"
module edrv32_ram_cpu2_fast (
    // Clock and single update port.
    input wire clk_i,
    input wire wr_en_i,
    input wire [11:0] wr_addr_i,
    input wire [1:0] wr_data_i,
    // Two prediction reads plus current-counter training read.
    input wire [23:0] rd_addr_i,
    output wire [3:0] rd_data_o,
    output wire [1:0] update_data_o
);
`ifdef EDRV32_FPGA_MEMORY_MODE
    // Separate write decode and the update-read bank selection regions.
    wire [3:0] addr_high_regions_w;
    wire [7:0] addr_high_regions_q_w;
    wire unused_addr_high_regions_w = ^(addr_high_regions_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_addr_high_regions (
        .clk_i(clk_i),
        .rst_n_i(1'b1),
        .data0_i({{4{1'b0}}, {wr_addr_i[11:10],wr_addr_i[11:10]}}),
        .data1_i({{4{1'b0}}, {wr_addr_i[11:10],wr_addr_i[11:10]}}),
        .select_i(1'b0),
        .data_o(addr_high_regions_q_w)
    );
    assign addr_high_regions_w = addr_high_regions_q_w[3:0];
    wire [11:0] bank_write_copies_w;
    genvar write_bank;
    generate
        for (write_bank = 0; write_bank < 4; write_bank = write_bank+1) begin : g_write_copy
            localparam [1:0] WRITE_BANK = write_bank;
            wire bank_enable_w = wr_en_i && addr_high_regions_w[1:0] == WRITE_BANK;
            wire [1:0] first_w;
            wire [1:0] second_w;
            wire [7:0] write_first_q_w;
            wire unused_write_first_w = ^(write_first_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_first (
                .clk_i(clk_i),
                .rst_n_i(1'b1),
                .data0_i({{6{1'b0}}, {2{bank_enable_w}}}),
                .data1_i({{6{1'b0}}, {2{bank_enable_w}}}),
                .select_i(1'b0),
                .data_o(write_first_q_w)
            );
            assign first_w = write_first_q_w[1:0];
            wire [7:0] write_second_q_w;
            wire unused_write_second_w = ^(write_second_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_second (
                .clk_i(clk_i),
                .rst_n_i(1'b1),
                .data0_i({{6{1'b0}}, {2{first_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{first_w[1]}}}),
                .select_i(1'b0),
                .data_o(write_second_q_w)
            );
            assign second_w = write_second_q_w[1:0];
            assign bank_write_copies_w[3*write_bank +: 3] = {second_w,first_w[0]};
        end
    endgenerate
    // The existing low address drives separate write and update-read regions.
    wire [9:0] write_low_addr_w;
    wire [9:0] training_low_addr_w;
    genvar address_bit;
    generate
        for (address_bit = 0; address_bit < 10; address_bit = address_bit+1) begin : g_address_roles
            wire [7:0] roles_w;
            wire unused_roles_w = ^roles_w[7:2];
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_roles (
                .clk_i(clk_i),
                .rst_n_i(1'b1),
                .data0_i({6'd0,{2{wr_addr_i[address_bit]}}}),
                .data1_i({6'd0,{2{wr_addr_i[address_bit]}}}),
                .select_i(1'b0),
                .data_o(roles_w)
            );
            assign write_low_addr_w[address_bit] = roles_w[0];
            assign training_low_addr_w[address_bit] = roles_w[1];
        end
    endgenerate
    wire [5:0] copy_data_w;
    genvar copy;
    genvar bank;
    generate
        for (copy = 0; copy < 3; copy = copy + 1) begin : g_copy
            wire [11:0] addr_w;
            wire [7:0] data_w;
            if (copy < 2) begin : g_query
                assign addr_w = rd_addr_i[12*copy +: 12];
            end else begin : g_training
                assign addr_w = {addr_high_regions_w[3:2],training_low_addr_w};
            end
            for (bank = 0; bank < 4; bank = bank + 1) begin : g_bank
                ip_lutram_cpu2_fast u_ip (
                    .wr_clk(clk_i),
                    .rd_clk(clk_i),
                    .rst(1'b0),
                    .wr_en(bank_write_copies_w[3*bank+copy]),
                    .wr_addr(write_low_addr_w),
                    .wr_data(wr_data_i),
                    .rd_addr(addr_w[9:0]),
                    .rd_data(data_w[2*bank +: 2])
                );
            end
            wire [3:0] selected_pair_w;
            wire [7:0] bank_pair_q_w;
            wire unused_bank_pair_w = ^(bank_pair_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_bank_pair (
                .clk_i(clk_i),
                .rst_n_i(1'b1),
                .data0_i({{4{1'b0}}, {data_w[5:4],data_w[1:0]}}),
                .data1_i({{4{1'b0}}, {data_w[7:6],data_w[3:2]}}),
                .select_i(addr_w[10]),
                .data_o(bank_pair_q_w)
            );
            assign selected_pair_w = bank_pair_q_w[3:0];
            wire [7:0] bank_final_q_w;
            wire unused_bank_final_w = ^(bank_final_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_bank_final (
                .clk_i(clk_i),
                .rst_n_i(1'b1),
                .data0_i({{6{1'b0}}, selected_pair_w[1:0]}),
                .data1_i({{6{1'b0}}, selected_pair_w[3:2]}),
                .select_i(addr_w[11]),
                .data_o(bank_final_q_w)
            );
            assign copy_data_w[2*copy +: 2] = bank_final_q_w[1:0];

        end
    endgenerate
    assign rd_data_o = copy_data_w[3:0];
    assign update_data_o = copy_data_w[5:4];
`else
    reg [1:0] memory_r [0:4095];
    integer entry;
    initial begin
        for (entry = 0; entry < 4096; entry = entry + 1)
            memory_r[entry] = 2'd1;
    end
    assign rd_data_o = {memory_r[rd_addr_i[23:12]], memory_r[rd_addr_i[11:0]]};
    assign update_data_o = memory_r[wr_addr_i];
    always @(posedge clk_i) begin
        if (wr_en_i)
            memory_r[wr_addr_i] <= wr_data_i;
    end
`endif
endmodule
