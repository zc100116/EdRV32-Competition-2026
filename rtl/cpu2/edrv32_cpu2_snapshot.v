// File: edrv32_cpu2_snapshot.v
// Spec: cpu-v2-spec 3.3; backend microarchitecture 5 (R1 group snapshots).
// Description: One LUTRAM row per fetch group, with EX/MEM training read copies.
// Group-entry RAS top, pointer and count share one recovery read port.
// Clock domain: clk_sys.
module edrv32_cpu2_snapshot #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    input wire clk_i,
    input wire rst_n_i,
    input wire write_valid_i,
    input wire [2-1:0] retire_group_count_i,
    input wire cancel_valid_i,
    input wire cancel_all_i,
    input wire [5-1:0] cancel_gid_i,
    input wire cancel_keep_group_i,
    output wire [6-1:0] write0_sid_o,
    output wire [6-1:0] write1_sid_o,
    output wire [5+1-1:0] credit_o,
    input wire write0_token_i,
    input wire [3-1:0] write0_provider_i,
    input wire write0_alternate_i,
    input wire [9-1:0] write0_index0_i,
    input wire [9-1:0] write0_index1_i,
    input wire [9-1:0] write0_index2_i,
    input wire [9-1:0] write0_index3_i,
    input wire [10-1:0] write0_tag0_i,
    input wire [10-1:0] write0_tag1_i,
    input wire [10-1:0] write0_tag2_i,
    input wire [10-1:0] write0_tag3_i,
    input wire [12-1:0] write0_base_index_i,
    input wire [12-1:0] write0_fast_index_i,
    input wire write1_token_i,
    input wire [3-1:0] write1_provider_i,
    input wire write1_alternate_i,
    input wire [9-1:0] write1_index0_i,
    input wire [9-1:0] write1_index1_i,
    input wire [9-1:0] write1_index2_i,
    input wire [9-1:0] write1_index3_i,
    input wire [10-1:0] write1_tag0_i,
    input wire [10-1:0] write1_tag1_i,
    input wire [10-1:0] write1_tag2_i,
    input wire [10-1:0] write1_tag3_i,
    input wire [12-1:0] write1_base_index_i,
    input wire [12-1:0] write1_fast_index_i,
    input wire [31:0] write_ras_top_i,
    output wire [31:0] restore_ras_top_o,
    input wire [3-1:0] write_ras_ptr_i,
    output wire [3-1:0] restore_ras_ptr_o,
    input wire [4-1:0] write_ras_count_i,
    output wire [4-1:0] restore_ras_count_o,
    input wire [6-1:0] ex_sid_i,
    output wire ex_token_o,
    output wire [3-1:0] ex_provider_o,
    output wire ex_alternate_o,
    output wire [9-1:0] ex_index0_o,
    output wire [9-1:0] ex_index1_o,
    output wire [9-1:0] ex_index2_o,
    output wire [9-1:0] ex_index3_o,
    output wire [10-1:0] ex_tag0_o,
    output wire [10-1:0] ex_tag1_o,
    output wire [10-1:0] ex_tag2_o,
    output wire [10-1:0] ex_tag3_o,
    output wire [12-1:0] ex_base_index_o,
    output wire [12-1:0] ex_fast_index_o,
    input wire [6-1:0] mem_sid_i,
    output wire mem_token_o,
    output wire [3-1:0] mem_provider_o,
    output wire mem_alternate_o,
    output wire [9-1:0] mem_index0_o,
    output wire [9-1:0] mem_index1_o,
    output wire [9-1:0] mem_index2_o,
    output wire [9-1:0] mem_index3_o,
    output wire [10-1:0] mem_tag0_o,
    output wire [10-1:0] mem_tag1_o,
    output wire [10-1:0] mem_tag2_o,
    output wire [10-1:0] mem_tag3_o,
    output wire [12-1:0] mem_base_index_o,
    output wire [12-1:0] mem_fast_index_o,
    input wire [6-1:0] restore_sid_i
);
    wire unused_config_w = &{1'b0, FPU_FORMAT};
    localparam GID = 5;
    localparam SID = GID+1;
    localparam TRAIN = 105;
    localparam READS = ISSUE_WIDTH == 2 ? 2 : 1;
    localparam PTR_BITS = 3;
    localparam COUNT_BITS = 4;
    localparam CTRL = PTR_BITS+COUNT_BITS;
    localparam [GID:0] DEPTH = {1'b1, {GID{1'b0}}};
    reg [GID-1:0] head_r;
    reg [GID-1:0] tail_r;
    reg [GID:0] count_r;
    wire [GID-1:0] rollback_w = cancel_all_i ? head_r : cancel_gid_i +
        {{(GID-1){1'b0}}, cancel_keep_group_i};
    wire [GID-1:0] retained_w = rollback_w - head_r;
    wire [2:0] write_control_roles_w;
    wire [2:0] cancel_control_roles_w;
    wire [7:0] write_control_roles_q_w;
    wire unused_write_control_roles_w = ^(write_control_roles_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_control_roles (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, {3{write_valid_i}}}),
        .data1_i({{5{1'b0}}, {3{write_valid_i}}}),
        .select_i(1'b0),
        .data_o(write_control_roles_q_w)
    );
    assign write_control_roles_w = write_control_roles_q_w[2:0];
    wire [7:0] cancel_control_roles_q_w;
    wire unused_cancel_control_roles_w = ^(cancel_control_roles_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_cancel_control_roles (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, {3{cancel_valid_i}}}),
        .data1_i({{5{1'b0}}, {3{cancel_valid_i}}}),
        .select_i(1'b0),
        .data_o(cancel_control_roles_q_w)
    );
    assign cancel_control_roles_w = cancel_control_roles_q_w[2:0];
    wire [GID:0] count_cancel_w = {1'b0,retained_w} -
    {{(GID-1){1'b0}},retire_group_count_i};
    wire [GID:0] count_next_w;
    wire [GID-1:0] tail_next_w;
    wire [7:0] count_next_q_w;
    wire unused_count_next_w = ^(count_next_q_w >> 6);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_count_next (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{2{1'b0}}, count_normal_w}),
        .data1_i({{2{1'b0}}, count_cancel_w}),
        .select_i(cancel_control_roles_w[0]),
        .data_o(count_next_q_w)
    );
    assign count_next_w = count_next_q_w[5:0];
    wire [7:0] tail_next_q_w;
    wire unused_tail_next_w = ^(tail_next_q_w >> 5);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_tail_next (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{3{1'b0}}, tail_normal_w}),
        .data1_i({{3{1'b0}}, rollback_w}),
        .select_i(cancel_control_roles_w[1]),
        .data_o(tail_next_q_w)
    );
    assign tail_next_w = tail_next_q_w[4:0];
    wire [31:0] write_regions_w;
    assign write_regions_w[0] = 1'b0;
    assign write_regions_w[1] = write_w;
    wire unused_write_regions_w = ^write_regions_w;
    genvar write_node;
    generate
        for (write_node=1; write_node<16; write_node=write_node+1) begin : g_write_regions
            wire [7:0] write_copy_q_w;
            wire unused_write_copy_w = ^(write_copy_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_copy (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{write_regions_w[write_node]}}}),
                .data1_i({{6{1'b0}}, {2{write_regions_w[write_node]}}}),
                .select_i(1'b0),
                .data_o(write_copy_q_w)
            );
            assign write_regions_w[2*write_node +: 2] = write_copy_q_w[1:0];
        end
    endgenerate
    wire write_w;
    wire [7:0] write_enable_q_w;
    wire unused_write_enable_w = ^(write_enable_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_enable (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, !cancel_control_roles_w[2]}),
        .select_i(write_control_roles_w[2]),
        .data_o(write_enable_q_w)
    );
    assign write_w = write_enable_q_w[0:0];
    wire [GID:0] count_without_write_w = count_r - {{(GID-1){1'b0}},retire_group_count_i};
    wire [GID:0] count_with_write_w = count_without_write_w + {{GID{1'b0}},1'b1};
    wire [GID-1:0] tail_with_write_w = tail_r + {{(GID-1){1'b0}},1'b1};
    wire [GID:0] count_normal_w;
    wire [GID-1:0] tail_normal_w;
    wire [7:0] count_normal_q_w;
    wire unused_count_normal_w = ^(count_normal_q_w >> 6);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_count_normal (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{2{1'b0}}, count_without_write_w}),
        .data1_i({{2{1'b0}}, count_with_write_w}),
        .select_i(write_control_roles_w[0]),
        .data_o(count_normal_q_w)
    );
    assign count_normal_w = count_normal_q_w[5:0];
    wire [7:0] tail_normal_q_w;
    wire unused_tail_normal_w = ^(tail_normal_q_w >> 5);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_tail_normal (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{3{1'b0}}, tail_r}),
        .data1_i({{3{1'b0}}, tail_with_write_w}),
        .select_i(write_control_roles_w[1]),
        .data_o(tail_normal_q_w)
    );
    assign tail_normal_w = tail_normal_q_w[4:0];

    wire [4:0] write_addr_w = {{(5-GID){1'b0}}, tail_r};
    assign write0_sid_o = {tail_r, 1'b0};
    assign write1_sid_o = {tail_r, 1'b1};
    assign credit_o = DEPTH - count_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            head_r <= {GID{1'b0}};
            tail_r <= {GID{1'b0}};
            count_r <= {(GID+1){1'b0}};
        end else begin
            head_r <= head_r + {{(GID-2){1'b0}}, retire_group_count_i};
            tail_r <= tail_next_w;
            count_r <= count_next_w;
        end
    end
    wire [TRAIN-1:0] train_write_w [0:1];
    wire [TRAIN-1:0] train_ex_w;
    wire [TRAIN-1:0] unused_train_mem_w;
    assign train_write_w[0] = {
        write0_token_i, write0_provider_i, write0_alternate_i,
        write0_index0_i, write0_index1_i, write0_index2_i, write0_index3_i,
        write0_tag0_i, write0_tag1_i, write0_tag2_i, write0_tag3_i,
        write0_base_index_i, write0_fast_index_i};
    assign train_write_w[1] = {
        write1_token_i, write1_provider_i, write1_alternate_i,
        write1_index0_i, write1_index1_i, write1_index2_i, write1_index3_i,
        write1_tag0_i, write1_tag1_i, write1_tag2_i, write1_tag3_i,
        write1_base_index_i, write1_fast_index_i};
    assign {
        ex_token_o, ex_provider_o, ex_alternate_o,
        ex_index0_o, ex_index1_o, ex_index2_o, ex_index3_o,
        ex_tag0_o, ex_tag1_o, ex_tag2_o, ex_tag3_o,
        ex_base_index_o, ex_fast_index_o} = train_ex_w;
    assign {
        mem_token_o, mem_provider_o, mem_alternate_o,
        mem_index0_o, mem_index1_o, mem_index2_o, mem_index3_o,
        mem_tag0_o, mem_tag1_o, mem_tag2_o, mem_tag3_o,
        mem_base_index_o, mem_fast_index_o} = unused_train_mem_w;
    wire [TRAIN-1:0] train_read_w [0:1];
    assign train_ex_w = train_read_w[0];
    assign unused_train_mem_w = train_read_w[1];
    genvar read_port;
    genvar word;
    generate
        for (read_port = 0; read_port < READS;
            read_port = read_port+1) begin : g_training_read
            wire [SID-1:0] sid_w = read_port == 0 ? ex_sid_i : mem_sid_i;
            wire [4:0] addr_w = {{(5-GID){1'b0}}, sid_w[SID-1:1]};
            wire [2*TRAIN-1:0] data_w;
            wire [2*TRAIN-1:0] write_data_w = {train_write_w[1], train_write_w[0]};
            for (word = 0; word < (2*TRAIN+31)/32; word = word+1) begin : g_word
                localparam WIDTH = 2*TRAIN-32*word < 32 ? 2*TRAIN-32*word : 32;
                wire [31:0] unused_word_data_w;
                edrv32_ram_cpu2_rf u_ram (
                    .clk_i(clk_i),
                    .wr_en_i(write_regions_w[16+7*read_port+word]),
                    .wr_addr_i(write_addr_w),
                    .wr_data_i({{(32-WIDTH){1'b0}},
                        write_data_w[32*word +: WIDTH]}),
                    .rd_addr_i(addr_w),
                    .rd_data_o(unused_word_data_w)
                );
                assign data_w[32*word +: WIDTH] = unused_word_data_w[WIDTH-1:0];
            end
            wire [TRAIN-1:0] train_selected_w;
            wire [104:0] train_selected_a_w = data_w[0 +: TRAIN];
            wire [104:0] train_selected_b_w = data_w[TRAIN +: TRAIN];
            wire [15:0] train_selected_select_w;
            assign train_selected_select_w[1] = sid_w[0];
            wire [7:0] train_selected_copy1_q_w;
            wire unused_train_selected_copy1_w = ^(train_selected_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_train_selected_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{train_selected_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{train_selected_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(train_selected_copy1_q_w)
            );
            assign train_selected_select_w[2 +: 2] = train_selected_copy1_q_w[1:0];
            wire [7:0] train_selected_copy2_q_w;
            wire unused_train_selected_copy2_w = ^(train_selected_copy2_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_train_selected_copy2 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{train_selected_select_w[2]}}}),
                .data1_i({{6{1'b0}}, {2{train_selected_select_w[2]}}}),
                .select_i(1'b0),
                .data_o(train_selected_copy2_q_w)
            );
            assign train_selected_select_w[4 +: 2] = train_selected_copy2_q_w[1:0];
            wire [7:0] train_selected_copy3_q_w;
            wire unused_train_selected_copy3_w = ^(train_selected_copy3_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_train_selected_copy3 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{train_selected_select_w[3]}}}),
                .data1_i({{6{1'b0}}, {2{train_selected_select_w[3]}}}),
                .select_i(1'b0),
                .data_o(train_selected_copy3_q_w)
            );
            assign train_selected_select_w[6 +: 2] = train_selected_copy3_q_w[1:0];
            wire [7:0] train_selected_copy4_q_w;
            wire unused_train_selected_copy4_w = ^(train_selected_copy4_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_train_selected_copy4 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{train_selected_select_w[4]}}}),
                .data1_i({{6{1'b0}}, {2{train_selected_select_w[4]}}}),
                .select_i(1'b0),
                .data_o(train_selected_copy4_q_w)
            );
            assign train_selected_select_w[8 +: 2] = train_selected_copy4_q_w[1:0];
            wire [7:0] train_selected_copy5_q_w;
            wire unused_train_selected_copy5_w = ^(train_selected_copy5_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_train_selected_copy5 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{train_selected_select_w[5]}}}),
                .data1_i({{6{1'b0}}, {2{train_selected_select_w[5]}}}),
                .select_i(1'b0),
                .data_o(train_selected_copy5_q_w)
            );
            assign train_selected_select_w[10 +: 2] = train_selected_copy5_q_w[1:0];
            wire [7:0] train_selected_copy6_q_w;
            wire unused_train_selected_copy6_w = ^(train_selected_copy6_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_train_selected_copy6 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{train_selected_select_w[6]}}}),
                .data1_i({{6{1'b0}}, {2{train_selected_select_w[6]}}}),
                .select_i(1'b0),
                .data_o(train_selected_copy6_q_w)
            );
            assign train_selected_select_w[12 +: 2] = train_selected_copy6_q_w[1:0];
            wire [7:0] train_selected_copy7_q_w;
            wire unused_train_selected_copy7_w = ^(train_selected_copy7_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_train_selected_copy7 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{train_selected_select_w[7]}}}),
                .data1_i({{6{1'b0}}, {2{train_selected_select_w[7]}}}),
                .select_i(1'b0),
                .data_o(train_selected_copy7_q_w)
            );
            assign train_selected_select_w[14 +: 2] = train_selected_copy7_q_w[1:0];
            wire [7:0] train_selected0_q_w;
            wire unused_train_selected0_w = ^(train_selected0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[7:0]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[7:0]}),
                .select_i(train_selected_select_w[8]),
                .data_o(train_selected0_q_w)
            );
            assign train_selected_w[7:0] = train_selected0_q_w[7:0];
            wire [7:0] train_selected8_q_w;
            wire unused_train_selected8_w = ^(train_selected8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[15:8]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[15:8]}),
                .select_i(train_selected_select_w[8]),
                .data_o(train_selected8_q_w)
            );
            assign train_selected_w[15:8] = train_selected8_q_w[7:0];
            wire [7:0] train_selected16_q_w;
            wire unused_train_selected16_w = ^(train_selected16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[23:16]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[23:16]}),
                .select_i(train_selected_select_w[9]),
                .data_o(train_selected16_q_w)
            );
            assign train_selected_w[23:16] = train_selected16_q_w[7:0];
            wire [7:0] train_selected24_q_w;
            wire unused_train_selected24_w = ^(train_selected24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[31:24]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[31:24]}),
                .select_i(train_selected_select_w[9]),
                .data_o(train_selected24_q_w)
            );
            assign train_selected_w[31:24] = train_selected24_q_w[7:0];
            wire [7:0] train_selected32_q_w;
            wire unused_train_selected32_w = ^(train_selected32_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected32 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[39:32]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[39:32]}),
                .select_i(train_selected_select_w[10]),
                .data_o(train_selected32_q_w)
            );
            assign train_selected_w[39:32] = train_selected32_q_w[7:0];
            wire [7:0] train_selected40_q_w;
            wire unused_train_selected40_w = ^(train_selected40_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected40 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[47:40]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[47:40]}),
                .select_i(train_selected_select_w[10]),
                .data_o(train_selected40_q_w)
            );
            assign train_selected_w[47:40] = train_selected40_q_w[7:0];
            wire [7:0] train_selected48_q_w;
            wire unused_train_selected48_w = ^(train_selected48_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected48 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[55:48]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[55:48]}),
                .select_i(train_selected_select_w[11]),
                .data_o(train_selected48_q_w)
            );
            assign train_selected_w[55:48] = train_selected48_q_w[7:0];
            wire [7:0] train_selected56_q_w;
            wire unused_train_selected56_w = ^(train_selected56_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected56 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[63:56]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[63:56]}),
                .select_i(train_selected_select_w[11]),
                .data_o(train_selected56_q_w)
            );
            assign train_selected_w[63:56] = train_selected56_q_w[7:0];
            wire [7:0] train_selected64_q_w;
            wire unused_train_selected64_w = ^(train_selected64_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected64 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[71:64]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[71:64]}),
                .select_i(train_selected_select_w[12]),
                .data_o(train_selected64_q_w)
            );
            assign train_selected_w[71:64] = train_selected64_q_w[7:0];
            wire [7:0] train_selected72_q_w;
            wire unused_train_selected72_w = ^(train_selected72_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected72 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[79:72]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[79:72]}),
                .select_i(train_selected_select_w[12]),
                .data_o(train_selected72_q_w)
            );
            assign train_selected_w[79:72] = train_selected72_q_w[7:0];
            wire [7:0] train_selected80_q_w;
            wire unused_train_selected80_w = ^(train_selected80_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected80 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[87:80]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[87:80]}),
                .select_i(train_selected_select_w[13]),
                .data_o(train_selected80_q_w)
            );
            assign train_selected_w[87:80] = train_selected80_q_w[7:0];
            wire [7:0] train_selected88_q_w;
            wire unused_train_selected88_w = ^(train_selected88_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected88 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[95:88]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[95:88]}),
                .select_i(train_selected_select_w[13]),
                .data_o(train_selected88_q_w)
            );
            assign train_selected_w[95:88] = train_selected88_q_w[7:0];
            wire [7:0] train_selected96_q_w;
            wire unused_train_selected96_w = ^(train_selected96_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected96 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, train_selected_a_w[103:96]}),
                .data1_i({{0{1'b0}}, train_selected_b_w[103:96]}),
                .select_i(train_selected_select_w[14]),
                .data_o(train_selected96_q_w)
            );
            assign train_selected_w[103:96] = train_selected96_q_w[7:0];
            wire [7:0] train_selected104_q_w;
            wire unused_train_selected104_w = ^(train_selected104_q_w >> 1);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_train_selected104 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{7{1'b0}}, train_selected_a_w[104:104]}),
                .data1_i({{7{1'b0}}, train_selected_b_w[104:104]}),
                .select_i(train_selected_select_w[14]),
                .data_o(train_selected104_q_w)
            );
            assign train_selected_w[104:104] = train_selected104_q_w[0:0];
            wire unused_train_selected_select_w = ^train_selected_select_w;
            assign train_selected_select_w[0] = 1'b0;
            assign train_read_w[read_port] = train_selected_w;
        end
        if (ISSUE_WIDTH == 1) begin : g_no_mem
            wire unused_mem_sid_w = &{1'b0, mem_sid_i};
            assign train_read_w[1] = {TRAIN{1'b0}};
        end
    endgenerate
    wire [4:0] restore_addr_w = {{(5-GID){1'b0}}, restore_sid_i[SID-1:1]};
    wire unused_restore_slot_w = restore_sid_i[0];
    wire [CTRL-1:0] restore_ctrl_w;
    wire [31:0] unused_ctrl_data_w;
    edrv32_ram_cpu2_rf u_ras_top (
        .clk_i(clk_i),
        .wr_en_i(write_regions_w[16+7*READS]),
        .wr_addr_i(write_addr_w),
        .wr_data_i(write_ras_top_i),
        .rd_addr_i(restore_addr_w),
        .rd_data_o(restore_ras_top_o)
    );
    edrv32_ram_cpu2_rf u_ras_ctrl (
        .clk_i(clk_i),
        .wr_en_i(write_regions_w[16+7*READS+1]),
        .wr_addr_i(write_addr_w),
        .wr_data_i({{(32-CTRL){1'b0}}, write_ras_ptr_i, write_ras_count_i}),
        .rd_addr_i(restore_addr_w),
        .rd_data_o(unused_ctrl_data_w)
    );
    assign restore_ctrl_w = unused_ctrl_data_w[CTRL-1:0];
    assign {restore_ras_ptr_o, restore_ras_count_o} =
        restore_ctrl_w;
endmodule
