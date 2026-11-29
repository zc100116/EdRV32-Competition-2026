// File: edrv32_cpu2_fetch.v
// Spec: cpu-v2-spec 3.3, 5.2, 5.5.
// Description: Parallel cache-way LVT candidates before instruction way selection.
// Private interfaces carry frontend context and explicit credit reservation events.
// Clock domain: clk_sys.
module edrv32_cpu2_fetch #(
    parameter ISSUE_WIDTH = 2
) (
    clk_i,
    rst_n_i,
    ic_resp_valid_i,
    ic_resp_ready_o,
    word0_control_o,
    word1_control_o,
    ic_resp_bank0_way0_instr_i,
    ic_resp_bank0_way0_control_i,
    ic_resp_bank0_way1_instr_i,
    ic_resp_bank0_way1_control_i,
    ic_resp_bank1_way0_instr_i,
    ic_resp_bank1_way0_control_i,
    ic_resp_bank1_way1_instr_i,
    ic_resp_bank1_way1_control_i,
    ic_resp_bank0_way_hit_i,
    ic_resp_bank0_error_i,
    ic_resp_bank1_way_hit_i,
    ic_resp_bank1_error_i,
    context_valid_i,
    context_count_i,
    context_skip0_i,
    context_parity_i,
    context0_pc_i,
    context0_predict_taken_i,
    context0_predict_target_i,
    context0_predict_token_i,
    context0_predict_provider_i,
    context0_predict_alternate_i,
    context0_predict_index0_i,
    context0_predict_index1_i,
    context0_predict_index2_i,
    context0_predict_index3_i,
    context0_predict_tag0_i,
    context0_predict_tag1_i,
    context0_predict_tag2_i,
    context0_predict_tag3_i,
    context0_predict_base_index_i,
    context0_predict_fast_index_i,
    context1_pc_i,
    context1_predict_taken_i,
    context1_predict_target_i,
    context1_predict_token_i,
    context1_predict_provider_i,
    context1_predict_alternate_i,
    context1_predict_index0_i,
    context1_predict_index1_i,
    context1_predict_index2_i,
    context1_predict_index3_i,
    context1_predict_tag0_i,
    context1_predict_tag1_i,
    context1_predict_tag2_i,
    context1_predict_tag3_i,
    context1_predict_base_index_i,
    context1_predict_fast_index_i,
    lvt_i,
    wb0_valid_i,
    wb0_rd_i,
    wb1_valid_i,
    wb1_rd_i,
    wb0_valid_copy_i,
    wb0_rd_copy_i,
    wb1_valid_copy_i,
    wb1_rd_copy_i,
    fetch_push_valid_o,
    fetch_push_ready_i,
    fetch_push_count_o,
    fetch_push0_pc_o,
    fetch_push0_instr_o,
    fetch_push0_control_o,
    fetch_push0_error_o,
    fetch_push0_candidates_o,
    fetch_push0_predict_taken_o,
    fetch_push0_predict_target_o,
    fetch_push0_predict_token_o,
    fetch_push0_predict_provider_o,
    fetch_push0_predict_alternate_o,
    fetch_push0_predict_index0_o,
    fetch_push0_predict_index1_o,
    fetch_push0_predict_index2_o,
    fetch_push0_predict_index3_o,
    fetch_push0_predict_tag0_o,
    fetch_push0_predict_tag1_o,
    fetch_push0_predict_tag2_o,
    fetch_push0_predict_tag3_o,
    fetch_push0_predict_base_index_o,
    fetch_push0_predict_fast_index_o,
    fetch_push1_pc_o,
    fetch_push1_instr_o,
    fetch_push1_control_o,
    fetch_push1_error_o,
    fetch_push1_candidates_o,
    fetch_push1_predict_taken_o,
    fetch_push1_predict_target_o,
    fetch_push1_predict_token_o,
    fetch_push1_predict_provider_o,
    fetch_push1_predict_alternate_o,
    fetch_push1_predict_index0_o,
    fetch_push1_predict_index1_o,
    fetch_push1_predict_index2_o,
    fetch_push1_predict_index3_o,
    fetch_push1_predict_tag0_o,
    fetch_push1_predict_tag1_o,
    fetch_push1_predict_tag2_o,
    fetch_push1_predict_tag3_o,
    fetch_push1_predict_base_index_o,
    fetch_push1_predict_fast_index_o
);
    input wire clk_i;
    input wire rst_n_i;

    // Physical cache-bank results; owner and opcode queries precede both selection muxes.
    input wire ic_resp_valid_i;
    output wire ic_resp_ready_o;
    // Opcode family decode is parallel with LVT/WB candidates in each physical way.
    output wire word0_control_o;
    output wire word1_control_o;
    input wire [32-1:0] ic_resp_bank0_way0_instr_i;
    input wire [21:0] ic_resp_bank0_way0_control_i;
    input wire [32-1:0] ic_resp_bank0_way1_instr_i;
    input wire [21:0] ic_resp_bank0_way1_control_i;
    input wire [32-1:0] ic_resp_bank1_way0_instr_i;
    input wire [21:0] ic_resp_bank1_way0_control_i;
    input wire [32-1:0] ic_resp_bank1_way1_instr_i;
    input wire [21:0] ic_resp_bank1_way1_control_i;
    input wire [2-1:0] ic_resp_bank0_way_hit_i;
    input wire ic_resp_bank0_error_i;
    input wire [2-1:0] ic_resp_bank1_way_hit_i;
    input wire ic_resp_bank1_error_i;

    // Private oldest F2 context: metadata j is logical PC+j*4, parity orders the raw banks.
    // skip0 removes the lower word only in the aligned single-issue configuration.
    input wire context_valid_i;
    input wire [2-1:0] context_count_i;
    input wire context_skip0_i;
    input wire context_parity_i;
    input wire [32-1:0] context0_pc_i;
    input wire context0_predict_taken_i;
    input wire [32-1:0] context0_predict_target_i;
    input wire context0_predict_token_i;
    input wire [3-1:0] context0_predict_provider_i;
    input wire context0_predict_alternate_i;
    input wire [9-1:0] context0_predict_index0_i;
    input wire [9-1:0] context0_predict_index1_i;
    input wire [9-1:0] context0_predict_index2_i;
    input wire [9-1:0] context0_predict_index3_i;
    input wire [10-1:0] context0_predict_tag0_i;
    input wire [10-1:0] context0_predict_tag1_i;
    input wire [10-1:0] context0_predict_tag2_i;
    input wire [10-1:0] context0_predict_tag3_i;
    input wire [12-1:0] context0_predict_base_index_i;
    input wire [12-1:0] context0_predict_fast_index_i;
    input wire [32-1:0] context1_pc_i;
    input wire context1_predict_taken_i;
    input wire [32-1:0] context1_predict_target_i;
    input wire context1_predict_token_i;
    input wire [3-1:0] context1_predict_provider_i;
    input wire context1_predict_alternate_i;
    input wire [9-1:0] context1_predict_index0_i;
    input wire [9-1:0] context1_predict_index1_i;
    input wire [9-1:0] context1_predict_index2_i;
    input wire [9-1:0] context1_predict_index3_i;
    input wire [10-1:0] context1_predict_tag0_i;
    input wire [10-1:0] context1_predict_tag1_i;
    input wire [10-1:0] context1_predict_tag2_i;
    input wire [10-1:0] context1_predict_tag3_i;
    input wire [12-1:0] context1_predict_base_index_i;
    input wire [12-1:0] context1_predict_fast_index_i;
    input wire [31:1] lvt_i;
    input wire wb0_valid_i;
    input wire [5-1:0] wb0_rd_i;
    input wire wb1_valid_i;
    input wire [5-1:0] wb1_rd_i;
    input wire wb0_valid_copy_i;
    input wire [4:0] wb0_rd_copy_i;
    input wire wb1_valid_copy_i;
    input wire [4:0] wb1_rd_copy_i;
    output wire fetch_push_valid_o;
    input wire fetch_push_ready_i;
    output wire [2-1:0] fetch_push_count_o;
    output wire [32-1:0] fetch_push0_pc_o;
    output wire [32-1:0] fetch_push0_instr_o;
    output wire [21:0] fetch_push0_control_o;
    output wire fetch_push0_error_o;
    output wire [5-1:0] fetch_push0_candidates_o;
    output wire fetch_push0_predict_taken_o;
    output wire [32-1:0] fetch_push0_predict_target_o;
    output wire fetch_push0_predict_token_o;
    output wire [3-1:0] fetch_push0_predict_provider_o;
    output wire fetch_push0_predict_alternate_o;
    output wire [9-1:0] fetch_push0_predict_index0_o;
    output wire [9-1:0] fetch_push0_predict_index1_o;
    output wire [9-1:0] fetch_push0_predict_index2_o;
    output wire [9-1:0] fetch_push0_predict_index3_o;
    output wire [10-1:0] fetch_push0_predict_tag0_o;
    output wire [10-1:0] fetch_push0_predict_tag1_o;
    output wire [10-1:0] fetch_push0_predict_tag2_o;
    output wire [10-1:0] fetch_push0_predict_tag3_o;
    output wire [12-1:0] fetch_push0_predict_base_index_o;
    output wire [12-1:0] fetch_push0_predict_fast_index_o;
    output wire [32-1:0] fetch_push1_pc_o;
    output wire [32-1:0] fetch_push1_instr_o;
    output wire [21:0] fetch_push1_control_o;
    output wire fetch_push1_error_o;
    output wire [5-1:0] fetch_push1_candidates_o;
    output wire fetch_push1_predict_taken_o;
    output wire [32-1:0] fetch_push1_predict_target_o;
    output wire fetch_push1_predict_token_o;
    output wire [3-1:0] fetch_push1_predict_provider_o;
    output wire fetch_push1_predict_alternate_o;
    output wire [9-1:0] fetch_push1_predict_index0_o;
    output wire [9-1:0] fetch_push1_predict_index1_o;
    output wire [9-1:0] fetch_push1_predict_index2_o;
    output wire [9-1:0] fetch_push1_predict_index3_o;
    output wire [10-1:0] fetch_push1_predict_tag0_o;
    output wire [10-1:0] fetch_push1_predict_tag1_o;
    output wire [10-1:0] fetch_push1_predict_tag2_o;
    output wire [10-1:0] fetch_push1_predict_tag3_o;
    output wire [12-1:0] fetch_push1_predict_base_index_o;
    output wire [12-1:0] fetch_push1_predict_fast_index_o;

    wire [63:0] selected_instr_w;
    wire [9:0] selected_candidates_w;
    wire [63:0] physical_instr_w;
    wire [43:0] physical_predecode_w;
    wire [43:0] selected_predecode_w;
    wire [3:0] physical_owner_w;
    wire [1:0] physical_error_w;
    wire [1:0] physical_control_w;
    wire [1:0] selected_error_w;
    wire [1:0] selected_control_w;
    genvar bank;
    genvar way;
    wire unused_w;





    assign fetch_push_valid_o = ic_resp_valid_i && context_valid_i;
    assign ic_resp_ready_o = fetch_push_ready_i && context_valid_i;
    assign fetch_push_count_o = context_count_i;
    assign word0_control_o = selected_control_w[0];
    assign word1_control_o = selected_control_w[1];
    generate
        for (bank = 0; bank < 2; bank = bank + 1) begin : g_bank
            wire [63:0] instr_w;
            wire [1:0] hit_w;
            wire [2:0] way_regions_w;
            (* keep = "true", syn_keep = 1 *) wire [3:0] owners_w;
            wire [1:0] controls_w;
            wire [43:0] predecode_w;
            wire [43:0] checked_predecode_w;
            wire error_w;
            if (bank == 0) begin : g_bank0
                assign instr_w = {ic_resp_bank0_way1_instr_i, ic_resp_bank0_way0_instr_i};
                assign predecode_w = {ic_resp_bank0_way1_control_i,
                    ic_resp_bank0_way0_control_i};
                assign hit_w = ic_resp_bank0_way_hit_i;
                assign error_w = ic_resp_bank0_error_i;
            end else begin : g_bank1
                assign instr_w = {ic_resp_bank1_way1_instr_i, ic_resp_bank1_way0_instr_i};
                assign predecode_w = {ic_resp_bank1_way1_control_i,
                    ic_resp_bank1_way0_control_i};
                assign hit_w = ic_resp_bank1_way_hit_i;
                assign error_w = ic_resp_bank1_error_i;
            end
            wire [7:0] fetch_way_regions_q_w;
            wire unused_fetch_way_regions_w = ^(fetch_way_regions_q_w >> 3);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_fetch_way_regions (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{5{1'b0}}, {3{hit_w[1]}}}),
                .data1_i({{5{1'b0}}, {3{hit_w[1]}}}),
                .select_i(1'b0),
                .data_o(fetch_way_regions_q_w)
            );
            assign way_regions_w = fetch_way_regions_q_w[2:0];
            wire [1:0] error_regions_w;
            wire [7:0] error_regions_q_w;
            wire unused_error_regions_w = ^(error_regions_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_error_regions (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{error_w}}}),
                .data1_i({{6{1'b0}}, {2{error_w}}}),
                .select_i(1'b0),
                .data_o(error_regions_q_w)
            );
            assign error_regions_w = error_regions_q_w[1:0];
            for (way = 0; way < 2; way = way + 1) begin : g_way
                wire [31:0] word_w;
                assign word_w = instr_w[32*way +: 32];
                wire [21:0] control_w = predecode_w[22*way +: 22];
                wire failure_w = error_regions_w[way] || |context0_pc_i[1:0];
                wire [2:0] exception_kind_w = |context0_pc_i[1:0] ? 3'd4 :
                error_regions_w[way] ? 3'd5 : control_w[16:14];
                // Fill-time decode is static. Fetch address/access faults retain
                // priority and suppress source use and side effects at capture.
                assign checked_predecode_w[22*way +: 22] =
                    {control_w[21:17], exception_kind_w,
                    failure_w ? 4'd0 : control_w[13:10],
                    failure_w ? 2'd0 : control_w[9:8], control_w[7:6],
                    failure_w ? 3'd0 : control_w[5:3], control_w[2:0]};
                assign controls_w[way] = control_w[2:0] == 1 || control_w[2:0] == 2;
                if (ISSUE_WIDTH == 2) begin : g_owners
                    wire [1-1:0] region_wb0_valid_w;
                    wire [5-1:0] region_wb0_rd_w;
                    wire [1-1:0] region_wb1_valid_w;
                    wire [5-1:0] region_wb1_rd_w;
                    if (bank == 0) begin : g_wb_region0
                        assign region_wb0_valid_w = wb0_valid_i;
                        assign region_wb0_rd_w = wb0_rd_i;
                        assign region_wb1_valid_w = wb1_valid_i;
                        assign region_wb1_rd_w = wb1_rd_i;
                    end else begin : g_wb_region1
                        assign region_wb0_valid_w = wb0_valid_copy_i;
                        assign region_wb0_rd_w = wb0_rd_copy_i;
                        assign region_wb1_valid_w = wb1_valid_copy_i;
                        assign region_wb1_rd_w = wb1_rd_copy_i;
                    end
                    wire [4:0] rs1_w;
                    wire [4:0] rs2_w;
                    wire [31:0] owner_table_w = {lvt_i,1'b0};
                    wire write0_w = region_wb0_valid_w && |region_wb0_rd_w;
                    wire write1_w = region_wb1_valid_w && |region_wb1_rd_w;
                    wire wb0_source1_w;
                    wire wb0_source2_w;
                    wire wb1_source1_w;
                    wire wb1_source2_w;
                    assign rs1_w = word_w[19:15];
                    assign rs2_w = word_w[24:20];
                    wire [6:0] wb0_source1_unequal_w =
                    {1'b0, !write0_w, (region_wb0_rd_w ^ rs1_w)} + 7'h3f;
                    wire unused_wb0_source1_w = ^wb0_source1_unequal_w[5:0];
                    assign wb0_source1_w = !wb0_source1_unequal_w[6];
                    wire [6:0] wb0_source2_unequal_w =
                    {1'b0, !write0_w, (region_wb0_rd_w ^ rs2_w)} + 7'h3f;
                    wire unused_wb0_source2_w = ^wb0_source2_unequal_w[5:0];
                    assign wb0_source2_w = !wb0_source2_unequal_w[6];
                    wire [6:0] wb1_source1_unequal_w =
                    {1'b0, !write1_w, (region_wb1_rd_w ^ rs1_w)} + 7'h3f;
                    wire unused_wb1_source1_w = ^wb1_source1_unequal_w[5:0];
                    assign wb1_source1_w = !wb1_source1_unequal_w[6];
                    wire [6:0] wb1_source2_unequal_w =
                    {1'b0, !write1_w, (region_wb1_rd_w ^ rs2_w)} + 7'h3f;
                    wire unused_wb1_source2_w = ^wb1_source2_unequal_w[5:0];
                    assign wb1_source2_w = !wb1_source2_unequal_w[6];
                    // Decode WB validity from registered rd, independently of RAM
                    // output rs. The same two compares run beside the LVT lookup;
                    // one final gate applies WB1 priority, with table entry x0=0.
                    wire [15:0] lvt1_s0_w;
                    wire [15:0] lvt1_stage0_a_w = {{0{1'b0}}, {owner_table_w[30],owner_table_w[28],
                        owner_table_w[26],owner_table_w[24],owner_table_w[22],owner_table_w[20],
                        owner_table_w[18],owner_table_w[16],owner_table_w[14],owner_table_w[12],
                        owner_table_w[10],owner_table_w[8],owner_table_w[6],owner_table_w[4],
                        owner_table_w[2],owner_table_w[0]}};
                    wire [15:0] lvt1_stage0_b_w = {{0{1'b0}}, {owner_table_w[31],owner_table_w[29],
                        owner_table_w[27],owner_table_w[25],owner_table_w[23],owner_table_w[21],
                        owner_table_w[19],owner_table_w[17],owner_table_w[15],owner_table_w[13],
                        owner_table_w[11],owner_table_w[9],owner_table_w[7],owner_table_w[5],
                        owner_table_w[3],owner_table_w[1]}};
                    wire [15:0] lvt1_stage0_q_w;
                    wire unused_lvt1_stage0_w = ^(lvt1_stage0_q_w >> 16);
                    genvar lvt1_stage0_part;
                    for (lvt1_stage0_part = 0; lvt1_stage0_part < 1; lvt1_stage0_part =
                        lvt1_stage0_part+1) begin : g_lvt1_stage0
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(lvt1_stage0_a_w[16*lvt1_stage0_part +: 16]),
                            .data1_i(lvt1_stage0_b_w[16*lvt1_stage0_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(rs1_w[0]),
                            .data_o(lvt1_stage0_q_w[16*lvt1_stage0_part +: 16])
                        );
                    end
                    assign lvt1_s0_w = lvt1_stage0_q_w[15:0];
                    wire [7:0] lvt1_s1_w;
                    wire [15:0] lvt1_stage1_a_w = {{8{1'b0}}, {lvt1_s0_w[14],lvt1_s0_w[12],
                        lvt1_s0_w[10],lvt1_s0_w[8],lvt1_s0_w[6],lvt1_s0_w[4],lvt1_s0_w[2],
                        lvt1_s0_w[0]}};
                    wire [15:0] lvt1_stage1_b_w = {{8{1'b0}}, {lvt1_s0_w[15],lvt1_s0_w[13],
                        lvt1_s0_w[11],lvt1_s0_w[9],lvt1_s0_w[7],lvt1_s0_w[5],lvt1_s0_w[3],
                        lvt1_s0_w[1]}};
                    wire [15:0] lvt1_stage1_q_w;
                    wire unused_lvt1_stage1_w = ^(lvt1_stage1_q_w >> 8);
                    genvar lvt1_stage1_part;
                    for (lvt1_stage1_part = 0; lvt1_stage1_part < 1; lvt1_stage1_part =
                        lvt1_stage1_part+1) begin : g_lvt1_stage1
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(lvt1_stage1_a_w[16*lvt1_stage1_part +: 16]),
                            .data1_i(lvt1_stage1_b_w[16*lvt1_stage1_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(rs1_w[1]),
                            .data_o(lvt1_stage1_q_w[16*lvt1_stage1_part +: 16])
                        );
                    end
                    assign lvt1_s1_w = lvt1_stage1_q_w[7:0];
                    wire [3:0] lvt1_s2_w;
                    wire [15:0] lvt1_stage2_a_w = {{12{1'b0}}, {lvt1_s1_w[6],lvt1_s1_w[4],
                        lvt1_s1_w[2],lvt1_s1_w[0]}};
                    wire [15:0] lvt1_stage2_b_w = {{12{1'b0}}, {lvt1_s1_w[7],lvt1_s1_w[5],
                        lvt1_s1_w[3],lvt1_s1_w[1]}};
                    wire [15:0] lvt1_stage2_q_w;
                    wire unused_lvt1_stage2_w = ^(lvt1_stage2_q_w >> 4);
                    genvar lvt1_stage2_part;
                    for (lvt1_stage2_part = 0; lvt1_stage2_part < 1; lvt1_stage2_part =
                        lvt1_stage2_part+1) begin : g_lvt1_stage2
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(lvt1_stage2_a_w[16*lvt1_stage2_part +: 16]),
                            .data1_i(lvt1_stage2_b_w[16*lvt1_stage2_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(rs1_w[2]),
                            .data_o(lvt1_stage2_q_w[16*lvt1_stage2_part +: 16])
                        );
                    end
                    assign lvt1_s2_w = lvt1_stage2_q_w[3:0];
                    wire [1:0] lvt1_s3_w;
                    wire [15:0] lvt1_stage3_a_w = {{14{1'b0}}, {lvt1_s2_w[2],lvt1_s2_w[0]}};
                    wire [15:0] lvt1_stage3_b_w = {{14{1'b0}}, {lvt1_s2_w[3],lvt1_s2_w[1]}};
                    wire [15:0] lvt1_stage3_q_w;
                    wire unused_lvt1_stage3_w = ^(lvt1_stage3_q_w >> 2);
                    genvar lvt1_stage3_part;
                    for (lvt1_stage3_part = 0; lvt1_stage3_part < 1; lvt1_stage3_part =
                        lvt1_stage3_part+1) begin : g_lvt1_stage3
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(lvt1_stage3_a_w[16*lvt1_stage3_part +: 16]),
                            .data1_i(lvt1_stage3_b_w[16*lvt1_stage3_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(rs1_w[3]),
                            .data_o(lvt1_stage3_q_w[16*lvt1_stage3_part +: 16])
                        );
                    end
                    assign lvt1_s3_w = lvt1_stage3_q_w[1:0];
                    wire [0:0] lvt1_s4_w;
                    wire [15:0] lvt1_stage4_a_w = {{15{1'b0}}, {lvt1_s3_w[0]}};
                    wire [15:0] lvt1_stage4_b_w = {{15{1'b0}}, {lvt1_s3_w[1]}};
                    wire [15:0] lvt1_stage4_q_w;
                    wire unused_lvt1_stage4_w = ^(lvt1_stage4_q_w >> 1);
                    genvar lvt1_stage4_part;
                    for (lvt1_stage4_part = 0; lvt1_stage4_part < 1; lvt1_stage4_part =
                        lvt1_stage4_part+1) begin : g_lvt1_stage4
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(lvt1_stage4_a_w[16*lvt1_stage4_part +: 16]),
                            .data1_i(lvt1_stage4_b_w[16*lvt1_stage4_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(rs1_w[4]),
                            .data_o(lvt1_stage4_q_w[16*lvt1_stage4_part +: 16])
                        );
                    end
                    assign lvt1_s4_w = lvt1_stage4_q_w[0:0];
                    wire owner1_after0_w;
                    wire [15:0] owner1_wb0_a_w = {{15{1'b0}}, lvt1_s4_w[0]};
                    wire [15:0] owner1_wb0_b_w = {{15{1'b0}}, 1'b0};
                    wire [15:0] owner1_wb0_q_w;
                    wire unused_owner1_wb0_w = ^(owner1_wb0_q_w >> 1);
                    genvar owner1_wb0_part;
                    for (owner1_wb0_part = 0; owner1_wb0_part < 1; owner1_wb0_part =
                        owner1_wb0_part+1) begin : g_owner1_wb0
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(owner1_wb0_a_w[16*owner1_wb0_part +: 16]),
                            .data1_i(owner1_wb0_b_w[16*owner1_wb0_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(wb0_source1_w),
                            .data_o(owner1_wb0_q_w[16*owner1_wb0_part +: 16])
                        );
                    end
                    assign owner1_after0_w = owner1_wb0_q_w[0:0];
                    wire [15:0] owner1_wb1_a_w = {{15{1'b0}}, owner1_after0_w};
                    wire [15:0] owner1_wb1_b_w = {{15{1'b0}}, 1'b1};
                    wire [15:0] owner1_wb1_q_w;
                    wire unused_owner1_wb1_w = ^(owner1_wb1_q_w >> 1);
                    genvar owner1_wb1_part;
                    for (owner1_wb1_part = 0; owner1_wb1_part < 1; owner1_wb1_part =
                        owner1_wb1_part+1) begin : g_owner1_wb1
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(owner1_wb1_a_w[16*owner1_wb1_part +: 16]),
                            .data1_i(owner1_wb1_b_w[16*owner1_wb1_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(wb1_source1_w),
                            .data_o(owner1_wb1_q_w[16*owner1_wb1_part +: 16])
                        );
                    end
                    assign owners_w[2*way] = owner1_wb1_q_w[0:0];

                    wire [15:0] lvt2_s0_w;
                    wire [15:0] lvt2_stage0_a_w = {{0{1'b0}}, {owner_table_w[30],owner_table_w[28],
                        owner_table_w[26],owner_table_w[24],owner_table_w[22],owner_table_w[20],
                        owner_table_w[18],owner_table_w[16],owner_table_w[14],owner_table_w[12],
                        owner_table_w[10],owner_table_w[8],owner_table_w[6],owner_table_w[4],
                        owner_table_w[2],owner_table_w[0]}};
                    wire [15:0] lvt2_stage0_b_w = {{0{1'b0}}, {owner_table_w[31],owner_table_w[29],
                        owner_table_w[27],owner_table_w[25],owner_table_w[23],owner_table_w[21],
                        owner_table_w[19],owner_table_w[17],owner_table_w[15],owner_table_w[13],
                        owner_table_w[11],owner_table_w[9],owner_table_w[7],owner_table_w[5],
                        owner_table_w[3],owner_table_w[1]}};
                    wire [15:0] lvt2_stage0_q_w;
                    wire unused_lvt2_stage0_w = ^(lvt2_stage0_q_w >> 16);
                    genvar lvt2_stage0_part;
                    for (lvt2_stage0_part = 0; lvt2_stage0_part < 1; lvt2_stage0_part =
                        lvt2_stage0_part+1) begin : g_lvt2_stage0
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(lvt2_stage0_a_w[16*lvt2_stage0_part +: 16]),
                            .data1_i(lvt2_stage0_b_w[16*lvt2_stage0_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(rs2_w[0]),
                            .data_o(lvt2_stage0_q_w[16*lvt2_stage0_part +: 16])
                        );
                    end
                    assign lvt2_s0_w = lvt2_stage0_q_w[15:0];
                    wire [7:0] lvt2_s1_w;
                    wire [15:0] lvt2_stage1_a_w = {{8{1'b0}}, {lvt2_s0_w[14],lvt2_s0_w[12],
                        lvt2_s0_w[10],lvt2_s0_w[8],lvt2_s0_w[6],lvt2_s0_w[4],lvt2_s0_w[2],
                        lvt2_s0_w[0]}};
                    wire [15:0] lvt2_stage1_b_w = {{8{1'b0}}, {lvt2_s0_w[15],lvt2_s0_w[13],
                        lvt2_s0_w[11],lvt2_s0_w[9],lvt2_s0_w[7],lvt2_s0_w[5],lvt2_s0_w[3],
                        lvt2_s0_w[1]}};
                    wire [15:0] lvt2_stage1_q_w;
                    wire unused_lvt2_stage1_w = ^(lvt2_stage1_q_w >> 8);
                    genvar lvt2_stage1_part;
                    for (lvt2_stage1_part = 0; lvt2_stage1_part < 1; lvt2_stage1_part =
                        lvt2_stage1_part+1) begin : g_lvt2_stage1
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(lvt2_stage1_a_w[16*lvt2_stage1_part +: 16]),
                            .data1_i(lvt2_stage1_b_w[16*lvt2_stage1_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(rs2_w[1]),
                            .data_o(lvt2_stage1_q_w[16*lvt2_stage1_part +: 16])
                        );
                    end
                    assign lvt2_s1_w = lvt2_stage1_q_w[7:0];
                    wire [3:0] lvt2_s2_w;
                    wire [15:0] lvt2_stage2_a_w = {{12{1'b0}}, {lvt2_s1_w[6],lvt2_s1_w[4],
                        lvt2_s1_w[2],lvt2_s1_w[0]}};
                    wire [15:0] lvt2_stage2_b_w = {{12{1'b0}}, {lvt2_s1_w[7],lvt2_s1_w[5],
                        lvt2_s1_w[3],lvt2_s1_w[1]}};
                    wire [15:0] lvt2_stage2_q_w;
                    wire unused_lvt2_stage2_w = ^(lvt2_stage2_q_w >> 4);
                    genvar lvt2_stage2_part;
                    for (lvt2_stage2_part = 0; lvt2_stage2_part < 1; lvt2_stage2_part =
                        lvt2_stage2_part+1) begin : g_lvt2_stage2
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(lvt2_stage2_a_w[16*lvt2_stage2_part +: 16]),
                            .data1_i(lvt2_stage2_b_w[16*lvt2_stage2_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(rs2_w[2]),
                            .data_o(lvt2_stage2_q_w[16*lvt2_stage2_part +: 16])
                        );
                    end
                    assign lvt2_s2_w = lvt2_stage2_q_w[3:0];
                    wire [1:0] lvt2_s3_w;
                    wire [15:0] lvt2_stage3_a_w = {{14{1'b0}}, {lvt2_s2_w[2],lvt2_s2_w[0]}};
                    wire [15:0] lvt2_stage3_b_w = {{14{1'b0}}, {lvt2_s2_w[3],lvt2_s2_w[1]}};
                    wire [15:0] lvt2_stage3_q_w;
                    wire unused_lvt2_stage3_w = ^(lvt2_stage3_q_w >> 2);
                    genvar lvt2_stage3_part;
                    for (lvt2_stage3_part = 0; lvt2_stage3_part < 1; lvt2_stage3_part =
                        lvt2_stage3_part+1) begin : g_lvt2_stage3
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(lvt2_stage3_a_w[16*lvt2_stage3_part +: 16]),
                            .data1_i(lvt2_stage3_b_w[16*lvt2_stage3_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(rs2_w[3]),
                            .data_o(lvt2_stage3_q_w[16*lvt2_stage3_part +: 16])
                        );
                    end
                    assign lvt2_s3_w = lvt2_stage3_q_w[1:0];
                    wire [0:0] lvt2_s4_w;
                    wire [15:0] lvt2_stage4_a_w = {{15{1'b0}}, {lvt2_s3_w[0]}};
                    wire [15:0] lvt2_stage4_b_w = {{15{1'b0}}, {lvt2_s3_w[1]}};
                    wire [15:0] lvt2_stage4_q_w;
                    wire unused_lvt2_stage4_w = ^(lvt2_stage4_q_w >> 1);
                    genvar lvt2_stage4_part;
                    for (lvt2_stage4_part = 0; lvt2_stage4_part < 1; lvt2_stage4_part =
                        lvt2_stage4_part+1) begin : g_lvt2_stage4
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(lvt2_stage4_a_w[16*lvt2_stage4_part +: 16]),
                            .data1_i(lvt2_stage4_b_w[16*lvt2_stage4_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(rs2_w[4]),
                            .data_o(lvt2_stage4_q_w[16*lvt2_stage4_part +: 16])
                        );
                    end
                    assign lvt2_s4_w = lvt2_stage4_q_w[0:0];
                    wire owner2_after0_w;
                    wire [15:0] owner2_wb0_a_w = {{15{1'b0}}, lvt2_s4_w[0]};
                    wire [15:0] owner2_wb0_b_w = {{15{1'b0}}, 1'b0};
                    wire [15:0] owner2_wb0_q_w;
                    wire unused_owner2_wb0_w = ^(owner2_wb0_q_w >> 1);
                    genvar owner2_wb0_part;
                    for (owner2_wb0_part = 0; owner2_wb0_part < 1; owner2_wb0_part =
                        owner2_wb0_part+1) begin : g_owner2_wb0
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(owner2_wb0_a_w[16*owner2_wb0_part +: 16]),
                            .data1_i(owner2_wb0_b_w[16*owner2_wb0_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(wb0_source2_w),
                            .data_o(owner2_wb0_q_w[16*owner2_wb0_part +: 16])
                        );
                    end
                    assign owner2_after0_w = owner2_wb0_q_w[0:0];
                    wire [15:0] owner2_wb1_a_w = {{15{1'b0}}, owner2_after0_w};
                    wire [15:0] owner2_wb1_b_w = {{15{1'b0}}, 1'b1};
                    wire [15:0] owner2_wb1_q_w;
                    wire unused_owner2_wb1_w = ^(owner2_wb1_q_w >> 1);
                    genvar owner2_wb1_part;
                    for (owner2_wb1_part = 0; owner2_wb1_part < 1; owner2_wb1_part =
                        owner2_wb1_part+1) begin : g_owner2_wb1
                        (* keep = "true", keep_hierarchy =
                            "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                            .clk_i(clk_i),
                            .rst_n_i(rst_n_i),
                            .data0_i(owner2_wb1_a_w[16*owner2_wb1_part +: 16]),
                            .data1_i(owner2_wb1_b_w[16*owner2_wb1_part +: 16]),
                            .live_i(1'b1),
                            .known_way1_i(1'b0),
                            .late_way1_i(wb1_source2_w),
                            .data_o(owner2_wb1_q_w[16*owner2_wb1_part +: 16])
                        );
                    end
                    assign owners_w[2*way+1] = owner2_wb1_q_w[0:0];

                end else begin : g_no_owners
                    assign owners_w[2*way +: 2] = 2'd0;
                end
                wire unused_word_w;
                assign unused_word_w = ^word_w;
            end
            wire [31:0] physical_instr_a_w = {{0{1'b0}}, instr_w[31:0]};
            wire [31:0] physical_instr_b_w = {{0{1'b0}}, instr_w[63:32]};
            wire [31:0] physical_instr_q_w;
            wire unused_physical_instr_w = ^(physical_instr_q_w >> 32);
            genvar physical_instr_part;
            for (physical_instr_part = 0; physical_instr_part < 2; physical_instr_part =
                physical_instr_part+1) begin : g_physical_instr
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(physical_instr_a_w[16*physical_instr_part +: 16]),
                    .data1_i(physical_instr_b_w[16*physical_instr_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(way_regions_w[0]),
                    .data_o(physical_instr_q_w[16*physical_instr_part +: 16])
                );
            end
            assign physical_instr_w[32*bank +: 32] = physical_instr_q_w[31:0];

            wire [15:0] physical_owner_a_w = {{14{1'b0}}, owners_w[1:0]};
            wire [15:0] physical_owner_b_w = {{14{1'b0}}, owners_w[3:2]};
            wire [15:0] physical_owner_q_w;
            wire unused_physical_owner_w = ^(physical_owner_q_w >> 2);
            genvar physical_owner_part;
            for (physical_owner_part = 0; physical_owner_part < 1; physical_owner_part =
                physical_owner_part+1) begin : g_physical_owner
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(physical_owner_a_w[16*physical_owner_part +: 16]),
                    .data1_i(physical_owner_b_w[16*physical_owner_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(way_regions_w[0]),
                    .data_o(physical_owner_q_w[16*physical_owner_part +: 16])
                );
            end
            assign physical_owner_w[2*bank +: 2] = physical_owner_q_w[1:0];

            wire [31:0] physical_control_a_w = {{10{1'b0}}, checked_predecode_w[21:0]};
            wire [31:0] physical_control_b_w = {{10{1'b0}}, checked_predecode_w[43:22]};
            wire [31:0] physical_control_q_w;
            wire unused_physical_control_w = ^(physical_control_q_w >> 22);
            genvar physical_control_part;
            for (physical_control_part = 0; physical_control_part < 2; physical_control_part =
                physical_control_part+1) begin : g_physical_control
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(physical_control_a_w[16*physical_control_part +: 16]),
                    .data1_i(physical_control_b_w[16*physical_control_part +: 16]),
                    .live_i(1'b1),
                    .known_way1_i(1'b0),
                    .late_way1_i(way_regions_w[0]),
                    .data_o(physical_control_q_w[16*physical_control_part +: 16])
                );
            end
            assign physical_predecode_w[22*bank +: 22] = physical_control_q_w[21:0];

            assign physical_error_w[bank] = error_regions_w[1];
            wire [7:0] physical_control_bit_q_w;
            wire unused_physical_control_bit_w = ^(physical_control_bit_q_w >> 1);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_physical_control_bit (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{7{1'b0}}, controls_w[0]}),
                .data1_i({{7{1'b0}}, controls_w[1]}),
                .select_i(way_regions_w[1]),
                .data_o(physical_control_bit_q_w)
            );
            assign physical_control_w[bank] = physical_control_bit_q_w[0:0];

            wire unused_hit_w;
            assign unused_hit_w = ^{hit_w[0],way_regions_w[2]};
        end
    endgenerate
    // Parity only selects already decoded physical-bank results.
    generate
        wire [31:0] order_instr0_a_w = {{0{1'b0}}, physical_instr_w[0 +: 32]};
        wire [31:0] order_instr0_b_w = {{0{1'b0}}, physical_instr_w[32 +: 32]};
        wire [31:0] order_instr0_q_w;
        wire unused_order_instr0_w = ^(order_instr0_q_w >> 32);
        genvar order_instr0_part;
        for (order_instr0_part = 0; order_instr0_part < 2; order_instr0_part =
            order_instr0_part+1) begin : g_order_instr0
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(order_instr0_a_w[16*order_instr0_part +: 16]),
                .data1_i(order_instr0_b_w[16*order_instr0_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(context_parity_i),
                .data_o(order_instr0_q_w[16*order_instr0_part +: 16])
            );
        end
        assign selected_instr_w[0 +: 32] = order_instr0_q_w[31:0];
    endgenerate

    generate
        wire [31:0] order_instr1_a_w = {{0{1'b0}}, physical_instr_w[32 +: 32]};
        wire [31:0] order_instr1_b_w = {{0{1'b0}}, physical_instr_w[0 +: 32]};
        wire [31:0] order_instr1_q_w;
        wire unused_order_instr1_w = ^(order_instr1_q_w >> 32);
        genvar order_instr1_part;
        for (order_instr1_part = 0; order_instr1_part < 2; order_instr1_part =
            order_instr1_part+1) begin : g_order_instr1
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(order_instr1_a_w[16*order_instr1_part +: 16]),
                .data1_i(order_instr1_b_w[16*order_instr1_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(context_parity_i),
                .data_o(order_instr1_q_w[16*order_instr1_part +: 16])
            );
        end
        assign selected_instr_w[32 +: 32] = order_instr1_q_w[31:0];
    endgenerate

    generate
        wire [31:0] order_control0_a_w = {{10{1'b0}}, physical_predecode_w[0 +: 22]};
        wire [31:0] order_control0_b_w = {{10{1'b0}}, physical_predecode_w[22 +: 22]};
        wire [31:0] order_control0_q_w;
        wire unused_order_control0_w = ^(order_control0_q_w >> 22);
        genvar order_control0_part;
        for (order_control0_part = 0; order_control0_part < 2; order_control0_part =
            order_control0_part+1) begin : g_order_control0
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(order_control0_a_w[16*order_control0_part +: 16]),
                .data1_i(order_control0_b_w[16*order_control0_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(context_parity_i),
                .data_o(order_control0_q_w[16*order_control0_part +: 16])
            );
        end
        assign selected_predecode_w[0 +: 22] = order_control0_q_w[21:0];
        wire [31:0] order_control1_a_w = {{10{1'b0}}, physical_predecode_w[22 +: 22]};
        wire [31:0] order_control1_b_w = {{10{1'b0}}, physical_predecode_w[0 +: 22]};
        wire [31:0] order_control1_q_w;
        wire unused_order_control1_w = ^(order_control1_q_w >> 22);
        genvar order_control1_part;
        for (order_control1_part = 0; order_control1_part < 2; order_control1_part =
            order_control1_part+1) begin : g_order_control1
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(order_control1_a_w[16*order_control1_part +: 16]),
                .data1_i(order_control1_b_w[16*order_control1_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(context_parity_i),
                .data_o(order_control1_q_w[16*order_control1_part +: 16])
            );
        end
        assign selected_predecode_w[22 +: 22] = order_control1_q_w[21:0];
    endgenerate

    assign selected_error_w = context_parity_i ?
    {physical_error_w[0], physical_error_w[1]} : physical_error_w;
    generate
        wire [15:0] control_order_a_w = {{14{1'b0}}, physical_control_w};
        wire [15:0] control_order_b_w = {{14{1'b0}}, {physical_control_w[0],physical_control_w[1]}};
        wire [15:0] control_order_q_w;
        wire unused_control_order_w = ^(control_order_q_w >> 2);
        genvar control_order_part;
        for (control_order_part = 0; control_order_part < 1; control_order_part =
            control_order_part+1) begin : g_control_order
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(control_order_a_w[16*control_order_part +: 16]),
                .data1_i(control_order_b_w[16*control_order_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(context_parity_i),
                .data_o(control_order_q_w[16*control_order_part +: 16])
            );
        end
        assign selected_control_w = control_order_q_w[1:0];
    endgenerate

    assign selected_candidates_w[4:0] = ISSUE_WIDTH == 2 ?
        {context_parity_i, physical_owner_w} : 5'd0;
    assign selected_candidates_w[9:5] = ISSUE_WIDTH == 2 ?
        {!context_parity_i, physical_owner_w} : 5'd0;
    assign fetch_push0_pc_o = context_skip0_i ? context1_pc_i : context0_pc_i;
    generate
        wire [31:0] skip_instr_a_w = {{0{1'b0}}, selected_instr_w[31:0]};
        wire [31:0] skip_instr_b_w = {{0{1'b0}}, selected_instr_w[63:32]};
        wire [31:0] skip_instr_q_w;
        wire unused_skip_instr_w = ^(skip_instr_q_w >> 32);
        genvar skip_instr_part;
        for (skip_instr_part = 0; skip_instr_part < 2; skip_instr_part =
            skip_instr_part+1) begin : g_skip_instr
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(skip_instr_a_w[16*skip_instr_part +: 16]),
                .data1_i(skip_instr_b_w[16*skip_instr_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(context_skip0_i),
                .data_o(skip_instr_q_w[16*skip_instr_part +: 16])
            );
        end
        assign fetch_push0_instr_o = skip_instr_q_w[31:0];
    endgenerate

    generate
        wire [31:0] skip_control_a_w = {{10{1'b0}}, selected_predecode_w[21:0]};
        wire [31:0] skip_control_b_w = {{10{1'b0}}, selected_predecode_w[43:22]};
        wire [31:0] skip_control_q_w;
        wire unused_skip_control_w = ^(skip_control_q_w >> 22);
        genvar skip_control_part;
        for (skip_control_part = 0; skip_control_part < 2; skip_control_part =
            skip_control_part+1) begin : g_skip_control
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(skip_control_a_w[16*skip_control_part +: 16]),
                .data1_i(skip_control_b_w[16*skip_control_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(context_skip0_i),
                .data_o(skip_control_q_w[16*skip_control_part +: 16])
            );
        end
        assign fetch_push0_control_o = skip_control_q_w[21:0];
    endgenerate

    assign fetch_push1_control_o = selected_predecode_w[43:22];
    assign fetch_push0_error_o = context_skip0_i ? selected_error_w[1] : selected_error_w[0];
    assign fetch_push0_candidates_o = context_skip0_i ? selected_candidates_w[5 +: 5] :
        selected_candidates_w[0 +: 5];
    generate
        wire [7:0] skip_taken_q_w;
        wire unused_skip_taken_w = ^(skip_taken_q_w >> 1);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_skip_taken (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{7{1'b0}}, context0_predict_taken_i}),
            .data1_i({{7{1'b0}}, context1_predict_taken_i}),
            .select_i(context_skip0_i),
            .data_o(skip_taken_q_w)
        );
        assign fetch_push0_predict_taken_o = skip_taken_q_w[0:0];
    endgenerate

    generate
        wire [31:0] skip_target_a_w = {{0{1'b0}}, context0_predict_target_i};
        wire [31:0] skip_target_b_w = {{0{1'b0}}, context1_predict_target_i};
        wire [31:0] skip_target_q_w;
        wire unused_skip_target_w = ^(skip_target_q_w >> 32);
        genvar skip_target_part;
        for (skip_target_part = 0; skip_target_part < 2; skip_target_part =
            skip_target_part+1) begin : g_skip_target
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(skip_target_a_w[16*skip_target_part +: 16]),
                .data1_i(skip_target_b_w[16*skip_target_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(context_skip0_i),
                .data_o(skip_target_q_w[16*skip_target_part +: 16])
            );
        end
        assign fetch_push0_predict_target_o = skip_target_q_w[31:0];
    endgenerate

    assign fetch_push0_predict_token_o = context_skip0_i ? context1_predict_token_i :
        context0_predict_token_i;
    assign fetch_push0_predict_provider_o = context_skip0_i ? context1_predict_provider_i :
        context0_predict_provider_i;
    assign fetch_push0_predict_alternate_o = context_skip0_i ? context1_predict_alternate_i :
        context0_predict_alternate_i;
    assign fetch_push0_predict_index0_o = context_skip0_i ? context1_predict_index0_i :
        context0_predict_index0_i;
    assign fetch_push0_predict_index1_o = context_skip0_i ? context1_predict_index1_i :
        context0_predict_index1_i;
    assign fetch_push0_predict_index2_o = context_skip0_i ? context1_predict_index2_i :
        context0_predict_index2_i;
    assign fetch_push0_predict_index3_o = context_skip0_i ? context1_predict_index3_i :
        context0_predict_index3_i;
    assign fetch_push0_predict_tag0_o = context_skip0_i ? context1_predict_tag0_i :
        context0_predict_tag0_i;
    assign fetch_push0_predict_tag1_o = context_skip0_i ? context1_predict_tag1_i :
        context0_predict_tag1_i;
    assign fetch_push0_predict_tag2_o = context_skip0_i ? context1_predict_tag2_i :
        context0_predict_tag2_i;
    assign fetch_push0_predict_tag3_o = context_skip0_i ? context1_predict_tag3_i :
        context0_predict_tag3_i;
    assign fetch_push0_predict_base_index_o = context_skip0_i ? context1_predict_base_index_i :
        context0_predict_base_index_i;
    assign fetch_push0_predict_fast_index_o = context_skip0_i ? context1_predict_fast_index_i :
        context0_predict_fast_index_i;
    assign fetch_push1_pc_o = context1_pc_i;
    assign fetch_push1_instr_o = selected_instr_w[32 +: 32];
    assign fetch_push1_error_o = selected_error_w[1];
    assign fetch_push1_candidates_o = selected_candidates_w[5 +: 5];
    assign fetch_push1_predict_taken_o = context1_predict_taken_i;
    assign fetch_push1_predict_target_o = context1_predict_target_i;
    assign fetch_push1_predict_token_o = context1_predict_token_i;
    assign fetch_push1_predict_provider_o = context1_predict_provider_i;
    assign fetch_push1_predict_alternate_o = context1_predict_alternate_i;
    assign fetch_push1_predict_index0_o = context1_predict_index0_i;
    assign fetch_push1_predict_index1_o = context1_predict_index1_i;
    assign fetch_push1_predict_index2_o = context1_predict_index2_i;
    assign fetch_push1_predict_index3_o = context1_predict_index3_i;
    assign fetch_push1_predict_tag0_o = context1_predict_tag0_i;
    assign fetch_push1_predict_tag1_o = context1_predict_tag1_i;
    assign fetch_push1_predict_tag2_o = context1_predict_tag2_i;
    assign fetch_push1_predict_tag3_o = context1_predict_tag3_i;
    assign fetch_push1_predict_base_index_o = context1_predict_base_index_i;
    assign fetch_push1_predict_fast_index_o = context1_predict_fast_index_i;
    assign unused_w = ^{clk_i, rst_n_i, lvt_i, wb0_valid_i, wb0_rd_i, wb1_valid_i,
        wb1_rd_i, wb0_valid_copy_i, wb0_rd_copy_i, wb1_valid_copy_i, wb1_rd_copy_i};
endmodule
