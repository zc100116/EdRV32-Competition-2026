// File: edrv32_cpu2_id_agu.v
// Spec: cpu-v2-spec 3.4, 5.2; interface-freeze C05/C06.
// Description: Independent RF read copies preserve the measured RF/WB-to-ID-AGU boundary.
// I02 rs1_pending includes same-group and all uncommitted producers; WB is already committed.
// Clock domain: clk_sys.
module edrv32_cpu2_id_agu #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    // ID qualification and actual allocation pulse, never speculative IB presence.
    input wire clk_i,
    input wire rst_n_i,
    input wire id_valid_i,
    input wire id_load_i,
    input wire id_store_i,
    input wire [4:0] id_rs1_i,
    input wire [4:0] id_candidates_i,
    input wire [31:0] id_imm_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] id_tag_i,
    input wire rs1_pending_i,
    // Committed values, forwarded before the address adder.
    input wire wb0_valid_i,
    input wire [4:0] wb0_rd_i,
    input wire [31:0] wb0_data_i,
    input wire wb1_valid_i,
    input wire [4:0] wb1_rd_i,
    input wire [31:0] wb1_data_i,
    // Fixed-latency query accepted by LSU only with actual load issue.
    output wire id_eligible_o,
    output wire [31:0] id_addr_o,
    output wire early_req_valid_o,
    output wire [31:0] early_req_addr_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] early_req_tag_o
);
    wire [31:0] bank0_data_w;
    wire [31:0] bank1_data_w;
    wire [31:0] owner_data_w;
    wire [31:0] source_w;
    wire wb0_write_w;
    wire wb1_write_w;
    wire owner_w;
    assign wb0_write_w = wb0_valid_i && (wb0_rd_i != 5'd0);
    assign wb1_write_w = (ISSUE_WIDTH == 2) && wb1_valid_i && (wb1_rd_i != 5'd0);
    edrv32_ram_cpu2_rf u_bank0 (
        .clk_i(clk_i),
        .wr_en_i(wb0_write_w),
        .wr_addr_i(wb0_rd_i),
        .wr_data_i(wb0_data_i),
        .rd_addr_i(id_rs1_i),
        .rd_data_o(bank0_data_w)
    );
    generate
        if (ISSUE_WIDTH == 2) begin : g_dual
            edrv32_ram_cpu2_rf u_bank1 (
                .clk_i(clk_i),
                .wr_en_i(wb1_write_w),
                .wr_addr_i(wb1_rd_i),
                .wr_data_i(wb1_data_i),
                .rd_addr_i(id_rs1_i),
                .rd_data_o(bank1_data_w)
            );
            assign owner_w = id_candidates_i[4] ? id_candidates_i[2] : id_candidates_i[0];
        end else begin : g_single
            assign bank1_data_w = 32'd0;
            assign owner_w = 1'b0;
        end
    endgenerate
    generate
        if (ISSUE_WIDTH == 2) begin : g_owner_data
            wire [31:0] rf_owner_a_w = bank0_data_w;
            wire [31:0] rf_owner_b_w = bank1_data_w;
            wire [1:0] rf_owner_regions_w;
            wire [7:0] rf_owner_regions_q_w;
            wire unused_rf_owner_regions_w = ^(rf_owner_regions_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_rf_owner_regions (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{owner_w}}}),
                .data1_i({{6{1'b0}}, {2{owner_w}}}),
                .select_i(1'b0),
                .data_o(rf_owner_regions_q_w)
            );
            assign rf_owner_regions_w = rf_owner_regions_q_w[1:0];
            wire [7:0] rf_owner0_q_w;
            wire unused_rf_owner0_w = ^(rf_owner0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_rf_owner0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, rf_owner_a_w[7:0]}),
                .data1_i({{0{1'b0}}, rf_owner_b_w[7:0]}),
                .select_i(rf_owner_regions_w[0]),
                .data_o(rf_owner0_q_w)
            );
            assign owner_data_w[7:0] = rf_owner0_q_w[7:0];
            wire [7:0] rf_owner8_q_w;
            wire unused_rf_owner8_w = ^(rf_owner8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_rf_owner8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, rf_owner_a_w[15:8]}),
                .data1_i({{0{1'b0}}, rf_owner_b_w[15:8]}),
                .select_i(rf_owner_regions_w[0]),
                .data_o(rf_owner8_q_w)
            );
            assign owner_data_w[15:8] = rf_owner8_q_w[7:0];
            wire [7:0] rf_owner16_q_w;
            wire unused_rf_owner16_w = ^(rf_owner16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_rf_owner16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, rf_owner_a_w[23:16]}),
                .data1_i({{0{1'b0}}, rf_owner_b_w[23:16]}),
                .select_i(rf_owner_regions_w[1]),
                .data_o(rf_owner16_q_w)
            );
            assign owner_data_w[23:16] = rf_owner16_q_w[7:0];
            wire [7:0] rf_owner24_q_w;
            wire unused_rf_owner24_w = ^(rf_owner24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_rf_owner24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, rf_owner_a_w[31:24]}),
                .data1_i({{0{1'b0}}, rf_owner_b_w[31:24]}),
                .select_i(rf_owner_regions_w[1]),
                .data_o(rf_owner24_q_w)
            );
            assign owner_data_w[31:24] = rf_owner24_q_w[7:0];

        end else begin : g_single_owner_data
            assign owner_data_w = bank0_data_w;
        end
    endgenerate
    wire [31:0] forwarded0_w;
    wire [31:0] forwarded1_w;
    wire wb0_match_w = wb0_write_w && wb0_rd_i == id_rs1_i;
    wire wb1_match_w = wb1_write_w && wb1_rd_i == id_rs1_i;
    wire zero_w = id_rs1_i == 5'd0;
    wire [31:0] wb0_forward_a_w = owner_data_w;
    wire [31:0] wb0_forward_b_w = wb0_data_i;
    wire [1:0] wb0_forward_regions_w;
    wire [7:0] wb0_forward_regions_q_w;
    wire unused_wb0_forward_regions_w = ^(wb0_forward_regions_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_forward_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{wb0_match_w}}}),
        .data1_i({{6{1'b0}}, {2{wb0_match_w}}}),
        .select_i(1'b0),
        .data_o(wb0_forward_regions_q_w)
    );
    assign wb0_forward_regions_w = wb0_forward_regions_q_w[1:0];
    wire [7:0] wb0_forward0_q_w;
    wire unused_wb0_forward0_w = ^(wb0_forward0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_forward0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, wb0_forward_a_w[7:0]}),
        .data1_i({{0{1'b0}}, wb0_forward_b_w[7:0]}),
        .select_i(wb0_forward_regions_w[0]),
        .data_o(wb0_forward0_q_w)
    );
    assign forwarded0_w[7:0] = wb0_forward0_q_w[7:0];
    wire [7:0] wb0_forward8_q_w;
    wire unused_wb0_forward8_w = ^(wb0_forward8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_forward8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, wb0_forward_a_w[15:8]}),
        .data1_i({{0{1'b0}}, wb0_forward_b_w[15:8]}),
        .select_i(wb0_forward_regions_w[0]),
        .data_o(wb0_forward8_q_w)
    );
    assign forwarded0_w[15:8] = wb0_forward8_q_w[7:0];
    wire [7:0] wb0_forward16_q_w;
    wire unused_wb0_forward16_w = ^(wb0_forward16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_forward16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, wb0_forward_a_w[23:16]}),
        .data1_i({{0{1'b0}}, wb0_forward_b_w[23:16]}),
        .select_i(wb0_forward_regions_w[1]),
        .data_o(wb0_forward16_q_w)
    );
    assign forwarded0_w[23:16] = wb0_forward16_q_w[7:0];
    wire [7:0] wb0_forward24_q_w;
    wire unused_wb0_forward24_w = ^(wb0_forward24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb0_forward24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, wb0_forward_a_w[31:24]}),
        .data1_i({{0{1'b0}}, wb0_forward_b_w[31:24]}),
        .select_i(wb0_forward_regions_w[1]),
        .data_o(wb0_forward24_q_w)
    );
    assign forwarded0_w[31:24] = wb0_forward24_q_w[7:0];
    generate
        if (ISSUE_WIDTH == 2) begin : g_wb1_data
            wire [31:0] wb1_forward_a_w = forwarded0_w;
            wire [31:0] wb1_forward_b_w = wb1_data_i;
            wire [1:0] wb1_forward_regions_w;
            wire [7:0] wb1_forward_regions_q_w;
            wire unused_wb1_forward_regions_w = ^(wb1_forward_regions_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_wb1_forward_regions (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{wb1_match_w}}}),
                .data1_i({{6{1'b0}}, {2{wb1_match_w}}}),
                .select_i(1'b0),
                .data_o(wb1_forward_regions_q_w)
            );
            assign wb1_forward_regions_w = wb1_forward_regions_q_w[1:0];
            wire [7:0] wb1_forward0_q_w;
            wire unused_wb1_forward0_w = ^(wb1_forward0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_forward0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_forward_a_w[7:0]}),
                .data1_i({{0{1'b0}}, wb1_forward_b_w[7:0]}),
                .select_i(wb1_forward_regions_w[0]),
                .data_o(wb1_forward0_q_w)
            );
            assign forwarded1_w[7:0] = wb1_forward0_q_w[7:0];
            wire [7:0] wb1_forward8_q_w;
            wire unused_wb1_forward8_w = ^(wb1_forward8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_forward8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_forward_a_w[15:8]}),
                .data1_i({{0{1'b0}}, wb1_forward_b_w[15:8]}),
                .select_i(wb1_forward_regions_w[0]),
                .data_o(wb1_forward8_q_w)
            );
            assign forwarded1_w[15:8] = wb1_forward8_q_w[7:0];
            wire [7:0] wb1_forward16_q_w;
            wire unused_wb1_forward16_w = ^(wb1_forward16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_forward16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_forward_a_w[23:16]}),
                .data1_i({{0{1'b0}}, wb1_forward_b_w[23:16]}),
                .select_i(wb1_forward_regions_w[1]),
                .data_o(wb1_forward16_q_w)
            );
            assign forwarded1_w[23:16] = wb1_forward16_q_w[7:0];
            wire [7:0] wb1_forward24_q_w;
            wire unused_wb1_forward24_w = ^(wb1_forward24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_wb1_forward24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, wb1_forward_a_w[31:24]}),
                .data1_i({{0{1'b0}}, wb1_forward_b_w[31:24]}),
                .select_i(wb1_forward_regions_w[1]),
                .data_o(wb1_forward24_q_w)
            );
            assign forwarded1_w[31:24] = wb1_forward24_q_w[7:0];
        end else begin : g_single_wb1_data
            assign forwarded1_w = forwarded0_w;
        end
    endgenerate
    wire [31:0] zero_source_a_w = forwarded1_w;
    wire [31:0] zero_source_b_w = 32'd0;
    wire [1:0] zero_source_regions_w;
    wire [7:0] zero_source_regions_q_w;
    wire unused_zero_source_regions_w = ^(zero_source_regions_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_zero_source_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{zero_w}}}),
        .data1_i({{6{1'b0}}, {2{zero_w}}}),
        .select_i(1'b0),
        .data_o(zero_source_regions_q_w)
    );
    assign zero_source_regions_w = zero_source_regions_q_w[1:0];
    wire [7:0] zero_source0_q_w;
    wire unused_zero_source0_w = ^(zero_source0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_zero_source0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, zero_source_a_w[7:0]}),
        .data1_i({{0{1'b0}}, zero_source_b_w[7:0]}),
        .select_i(zero_source_regions_w[0]),
        .data_o(zero_source0_q_w)
    );
    assign source_w[7:0] = zero_source0_q_w[7:0];
    wire [7:0] zero_source8_q_w;
    wire unused_zero_source8_w = ^(zero_source8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_zero_source8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, zero_source_a_w[15:8]}),
        .data1_i({{0{1'b0}}, zero_source_b_w[15:8]}),
        .select_i(zero_source_regions_w[0]),
        .data_o(zero_source8_q_w)
    );
    assign source_w[15:8] = zero_source8_q_w[7:0];
    wire [7:0] zero_source16_q_w;
    wire unused_zero_source16_w = ^(zero_source16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_zero_source16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, zero_source_a_w[23:16]}),
        .data1_i({{0{1'b0}}, zero_source_b_w[23:16]}),
        .select_i(zero_source_regions_w[1]),
        .data_o(zero_source16_q_w)
    );
    assign source_w[23:16] = zero_source16_q_w[7:0];
    wire [7:0] zero_source24_q_w;
    wire unused_zero_source24_w = ^(zero_source24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_zero_source24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, zero_source_a_w[31:24]}),
        .data1_i({{0{1'b0}}, zero_source_b_w[31:24]}),
        .select_i(zero_source_regions_w[1]),
        .data_o(zero_source24_q_w)
    );
    assign source_w[31:24] = zero_source24_q_w[7:0];

    // Load/store and zero-source eligibility use only registered ID fields;
    // late retirement selects the same two cofactors without extending them.
    wire eligible_without_pending_w = id_load_i && !id_store_i;
    wire eligible_with_pending_w = eligible_without_pending_w && id_rs1_i == 5'd0;
    wire [7:0] eligible_q_w;
    wire unused_eligible_w = ^(eligible_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_eligible (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, eligible_without_pending_w}),
        .data1_i({{7{1'b0}}, eligible_with_pending_w}),
        .select_i(rs1_pending_i),
        .data_o(eligible_q_w)
    );
    assign id_eligible_o = eligible_q_w[0:0];

    assign id_addr_o = source_w + id_imm_i;
    assign early_req_valid_o = id_valid_i && id_eligible_o;
    assign early_req_addr_o = id_addr_o;
    assign early_req_tag_o = id_tag_i;
    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{owner_w,bank1_data_w,wb1_match_w,rst_n_i, id_candidates_i, wb1_valid_i,
        wb1_rd_i, wb1_data_i};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
