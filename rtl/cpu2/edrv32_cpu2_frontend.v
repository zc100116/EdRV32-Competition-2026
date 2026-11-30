// File: edrv32_cpu2_frontend.v
// Spec: cpu-v2-spec 3.3, 3.8, 5.1, 5.4, 5.5, 6.2/6.3.
// Description: Two ordered request contexts connect F1 prediction to F2 cache return.
// Registered corrections cancel younger contexts and restore the retained RAS prefix.
// Clock domain: clk_sys.
module edrv32_cpu2_frontend #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    clk_i,
    rst_n_i,
    snapshot_retire_group_count_i,
    snapshot_cancel_valid_i,
    snapshot_cancel_all_i,
    snapshot_cancel_gid_i,
    snapshot_cancel_keep_group_i,
    branch_redirect_sid_i,
    snapshot_ex_sid_i,
    snapshot_mem_sid_i,
    ib_head0_group_last_o,
    ib_head1_group_last_o,
    frontend_flush_i,
    redirect_valid_i,
    redirect_pc_i,
    branch_redirect_valid_i,
    branch_redirect_tag_i,
    branch_redirect_pc_i,
    commit_redirect_valid_i,
    commit_redirect_pc_i,
    fetch_stop_i,
    branch_redirect_ras_pop_i,
    branch_redirect_ras_push_i,
    branch_redirect_link_i,
    ib_remove_count_i,
    ib_credit_o,
    lvt_i,
    wb0_valid_i,
    wb0_rd_i,
    wb1_valid_i,
    wb1_rd_i,
    wb0_valid_copy_i,
    wb0_rd_copy_i,
    wb1_valid_copy_i,
    wb1_rd_copy_i,
    ib_head0_valid_o,
    ib_head1_valid_o,
    ib_head0_pc_o,
    ib_head0_instr_o,
    ib_head0_control_o,
    ib_head0_error_o,
    ib_head0_candidates_o,
    ib_head0_predict_taken_o,
    ib_head0_predict_target_o,
    ib_head0_sid_o,
    ib_head1_pc_o,
    ib_head1_instr_o,
    ib_head1_control_o,
    ib_head1_error_o,
    ib_head1_candidates_o,
    ib_head1_predict_taken_o,
    ib_head1_predict_target_o,
    ib_head1_sid_o,
    ic_req_valid_o,
    ic_req_ready_i,
    ic_req_addr_o,
    ic_resp_valid_i,
    ic_resp_lookup_valid_i,
    ic_resp_lookup_miss_i,
    ic_resp_ready_o,
    ic_cancel_o,
    f2_redirect_valid_o,
    f2_redirect_pc_o,
    f2_redirect_target_o,
    f2_redirect_cause_o,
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
    ex_predict_train_valid_i,
    ex_predict_train_tag_i,
    ex_predict_train_pc_i,
    ex_predict_train_taken_i,
    ex_predict_train_target_i,
    ex_predict_train_type_i,
    ex_predict_train_prediction_i,
    mem_predict_train_valid_i,
    mem_predict_train_tag_i,
    mem_predict_train_pc_i,
    mem_predict_train_taken_i,
    mem_predict_train_target_i,
    mem_predict_train_type_i,
    mem_predict_train_prediction_i,
    age_head_i,
    cancel_valid_i,
    cancel_tag_i,
    ib_count_o,
    frontend_active_o,
    oldest_pc_o
);
    localparam SID = 6;
    localparam GID = SID-1;
    localparam TAG_BITS = (ISSUE_WIDTH == 2 || FPU_FORMAT == "FD") ? 4 : 3;
    localparam RAS_PTR_BITS = 3;
    localparam RAS_COUNT_BITS = RAS_PTR_BITS+1;

    // Clock and domain reset.
    output wire [4-1:0] ib_count_o;
    output wire [1:0] frontend_active_o;
    output wire [31:0] oldest_pc_o;
    assign frontend_active_o = {predict_slot_valid_r, ic_req_valid_o};
    input wire [1:0] snapshot_retire_group_count_i;
    input wire snapshot_cancel_valid_i;
    input wire snapshot_cancel_all_i;
    input wire [GID-1:0] snapshot_cancel_gid_i;
    input wire snapshot_cancel_keep_group_i;
    input wire [SID-1:0] branch_redirect_sid_i;
    input wire [SID-1:0] snapshot_ex_sid_i;
    wire snapshot_ex_token_w;
    wire [3-1:0] snapshot_ex_provider_w;
    wire snapshot_ex_alternate_w;
    wire [9-1:0] snapshot_ex_index0_w;
    wire [9-1:0] snapshot_ex_index1_w;
    wire [9-1:0] snapshot_ex_index2_w;
    wire [9-1:0] snapshot_ex_index3_w;
    wire [10-1:0] snapshot_ex_tag0_w;
    wire [10-1:0] snapshot_ex_tag1_w;
    wire [10-1:0] snapshot_ex_tag2_w;
    wire [10-1:0] snapshot_ex_tag3_w;
    wire [12-1:0] snapshot_ex_base_index_w;
    wire [12-1:0] snapshot_ex_fast_index_w;
    input wire [SID-1:0] snapshot_mem_sid_i;
    wire snapshot_mem_token_w;
    wire [3-1:0] snapshot_mem_provider_w;
    wire snapshot_mem_alternate_w;
    wire [9-1:0] snapshot_mem_index0_w;
    wire [9-1:0] snapshot_mem_index1_w;
    wire [9-1:0] snapshot_mem_index2_w;
    wire [9-1:0] snapshot_mem_index3_w;
    wire [10-1:0] snapshot_mem_tag0_w;
    wire [10-1:0] snapshot_mem_tag1_w;
    wire [10-1:0] snapshot_mem_tag2_w;
    wire [10-1:0] snapshot_mem_tag3_w;
    wire [12-1:0] snapshot_mem_base_index_w;
    wire [12-1:0] snapshot_mem_fast_index_w;
    output wire ib_head0_group_last_o;
    output wire ib_head1_group_last_o;
    input wire clk_i;
    input wire rst_n_i;

    // Registered backend recovery; commit wins over the younger branch.
    input wire frontend_flush_i;
    input wire redirect_valid_i;
    input wire [32-1:0] redirect_pc_i;
    input wire branch_redirect_valid_i;
    input wire [TAG_BITS-1:0] branch_redirect_tag_i;
    input wire [32-1:0] branch_redirect_pc_i;
    input wire commit_redirect_valid_i;
    input wire [32-1:0] commit_redirect_pc_i;
    input wire fetch_stop_i;
    input wire branch_redirect_ras_pop_i;
    input wire branch_redirect_ras_push_i;
    input wire [32-1:0] branch_redirect_link_i;

    // Issue heads and same-edge registered WB snoops (two physical regions).
    input wire [2-1:0] ib_remove_count_i;
    output wire [4-1:0] ib_credit_o;
    input wire [31:1] lvt_i;
    input wire wb0_valid_i;
    input wire [5-1:0] wb0_rd_i;
    input wire wb1_valid_i;
    input wire [5-1:0] wb1_rd_i;
    input wire wb0_valid_copy_i;
    input wire [4:0] wb0_rd_copy_i;
    input wire wb1_valid_copy_i;
    input wire [4:0] wb1_rd_copy_i;
    output wire ib_head0_valid_o;
    output wire ib_head1_valid_o;
    output wire [32-1:0] ib_head0_pc_o;
    output wire [32-1:0] ib_head0_instr_o;
    output wire [21:0] ib_head0_control_o;
    output wire ib_head0_error_o;
    output wire [5-1:0] ib_head0_candidates_o;
    output wire ib_head0_predict_taken_o;
    output wire [32-1:0] ib_head0_predict_target_o;
    output wire [SID-1:0] ib_head0_sid_o;
    output wire [32-1:0] ib_head1_pc_o;
    output wire [32-1:0] ib_head1_instr_o;
    output wire [21:0] ib_head1_control_o;
    output wire ib_head1_error_o;
    output wire [5-1:0] ib_head1_candidates_o;
    output wire ib_head1_predict_taken_o;
    output wire [32-1:0] ib_head1_predict_target_o;
    output wire [SID-1:0] ib_head1_sid_o;

    // Ordered I$ groups: bank0 even, bank1 odd, before instruction parity selection.
    output wire ic_req_valid_o;
    input wire ic_req_ready_i;
    output wire [32-1:0] ic_req_addr_o;
    input wire ic_resp_valid_i;
    input wire ic_resp_lookup_valid_i;
    input wire ic_resp_lookup_miss_i;
    output wire ic_resp_ready_o;
    output wire ic_cancel_o;
    // Registered correction event for top-level trace (stage=1, unallocated tag=0).
    output wire f2_redirect_valid_o;
    output wire [31:0] f2_redirect_pc_o;
    output wire [31:0] f2_redirect_target_o;
    output wire [1:0] f2_redirect_cause_o;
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


    // EX/MEM resolution fields; snapshot training data is read locally by sid.
    input wire ex_predict_train_valid_i;
    input wire [TAG_BITS-1:0] ex_predict_train_tag_i;
    input wire [32-1:0] ex_predict_train_pc_i;
    input wire ex_predict_train_taken_i;
    input wire [32-1:0] ex_predict_train_target_i;
    input wire [3-1:0] ex_predict_train_type_i;
    input wire ex_predict_train_prediction_i;
    input wire mem_predict_train_valid_i;
    input wire [TAG_BITS-1:0] mem_predict_train_tag_i;
    input wire [32-1:0] mem_predict_train_pc_i;
    input wire mem_predict_train_taken_i;
    input wire [32-1:0] mem_predict_train_target_i;
    input wire [3-1:0] mem_predict_train_type_i;
    input wire mem_predict_train_prediction_i;

    // Shared modulo-tag age and inclusive same-edge cancellation.
    input wire [TAG_BITS-1:0] age_head_i;
    input wire cancel_valid_i;
    input wire [TAG_BITS-1:0] cancel_tag_i;

    // Resolution and the selected snapshot row cross one training boundary together.
    reg ex_predict_train_valid_r;
    reg [TAG_BITS-1:0] ex_predict_train_tag_r;
    reg [32-1:0] ex_predict_train_pc_r;
    reg ex_predict_train_taken_r;
    reg [32-1:0] ex_predict_train_target_r;
    reg [3-1:0] ex_predict_train_type_r;
    reg ex_predict_train_prediction_r;
    reg [12-1:0] ex_predict_train_fast_index_r;
    reg ex_predict_train_token_r;
    reg [3-1:0] ex_predict_train_provider_r;
    reg ex_predict_train_alternate_r;
    reg [9-1:0] ex_predict_train_index0_r;
    reg [9-1:0] ex_predict_train_index1_r;
    reg [9-1:0] ex_predict_train_index2_r;
    reg [9-1:0] ex_predict_train_index3_r;
    reg [10-1:0] ex_predict_train_tag0_r;
    reg [10-1:0] ex_predict_train_tag1_r;
    reg [10-1:0] ex_predict_train_tag2_r;
    reg [10-1:0] ex_predict_train_tag3_r;
    reg [12-1:0] ex_predict_train_base_index_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) ex_predict_train_valid_r <= 1'b0;
        else ex_predict_train_valid_r <= ex_predict_train_valid_i;
    end
    always @(posedge clk_i) begin
        if (ex_predict_train_valid_i) begin
            ex_predict_train_tag_r <= ex_predict_train_tag_i;
            ex_predict_train_pc_r <= ex_predict_train_pc_i;
            ex_predict_train_taken_r <= ex_predict_train_taken_i;
            ex_predict_train_target_r <= ex_predict_train_target_i;
            ex_predict_train_type_r <= ex_predict_train_type_i;
            ex_predict_train_prediction_r <= ex_predict_train_prediction_i;
            ex_predict_train_fast_index_r <= snapshot_ex_fast_index_w;
            ex_predict_train_token_r <= snapshot_ex_token_w;
            ex_predict_train_provider_r <= snapshot_ex_provider_w;
            ex_predict_train_alternate_r <= snapshot_ex_alternate_w;
            ex_predict_train_index0_r <= snapshot_ex_index0_w;
            ex_predict_train_index1_r <= snapshot_ex_index1_w;
            ex_predict_train_index2_r <= snapshot_ex_index2_w;
            ex_predict_train_index3_r <= snapshot_ex_index3_w;
            ex_predict_train_tag0_r <= snapshot_ex_tag0_w;
            ex_predict_train_tag1_r <= snapshot_ex_tag1_w;
            ex_predict_train_tag2_r <= snapshot_ex_tag2_w;
            ex_predict_train_tag3_r <= snapshot_ex_tag3_w;
            ex_predict_train_base_index_r <= snapshot_ex_base_index_w;
        end
    end
    reg mem_predict_train_valid_r;
    reg [TAG_BITS-1:0] mem_predict_train_tag_r;
    reg [32-1:0] mem_predict_train_pc_r;
    reg mem_predict_train_taken_r;
    reg [32-1:0] mem_predict_train_target_r;
    reg [3-1:0] mem_predict_train_type_r;
    reg mem_predict_train_prediction_r;
    reg [12-1:0] mem_predict_train_fast_index_r;
    reg mem_predict_train_token_r;
    reg [3-1:0] mem_predict_train_provider_r;
    reg mem_predict_train_alternate_r;
    reg [9-1:0] mem_predict_train_index0_r;
    reg [9-1:0] mem_predict_train_index1_r;
    reg [9-1:0] mem_predict_train_index2_r;
    reg [9-1:0] mem_predict_train_index3_r;
    reg [10-1:0] mem_predict_train_tag0_r;
    reg [10-1:0] mem_predict_train_tag1_r;
    reg [10-1:0] mem_predict_train_tag2_r;
    reg [10-1:0] mem_predict_train_tag3_r;
    reg [12-1:0] mem_predict_train_base_index_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) mem_predict_train_valid_r <= 1'b0;
        else mem_predict_train_valid_r <= mem_predict_train_valid_i;
    end
    always @(posedge clk_i) begin
        if (mem_predict_train_valid_i) begin
            mem_predict_train_tag_r <= mem_predict_train_tag_i;
            mem_predict_train_pc_r <= mem_predict_train_pc_i;
            mem_predict_train_taken_r <= mem_predict_train_taken_i;
            mem_predict_train_target_r <= mem_predict_train_target_i;
            mem_predict_train_type_r <= mem_predict_train_type_i;
            mem_predict_train_prediction_r <= mem_predict_train_prediction_i;
            mem_predict_train_fast_index_r <= snapshot_mem_fast_index_w;
            mem_predict_train_token_r <= snapshot_mem_token_w;
            mem_predict_train_provider_r <= snapshot_mem_provider_w;
            mem_predict_train_alternate_r <= snapshot_mem_alternate_w;
            mem_predict_train_index0_r <= snapshot_mem_index0_w;
            mem_predict_train_index1_r <= snapshot_mem_index1_w;
            mem_predict_train_index2_r <= snapshot_mem_index2_w;
            mem_predict_train_index3_r <= snapshot_mem_index3_w;
            mem_predict_train_tag0_r <= snapshot_mem_tag0_w;
            mem_predict_train_tag1_r <= snapshot_mem_tag1_w;
            mem_predict_train_tag2_r <= snapshot_mem_tag2_w;
            mem_predict_train_tag3_r <= snapshot_mem_tag3_w;
            mem_predict_train_base_index_r <= snapshot_mem_base_index_w;
        end
    end

    reg [31:0] pc_r;
    reg head_r;
    reg tail_r;
    reg [1:0] contexts_r;
    reg predict_slot_r;
    reg predict_slot_valid_r;
    reg correction_r;
    reg [1:0] correction_cause_r;
    wire [31:0] correction_source_pc_r;
    wire correction_needed_w;
    reg clear0_valid_r;
    reg clear1_valid_r;
    wire [31:0] clear0_pc_r;
    wire [31:0] clear1_pc_r;
    wire word0_control_w;
    wire word1_control_w;
    wire context0_raw_taken_w;
    wire context1_raw_taken_w;
    wire [31:0] correction_pc_r;
    wire [31:0] correction_ras_top_r;
    reg [RAS_PTR_BITS-1:0] correction_ras_ptr_r;
    reg [RAS_COUNT_BITS-1:0] correction_ras_count_r;
    reg correction_pop_r;
    reg correction_push_r;
    wire [31:0] correction_link_r;
    wire flush_w;
    wire request_w;
    localparam REQUEST_LEAVES = 16;
    wire [31:0] request_roles_w;
    assign request_roles_w[0] = 1'b0;
    assign request_roles_w[1] = request_w;
    wire unused_request_roles_w = ^request_roles_w;
    genvar request_node;
    generate
        for (request_node=1;request_node<16;request_node=request_node+1) begin : g_request_roles
            wire [7:0] role_copy_q_w;
            wire unused_role_copy_w = ^(role_copy_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_role_copy (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{request_roles_w[request_node]}}}),
                .data1_i({{6{1'b0}}, {2{request_roles_w[request_node]}}}),
                .select_i(1'b0),
                .data_o(role_copy_q_w)
            );
            assign request_roles_w[2*request_node +: 2] = role_copy_q_w[1:0];
        end
    endgenerate

    wire pc_capture_event_w;
    localparam PC_CAPTURE_LEAVES = 4;
    wire [7:0] pc_capture_roles_w;
    assign pc_capture_roles_w[0] = 1'b0;
    assign pc_capture_roles_w[1] = pc_capture_event_w;
    wire unused_pc_capture_roles_w = ^pc_capture_roles_w;
    genvar pc_capture_node;
    generate
        for (pc_capture_node=1;pc_capture_node<4;pc_capture_node=pc_capture_node+1) begin :
            g_pc_capture_roles
            wire [7:0] role_copy_q_w;
            wire unused_role_copy_w = ^(role_copy_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_role_copy (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{pc_capture_roles_w[pc_capture_node]}}}),
                .data1_i({{6{1'b0}}, {2{pc_capture_roles_w[pc_capture_node]}}}),
                .select_i(1'b0),
                .data_o(role_copy_q_w)
            );
            assign pc_capture_roles_w[2*pc_capture_node +: 2] = role_copy_q_w[1:0];
        end
    endgenerate

    wire response_w;
    localparam RESPONSE_LEAVES = 32;
    wire [63:0] response_roles_w;
    assign response_roles_w[0] = 1'b0;
    assign response_roles_w[1] = response_w;
    wire unused_response_roles_w = ^response_roles_w;
    genvar response_node;
    generate
        for (response_node=1;response_node<32;response_node=response_node+1) begin :
            g_response_roles
            wire [7:0] role_copy_q_w;
            wire unused_role_copy_w = ^(role_copy_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_role_copy (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{response_roles_w[response_node]}}}),
                .data1_i({{6{1'b0}}, {2{response_roles_w[response_node]}}}),
                .select_i(1'b0),
                .data_o(role_copy_q_w)
            );
            assign response_roles_w[2*response_node +: 2] = role_copy_q_w[1:0];
        end
    endgenerate

    wire [31:0] query_pc_w;
    wire [31:0] sequential_pc_w;
    wire [31:0] fast_next_pc_w;
    wire [31:0] final_next_pc_w;
    wire [3:0] credit_w;
    wire push_valid_w;
    wire push_ready_w;
    wire [1:0] push_count_w;
    wire fetch_ready_w;
    wire fetch_response_w;
    wire query_skip_w;
    wire ras_restore_valid_w;
    wire [31:0] ras_restore_top_w;
    wire [RAS_PTR_BITS-1:0] ras_restore_ptr_w;
    wire [RAS_COUNT_BITS-1:0] ras_restore_count_w;
    wire ras_restore_pop_w;
    wire ras_restore_push_w;
    wire [31:0] ras_restore_link_w;
    wire [1-1:0] fast0_hit_w;
    wire [1-1:0] fast0_taken_w;
    wire [32-1:0] fast0_target_w;
    wire [3-1:0] fast0_type_w;
    wire [12-1:0] fast0_fast_index_w;
    wire [RAS_PTR_BITS-1:0] fast0_ras_ptr_w;
    wire [RAS_COUNT_BITS-1:0] fast0_ras_count_w;
    wire [1-1:0] fast1_hit_w;
    wire [1-1:0] fast1_taken_w;
    wire [32-1:0] fast1_target_w;
    wire [3-1:0] fast1_type_w;
    wire [12-1:0] fast1_fast_index_w;
    wire tage_valid_w;
    wire [1:0] tage_prediction_w;
    wire [1:0] tage_alternate_w;
    wire [5:0] tage_provider_w;
    wire [71:0] tage_indices_w;
    wire [79:0] tage_tags_w;
    wire [23:0] tage_base_w;
    wire [2*32-1:0] saved_base_pc_w;
    wire [32-1:0] context_base_pc_w;
    wire [2*1-1:0] saved_skip_w;
    wire [1-1:0] context_skip_w;
    wire [2*32-1:0] saved_fast_next_w;
    wire [32-1:0] context_fast_next_w;
    wire [2*1-1:0] saved_0_hit_w;
    wire [1-1:0] context_0_hit_w;
    wire [2*1-1:0] saved_0_taken_w;
    wire [1-1:0] context_0_taken_w;
    wire [2*32-1:0] saved_0_target_w;
    wire [32-1:0] context_0_target_w;
    wire [2*3-1:0] saved_0_type_w;
    wire [3-1:0] context_0_type_w;
    wire [2*12-1:0] saved_0_fast_index_w;
    wire [12-1:0] context_0_fast_index_w;
    wire [2*RAS_PTR_BITS-1:0] saved_0_ras_ptr_w;
    wire [RAS_PTR_BITS-1:0] context_0_ras_ptr_w;
    wire [2*RAS_COUNT_BITS-1:0] saved_0_ras_count_w;
    wire [RAS_COUNT_BITS-1:0] context_0_ras_count_w;
    wire [2*1-1:0] saved_0_tage_prediction_w;
    wire [1-1:0] context_0_tage_prediction_w;
    wire [2*1-1:0] saved_0_tage_alternate_w;
    wire [1-1:0] context_0_tage_alternate_w;
    wire [2*3-1:0] saved_0_tage_provider_w;
    wire [3-1:0] context_0_tage_provider_w;
    wire [2*36-1:0] saved_0_tage_indices_w;
    wire [36-1:0] context_0_tage_indices_w;
    wire [2*40-1:0] saved_0_tage_tags_w;
    wire [40-1:0] context_0_tage_tags_w;
    wire [2*12-1:0] saved_0_tage_base_w;
    wire [12-1:0] context_0_tage_base_w;
    wire [2*1-1:0] saved_1_hit_w;
    wire [1-1:0] context_1_hit_w;
    wire [2*1-1:0] saved_1_taken_w;
    wire [1-1:0] context_1_taken_w;
    wire [2*32-1:0] saved_1_target_w;
    wire [32-1:0] context_1_target_w;
    wire [2*3-1:0] saved_1_type_w;
    wire [3-1:0] context_1_type_w;
    wire [2*12-1:0] saved_1_fast_index_w;
    wire [12-1:0] context_1_fast_index_w;
    wire [2*1-1:0] saved_1_tage_prediction_w;
    wire [1-1:0] context_1_tage_prediction_w;
    wire [2*1-1:0] saved_1_tage_alternate_w;
    wire [1-1:0] context_1_tage_alternate_w;
    wire [2*3-1:0] saved_1_tage_provider_w;
    wire [3-1:0] context_1_tage_provider_w;
    wire [2*36-1:0] saved_1_tage_indices_w;
    wire [36-1:0] context_1_tage_indices_w;
    wire [2*40-1:0] saved_1_tage_tags_w;
    wire [40-1:0] context_1_tage_tags_w;
    wire [2*12-1:0] saved_1_tage_base_w;
    wire [12-1:0] context_1_tage_base_w;
    genvar slot;
    wire [32-1:0] context0_pc_w;
    wire [1-1:0] context0_predict_taken_w;
    wire [32-1:0] context0_predict_target_w;
    wire [1-1:0] context0_predict_token_w;
    wire [3-1:0] context0_predict_provider_w;
    wire [1-1:0] context0_predict_alternate_w;
    wire [9-1:0] context0_predict_index0_w;
    wire [9-1:0] context0_predict_index1_w;
    wire [9-1:0] context0_predict_index2_w;
    wire [9-1:0] context0_predict_index3_w;
    wire [10-1:0] context0_predict_tag0_w;
    wire [10-1:0] context0_predict_tag1_w;
    wire [10-1:0] context0_predict_tag2_w;
    wire [10-1:0] context0_predict_tag3_w;
    wire [12-1:0] context0_predict_base_index_w;
    wire [12-1:0] context0_predict_fast_index_w;
    wire [RAS_PTR_BITS-1:0] context0_ras_ptr_w;
    wire [RAS_COUNT_BITS-1:0] context0_ras_count_w;
    wire [1-1:0] current0_prediction_w;
    wire [1-1:0] current0_alternate_w;
    wire [3-1:0] current0_provider_w;
    wire [36-1:0] current0_indices_w;
    wire [40-1:0] current0_tags_w;
    wire [12-1:0] current0_base_w;
    wire [32-1:0] context1_pc_w;
    wire [1-1:0] context1_predict_taken_w;
    wire [32-1:0] context1_predict_target_w;
    wire [1-1:0] context1_predict_token_w;
    wire [3-1:0] context1_predict_provider_w;
    wire [1-1:0] context1_predict_alternate_w;
    wire [9-1:0] context1_predict_index0_w;
    wire [9-1:0] context1_predict_index1_w;
    wire [9-1:0] context1_predict_index2_w;
    wire [9-1:0] context1_predict_index3_w;
    wire [10-1:0] context1_predict_tag0_w;
    wire [10-1:0] context1_predict_tag1_w;
    wire [10-1:0] context1_predict_tag2_w;
    wire [10-1:0] context1_predict_tag3_w;
    wire [12-1:0] context1_predict_base_index_w;
    wire [12-1:0] context1_predict_fast_index_w;
    wire [1-1:0] current1_prediction_w;
    wire [1-1:0] current1_alternate_w;
    wire [3-1:0] current1_provider_w;
    wire [36-1:0] current1_indices_w;
    wire [40-1:0] current1_tags_w;
    wire [12-1:0] current1_base_w;
    wire [31:0] context_ras_top_w;
    wire [31:0] fast0_ras_top_w;
    wire [63:0] saved_ras_top_w;
    wire oldest_taken_w;
    wire youngest_taken_w;
    wire [1:0] context_count_w;
    wire final_taken_w;
    wire [2:0] final_type_w;
    wire [31:0] final_pc_w;
    wire final_pop_w;
    wire final_push_w;
    wire [31:0] final_link_w;
    wire [32-1:0] push0_pc_w;
    wire [32-1:0] push0_instr_w;
    wire [21:0] push0_control_w;
    wire [1-1:0] push0_error_w;
    wire [5-1:0] push0_candidates_w;
    wire [1-1:0] push0_predict_taken_w;
    wire [32-1:0] push0_predict_target_w;
    wire [1-1:0] push0_predict_token_w;
    wire [3-1:0] push0_predict_provider_w;
    wire [1-1:0] push0_predict_alternate_w;
    wire [9-1:0] push0_predict_index0_w;
    wire [9-1:0] push0_predict_index1_w;
    wire [9-1:0] push0_predict_index2_w;
    wire [9-1:0] push0_predict_index3_w;
    wire [10-1:0] push0_predict_tag0_w;
    wire [10-1:0] push0_predict_tag1_w;
    wire [10-1:0] push0_predict_tag2_w;
    wire [10-1:0] push0_predict_tag3_w;
    wire [12-1:0] push0_predict_base_index_w;
    wire [12-1:0] push0_predict_fast_index_w;
    wire [32-1:0] push1_pc_w;
    wire [32-1:0] push1_instr_w;
    wire [21:0] push1_control_w;
    wire [1-1:0] push1_error_w;
    wire [5-1:0] push1_candidates_w;
    wire [1-1:0] push1_predict_taken_w;
    wire [32-1:0] push1_predict_target_w;
    wire [1-1:0] push1_predict_token_w;
    wire [3-1:0] push1_predict_provider_w;
    wire [1-1:0] push1_predict_alternate_w;
    wire [9-1:0] push1_predict_index0_w;
    wire [9-1:0] push1_predict_index1_w;
    wire [9-1:0] push1_predict_index2_w;
    wire [9-1:0] push1_predict_index3_w;
    wire [10-1:0] push1_predict_tag0_w;
    wire [10-1:0] push1_predict_tag1_w;
    wire [10-1:0] push1_predict_tag2_w;
    wire [10-1:0] push1_predict_tag3_w;
    wire [12-1:0] push1_predict_base_index_w;
    wire [12-1:0] push1_predict_fast_index_w;
    wire unused_w;
    wire [32-1:0] correction_source_pc_capture_w;
    genvar correction_source_pc_part;
    wire [32-1:0] clear0_pc_capture_w;
    genvar clear0_pc_part;
    wire [32-1:0] clear1_pc_capture_w;
    genvar clear1_pc_part;
    wire [32-1:0] correction_pc_capture_w;
    genvar correction_pc_part;
    wire [31:0] correction_ras_top_capture_w;
    genvar correction_ras_top_part;
    wire [32-1:0] correction_link_capture_w;
    genvar correction_link_part;

    wire [SID-1:0] snapshot_write0_sid_w;
    wire [SID-1:0] snapshot_write1_sid_w;
    wire [GID:0] unused_snapshot_credit_w;
    wire [31:0] snapshot_ras_top_w;
    wire [RAS_PTR_BITS-1:0] snapshot_ras_ptr_w;
    wire [RAS_COUNT_BITS-1:0] snapshot_ras_count_w;
    assign flush_w = frontend_flush_i || redirect_valid_i ||
        commit_redirect_valid_i || branch_redirect_valid_i;
    // Registered recovery targets can start F1 while old contexts are canceled.
    wire recovery_valid_w = commit_redirect_valid_i || redirect_valid_i ||
        branch_redirect_valid_i || (!frontend_flush_i && correction_r);
    wire recovery_w = flush_w || correction_r;
    wire [31:0] recovery_pc_w;
    wire [31:0] request_pc_w;
    wire [31:0] correction_choice_w;
    wire [31:0] branch_choice_w;
    wire [31:0] redirect_choice_w;
    wire [31:0] correction_choice_a_w = pc_r;
    wire [31:0] correction_choice_b_w = correction_pc_r;
    wire [3:0] correction_choice_select_w;
    assign correction_choice_select_w[1] = correction_r;
    wire [7:0] correction_choice_copy1_q_w;
    wire unused_correction_choice_copy1_w = ^(correction_choice_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_correction_choice_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{correction_choice_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{correction_choice_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(correction_choice_copy1_q_w)
    );
    assign correction_choice_select_w[2 +: 2] = correction_choice_copy1_q_w[1:0];
    wire [7:0] correction_choice0_q_w;
    wire unused_correction_choice0_w = ^(correction_choice0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_correction_choice0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, correction_choice_a_w[7:0]}),
        .data1_i({{0{1'b0}}, correction_choice_b_w[7:0]}),
        .select_i(correction_choice_select_w[2]),
        .data_o(correction_choice0_q_w)
    );
    assign correction_choice_w[7:0] = correction_choice0_q_w[7:0];
    wire [7:0] correction_choice8_q_w;
    wire unused_correction_choice8_w = ^(correction_choice8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_correction_choice8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, correction_choice_a_w[15:8]}),
        .data1_i({{0{1'b0}}, correction_choice_b_w[15:8]}),
        .select_i(correction_choice_select_w[2]),
        .data_o(correction_choice8_q_w)
    );
    assign correction_choice_w[15:8] = correction_choice8_q_w[7:0];
    wire [7:0] correction_choice16_q_w;
    wire unused_correction_choice16_w = ^(correction_choice16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_correction_choice16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, correction_choice_a_w[23:16]}),
        .data1_i({{0{1'b0}}, correction_choice_b_w[23:16]}),
        .select_i(correction_choice_select_w[3]),
        .data_o(correction_choice16_q_w)
    );
    assign correction_choice_w[23:16] = correction_choice16_q_w[7:0];
    wire [7:0] correction_choice24_q_w;
    wire unused_correction_choice24_w = ^(correction_choice24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_correction_choice24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, correction_choice_a_w[31:24]}),
        .data1_i({{0{1'b0}}, correction_choice_b_w[31:24]}),
        .select_i(correction_choice_select_w[3]),
        .data_o(correction_choice24_q_w)
    );
    assign correction_choice_w[31:24] = correction_choice24_q_w[7:0];
    wire unused_correction_choice_select_w = ^correction_choice_select_w;
    assign correction_choice_select_w[0] = 1'b0;
    wire [31:0] branch_choice_a_w = correction_choice_w;
    wire [31:0] branch_choice_b_w = branch_redirect_pc_i;
    wire [3:0] branch_choice_select_w;
    assign branch_choice_select_w[1] = branch_redirect_valid_i;
    wire [7:0] branch_choice_copy1_q_w;
    wire unused_branch_choice_copy1_w = ^(branch_choice_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_branch_choice_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{branch_choice_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{branch_choice_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(branch_choice_copy1_q_w)
    );
    assign branch_choice_select_w[2 +: 2] = branch_choice_copy1_q_w[1:0];
    wire [7:0] branch_choice0_q_w;
    wire unused_branch_choice0_w = ^(branch_choice0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_branch_choice0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, branch_choice_a_w[7:0]}),
        .data1_i({{0{1'b0}}, branch_choice_b_w[7:0]}),
        .select_i(branch_choice_select_w[2]),
        .data_o(branch_choice0_q_w)
    );
    assign branch_choice_w[7:0] = branch_choice0_q_w[7:0];
    wire [7:0] branch_choice8_q_w;
    wire unused_branch_choice8_w = ^(branch_choice8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_branch_choice8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, branch_choice_a_w[15:8]}),
        .data1_i({{0{1'b0}}, branch_choice_b_w[15:8]}),
        .select_i(branch_choice_select_w[2]),
        .data_o(branch_choice8_q_w)
    );
    assign branch_choice_w[15:8] = branch_choice8_q_w[7:0];
    wire [7:0] branch_choice16_q_w;
    wire unused_branch_choice16_w = ^(branch_choice16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_branch_choice16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, branch_choice_a_w[23:16]}),
        .data1_i({{0{1'b0}}, branch_choice_b_w[23:16]}),
        .select_i(branch_choice_select_w[3]),
        .data_o(branch_choice16_q_w)
    );
    assign branch_choice_w[23:16] = branch_choice16_q_w[7:0];
    wire [7:0] branch_choice24_q_w;
    wire unused_branch_choice24_w = ^(branch_choice24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_branch_choice24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, branch_choice_a_w[31:24]}),
        .data1_i({{0{1'b0}}, branch_choice_b_w[31:24]}),
        .select_i(branch_choice_select_w[3]),
        .data_o(branch_choice24_q_w)
    );
    assign branch_choice_w[31:24] = branch_choice24_q_w[7:0];
    wire unused_branch_choice_select_w = ^branch_choice_select_w;
    assign branch_choice_select_w[0] = 1'b0;
    wire [31:0] redirect_choice_a_w = branch_choice_w;
    wire [31:0] redirect_choice_b_w = redirect_pc_i;
    wire [3:0] redirect_choice_select_w;
    assign redirect_choice_select_w[1] = redirect_valid_i;
    wire [7:0] redirect_choice_copy1_q_w;
    wire unused_redirect_choice_copy1_w = ^(redirect_choice_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_redirect_choice_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{redirect_choice_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{redirect_choice_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(redirect_choice_copy1_q_w)
    );
    assign redirect_choice_select_w[2 +: 2] = redirect_choice_copy1_q_w[1:0];
    wire [7:0] redirect_choice0_q_w;
    wire unused_redirect_choice0_w = ^(redirect_choice0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_redirect_choice0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, redirect_choice_a_w[7:0]}),
        .data1_i({{0{1'b0}}, redirect_choice_b_w[7:0]}),
        .select_i(redirect_choice_select_w[2]),
        .data_o(redirect_choice0_q_w)
    );
    assign redirect_choice_w[7:0] = redirect_choice0_q_w[7:0];
    wire [7:0] redirect_choice8_q_w;
    wire unused_redirect_choice8_w = ^(redirect_choice8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_redirect_choice8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, redirect_choice_a_w[15:8]}),
        .data1_i({{0{1'b0}}, redirect_choice_b_w[15:8]}),
        .select_i(redirect_choice_select_w[2]),
        .data_o(redirect_choice8_q_w)
    );
    assign redirect_choice_w[15:8] = redirect_choice8_q_w[7:0];
    wire [7:0] redirect_choice16_q_w;
    wire unused_redirect_choice16_w = ^(redirect_choice16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_redirect_choice16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, redirect_choice_a_w[23:16]}),
        .data1_i({{0{1'b0}}, redirect_choice_b_w[23:16]}),
        .select_i(redirect_choice_select_w[3]),
        .data_o(redirect_choice16_q_w)
    );
    assign redirect_choice_w[23:16] = redirect_choice16_q_w[7:0];
    wire [7:0] redirect_choice24_q_w;
    wire unused_redirect_choice24_w = ^(redirect_choice24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_redirect_choice24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, redirect_choice_a_w[31:24]}),
        .data1_i({{0{1'b0}}, redirect_choice_b_w[31:24]}),
        .select_i(redirect_choice_select_w[3]),
        .data_o(redirect_choice24_q_w)
    );
    assign redirect_choice_w[31:24] = redirect_choice24_q_w[7:0];
    wire unused_redirect_choice_select_w = ^redirect_choice_select_w;
    assign redirect_choice_select_w[0] = 1'b0;
    wire [31:0] commit_choice_a_w = redirect_choice_w;
    wire [31:0] commit_choice_b_w = commit_redirect_pc_i;
    wire [3:0] commit_choice_select_w;
    assign commit_choice_select_w[1] = commit_redirect_valid_i;
    wire [7:0] commit_choice_copy1_q_w;
    wire unused_commit_choice_copy1_w = ^(commit_choice_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_commit_choice_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{commit_choice_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{commit_choice_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(commit_choice_copy1_q_w)
    );
    assign commit_choice_select_w[2 +: 2] = commit_choice_copy1_q_w[1:0];
    wire [7:0] commit_choice0_q_w;
    wire unused_commit_choice0_w = ^(commit_choice0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_commit_choice0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, commit_choice_a_w[7:0]}),
        .data1_i({{0{1'b0}}, commit_choice_b_w[7:0]}),
        .select_i(commit_choice_select_w[2]),
        .data_o(commit_choice0_q_w)
    );
    assign recovery_pc_w[7:0] = commit_choice0_q_w[7:0];
    wire [7:0] commit_choice8_q_w;
    wire unused_commit_choice8_w = ^(commit_choice8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_commit_choice8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, commit_choice_a_w[15:8]}),
        .data1_i({{0{1'b0}}, commit_choice_b_w[15:8]}),
        .select_i(commit_choice_select_w[2]),
        .data_o(commit_choice8_q_w)
    );
    assign recovery_pc_w[15:8] = commit_choice8_q_w[7:0];
    wire [7:0] commit_choice16_q_w;
    wire unused_commit_choice16_w = ^(commit_choice16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_commit_choice16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, commit_choice_a_w[23:16]}),
        .data1_i({{0{1'b0}}, commit_choice_b_w[23:16]}),
        .select_i(commit_choice_select_w[3]),
        .data_o(commit_choice16_q_w)
    );
    assign recovery_pc_w[23:16] = commit_choice16_q_w[7:0];
    wire [7:0] commit_choice24_q_w;
    wire unused_commit_choice24_w = ^(commit_choice24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_commit_choice24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, commit_choice_a_w[31:24]}),
        .data1_i({{0{1'b0}}, commit_choice_b_w[31:24]}),
        .select_i(commit_choice_select_w[3]),
        .data_o(commit_choice24_q_w)
    );
    assign recovery_pc_w[31:24] = commit_choice24_q_w[7:0];
    wire unused_commit_choice_select_w = ^commit_choice_select_w;
    assign commit_choice_select_w[0] = 1'b0;
    wire [31:0] request_choice_a_w = pc_r;
    wire [31:0] request_choice_b_w = recovery_pc_w;
    wire [3:0] request_choice_select_w;
    assign request_choice_select_w[1] = recovery_valid_w;
    wire [7:0] request_choice_copy1_q_w;
    wire unused_request_choice_copy1_w = ^(request_choice_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_request_choice_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{request_choice_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{request_choice_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(request_choice_copy1_q_w)
    );
    assign request_choice_select_w[2 +: 2] = request_choice_copy1_q_w[1:0];
    wire [7:0] request_choice0_q_w;
    wire unused_request_choice0_w = ^(request_choice0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_request_choice0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, request_choice_a_w[7:0]}),
        .data1_i({{0{1'b0}}, request_choice_b_w[7:0]}),
        .select_i(request_choice_select_w[2]),
        .data_o(request_choice0_q_w)
    );
    assign request_pc_w[7:0] = request_choice0_q_w[7:0];
    wire [7:0] request_choice8_q_w;
    wire unused_request_choice8_w = ^(request_choice8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_request_choice8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, request_choice_a_w[15:8]}),
        .data1_i({{0{1'b0}}, request_choice_b_w[15:8]}),
        .select_i(request_choice_select_w[2]),
        .data_o(request_choice8_q_w)
    );
    assign request_pc_w[15:8] = request_choice8_q_w[7:0];
    wire [7:0] request_choice16_q_w;
    wire unused_request_choice16_w = ^(request_choice16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_request_choice16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, request_choice_a_w[23:16]}),
        .data1_i({{0{1'b0}}, request_choice_b_w[23:16]}),
        .select_i(request_choice_select_w[3]),
        .data_o(request_choice16_q_w)
    );
    assign request_pc_w[23:16] = request_choice16_q_w[7:0];
    wire [7:0] request_choice24_q_w;
    wire unused_request_choice24_w = ^(request_choice24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_request_choice24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, request_choice_a_w[31:24]}),
        .data1_i({{0{1'b0}}, request_choice_b_w[31:24]}),
        .select_i(request_choice_select_w[3]),
        .data_o(request_choice24_q_w)
    );
    assign request_pc_w[31:24] = request_choice24_q_w[7:0];
    wire unused_request_choice_select_w = ^request_choice_select_w;
    assign request_choice_select_w[0] = 1'b0;

    wire request_slot_w = recovery_w ? 1'b0 : tail_r;
    wire redirect_request_w = commit_redirect_valid_i || redirect_valid_i ||
        branch_redirect_valid_i;
    wire correction_request_w = !flush_w && correction_r &&
        (credit_w >= 4'd2 || contexts_r != 0);
    assign query_pc_w = (ISSUE_WIDTH == 2) ? request_pc_w : {request_pc_w[31:3], 3'd0};
    assign query_skip_w = (ISSUE_WIDTH == 1) && request_pc_w[2];
    assign sequential_pc_w = query_pc_w + 32'd8;
    assign ic_req_valid_o = !fetch_stop_i && (redirect_request_w || correction_request_w ||
        (!recovery_w && contexts_r < 2'd2 && credit_w >= 4'd2));
    assign ic_req_addr_o = query_pc_w;
    assign request_w = ic_req_valid_o && ic_req_ready_i;
    assign pc_capture_event_w = recovery_w || request_roles_w[REQUEST_LEAVES+0];
    assign ic_cancel_o = flush_w || correction_r;
    assign f2_redirect_valid_o = correction_r && !flush_w;
    assign f2_redirect_pc_o = correction_source_pc_r;
    assign f2_redirect_target_o = correction_pc_r;
    assign f2_redirect_cause_o = correction_cause_r;
    // Prefix changes need a correction even when the selected target addresses are equal.
    wire [31:0] f2_target_equal_w;
    genvar target_bit;
    generate
        for (target_bit=0; target_bit<32; target_bit=target_bit+1) begin : g_target_equal
            wire [7:0] target_equal_q_w;
            wire unused_target_equal_w = ^(target_equal_q_w >> 1);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target_equal (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{7{1'b0}}, !final_next_pc_w[target_bit]}),
                .data1_i({{7{1'b0}}, final_next_pc_w[target_bit]}),
                .select_i(context_fast_next_w[target_bit]),
                .data_o(target_equal_q_w)
            );
            assign f2_target_equal_w[target_bit] = target_equal_q_w[0:0];
        end
    endgenerate
    wire f2_old_prefix_error_w;
    wire f2_young_prefix_error_w;
    wire f2_young_prefix_expected_w = context_1_taken_w && !context_0_taken_w;
    wire [7:0] old_prefix_error_q_w;
    wire unused_old_prefix_error_w = ^(old_prefix_error_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_old_prefix_error (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, !context_skip_w && context_0_taken_w}),
        .data1_i({{7{1'b0}}, !context_skip_w && !context_0_taken_w}),
        .select_i(context0_predict_taken_w),
        .data_o(old_prefix_error_q_w)
    );
    assign f2_old_prefix_error_w = old_prefix_error_q_w[0:0];
    wire [7:0] young_prefix_error_q_w;
    wire unused_young_prefix_error_w = ^(young_prefix_error_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_young_prefix_error (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, f2_young_prefix_expected_w}),
        .data1_i({{7{1'b0}}, !f2_young_prefix_expected_w}),
        .select_i(youngest_taken_w),
        .data_o(young_prefix_error_q_w)
    );
    assign f2_young_prefix_error_w = young_prefix_error_q_w[0:0];
    wire [34:0] f2_correction_any_w =
    {1'b0,f2_old_prefix_error_w,f2_young_prefix_error_w,~f2_target_equal_w} +
    {1'b0,{34{1'b1}}};
    wire unused_f2_correction_w = ^f2_correction_any_w[33:0];
    assign correction_needed_w = f2_correction_any_w[34];

    assign ib_credit_o = credit_w;
    wire [7:0] response_accept_q_w;
    wire unused_response_accept_w = ^(response_accept_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_response_accept (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, ic_resp_ready_o}),
        .select_i(ic_resp_valid_i),
        .data_o(response_accept_q_w)
    );
    assign response_w = response_accept_q_w[0:0];

    assign fetch_response_w = ic_resp_lookup_valid_i && !flush_w && !correction_r;
    assign ic_resp_ready_o = fetch_ready_w && !flush_w && !correction_r;
    // Program-order PC used only when completion and IB contain no instruction.
    // Select next state here so consuming a response cannot expose its stale PC.
    wire clear0_cause_w;
    wire clear1_cause_w;
    wire [3:0] clear0_cause_fail_w = {1'b0,!(context0_raw_taken_w),!(!word0_control_w),!(
        !context_skip_w)} + {1'b0,{3{1'b1}}};
    wire unused_clear0_cause_w = ^clear0_cause_fail_w[2:0];
    assign clear0_cause_w = !clear0_cause_fail_w[3];
    wire [3:0] clear1_cause_fail_w = {1'b0,!(context1_raw_taken_w),!(!word1_control_w),!(
        !oldest_taken_w)} + {1'b0,{3{1'b1}}};
    wire unused_clear1_cause_w = ^clear1_cause_fail_w[2:0];
    assign clear1_cause_w = !clear1_cause_fail_w[3];
    wire [2:0] correction_cause_any_w = {1'b0,clear0_cause_w,clear1_cause_w} + 3'd3;
    wire unused_correction_cause_w = ^correction_cause_any_w[1:0];
    wire correction_next_w;
    wire clear0_next_w;
    wire clear1_next_w;
    wire [3:0] correction_next_fail_w = {1'b0,!(response_roles_w[RESPONSE_LEAVES+13]),!(
        correction_needed_w),!(!recovery_w)} + {1'b0,{3{1'b1}}};
    wire unused_correction_next_w = ^correction_next_fail_w[2:0];
    assign correction_next_w = !correction_next_fail_w[3];
    wire [5:0] clear0_next_fail_w = {1'b0,!(response_roles_w[RESPONSE_LEAVES+14]),!(
        !context_skip_w),!(context_0_hit_w),!(!word0_control_w),!(context0_raw_taken_w)} + {1'b0,
        {5{1'b1}}};
    wire unused_clear0_next_w = ^clear0_next_fail_w[4:0];
    assign clear0_next_w = !clear0_next_fail_w[5];
    wire [5:0] clear1_next_fail_w = {1'b0,!(response_roles_w[RESPONSE_LEAVES+15]),!(
        !oldest_taken_w),!(context_1_hit_w),!(!word1_control_w),!(context1_raw_taken_w)} + {1'b0,
        {5{1'b1}}};
    wire unused_clear1_next_w = ^clear1_next_fail_w[4:0];
    assign clear1_next_w = !clear1_next_fail_w[5];
    reg [31:0] oldest_pc_r;
    wire [31:0] next_context_base_w = head_r ? saved_base_pc_w[31:0] :
        saved_base_pc_w[63:32];
    wire next_context_skip_w = head_r ? saved_skip_w[0] : saved_skip_w[1];
    wire [31:0] next_context_pc_w = next_context_base_w |
        {29'd0, next_context_skip_w, 2'd0};
    assign oldest_pc_o = oldest_pc_r;
    wire [31:0] oldest_without_response_w = contexts_r != 0 ?
    context_base_pc_w | {29'd0,context_skip_w,2'd0} : request_pc_w;
    wire [31:0] oldest_with_response_w = contexts_r == 2 ? next_context_pc_w : request_pc_w;
    wire [31:0] oldest_corrected_w;
    wire [31:0] oldest_response_w;
    wire [31:0] oldest_next_w;
    generate
        wire [31:0] oldest_corrected_a_w = oldest_with_response_w;
        wire [31:0] oldest_corrected_b_w = final_next_pc_w;
        wire [3:0] oldest_corrected_select_w;
        assign oldest_corrected_select_w[1] = correction_needed_w;
        wire [7:0] oldest_corrected_copy1_q_w;
        wire unused_oldest_corrected_copy1_w = ^(oldest_corrected_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_corrected_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{oldest_corrected_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{oldest_corrected_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(oldest_corrected_copy1_q_w)
        );
        assign oldest_corrected_select_w[2 +: 2] = oldest_corrected_copy1_q_w[1:0];
        wire [7:0] oldest_corrected0_q_w;
        wire unused_oldest_corrected0_w = ^(oldest_corrected0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_corrected0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_corrected_a_w[7:0]}),
            .data1_i({{0{1'b0}}, oldest_corrected_b_w[7:0]}),
            .select_i(oldest_corrected_select_w[2]),
            .data_o(oldest_corrected0_q_w)
        );
        assign oldest_corrected_w[7:0] = oldest_corrected0_q_w[7:0];
        wire [7:0] oldest_corrected8_q_w;
        wire unused_oldest_corrected8_w = ^(oldest_corrected8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_corrected8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_corrected_a_w[15:8]}),
            .data1_i({{0{1'b0}}, oldest_corrected_b_w[15:8]}),
            .select_i(oldest_corrected_select_w[2]),
            .data_o(oldest_corrected8_q_w)
        );
        assign oldest_corrected_w[15:8] = oldest_corrected8_q_w[7:0];
        wire [7:0] oldest_corrected16_q_w;
        wire unused_oldest_corrected16_w = ^(oldest_corrected16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_corrected16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_corrected_a_w[23:16]}),
            .data1_i({{0{1'b0}}, oldest_corrected_b_w[23:16]}),
            .select_i(oldest_corrected_select_w[3]),
            .data_o(oldest_corrected16_q_w)
        );
        assign oldest_corrected_w[23:16] = oldest_corrected16_q_w[7:0];
        wire [7:0] oldest_corrected24_q_w;
        wire unused_oldest_corrected24_w = ^(oldest_corrected24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_corrected24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_corrected_a_w[31:24]}),
            .data1_i({{0{1'b0}}, oldest_corrected_b_w[31:24]}),
            .select_i(oldest_corrected_select_w[3]),
            .data_o(oldest_corrected24_q_w)
        );
        assign oldest_corrected_w[31:24] = oldest_corrected24_q_w[7:0];
        wire unused_oldest_corrected_select_w = ^oldest_corrected_select_w;
        assign oldest_corrected_select_w[0] = 1'b0;
        wire [31:0] oldest_response_a_w = oldest_without_response_w;
        wire [31:0] oldest_response_b_w = oldest_corrected_w;
        wire [3:0] oldest_response_select_w;
        assign oldest_response_select_w[1] = response_roles_w[RESPONSE_LEAVES+16];
        wire [7:0] oldest_response_copy1_q_w;
        wire unused_oldest_response_copy1_w = ^(oldest_response_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_response_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{oldest_response_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{oldest_response_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(oldest_response_copy1_q_w)
        );
        assign oldest_response_select_w[2 +: 2] = oldest_response_copy1_q_w[1:0];
        wire [7:0] oldest_response0_q_w;
        wire unused_oldest_response0_w = ^(oldest_response0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_response0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_response_a_w[7:0]}),
            .data1_i({{0{1'b0}}, oldest_response_b_w[7:0]}),
            .select_i(oldest_response_select_w[2]),
            .data_o(oldest_response0_q_w)
        );
        assign oldest_response_w[7:0] = oldest_response0_q_w[7:0];
        wire [7:0] oldest_response8_q_w;
        wire unused_oldest_response8_w = ^(oldest_response8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_response8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_response_a_w[15:8]}),
            .data1_i({{0{1'b0}}, oldest_response_b_w[15:8]}),
            .select_i(oldest_response_select_w[2]),
            .data_o(oldest_response8_q_w)
        );
        assign oldest_response_w[15:8] = oldest_response8_q_w[7:0];
        wire [7:0] oldest_response16_q_w;
        wire unused_oldest_response16_w = ^(oldest_response16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_response16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_response_a_w[23:16]}),
            .data1_i({{0{1'b0}}, oldest_response_b_w[23:16]}),
            .select_i(oldest_response_select_w[3]),
            .data_o(oldest_response16_q_w)
        );
        assign oldest_response_w[23:16] = oldest_response16_q_w[7:0];
        wire [7:0] oldest_response24_q_w;
        wire unused_oldest_response24_w = ^(oldest_response24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_response24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_response_a_w[31:24]}),
            .data1_i({{0{1'b0}}, oldest_response_b_w[31:24]}),
            .select_i(oldest_response_select_w[3]),
            .data_o(oldest_response24_q_w)
        );
        assign oldest_response_w[31:24] = oldest_response24_q_w[7:0];
        wire unused_oldest_response_select_w = ^oldest_response_select_w;
        assign oldest_response_select_w[0] = 1'b0;
        wire [31:0] oldest_recovery_a_w = oldest_response_w;
        wire [31:0] oldest_recovery_b_w = recovery_pc_w;
        wire [3:0] oldest_recovery_select_w;
        assign oldest_recovery_select_w[1] = recovery_w;
        wire [7:0] oldest_recovery_copy1_q_w;
        wire unused_oldest_recovery_copy1_w = ^(oldest_recovery_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_recovery_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{oldest_recovery_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{oldest_recovery_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(oldest_recovery_copy1_q_w)
        );
        assign oldest_recovery_select_w[2 +: 2] = oldest_recovery_copy1_q_w[1:0];
        wire [7:0] oldest_recovery0_q_w;
        wire unused_oldest_recovery0_w = ^(oldest_recovery0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_recovery0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_recovery_a_w[7:0]}),
            .data1_i({{0{1'b0}}, oldest_recovery_b_w[7:0]}),
            .select_i(oldest_recovery_select_w[2]),
            .data_o(oldest_recovery0_q_w)
        );
        assign oldest_next_w[7:0] = oldest_recovery0_q_w[7:0];
        wire [7:0] oldest_recovery8_q_w;
        wire unused_oldest_recovery8_w = ^(oldest_recovery8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_recovery8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_recovery_a_w[15:8]}),
            .data1_i({{0{1'b0}}, oldest_recovery_b_w[15:8]}),
            .select_i(oldest_recovery_select_w[2]),
            .data_o(oldest_recovery8_q_w)
        );
        assign oldest_next_w[15:8] = oldest_recovery8_q_w[7:0];
        wire [7:0] oldest_recovery16_q_w;
        wire unused_oldest_recovery16_w = ^(oldest_recovery16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_recovery16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_recovery_a_w[23:16]}),
            .data1_i({{0{1'b0}}, oldest_recovery_b_w[23:16]}),
            .select_i(oldest_recovery_select_w[3]),
            .data_o(oldest_recovery16_q_w)
        );
        assign oldest_next_w[23:16] = oldest_recovery16_q_w[7:0];
        wire [7:0] oldest_recovery24_q_w;
        wire unused_oldest_recovery24_w = ^(oldest_recovery24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_recovery24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, oldest_recovery_a_w[31:24]}),
            .data1_i({{0{1'b0}}, oldest_recovery_b_w[31:24]}),
            .select_i(oldest_recovery_select_w[3]),
            .data_o(oldest_recovery24_q_w)
        );
        assign oldest_next_w[31:24] = oldest_recovery24_q_w[7:0];
        wire unused_oldest_recovery_select_w = ^oldest_recovery_select_w;
        assign oldest_recovery_select_w[0] = 1'b0;
    endgenerate
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) oldest_pc_r <= 32'd0;
        else oldest_pc_r <= oldest_next_w;
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            pc_r <= 32'd0;
            head_r <= 1'b0;
            tail_r <= 1'b0;
            contexts_r <= 2'd0;
            predict_slot_valid_r <= 1'b0;
            correction_r <= 1'b0;
            clear0_valid_r <= 1'b0;
            clear1_valid_r <= 1'b0;
        end else begin
            correction_r <= correction_next_w;
            clear0_valid_r <= clear0_next_w;
            clear1_valid_r <= clear1_next_w;
            predict_slot_valid_r <= request_roles_w[REQUEST_LEAVES+1];
            if (pc_capture_roles_w[PC_CAPTURE_LEAVES+0]) pc_r[0 +: 8] <= f1_pc_capture_w[0 +: 8];
            if (pc_capture_roles_w[PC_CAPTURE_LEAVES+1]) pc_r[8 +: 8] <= f1_pc_capture_w[8 +: 8];
            if (pc_capture_roles_w[PC_CAPTURE_LEAVES+2]) pc_r[16 +: 8] <= f1_pc_capture_w[16 +: 8];
            if (pc_capture_roles_w[PC_CAPTURE_LEAVES+3]) pc_r[24 +: 8] <= f1_pc_capture_w[24 +: 8];
            // Direct next-pointer equations avoid a recovery-dependent FF enable chain.
            head_r <= !recovery_w && (head_r ^ response_roles_w[RESPONSE_LEAVES+17]);
            tail_r <= request_roles_w[REQUEST_LEAVES+2] ^ (tail_r && !recovery_w);
            if (recovery_w) begin
                contexts_r <= {1'b0, request_roles_w[REQUEST_LEAVES+3]};
                predict_slot_valid_r <= request_roles_w[REQUEST_LEAVES+4];


            end else begin

                // Precompute count +/- 1 from registered state, keeping recovery off the carry.
                case({request_roles_w[REQUEST_LEAVES+5], response_roles_w[RESPONSE_LEAVES+18]})
                    2'b10: contexts_r <= contexts_r + 2'd1;
                    2'b01: contexts_r <= contexts_r - 2'd1;
                    default: contexts_r <= contexts_r;
                endcase
            end
        end
    end
    always @(posedge clk_i) begin
        predict_slot_r <= request_slot_w;
        if (response_roles_w[RESPONSE_LEAVES]) begin
            correction_cause_r <= {correction_cause_any_w[2],1'b1};
            correction_ras_ptr_r <= context0_ras_ptr_w;
            correction_ras_count_r <= context0_ras_count_w;
            correction_pop_r <= final_pop_w;
            correction_push_r <= final_push_w;
        end
    end
    // Each retained correction payload slice has at most sixteen data-enable leaves.
    generate
        wire [31:0] correction_source_a_w = context1_pc_w;
        wire [31:0] correction_source_b_w = context0_pc_w;
        wire [3:0] correction_source_select_w;
        assign correction_source_select_w[1] = f2_old_prefix_error_w;
        wire [7:0] correction_source_copy1_q_w;
        wire unused_correction_source_copy1_w = ^(correction_source_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_correction_source_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{correction_source_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{correction_source_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(correction_source_copy1_q_w)
        );
        assign correction_source_select_w[2 +: 2] = correction_source_copy1_q_w[1:0];
        wire [7:0] correction_source0_q_w;
        wire unused_correction_source0_w = ^(correction_source0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_correction_source0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, correction_source_a_w[7:0]}),
            .data1_i({{0{1'b0}}, correction_source_b_w[7:0]}),
            .select_i(correction_source_select_w[2]),
            .data_o(correction_source0_q_w)
        );
        assign correction_source_pc_capture_w[7:0] = correction_source0_q_w[7:0];
        wire [7:0] correction_source8_q_w;
        wire unused_correction_source8_w = ^(correction_source8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_correction_source8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, correction_source_a_w[15:8]}),
            .data1_i({{0{1'b0}}, correction_source_b_w[15:8]}),
            .select_i(correction_source_select_w[2]),
            .data_o(correction_source8_q_w)
        );
        assign correction_source_pc_capture_w[15:8] = correction_source8_q_w[7:0];
        wire [7:0] correction_source16_q_w;
        wire unused_correction_source16_w = ^(correction_source16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_correction_source16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, correction_source_a_w[23:16]}),
            .data1_i({{0{1'b0}}, correction_source_b_w[23:16]}),
            .select_i(correction_source_select_w[3]),
            .data_o(correction_source16_q_w)
        );
        assign correction_source_pc_capture_w[23:16] = correction_source16_q_w[7:0];
        wire [7:0] correction_source24_q_w;
        wire unused_correction_source24_w = ^(correction_source24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_correction_source24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, correction_source_a_w[31:24]}),
            .data1_i({{0{1'b0}}, correction_source_b_w[31:24]}),
            .select_i(correction_source_select_w[3]),
            .data_o(correction_source24_q_w)
        );
        assign correction_source_pc_capture_w[31:24] = correction_source24_q_w[7:0];
        wire unused_correction_source_select_w = ^correction_source_select_w;
        assign correction_source_select_w[0] = 1'b0;
    endgenerate

    generate
        for (correction_source_pc_part = 0; correction_source_pc_part < (32+15)/16;
            correction_source_pc_part = correction_source_pc_part + 1) begin :
                g_correction_source_pc_slice
            localparam WIDTH = (32-16*correction_source_pc_part < 16) ?
                32-16*correction_source_pc_part : 16;
            reg [WIDTH-1:0] data_r;
            always @(posedge clk_i) begin
                if (response_roles_w[RESPONSE_LEAVES+1+correction_source_pc_part])
                    data_r <= correction_source_pc_capture_w[16*correction_source_pc_part +: WIDTH];
            end
            assign correction_source_pc_r[16*correction_source_pc_part +: WIDTH] = data_r;
        end
    endgenerate
    assign clear0_pc_capture_w = context0_pc_w;
    generate
        for (clear0_pc_part = 0; clear0_pc_part < (32+7)/8;
            clear0_pc_part = clear0_pc_part + 1) begin : g_clear0_pc_slice
            localparam WIDTH = (32-8*clear0_pc_part < 8) ?
            32-8*clear0_pc_part : 8;
            reg [WIDTH-1:0] data_r;
            always @(posedge clk_i) begin
                if (response_roles_w[RESPONSE_LEAVES+3+clear0_pc_part])
                data_r <= clear0_pc_capture_w[8*clear0_pc_part +: WIDTH];
            end
            assign clear0_pc_r[8*clear0_pc_part +: WIDTH] = data_r;
        end
    endgenerate
    assign clear1_pc_capture_w = context1_pc_w;
    generate
        for (clear1_pc_part = 0; clear1_pc_part < (32+7)/8;
            clear1_pc_part = clear1_pc_part + 1) begin : g_clear1_pc_slice
            localparam WIDTH = (32-8*clear1_pc_part < 8) ?
            32-8*clear1_pc_part : 8;
            reg [WIDTH-1:0] data_r;
            always @(posedge clk_i) begin
                if (response_roles_w[RESPONSE_LEAVES+3+clear1_pc_part])
                data_r <= clear1_pc_capture_w[8*clear1_pc_part +: WIDTH];
            end
            assign clear1_pc_r[8*clear1_pc_part +: WIDTH] = data_r;
        end
    endgenerate
    assign correction_pc_capture_w = final_next_pc_w;
    generate
        for (correction_pc_part = 0; correction_pc_part < (32+15)/16;
            correction_pc_part = correction_pc_part + 1) begin : g_correction_pc_slice
            localparam WIDTH = (32-16*correction_pc_part < 16) ?
                32-16*correction_pc_part : 16;
            reg [WIDTH-1:0] data_r;
            always @(posedge clk_i) begin
                if (response_roles_w[RESPONSE_LEAVES+7+correction_pc_part])
                    data_r <= correction_pc_capture_w[16*correction_pc_part +: WIDTH];
            end
            assign correction_pc_r[16*correction_pc_part +: WIDTH] = data_r;
        end
    endgenerate
    assign correction_ras_top_capture_w = context_ras_top_w;
    generate
        for (correction_ras_top_part = 0; correction_ras_top_part < 2;
            correction_ras_top_part = correction_ras_top_part + 1) begin :
                g_correction_ras_top_slice
            localparam WIDTH = (32-16*correction_ras_top_part < 16) ?
                32-16*correction_ras_top_part : 16;
            reg [WIDTH-1:0] data_r;
            always @(posedge clk_i) begin
                if (response_roles_w[RESPONSE_LEAVES+9+correction_ras_top_part])
                    data_r <= correction_ras_top_capture_w[16*correction_ras_top_part +: WIDTH];
            end
            assign correction_ras_top_r[16*correction_ras_top_part +: WIDTH] = data_r;
        end
    endgenerate
    assign correction_link_capture_w = final_link_w;
    generate
        for (correction_link_part = 0; correction_link_part < (32+15)/16;
            correction_link_part = correction_link_part + 1) begin : g_correction_link_slice
            localparam WIDTH = (32-16*correction_link_part < 16) ?
                32-16*correction_link_part : 16;
            reg [WIDTH-1:0] data_r;
            always @(posedge clk_i) begin
                if (response_roles_w[RESPONSE_LEAVES+11+correction_link_part])
                    data_r <= correction_link_capture_w[16*correction_link_part +: WIDTH];
            end
            assign correction_link_r[16*correction_link_part +: WIDTH] = data_r;
        end
    endgenerate
    wire [2:0] restore_source_regions_w;
    wire [7:0] restore_source_regions_q_w;
    wire unused_restore_source_regions_w = ^(restore_source_regions_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, {3{branch_redirect_valid_i}}}),
        .data1_i({{5{1'b0}}, {3{branch_redirect_valid_i}}}),
        .select_i(1'b0),
        .data_o(restore_source_regions_q_w)
    );
    assign restore_source_regions_w = restore_source_regions_q_w[2:0];
    generate
        wire [31:0] restore_source_top_a_w = correction_ras_top_r;
        wire [31:0] restore_source_top_b_w = snapshot_ras_top_w;
        wire [3:0] restore_source_top_select_w;
        assign restore_source_top_select_w[1] = restore_source_regions_w[0];
        wire [7:0] restore_source_top_copy1_q_w;
        wire unused_restore_source_top_copy1_w = ^(restore_source_top_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_restore_source_top_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{restore_source_top_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{restore_source_top_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(restore_source_top_copy1_q_w)
        );
        assign restore_source_top_select_w[2 +: 2] = restore_source_top_copy1_q_w[1:0];
        wire [7:0] restore_source_top0_q_w;
        wire unused_restore_source_top0_w = ^(restore_source_top0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_top0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_source_top_a_w[7:0]}),
            .data1_i({{0{1'b0}}, restore_source_top_b_w[7:0]}),
            .select_i(restore_source_top_select_w[2]),
            .data_o(restore_source_top0_q_w)
        );
        assign ras_restore_top_w[7:0] = restore_source_top0_q_w[7:0];
        wire [7:0] restore_source_top8_q_w;
        wire unused_restore_source_top8_w = ^(restore_source_top8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_top8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_source_top_a_w[15:8]}),
            .data1_i({{0{1'b0}}, restore_source_top_b_w[15:8]}),
            .select_i(restore_source_top_select_w[2]),
            .data_o(restore_source_top8_q_w)
        );
        assign ras_restore_top_w[15:8] = restore_source_top8_q_w[7:0];
        wire [7:0] restore_source_top16_q_w;
        wire unused_restore_source_top16_w = ^(restore_source_top16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_top16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_source_top_a_w[23:16]}),
            .data1_i({{0{1'b0}}, restore_source_top_b_w[23:16]}),
            .select_i(restore_source_top_select_w[3]),
            .data_o(restore_source_top16_q_w)
        );
        assign ras_restore_top_w[23:16] = restore_source_top16_q_w[7:0];
        wire [7:0] restore_source_top24_q_w;
        wire unused_restore_source_top24_w = ^(restore_source_top24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_top24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_source_top_a_w[31:24]}),
            .data1_i({{0{1'b0}}, restore_source_top_b_w[31:24]}),
            .select_i(restore_source_top_select_w[3]),
            .data_o(restore_source_top24_q_w)
        );
        assign ras_restore_top_w[31:24] = restore_source_top24_q_w[7:0];
        wire unused_restore_source_top_select_w = ^restore_source_top_select_w;
        assign restore_source_top_select_w[0] = 1'b0;
        wire [7:0] restore_source_ptr_q_w;
        wire unused_restore_source_ptr_w = ^(restore_source_ptr_q_w >> 3);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_ptr (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{5{1'b0}}, correction_ras_ptr_r}),
            .data1_i({{5{1'b0}}, snapshot_ras_ptr_w}),
            .select_i(restore_source_regions_w[0]),
            .data_o(restore_source_ptr_q_w)
        );
        assign ras_restore_ptr_w = restore_source_ptr_q_w[2:0];
        wire [7:0] restore_source_count_q_w;
        wire unused_restore_source_count_w = ^(restore_source_count_q_w >> 4);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_count (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{4{1'b0}}, correction_ras_count_r}),
            .data1_i({{4{1'b0}}, snapshot_ras_count_w}),
            .select_i(restore_source_regions_w[1]),
            .data_o(restore_source_count_q_w)
        );
        assign ras_restore_count_w = restore_source_count_q_w[3:0];
        wire [7:0] restore_source_pop_q_w;
        wire unused_restore_source_pop_w = ^(restore_source_pop_q_w >> 1);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_pop (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{7{1'b0}}, correction_pop_r}),
            .data1_i({{7{1'b0}}, branch_redirect_ras_pop_i}),
            .select_i(restore_source_regions_w[1]),
            .data_o(restore_source_pop_q_w)
        );
        assign ras_restore_pop_w = restore_source_pop_q_w[0:0];
        wire [7:0] restore_source_push_q_w;
        wire unused_restore_source_push_w = ^(restore_source_push_q_w >> 1);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_push (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{7{1'b0}}, correction_push_r}),
            .data1_i({{7{1'b0}}, branch_redirect_ras_push_i}),
            .select_i(restore_source_regions_w[1]),
            .data_o(restore_source_push_q_w)
        );
        assign ras_restore_push_w = restore_source_push_q_w[0:0];
        wire [31:0] restore_source_link_a_w = correction_link_r;
        wire [31:0] restore_source_link_b_w = branch_redirect_link_i;
        wire [3:0] restore_source_link_select_w;
        assign restore_source_link_select_w[1] = restore_source_regions_w[2];
        wire [7:0] restore_source_link_copy1_q_w;
        wire unused_restore_source_link_copy1_w = ^(restore_source_link_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_restore_source_link_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{restore_source_link_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{restore_source_link_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(restore_source_link_copy1_q_w)
        );
        assign restore_source_link_select_w[2 +: 2] = restore_source_link_copy1_q_w[1:0];
        wire [7:0] restore_source_link0_q_w;
        wire unused_restore_source_link0_w = ^(restore_source_link0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_link0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_source_link_a_w[7:0]}),
            .data1_i({{0{1'b0}}, restore_source_link_b_w[7:0]}),
            .select_i(restore_source_link_select_w[2]),
            .data_o(restore_source_link0_q_w)
        );
        assign ras_restore_link_w[7:0] = restore_source_link0_q_w[7:0];
        wire [7:0] restore_source_link8_q_w;
        wire unused_restore_source_link8_w = ^(restore_source_link8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_link8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_source_link_a_w[15:8]}),
            .data1_i({{0{1'b0}}, restore_source_link_b_w[15:8]}),
            .select_i(restore_source_link_select_w[2]),
            .data_o(restore_source_link8_q_w)
        );
        assign ras_restore_link_w[15:8] = restore_source_link8_q_w[7:0];
        wire [7:0] restore_source_link16_q_w;
        wire unused_restore_source_link16_w = ^(restore_source_link16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_link16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_source_link_a_w[23:16]}),
            .data1_i({{0{1'b0}}, restore_source_link_b_w[23:16]}),
            .select_i(restore_source_link_select_w[3]),
            .data_o(restore_source_link16_q_w)
        );
        assign ras_restore_link_w[23:16] = restore_source_link16_q_w[7:0];
        wire [7:0] restore_source_link24_q_w;
        wire unused_restore_source_link24_w = ^(restore_source_link24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_source_link24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_source_link_a_w[31:24]}),
            .data1_i({{0{1'b0}}, restore_source_link_b_w[31:24]}),
            .select_i(restore_source_link_select_w[3]),
            .data_o(restore_source_link24_q_w)
        );
        assign ras_restore_link_w[31:24] = restore_source_link24_q_w[7:0];
        wire unused_restore_source_link_select_w = ^restore_source_link_select_w;
        assign restore_source_link_select_w[0] = 1'b0;
    endgenerate
    assign ras_restore_valid_w = branch_redirect_valid_i && !commit_redirect_valid_i ||
        correction_r && !flush_w;






    edrv32_cpu2_predictor #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_predictor (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .predict_req_valid_i(request_roles_w[REQUEST_LEAVES+6]),
        .predict_req_pc_i(query_pc_w),
        .query_skip0_i(query_skip_w),
        .clear0_valid_i(clear0_valid_r),
        .clear0_pc_i(clear0_pc_r),
        .clear1_valid_i(clear1_valid_r),
        .clear1_pc_i(clear1_pc_r),
        .fast0_hit_o(fast0_hit_w),
        .fast0_taken_o(fast0_taken_w),
        .fast0_target_o(fast0_target_w),
        .fast0_type_o(fast0_type_w),
        .fast0_fast_index_o(fast0_fast_index_w),
        .fast0_ras_ptr_o(fast0_ras_ptr_w),
        .fast0_ras_count_o(fast0_ras_count_w),
        .fast0_ras_top_o(fast0_ras_top_w),
        .fast1_hit_o(fast1_hit_w),
        .fast1_taken_o(fast1_taken_w),
        .fast1_target_o(fast1_target_w),
        .fast1_type_o(fast1_type_w),
        .fast1_fast_index_o(fast1_fast_index_w),
        .ras_restore_valid_i(ras_restore_valid_w),
        .ras_restore_top_i(ras_restore_top_w),
        .ras_restore_ptr_i(ras_restore_ptr_w),
        .ras_restore_count_i(ras_restore_count_w),
        .ras_restore_pop_i(ras_restore_pop_w),
        .ras_restore_push_i(ras_restore_push_w),
        .ras_restore_link_i(ras_restore_link_w),
        .ex_predict_train_valid_i(ex_predict_train_valid_r),
        .ex_predict_train_tag_i(ex_predict_train_tag_r),
        .ex_predict_train_pc_i(ex_predict_train_pc_r),
        .ex_predict_train_taken_i(ex_predict_train_taken_r),
        .ex_predict_train_target_i(ex_predict_train_target_r),
        .ex_predict_train_type_i(ex_predict_train_type_r),
        .ex_predict_train_fast_index_i(ex_predict_train_fast_index_r),
        .mem_predict_train_valid_i(mem_predict_train_valid_r),
        .mem_predict_train_tag_i(mem_predict_train_tag_r),
        .mem_predict_train_pc_i(mem_predict_train_pc_r),
        .mem_predict_train_taken_i(mem_predict_train_taken_r),
        .mem_predict_train_target_i(mem_predict_train_target_r),
        .mem_predict_train_type_i(mem_predict_train_type_r),
        .mem_predict_train_fast_index_i(mem_predict_train_fast_index_r),
        .age_head_i(age_head_i),
        .cancel_valid_i(cancel_valid_i),
        .cancel_tag_i(cancel_tag_i)
    );
    wire [31:0] f1_young_pc_w;
    wire [31:0] f1_pc_capture_w;
    generate
        wire [31:0] f1_young_pc_a_w = sequential_pc_w;
        wire [31:0] f1_young_pc_b_w = fast1_target_w;
        wire [3:0] f1_young_pc_select_w;
        assign f1_young_pc_select_w[1] = fast1_taken_w;
        wire [7:0] f1_young_pc_copy1_q_w;
        wire unused_f1_young_pc_copy1_w = ^(f1_young_pc_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_young_pc_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{f1_young_pc_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{f1_young_pc_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(f1_young_pc_copy1_q_w)
        );
        assign f1_young_pc_select_w[2 +: 2] = f1_young_pc_copy1_q_w[1:0];
        wire [7:0] f1_young_pc0_q_w;
        wire unused_f1_young_pc0_w = ^(f1_young_pc0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_young_pc0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_young_pc_a_w[7:0]}),
            .data1_i({{0{1'b0}}, f1_young_pc_b_w[7:0]}),
            .select_i(f1_young_pc_select_w[2]),
            .data_o(f1_young_pc0_q_w)
        );
        assign f1_young_pc_w[7:0] = f1_young_pc0_q_w[7:0];
        wire [7:0] f1_young_pc8_q_w;
        wire unused_f1_young_pc8_w = ^(f1_young_pc8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_young_pc8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_young_pc_a_w[15:8]}),
            .data1_i({{0{1'b0}}, f1_young_pc_b_w[15:8]}),
            .select_i(f1_young_pc_select_w[2]),
            .data_o(f1_young_pc8_q_w)
        );
        assign f1_young_pc_w[15:8] = f1_young_pc8_q_w[7:0];
        wire [7:0] f1_young_pc16_q_w;
        wire unused_f1_young_pc16_w = ^(f1_young_pc16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_young_pc16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_young_pc_a_w[23:16]}),
            .data1_i({{0{1'b0}}, f1_young_pc_b_w[23:16]}),
            .select_i(f1_young_pc_select_w[3]),
            .data_o(f1_young_pc16_q_w)
        );
        assign f1_young_pc_w[23:16] = f1_young_pc16_q_w[7:0];
        wire [7:0] f1_young_pc24_q_w;
        wire unused_f1_young_pc24_w = ^(f1_young_pc24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_young_pc24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_young_pc_a_w[31:24]}),
            .data1_i({{0{1'b0}}, f1_young_pc_b_w[31:24]}),
            .select_i(f1_young_pc_select_w[3]),
            .data_o(f1_young_pc24_q_w)
        );
        assign f1_young_pc_w[31:24] = f1_young_pc24_q_w[7:0];
        wire unused_f1_young_pc_select_w = ^f1_young_pc_select_w;
        assign f1_young_pc_select_w[0] = 1'b0;
        wire [31:0] f1_old_pc_a_w = f1_young_pc_w;
        wire [31:0] f1_old_pc_b_w = fast0_target_w;
        wire [3:0] f1_old_pc_select_w;
        assign f1_old_pc_select_w[1] = fast0_taken_w;
        wire [7:0] f1_old_pc_copy1_q_w;
        wire unused_f1_old_pc_copy1_w = ^(f1_old_pc_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_old_pc_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{f1_old_pc_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{f1_old_pc_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(f1_old_pc_copy1_q_w)
        );
        assign f1_old_pc_select_w[2 +: 2] = f1_old_pc_copy1_q_w[1:0];
        wire [7:0] f1_old_pc0_q_w;
        wire unused_f1_old_pc0_w = ^(f1_old_pc0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_old_pc0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_old_pc_a_w[7:0]}),
            .data1_i({{0{1'b0}}, f1_old_pc_b_w[7:0]}),
            .select_i(f1_old_pc_select_w[2]),
            .data_o(f1_old_pc0_q_w)
        );
        assign fast_next_pc_w[7:0] = f1_old_pc0_q_w[7:0];
        wire [7:0] f1_old_pc8_q_w;
        wire unused_f1_old_pc8_w = ^(f1_old_pc8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_old_pc8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_old_pc_a_w[15:8]}),
            .data1_i({{0{1'b0}}, f1_old_pc_b_w[15:8]}),
            .select_i(f1_old_pc_select_w[2]),
            .data_o(f1_old_pc8_q_w)
        );
        assign fast_next_pc_w[15:8] = f1_old_pc8_q_w[7:0];
        wire [7:0] f1_old_pc16_q_w;
        wire unused_f1_old_pc16_w = ^(f1_old_pc16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_old_pc16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_old_pc_a_w[23:16]}),
            .data1_i({{0{1'b0}}, f1_old_pc_b_w[23:16]}),
            .select_i(f1_old_pc_select_w[3]),
            .data_o(f1_old_pc16_q_w)
        );
        assign fast_next_pc_w[23:16] = f1_old_pc16_q_w[7:0];
        wire [7:0] f1_old_pc24_q_w;
        wire unused_f1_old_pc24_w = ^(f1_old_pc24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_old_pc24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_old_pc_a_w[31:24]}),
            .data1_i({{0{1'b0}}, f1_old_pc_b_w[31:24]}),
            .select_i(f1_old_pc_select_w[3]),
            .data_o(f1_old_pc24_q_w)
        );
        assign fast_next_pc_w[31:24] = f1_old_pc24_q_w[7:0];
        wire unused_f1_old_pc_select_w = ^f1_old_pc_select_w;
        assign f1_old_pc_select_w[0] = 1'b0;
        wire [31:0] f1_pc_capture_a_w = recovery_pc_w;
        wire [31:0] f1_pc_capture_b_w = fast_next_pc_w;
        wire [3:0] f1_pc_capture_select_w;
        assign f1_pc_capture_select_w[1] = request_roles_w[REQUEST_LEAVES+7];
        wire [7:0] f1_pc_capture_copy1_q_w;
        wire unused_f1_pc_capture_copy1_w = ^(f1_pc_capture_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_pc_capture_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{f1_pc_capture_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{f1_pc_capture_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(f1_pc_capture_copy1_q_w)
        );
        assign f1_pc_capture_select_w[2 +: 2] = f1_pc_capture_copy1_q_w[1:0];
        wire [7:0] f1_pc_capture0_q_w;
        wire unused_f1_pc_capture0_w = ^(f1_pc_capture0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_pc_capture0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_pc_capture_a_w[7:0]}),
            .data1_i({{0{1'b0}}, f1_pc_capture_b_w[7:0]}),
            .select_i(f1_pc_capture_select_w[2]),
            .data_o(f1_pc_capture0_q_w)
        );
        assign f1_pc_capture_w[7:0] = f1_pc_capture0_q_w[7:0];
        wire [7:0] f1_pc_capture8_q_w;
        wire unused_f1_pc_capture8_w = ^(f1_pc_capture8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_pc_capture8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_pc_capture_a_w[15:8]}),
            .data1_i({{0{1'b0}}, f1_pc_capture_b_w[15:8]}),
            .select_i(f1_pc_capture_select_w[2]),
            .data_o(f1_pc_capture8_q_w)
        );
        assign f1_pc_capture_w[15:8] = f1_pc_capture8_q_w[7:0];
        wire [7:0] f1_pc_capture16_q_w;
        wire unused_f1_pc_capture16_w = ^(f1_pc_capture16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_pc_capture16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_pc_capture_a_w[23:16]}),
            .data1_i({{0{1'b0}}, f1_pc_capture_b_w[23:16]}),
            .select_i(f1_pc_capture_select_w[3]),
            .data_o(f1_pc_capture16_q_w)
        );
        assign f1_pc_capture_w[23:16] = f1_pc_capture16_q_w[7:0];
        wire [7:0] f1_pc_capture24_q_w;
        wire unused_f1_pc_capture24_w = ^(f1_pc_capture24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f1_pc_capture24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f1_pc_capture_a_w[31:24]}),
            .data1_i({{0{1'b0}}, f1_pc_capture_b_w[31:24]}),
            .select_i(f1_pc_capture_select_w[3]),
            .data_o(f1_pc_capture24_q_w)
        );
        assign f1_pc_capture_w[31:24] = f1_pc_capture24_q_w[7:0];
        wire unused_f1_pc_capture_select_w = ^f1_pc_capture_select_w;
        assign f1_pc_capture_select_w[0] = 1'b0;
    endgenerate

    generate
        begin : g_tage
            edrv32_cpu2_tage #(
                .ISSUE_WIDTH(ISSUE_WIDTH),
                .FPU_FORMAT(FPU_FORMAT)
            ) u_tage (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .f1_valid_i(request_roles_w[REQUEST_LEAVES+8]),
                .f1_pc_i(query_pc_w),
                .f2_valid_o(tage_valid_w),
                .f2_prediction_o(tage_prediction_w),
                .f2_alternate_o(tage_alternate_w),
                .f2_provider_o(tage_provider_w),
                .f2_indices_o(tage_indices_w),
                .f2_tags_o(tage_tags_w),
                .f2_base_indices_o(tage_base_w),
                .ex_predict_train_valid_i(ex_predict_train_valid_r &&
                    ex_predict_train_type_r == 3'd0),
                .ex_predict_train_tag_i(ex_predict_train_tag_r),
                .ex_predict_train_taken_i(ex_predict_train_taken_r),
                .ex_predict_train_token_i(ex_predict_train_token_r),
                .ex_predict_train_provider_i(ex_predict_train_provider_r),
                .ex_predict_train_prediction_i(ex_predict_train_prediction_r),
                .ex_predict_train_alternate_i(ex_predict_train_alternate_r),
                .ex_predict_train_index0_i(ex_predict_train_index0_r),
                .ex_predict_train_index1_i(ex_predict_train_index1_r),
                .ex_predict_train_index2_i(ex_predict_train_index2_r),
                .ex_predict_train_index3_i(ex_predict_train_index3_r),
                .ex_predict_train_tag0_i(ex_predict_train_tag0_r),
                .ex_predict_train_tag1_i(ex_predict_train_tag1_r),
                .ex_predict_train_tag2_i(ex_predict_train_tag2_r),
                .ex_predict_train_tag3_i(ex_predict_train_tag3_r),
                .ex_predict_train_base_index_i(ex_predict_train_base_index_r),
                .mem_predict_train_valid_i(mem_predict_train_valid_r &&
                    mem_predict_train_type_r == 3'd0),
                .mem_predict_train_tag_i(mem_predict_train_tag_r),
                .mem_predict_train_taken_i(mem_predict_train_taken_r),
                .mem_predict_train_token_i(mem_predict_train_token_r),
                .mem_predict_train_provider_i(mem_predict_train_provider_r),
                .mem_predict_train_prediction_i(mem_predict_train_prediction_r),
                .mem_predict_train_alternate_i(mem_predict_train_alternate_r),
                .mem_predict_train_index0_i(mem_predict_train_index0_r),
                .mem_predict_train_index1_i(mem_predict_train_index1_r),
                .mem_predict_train_index2_i(mem_predict_train_index2_r),
                .mem_predict_train_index3_i(mem_predict_train_index3_r),
                .mem_predict_train_tag0_i(mem_predict_train_tag0_r),
                .mem_predict_train_tag1_i(mem_predict_train_tag1_r),
                .mem_predict_train_tag2_i(mem_predict_train_tag2_r),
                .mem_predict_train_tag3_i(mem_predict_train_tag3_r),
                .mem_predict_train_base_index_i(mem_predict_train_base_index_r),
                .age_head_i(age_head_i),
                .cancel_valid_i(cancel_valid_i),
                .cancel_tag_i(cancel_tag_i)
            );
        end
    endgenerate



























    wire [31:0] context_head_base_pc_w;

    generate


        wire [63:0] context_head_select_w;
        assign context_head_select_w[1] = head_r;
        wire [7:0] context_head_copy1_q_w;
        wire unused_context_head_copy1_w = ^(context_head_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy1_q_w)
        );
        assign context_head_select_w[2 +: 2] = context_head_copy1_q_w[1:0];
        wire [7:0] context_head_copy2_q_w;
        wire unused_context_head_copy2_w = ^(context_head_copy2_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy2 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[2]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[2]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy2_q_w)
        );
        assign context_head_select_w[4 +: 2] = context_head_copy2_q_w[1:0];
        wire [7:0] context_head_copy3_q_w;
        wire unused_context_head_copy3_w = ^(context_head_copy3_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy3 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[3]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[3]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy3_q_w)
        );
        assign context_head_select_w[6 +: 2] = context_head_copy3_q_w[1:0];
        wire [7:0] context_head_copy4_q_w;
        wire unused_context_head_copy4_w = ^(context_head_copy4_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy4 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[4]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[4]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy4_q_w)
        );
        assign context_head_select_w[8 +: 2] = context_head_copy4_q_w[1:0];
        wire [7:0] context_head_copy5_q_w;
        wire unused_context_head_copy5_w = ^(context_head_copy5_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy5 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[5]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[5]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy5_q_w)
        );
        assign context_head_select_w[10 +: 2] = context_head_copy5_q_w[1:0];
        wire [7:0] context_head_copy6_q_w;
        wire unused_context_head_copy6_w = ^(context_head_copy6_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy6 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[6]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[6]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy6_q_w)
        );
        assign context_head_select_w[12 +: 2] = context_head_copy6_q_w[1:0];
        wire [7:0] context_head_copy7_q_w;
        wire unused_context_head_copy7_w = ^(context_head_copy7_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy7 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[7]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[7]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy7_q_w)
        );
        assign context_head_select_w[14 +: 2] = context_head_copy7_q_w[1:0];
        wire [7:0] context_head_copy8_q_w;
        wire unused_context_head_copy8_w = ^(context_head_copy8_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[8]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[8]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy8_q_w)
        );
        assign context_head_select_w[16 +: 2] = context_head_copy8_q_w[1:0];
        wire [7:0] context_head_copy9_q_w;
        wire unused_context_head_copy9_w = ^(context_head_copy9_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy9 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[9]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[9]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy9_q_w)
        );
        assign context_head_select_w[18 +: 2] = context_head_copy9_q_w[1:0];
        wire [7:0] context_head_copy10_q_w;
        wire unused_context_head_copy10_w = ^(context_head_copy10_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy10 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[10]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[10]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy10_q_w)
        );
        assign context_head_select_w[20 +: 2] = context_head_copy10_q_w[1:0];
        wire [7:0] context_head_copy11_q_w;
        wire unused_context_head_copy11_w = ^(context_head_copy11_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy11 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[11]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[11]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy11_q_w)
        );
        assign context_head_select_w[22 +: 2] = context_head_copy11_q_w[1:0];
        wire [7:0] context_head_copy12_q_w;
        wire unused_context_head_copy12_w = ^(context_head_copy12_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy12 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[12]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[12]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy12_q_w)
        );
        assign context_head_select_w[24 +: 2] = context_head_copy12_q_w[1:0];
        wire [7:0] context_head_copy13_q_w;
        wire unused_context_head_copy13_w = ^(context_head_copy13_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy13 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[13]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[13]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy13_q_w)
        );
        assign context_head_select_w[26 +: 2] = context_head_copy13_q_w[1:0];
        wire [7:0] context_head_copy14_q_w;
        wire unused_context_head_copy14_w = ^(context_head_copy14_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy14 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[14]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[14]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy14_q_w)
        );
        assign context_head_select_w[28 +: 2] = context_head_copy14_q_w[1:0];
        wire [7:0] context_head_copy15_q_w;
        wire unused_context_head_copy15_w = ^(context_head_copy15_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy15 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[15]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[15]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy15_q_w)
        );
        assign context_head_select_w[30 +: 2] = context_head_copy15_q_w[1:0];
        wire [7:0] context_head_copy16_q_w;
        wire unused_context_head_copy16_w = ^(context_head_copy16_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[16]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[16]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy16_q_w)
        );
        assign context_head_select_w[32 +: 2] = context_head_copy16_q_w[1:0];
        wire [7:0] context_head_copy17_q_w;
        wire unused_context_head_copy17_w = ^(context_head_copy17_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy17 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[17]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[17]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy17_q_w)
        );
        assign context_head_select_w[34 +: 2] = context_head_copy17_q_w[1:0];
        wire [7:0] context_head_copy18_q_w;
        wire unused_context_head_copy18_w = ^(context_head_copy18_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy18 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[18]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[18]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy18_q_w)
        );
        assign context_head_select_w[36 +: 2] = context_head_copy18_q_w[1:0];
        wire [7:0] context_head_copy19_q_w;
        wire unused_context_head_copy19_w = ^(context_head_copy19_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy19 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[19]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[19]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy19_q_w)
        );
        assign context_head_select_w[38 +: 2] = context_head_copy19_q_w[1:0];
        wire [7:0] context_head_copy20_q_w;
        wire unused_context_head_copy20_w = ^(context_head_copy20_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy20 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[20]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[20]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy20_q_w)
        );
        assign context_head_select_w[40 +: 2] = context_head_copy20_q_w[1:0];
        wire [7:0] context_head_copy21_q_w;
        wire unused_context_head_copy21_w = ^(context_head_copy21_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy21 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[21]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[21]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy21_q_w)
        );
        assign context_head_select_w[42 +: 2] = context_head_copy21_q_w[1:0];
        wire [7:0] context_head_copy22_q_w;
        wire unused_context_head_copy22_w = ^(context_head_copy22_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy22 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[22]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[22]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy22_q_w)
        );
        assign context_head_select_w[44 +: 2] = context_head_copy22_q_w[1:0];
        wire [7:0] context_head_copy23_q_w;
        wire unused_context_head_copy23_w = ^(context_head_copy23_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy23 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[23]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[23]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy23_q_w)
        );
        assign context_head_select_w[46 +: 2] = context_head_copy23_q_w[1:0];
        wire [7:0] context_head_copy24_q_w;
        wire unused_context_head_copy24_w = ^(context_head_copy24_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[24]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[24]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy24_q_w)
        );
        assign context_head_select_w[48 +: 2] = context_head_copy24_q_w[1:0];
        wire [7:0] context_head_copy25_q_w;
        wire unused_context_head_copy25_w = ^(context_head_copy25_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy25 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[25]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[25]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy25_q_w)
        );
        assign context_head_select_w[50 +: 2] = context_head_copy25_q_w[1:0];
        wire [7:0] context_head_copy26_q_w;
        wire unused_context_head_copy26_w = ^(context_head_copy26_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy26 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[26]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[26]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy26_q_w)
        );
        assign context_head_select_w[52 +: 2] = context_head_copy26_q_w[1:0];
        wire [7:0] context_head_copy27_q_w;
        wire unused_context_head_copy27_w = ^(context_head_copy27_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy27 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[27]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[27]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy27_q_w)
        );
        assign context_head_select_w[54 +: 2] = context_head_copy27_q_w[1:0];
        wire [7:0] context_head_copy28_q_w;
        wire unused_context_head_copy28_w = ^(context_head_copy28_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy28 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[28]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[28]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy28_q_w)
        );
        assign context_head_select_w[56 +: 2] = context_head_copy28_q_w[1:0];
        wire [7:0] context_head_copy29_q_w;
        wire unused_context_head_copy29_w = ^(context_head_copy29_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy29 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[29]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[29]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy29_q_w)
        );
        assign context_head_select_w[58 +: 2] = context_head_copy29_q_w[1:0];
        wire [7:0] context_head_copy30_q_w;
        wire unused_context_head_copy30_w = ^(context_head_copy30_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy30 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[30]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[30]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy30_q_w)
        );
        assign context_head_select_w[60 +: 2] = context_head_copy30_q_w[1:0];
        wire [7:0] context_head_copy31_q_w;
        wire unused_context_head_copy31_w = ^(context_head_copy31_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head_copy31 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_head_select_w[31]}}}),
            .data1_i({{6{1'b0}}, {2{context_head_select_w[31]}}}),
            .select_i(1'b0),
            .data_o(context_head_copy31_q_w)
        );
        assign context_head_select_w[62 +: 2] = context_head_copy31_q_w[1:0];
        wire [7:0] context_head0_q_w;
        wire unused_context_head0_w = ^(context_head0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_ras_top_w[7:0]}),
            .data1_i({{0{1'b0}}, saved_ras_top_w[39:32]}),
            .select_i(context_head_select_w[32]),
            .data_o(context_head0_q_w)
        );
        assign context_ras_top_w[7:0] = context_head0_q_w[7:0];
        wire [7:0] context_head8_q_w;
        wire unused_context_head8_w = ^(context_head8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_ras_top_w[15:8]}),
            .data1_i({{0{1'b0}}, saved_ras_top_w[47:40]}),
            .select_i(context_head_select_w[32]),
            .data_o(context_head8_q_w)
        );
        assign context_ras_top_w[15:8] = context_head8_q_w[7:0];
        wire [7:0] context_head16_q_w;
        wire unused_context_head16_w = ^(context_head16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_ras_top_w[23:16]}),
            .data1_i({{0{1'b0}}, saved_ras_top_w[55:48]}),
            .select_i(context_head_select_w[33]),
            .data_o(context_head16_q_w)
        );
        assign context_ras_top_w[23:16] = context_head16_q_w[7:0];
        wire [7:0] context_head24_q_w;
        wire unused_context_head24_w = ^(context_head24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_ras_top_w[31:24]}),
            .data1_i({{0{1'b0}}, saved_ras_top_w[63:56]}),
            .select_i(context_head_select_w[33]),
            .data_o(context_head24_q_w)
        );
        assign context_ras_top_w[31:24] = context_head24_q_w[7:0];
        wire [7:0] context_head32_q_w;
        wire unused_context_head32_w = ^(context_head32_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head32 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_tage_base_w[7:0]}),
            .data1_i({{0{1'b0}}, saved_1_tage_base_w[19:12]}),
            .select_i(context_head_select_w[34]),
            .data_o(context_head32_q_w)
        );
        assign context_1_tage_base_w[7:0] = context_head32_q_w[7:0];
        wire [7:0] context_head40_q_w;
        wire unused_context_head40_w = ^(context_head40_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head40 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_1_tage_tags_w[3:0],saved_1_tage_base_w[11:8]}}),
            .data1_i({{0{1'b0}}, {saved_1_tage_tags_w[43:40],saved_1_tage_base_w[23:20]}}),
            .select_i(context_head_select_w[34]),
            .data_o(context_head40_q_w)
        );
        assign {context_1_tage_tags_w[3:0],context_1_tage_base_w[11:8]} = context_head40_q_w[7:0];
        wire [7:0] context_head48_q_w;
        wire unused_context_head48_w = ^(context_head48_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head48 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_tage_tags_w[11:4]}),
            .data1_i({{0{1'b0}}, saved_1_tage_tags_w[51:44]}),
            .select_i(context_head_select_w[35]),
            .data_o(context_head48_q_w)
        );
        assign context_1_tage_tags_w[11:4] = context_head48_q_w[7:0];
        wire [7:0] context_head56_q_w;
        wire unused_context_head56_w = ^(context_head56_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head56 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_tage_tags_w[19:12]}),
            .data1_i({{0{1'b0}}, saved_1_tage_tags_w[59:52]}),
            .select_i(context_head_select_w[35]),
            .data_o(context_head56_q_w)
        );
        assign context_1_tage_tags_w[19:12] = context_head56_q_w[7:0];
        wire [7:0] context_head64_q_w;
        wire unused_context_head64_w = ^(context_head64_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head64 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_tage_tags_w[27:20]}),
            .data1_i({{0{1'b0}}, saved_1_tage_tags_w[67:60]}),
            .select_i(context_head_select_w[36]),
            .data_o(context_head64_q_w)
        );
        assign context_1_tage_tags_w[27:20] = context_head64_q_w[7:0];
        wire [7:0] context_head72_q_w;
        wire unused_context_head72_w = ^(context_head72_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head72 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_tage_tags_w[35:28]}),
            .data1_i({{0{1'b0}}, saved_1_tage_tags_w[75:68]}),
            .select_i(context_head_select_w[36]),
            .data_o(context_head72_q_w)
        );
        assign context_1_tage_tags_w[35:28] = context_head72_q_w[7:0];
        wire [7:0] context_head80_q_w;
        wire unused_context_head80_w = ^(context_head80_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head80 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_1_tage_indices_w[3:0],saved_1_tage_tags_w[39:36]}}),
            .data1_i({{0{1'b0}}, {saved_1_tage_indices_w[39:36],saved_1_tage_tags_w[79:76]}}),
            .select_i(context_head_select_w[37]),
            .data_o(context_head80_q_w)
        );
        assign {context_1_tage_indices_w[3:0],context_1_tage_tags_w[39:36]} =
            context_head80_q_w[7:0];
        wire [7:0] context_head88_q_w;
        wire unused_context_head88_w = ^(context_head88_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head88 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_tage_indices_w[11:4]}),
            .data1_i({{0{1'b0}}, saved_1_tage_indices_w[47:40]}),
            .select_i(context_head_select_w[37]),
            .data_o(context_head88_q_w)
        );
        assign context_1_tage_indices_w[11:4] = context_head88_q_w[7:0];
        wire [7:0] context_head96_q_w;
        wire unused_context_head96_w = ^(context_head96_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head96 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_tage_indices_w[19:12]}),
            .data1_i({{0{1'b0}}, saved_1_tage_indices_w[55:48]}),
            .select_i(context_head_select_w[38]),
            .data_o(context_head96_q_w)
        );
        assign context_1_tage_indices_w[19:12] = context_head96_q_w[7:0];
        wire [7:0] context_head104_q_w;
        wire unused_context_head104_w = ^(context_head104_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head104 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_tage_indices_w[27:20]}),
            .data1_i({{0{1'b0}}, saved_1_tage_indices_w[63:56]}),
            .select_i(context_head_select_w[38]),
            .data_o(context_head104_q_w)
        );
        assign context_1_tage_indices_w[27:20] = context_head104_q_w[7:0];
        wire [7:0] context_head112_q_w;
        wire unused_context_head112_w = ^(context_head112_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head112 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_tage_indices_w[35:28]}),
            .data1_i({{0{1'b0}}, saved_1_tage_indices_w[71:64]}),
            .select_i(context_head_select_w[39]),
            .data_o(context_head112_q_w)
        );
        assign context_1_tage_indices_w[35:28] = context_head112_q_w[7:0];
        wire [7:0] context_head120_q_w;
        wire unused_context_head120_w = ^(context_head120_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head120 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_1_fast_index_w[2:0],saved_1_tage_prediction_w[0],
                saved_1_tage_alternate_w[0],saved_1_tage_provider_w[2:0]}}),
            .data1_i({{0{1'b0}}, {saved_1_fast_index_w[14:12],saved_1_tage_prediction_w[1],
                saved_1_tage_alternate_w[1],saved_1_tage_provider_w[5:3]}}),
            .select_i(context_head_select_w[39]),
            .data_o(context_head120_q_w)
        );
        assign {context_1_fast_index_w[2:0],context_1_tage_prediction_w,context_1_tage_alternate_w,
            context_1_tage_provider_w[2:0]} = context_head120_q_w[7:0];
        wire [7:0] context_head128_q_w;
        wire unused_context_head128_w = ^(context_head128_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head128 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_fast_index_w[10:3]}),
            .data1_i({{0{1'b0}}, saved_1_fast_index_w[22:15]}),
            .select_i(context_head_select_w[40]),
            .data_o(context_head128_q_w)
        );
        assign context_1_fast_index_w[10:3] = context_head128_q_w[7:0];
        wire [7:0] context_head136_q_w;
        wire unused_context_head136_w = ^(context_head136_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head136 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_1_target_w[3:0],saved_1_type_w[2:0],
                saved_1_fast_index_w[11]}}),
            .data1_i({{0{1'b0}}, {saved_1_target_w[35:32],saved_1_type_w[5:3],
                saved_1_fast_index_w[23]}}),
            .select_i(context_head_select_w[40]),
            .data_o(context_head136_q_w)
        );
        assign {context_1_target_w[3:0],context_1_type_w[2:0],context_1_fast_index_w[11]} =
            context_head136_q_w[7:0];
        wire [7:0] context_head144_q_w;
        wire unused_context_head144_w = ^(context_head144_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head144 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_target_w[11:4]}),
            .data1_i({{0{1'b0}}, saved_1_target_w[43:36]}),
            .select_i(context_head_select_w[41]),
            .data_o(context_head144_q_w)
        );
        assign context_1_target_w[11:4] = context_head144_q_w[7:0];
        wire [7:0] context_head152_q_w;
        wire unused_context_head152_w = ^(context_head152_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head152 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_target_w[19:12]}),
            .data1_i({{0{1'b0}}, saved_1_target_w[51:44]}),
            .select_i(context_head_select_w[41]),
            .data_o(context_head152_q_w)
        );
        assign context_1_target_w[19:12] = context_head152_q_w[7:0];
        wire [7:0] context_head160_q_w;
        wire unused_context_head160_w = ^(context_head160_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head160 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_1_target_w[27:20]}),
            .data1_i({{0{1'b0}}, saved_1_target_w[59:52]}),
            .select_i(context_head_select_w[42]),
            .data_o(context_head160_q_w)
        );
        assign context_1_target_w[27:20] = context_head160_q_w[7:0];
        wire [7:0] context_head168_q_w;
        wire unused_context_head168_w = ^(context_head168_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head168 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_0_tage_base_w[1:0],saved_1_hit_w[0],saved_1_taken_w[0],
                saved_1_target_w[31:28]}}),
            .data1_i({{0{1'b0}}, {saved_0_tage_base_w[13:12],saved_1_hit_w[1],saved_1_taken_w[1],
                saved_1_target_w[63:60]}}),
            .select_i(context_head_select_w[42]),
            .data_o(context_head168_q_w)
        );
        assign {context_0_tage_base_w[1:0],context_1_hit_w,context_1_taken_w,
            context_1_target_w[31:28]} = context_head168_q_w[7:0];
        wire [7:0] context_head176_q_w;
        wire unused_context_head176_w = ^(context_head176_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head176 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_tage_base_w[9:2]}),
            .data1_i({{0{1'b0}}, saved_0_tage_base_w[21:14]}),
            .select_i(context_head_select_w[43]),
            .data_o(context_head176_q_w)
        );
        assign context_0_tage_base_w[9:2] = context_head176_q_w[7:0];
        wire [7:0] context_head184_q_w;
        wire unused_context_head184_w = ^(context_head184_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head184 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_0_tage_tags_w[5:0],saved_0_tage_base_w[11:10]}}),
            .data1_i({{0{1'b0}}, {saved_0_tage_tags_w[45:40],saved_0_tage_base_w[23:22]}}),
            .select_i(context_head_select_w[43]),
            .data_o(context_head184_q_w)
        );
        assign {context_0_tage_tags_w[5:0],context_0_tage_base_w[11:10]} = context_head184_q_w[7:0];
        wire [7:0] context_head192_q_w;
        wire unused_context_head192_w = ^(context_head192_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head192 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_tage_tags_w[13:6]}),
            .data1_i({{0{1'b0}}, saved_0_tage_tags_w[53:46]}),
            .select_i(context_head_select_w[44]),
            .data_o(context_head192_q_w)
        );
        assign context_0_tage_tags_w[13:6] = context_head192_q_w[7:0];
        wire [7:0] context_head200_q_w;
        wire unused_context_head200_w = ^(context_head200_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head200 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_tage_tags_w[21:14]}),
            .data1_i({{0{1'b0}}, saved_0_tage_tags_w[61:54]}),
            .select_i(context_head_select_w[44]),
            .data_o(context_head200_q_w)
        );
        assign context_0_tage_tags_w[21:14] = context_head200_q_w[7:0];
        wire [7:0] context_head208_q_w;
        wire unused_context_head208_w = ^(context_head208_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head208 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_tage_tags_w[29:22]}),
            .data1_i({{0{1'b0}}, saved_0_tage_tags_w[69:62]}),
            .select_i(context_head_select_w[45]),
            .data_o(context_head208_q_w)
        );
        assign context_0_tage_tags_w[29:22] = context_head208_q_w[7:0];
        wire [7:0] context_head216_q_w;
        wire unused_context_head216_w = ^(context_head216_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head216 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_tage_tags_w[37:30]}),
            .data1_i({{0{1'b0}}, saved_0_tage_tags_w[77:70]}),
            .select_i(context_head_select_w[45]),
            .data_o(context_head216_q_w)
        );
        assign context_0_tage_tags_w[37:30] = context_head216_q_w[7:0];
        wire [7:0] context_head224_q_w;
        wire unused_context_head224_w = ^(context_head224_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head224 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_0_tage_indices_w[5:0],saved_0_tage_tags_w[39:38]}}),
            .data1_i({{0{1'b0}}, {saved_0_tage_indices_w[41:36],saved_0_tage_tags_w[79:78]}}),
            .select_i(context_head_select_w[46]),
            .data_o(context_head224_q_w)
        );
        assign {context_0_tage_indices_w[5:0],context_0_tage_tags_w[39:38]} =
            context_head224_q_w[7:0];
        wire [7:0] context_head232_q_w;
        wire unused_context_head232_w = ^(context_head232_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head232 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_tage_indices_w[13:6]}),
            .data1_i({{0{1'b0}}, saved_0_tage_indices_w[49:42]}),
            .select_i(context_head_select_w[46]),
            .data_o(context_head232_q_w)
        );
        assign context_0_tage_indices_w[13:6] = context_head232_q_w[7:0];
        wire [7:0] context_head240_q_w;
        wire unused_context_head240_w = ^(context_head240_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head240 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_tage_indices_w[21:14]}),
            .data1_i({{0{1'b0}}, saved_0_tage_indices_w[57:50]}),
            .select_i(context_head_select_w[47]),
            .data_o(context_head240_q_w)
        );
        assign context_0_tage_indices_w[21:14] = context_head240_q_w[7:0];
        wire [7:0] context_head248_q_w;
        wire unused_context_head248_w = ^(context_head248_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head248 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_tage_indices_w[29:22]}),
            .data1_i({{0{1'b0}}, saved_0_tage_indices_w[65:58]}),
            .select_i(context_head_select_w[47]),
            .data_o(context_head248_q_w)
        );
        assign context_0_tage_indices_w[29:22] = context_head248_q_w[7:0];
        wire [7:0] context_head256_q_w;
        wire unused_context_head256_w = ^(context_head256_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head256 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_0_tage_provider_w[1:0],saved_0_tage_indices_w[35:30]}}),
            .data1_i({{0{1'b0}}, {saved_0_tage_provider_w[4:3],saved_0_tage_indices_w[71:66]}}),
            .select_i(context_head_select_w[48]),
            .data_o(context_head256_q_w)
        );
        assign {context_0_tage_provider_w[1:0],context_0_tage_indices_w[35:30]} =
            context_head256_q_w[7:0];
        wire [7:0] context_head264_q_w;
        wire unused_context_head264_w = ^(context_head264_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head264 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_0_ras_ptr_w[0],saved_0_ras_count_w[3:0],
                saved_0_tage_prediction_w[0],saved_0_tage_alternate_w[0],
                saved_0_tage_provider_w[2]}}),
            .data1_i({{0{1'b0}}, {saved_0_ras_ptr_w[3],saved_0_ras_count_w[7:4],
                saved_0_tage_prediction_w[1],saved_0_tage_alternate_w[1],
                saved_0_tage_provider_w[5]}}),
            .select_i(context_head_select_w[48]),
            .data_o(context_head264_q_w)
        );
        assign {context_0_ras_ptr_w[0],context_0_ras_count_w[3:0],context_0_tage_prediction_w,
            context_0_tage_alternate_w,context_0_tage_provider_w[2]} = context_head264_q_w[7:0];
        wire [7:0] context_head272_q_w;
        wire unused_context_head272_w = ^(context_head272_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head272 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_0_fast_index_w[5:0],saved_0_ras_ptr_w[2:1]}}),
            .data1_i({{0{1'b0}}, {saved_0_fast_index_w[17:12],saved_0_ras_ptr_w[5:4]}}),
            .select_i(context_head_select_w[49]),
            .data_o(context_head272_q_w)
        );
        assign {context_0_fast_index_w[5:0],context_0_ras_ptr_w[2:1]} = context_head272_q_w[7:0];
        wire [7:0] context_head280_q_w;
        wire unused_context_head280_w = ^(context_head280_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head280 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_0_type_w[1:0],saved_0_fast_index_w[11:6]}}),
            .data1_i({{0{1'b0}}, {saved_0_type_w[4:3],saved_0_fast_index_w[23:18]}}),
            .select_i(context_head_select_w[49]),
            .data_o(context_head280_q_w)
        );
        assign {context_0_type_w[1:0],context_0_fast_index_w[11:6]} = context_head280_q_w[7:0];
        wire [7:0] context_head288_q_w;
        wire unused_context_head288_w = ^(context_head288_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head288 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_0_target_w[6:0],saved_0_type_w[2]}}),
            .data1_i({{0{1'b0}}, {saved_0_target_w[38:32],saved_0_type_w[5]}}),
            .select_i(context_head_select_w[50]),
            .data_o(context_head288_q_w)
        );
        assign {context_0_target_w[6:0],context_0_type_w[2]} = context_head288_q_w[7:0];
        wire [7:0] context_head296_q_w;
        wire unused_context_head296_w = ^(context_head296_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head296 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_target_w[14:7]}),
            .data1_i({{0{1'b0}}, saved_0_target_w[46:39]}),
            .select_i(context_head_select_w[50]),
            .data_o(context_head296_q_w)
        );
        assign context_0_target_w[14:7] = context_head296_q_w[7:0];
        wire [7:0] context_head304_q_w;
        wire unused_context_head304_w = ^(context_head304_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head304 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_target_w[22:15]}),
            .data1_i({{0{1'b0}}, saved_0_target_w[54:47]}),
            .select_i(context_head_select_w[51]),
            .data_o(context_head304_q_w)
        );
        assign context_0_target_w[22:15] = context_head304_q_w[7:0];
        wire [7:0] context_head312_q_w;
        wire unused_context_head312_w = ^(context_head312_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head312 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_0_target_w[30:23]}),
            .data1_i({{0{1'b0}}, saved_0_target_w[62:55]}),
            .select_i(context_head_select_w[51]),
            .data_o(context_head312_q_w)
        );
        assign context_0_target_w[30:23] = context_head312_q_w[7:0];
        wire [7:0] context_head320_q_w;
        wire unused_context_head320_w = ^(context_head320_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head320 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_fast_next_w[4:0],saved_0_hit_w[0],saved_0_taken_w[0],
                saved_0_target_w[31]}}),
            .data1_i({{0{1'b0}}, {saved_fast_next_w[36:32],saved_0_hit_w[1],saved_0_taken_w[1],
                saved_0_target_w[63]}}),
            .select_i(context_head_select_w[52]),
            .data_o(context_head320_q_w)
        );
        assign {context_fast_next_w[4:0],context_0_hit_w,context_0_taken_w,
            context_0_target_w[31]} = context_head320_q_w[7:0];
        wire [7:0] context_head328_q_w;
        wire unused_context_head328_w = ^(context_head328_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head328 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_fast_next_w[12:5]}),
            .data1_i({{0{1'b0}}, saved_fast_next_w[44:37]}),
            .select_i(context_head_select_w[52]),
            .data_o(context_head328_q_w)
        );
        assign context_fast_next_w[12:5] = context_head328_q_w[7:0];
        wire [7:0] context_head336_q_w;
        wire unused_context_head336_w = ^(context_head336_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head336 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_fast_next_w[20:13]}),
            .data1_i({{0{1'b0}}, saved_fast_next_w[52:45]}),
            .select_i(context_head_select_w[53]),
            .data_o(context_head336_q_w)
        );
        assign context_fast_next_w[20:13] = context_head336_q_w[7:0];
        wire [7:0] context_head344_q_w;
        wire unused_context_head344_w = ^(context_head344_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head344 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_fast_next_w[28:21]}),
            .data1_i({{0{1'b0}}, saved_fast_next_w[60:53]}),
            .select_i(context_head_select_w[53]),
            .data_o(context_head344_q_w)
        );
        assign context_fast_next_w[28:21] = context_head344_q_w[7:0];
        wire [7:0] context_head352_q_w;
        wire unused_context_head352_w = ^(context_head352_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head352 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, {saved_base_pc_w[3:0],saved_skip_w[0],saved_fast_next_w[31:29]}}),
            .data1_i({{0{1'b0}}, {saved_base_pc_w[35:32],saved_skip_w[1],
                saved_fast_next_w[63:61]}}),
            .select_i(context_head_select_w[54]),
            .data_o(context_head352_q_w)
        );
        assign {context_head_base_pc_w[3:0],context_skip_w,context_fast_next_w[31:29]} =
            context_head352_q_w[7:0];
        wire [7:0] context_head360_q_w;
        wire unused_context_head360_w = ^(context_head360_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head360 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_base_pc_w[11:4]}),
            .data1_i({{0{1'b0}}, saved_base_pc_w[43:36]}),
            .select_i(context_head_select_w[54]),
            .data_o(context_head360_q_w)
        );
        assign context_head_base_pc_w[11:4] = context_head360_q_w[7:0];
        wire [7:0] context_head368_q_w;
        wire unused_context_head368_w = ^(context_head368_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head368 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_base_pc_w[19:12]}),
            .data1_i({{0{1'b0}}, saved_base_pc_w[51:44]}),
            .select_i(context_head_select_w[55]),
            .data_o(context_head368_q_w)
        );
        assign context_head_base_pc_w[19:12] = context_head368_q_w[7:0];
        wire [7:0] context_head376_q_w;
        wire unused_context_head376_w = ^(context_head376_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head376 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, saved_base_pc_w[27:20]}),
            .data1_i({{0{1'b0}}, saved_base_pc_w[59:52]}),
            .select_i(context_head_select_w[55]),
            .data_o(context_head376_q_w)
        );
        assign context_head_base_pc_w[27:20] = context_head376_q_w[7:0];
        wire [7:0] context_head384_q_w;
        wire unused_context_head384_w = ^(context_head384_q_w >> 4);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_head384 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{4{1'b0}}, saved_base_pc_w[31:28]}),
            .data1_i({{4{1'b0}}, saved_base_pc_w[63:60]}),
            .select_i(context_head_select_w[56]),
            .data_o(context_head384_q_w)
        );
        assign context_head_base_pc_w[31:28] = context_head384_q_w[3:0];
        wire unused_context_head_select_w = ^context_head_select_w;
        assign context_head_select_w[0] = 1'b0;
    endgenerate
    // W1 already captures an eight-byte aligned F1 query base.
    assign context_base_pc_w = ISSUE_WIDTH == 1 ?
    {context_head_base_pc_w[31:3],3'd0} : context_head_base_pc_w;
    wire unused_context_head_base_pc_w = ^context_head_base_pc_w[2:0];

    wire predict_current_w = predict_slot_valid_r && predict_slot_r == head_r;
    wire [185:0] current_prediction_data_w;
    generate
        wire [185:0] current_prediction_a_w = {context_0_tage_prediction_w,
            context_0_tage_alternate_w,context_0_tage_provider_w,context_0_tage_indices_w,
            context_0_tage_tags_w,context_0_tage_base_w,context_1_tage_prediction_w,
            context_1_tage_alternate_w,context_1_tage_provider_w,context_1_tage_indices_w,
            context_1_tage_tags_w,context_1_tage_base_w};
        wire [185:0] current_prediction_b_w = {tage_prediction_w[1*0 +: 1],
            tage_alternate_w[1*0 +: 1],tage_provider_w[3*0 +: 3],tage_indices_w[36*0 +: 36],
            tage_tags_w[40*0 +: 40],
            tage_base_w[12*0 +: 12],tage_prediction_w[1*1 +: 1],tage_alternate_w[1*1 +: 1],
            tage_provider_w[3*1 +: 3],tage_indices_w[36*1 +: 36],tage_tags_w[40*1 +: 40],
            tage_base_w[12*1 +: 12]};
        wire [31:0] current_prediction_select_w;
        assign current_prediction_select_w[1] = predict_current_w;
        wire [7:0] current_prediction_copy1_q_w;
        wire unused_current_prediction_copy1_w = ^(current_prediction_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy1_q_w)
        );
        assign current_prediction_select_w[2 +: 2] = current_prediction_copy1_q_w[1:0];
        wire [7:0] current_prediction_copy2_q_w;
        wire unused_current_prediction_copy2_w = ^(current_prediction_copy2_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy2 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[2]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[2]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy2_q_w)
        );
        assign current_prediction_select_w[4 +: 2] = current_prediction_copy2_q_w[1:0];
        wire [7:0] current_prediction_copy3_q_w;
        wire unused_current_prediction_copy3_w = ^(current_prediction_copy3_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy3 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[3]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[3]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy3_q_w)
        );
        assign current_prediction_select_w[6 +: 2] = current_prediction_copy3_q_w[1:0];
        wire [7:0] current_prediction_copy4_q_w;
        wire unused_current_prediction_copy4_w = ^(current_prediction_copy4_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy4 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[4]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[4]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy4_q_w)
        );
        assign current_prediction_select_w[8 +: 2] = current_prediction_copy4_q_w[1:0];
        wire [7:0] current_prediction_copy5_q_w;
        wire unused_current_prediction_copy5_w = ^(current_prediction_copy5_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy5 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[5]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[5]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy5_q_w)
        );
        assign current_prediction_select_w[10 +: 2] = current_prediction_copy5_q_w[1:0];
        wire [7:0] current_prediction_copy6_q_w;
        wire unused_current_prediction_copy6_w = ^(current_prediction_copy6_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy6 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[6]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[6]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy6_q_w)
        );
        assign current_prediction_select_w[12 +: 2] = current_prediction_copy6_q_w[1:0];
        wire [7:0] current_prediction_copy7_q_w;
        wire unused_current_prediction_copy7_w = ^(current_prediction_copy7_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy7 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[7]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[7]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy7_q_w)
        );
        assign current_prediction_select_w[14 +: 2] = current_prediction_copy7_q_w[1:0];
        wire [7:0] current_prediction_copy8_q_w;
        wire unused_current_prediction_copy8_w = ^(current_prediction_copy8_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[8]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[8]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy8_q_w)
        );
        assign current_prediction_select_w[16 +: 2] = current_prediction_copy8_q_w[1:0];
        wire [7:0] current_prediction_copy9_q_w;
        wire unused_current_prediction_copy9_w = ^(current_prediction_copy9_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy9 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[9]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[9]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy9_q_w)
        );
        assign current_prediction_select_w[18 +: 2] = current_prediction_copy9_q_w[1:0];
        wire [7:0] current_prediction_copy10_q_w;
        wire unused_current_prediction_copy10_w = ^(current_prediction_copy10_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy10 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[10]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[10]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy10_q_w)
        );
        assign current_prediction_select_w[20 +: 2] = current_prediction_copy10_q_w[1:0];
        wire [7:0] current_prediction_copy11_q_w;
        wire unused_current_prediction_copy11_w = ^(current_prediction_copy11_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy11 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[11]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[11]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy11_q_w)
        );
        assign current_prediction_select_w[22 +: 2] = current_prediction_copy11_q_w[1:0];
        wire [7:0] current_prediction_copy12_q_w;
        wire unused_current_prediction_copy12_w = ^(current_prediction_copy12_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy12 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[12]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[12]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy12_q_w)
        );
        assign current_prediction_select_w[24 +: 2] = current_prediction_copy12_q_w[1:0];
        wire [7:0] current_prediction_copy13_q_w;
        wire unused_current_prediction_copy13_w = ^(current_prediction_copy13_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy13 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[13]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[13]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy13_q_w)
        );
        assign current_prediction_select_w[26 +: 2] = current_prediction_copy13_q_w[1:0];
        wire [7:0] current_prediction_copy14_q_w;
        wire unused_current_prediction_copy14_w = ^(current_prediction_copy14_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy14 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[14]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[14]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy14_q_w)
        );
        assign current_prediction_select_w[28 +: 2] = current_prediction_copy14_q_w[1:0];
        wire [7:0] current_prediction_copy15_q_w;
        wire unused_current_prediction_copy15_w = ^(current_prediction_copy15_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_current_prediction_copy15 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{current_prediction_select_w[15]}}}),
            .data1_i({{6{1'b0}}, {2{current_prediction_select_w[15]}}}),
            .select_i(1'b0),
            .data_o(current_prediction_copy15_q_w)
        );
        assign current_prediction_select_w[30 +: 2] = current_prediction_copy15_q_w[1:0];
        wire [7:0] current_prediction0_q_w;
        wire unused_current_prediction0_w = ^(current_prediction0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[7:0]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[7:0]}),
            .select_i(current_prediction_select_w[16]),
            .data_o(current_prediction0_q_w)
        );
        assign current_prediction_data_w[7:0] = current_prediction0_q_w[7:0];
        wire [7:0] current_prediction8_q_w;
        wire unused_current_prediction8_w = ^(current_prediction8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[15:8]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[15:8]}),
            .select_i(current_prediction_select_w[16]),
            .data_o(current_prediction8_q_w)
        );
        assign current_prediction_data_w[15:8] = current_prediction8_q_w[7:0];
        wire [7:0] current_prediction16_q_w;
        wire unused_current_prediction16_w = ^(current_prediction16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[23:16]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[23:16]}),
            .select_i(current_prediction_select_w[17]),
            .data_o(current_prediction16_q_w)
        );
        assign current_prediction_data_w[23:16] = current_prediction16_q_w[7:0];
        wire [7:0] current_prediction24_q_w;
        wire unused_current_prediction24_w = ^(current_prediction24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[31:24]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[31:24]}),
            .select_i(current_prediction_select_w[17]),
            .data_o(current_prediction24_q_w)
        );
        assign current_prediction_data_w[31:24] = current_prediction24_q_w[7:0];
        wire [7:0] current_prediction32_q_w;
        wire unused_current_prediction32_w = ^(current_prediction32_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction32 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[39:32]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[39:32]}),
            .select_i(current_prediction_select_w[18]),
            .data_o(current_prediction32_q_w)
        );
        assign current_prediction_data_w[39:32] = current_prediction32_q_w[7:0];
        wire [7:0] current_prediction40_q_w;
        wire unused_current_prediction40_w = ^(current_prediction40_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction40 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[47:40]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[47:40]}),
            .select_i(current_prediction_select_w[18]),
            .data_o(current_prediction40_q_w)
        );
        assign current_prediction_data_w[47:40] = current_prediction40_q_w[7:0];
        wire [7:0] current_prediction48_q_w;
        wire unused_current_prediction48_w = ^(current_prediction48_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction48 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[55:48]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[55:48]}),
            .select_i(current_prediction_select_w[19]),
            .data_o(current_prediction48_q_w)
        );
        assign current_prediction_data_w[55:48] = current_prediction48_q_w[7:0];
        wire [7:0] current_prediction56_q_w;
        wire unused_current_prediction56_w = ^(current_prediction56_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction56 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[63:56]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[63:56]}),
            .select_i(current_prediction_select_w[19]),
            .data_o(current_prediction56_q_w)
        );
        assign current_prediction_data_w[63:56] = current_prediction56_q_w[7:0];
        wire [7:0] current_prediction64_q_w;
        wire unused_current_prediction64_w = ^(current_prediction64_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction64 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[71:64]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[71:64]}),
            .select_i(current_prediction_select_w[20]),
            .data_o(current_prediction64_q_w)
        );
        assign current_prediction_data_w[71:64] = current_prediction64_q_w[7:0];
        wire [7:0] current_prediction72_q_w;
        wire unused_current_prediction72_w = ^(current_prediction72_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction72 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[79:72]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[79:72]}),
            .select_i(current_prediction_select_w[20]),
            .data_o(current_prediction72_q_w)
        );
        assign current_prediction_data_w[79:72] = current_prediction72_q_w[7:0];
        wire [7:0] current_prediction80_q_w;
        wire unused_current_prediction80_w = ^(current_prediction80_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction80 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[87:80]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[87:80]}),
            .select_i(current_prediction_select_w[21]),
            .data_o(current_prediction80_q_w)
        );
        assign current_prediction_data_w[87:80] = current_prediction80_q_w[7:0];
        wire [7:0] current_prediction88_q_w;
        wire unused_current_prediction88_w = ^(current_prediction88_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction88 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[95:88]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[95:88]}),
            .select_i(current_prediction_select_w[21]),
            .data_o(current_prediction88_q_w)
        );
        assign current_prediction_data_w[95:88] = current_prediction88_q_w[7:0];
        wire [7:0] current_prediction96_q_w;
        wire unused_current_prediction96_w = ^(current_prediction96_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction96 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[103:96]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[103:96]}),
            .select_i(current_prediction_select_w[22]),
            .data_o(current_prediction96_q_w)
        );
        assign current_prediction_data_w[103:96] = current_prediction96_q_w[7:0];
        wire [7:0] current_prediction104_q_w;
        wire unused_current_prediction104_w = ^(current_prediction104_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction104 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[111:104]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[111:104]}),
            .select_i(current_prediction_select_w[22]),
            .data_o(current_prediction104_q_w)
        );
        assign current_prediction_data_w[111:104] = current_prediction104_q_w[7:0];
        wire [7:0] current_prediction112_q_w;
        wire unused_current_prediction112_w = ^(current_prediction112_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction112 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[119:112]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[119:112]}),
            .select_i(current_prediction_select_w[23]),
            .data_o(current_prediction112_q_w)
        );
        assign current_prediction_data_w[119:112] = current_prediction112_q_w[7:0];
        wire [7:0] current_prediction120_q_w;
        wire unused_current_prediction120_w = ^(current_prediction120_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction120 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[127:120]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[127:120]}),
            .select_i(current_prediction_select_w[23]),
            .data_o(current_prediction120_q_w)
        );
        assign current_prediction_data_w[127:120] = current_prediction120_q_w[7:0];
        wire [7:0] current_prediction128_q_w;
        wire unused_current_prediction128_w = ^(current_prediction128_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction128 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[135:128]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[135:128]}),
            .select_i(current_prediction_select_w[24]),
            .data_o(current_prediction128_q_w)
        );
        assign current_prediction_data_w[135:128] = current_prediction128_q_w[7:0];
        wire [7:0] current_prediction136_q_w;
        wire unused_current_prediction136_w = ^(current_prediction136_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction136 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[143:136]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[143:136]}),
            .select_i(current_prediction_select_w[24]),
            .data_o(current_prediction136_q_w)
        );
        assign current_prediction_data_w[143:136] = current_prediction136_q_w[7:0];
        wire [7:0] current_prediction144_q_w;
        wire unused_current_prediction144_w = ^(current_prediction144_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction144 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[151:144]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[151:144]}),
            .select_i(current_prediction_select_w[25]),
            .data_o(current_prediction144_q_w)
        );
        assign current_prediction_data_w[151:144] = current_prediction144_q_w[7:0];
        wire [7:0] current_prediction152_q_w;
        wire unused_current_prediction152_w = ^(current_prediction152_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction152 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[159:152]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[159:152]}),
            .select_i(current_prediction_select_w[25]),
            .data_o(current_prediction152_q_w)
        );
        assign current_prediction_data_w[159:152] = current_prediction152_q_w[7:0];
        wire [7:0] current_prediction160_q_w;
        wire unused_current_prediction160_w = ^(current_prediction160_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction160 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[167:160]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[167:160]}),
            .select_i(current_prediction_select_w[26]),
            .data_o(current_prediction160_q_w)
        );
        assign current_prediction_data_w[167:160] = current_prediction160_q_w[7:0];
        wire [7:0] current_prediction168_q_w;
        wire unused_current_prediction168_w = ^(current_prediction168_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction168 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[175:168]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[175:168]}),
            .select_i(current_prediction_select_w[26]),
            .data_o(current_prediction168_q_w)
        );
        assign current_prediction_data_w[175:168] = current_prediction168_q_w[7:0];
        wire [7:0] current_prediction176_q_w;
        wire unused_current_prediction176_w = ^(current_prediction176_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction176 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, current_prediction_a_w[183:176]}),
            .data1_i({{0{1'b0}}, current_prediction_b_w[183:176]}),
            .select_i(current_prediction_select_w[27]),
            .data_o(current_prediction176_q_w)
        );
        assign current_prediction_data_w[183:176] = current_prediction176_q_w[7:0];
        wire [7:0] current_prediction184_q_w;
        wire unused_current_prediction184_w = ^(current_prediction184_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_current_prediction184 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, current_prediction_a_w[185:184]}),
            .data1_i({{6{1'b0}}, current_prediction_b_w[185:184]}),
            .select_i(current_prediction_select_w[27]),
            .data_o(current_prediction184_q_w)
        );
        assign current_prediction_data_w[185:184] = current_prediction184_q_w[1:0];
        wire unused_current_prediction_select_w = ^current_prediction_select_w;
        assign current_prediction_select_w[0] = 1'b0;
    endgenerate
    assign {current0_prediction_w,current0_alternate_w,current0_provider_w,current0_indices_w,
        current0_tags_w,current0_base_w,current1_prediction_w,current1_alternate_w,
        current1_provider_w,current1_indices_w,current1_tags_w,current1_base_w} =
        current_prediction_data_w;
    generate
        for (slot = 0; slot < 2; slot = slot + 1) begin : g_context
            localparam SLOT = (slot != 0);
            wire prediction_capture_w = predict_slot_valid_r && predict_slot_r == SLOT;
            localparam PREDICTION_CAPTURE_LEAVES = 32;
            wire [63:0] prediction_capture_regions_w;
            assign prediction_capture_regions_w[0] = 1'b0;
            assign prediction_capture_regions_w[1] = prediction_capture_w;
            wire unused_prediction_capture_regions_w = ^prediction_capture_regions_w;
            genvar prediction_capture_node;
            for (prediction_capture_node=1; prediction_capture_node<32;
                prediction_capture_node=prediction_capture_node+1) begin :
                g_prediction_capture_regions
                wire [7:0] prediction_capture_copy_q_w;
                wire unused_prediction_capture_copy_w = ^(prediction_capture_copy_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_prediction_capture_copy (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}},
                        {2{prediction_capture_regions_w[prediction_capture_node]}}}),
                    .data1_i({{6{1'b0}},
                        {2{prediction_capture_regions_w[prediction_capture_node]}}}),
                    .select_i(1'b0),
                    .data_o(prediction_capture_copy_q_w)
                );
                assign prediction_capture_regions_w[2*prediction_capture_node +: 2] =
                    prediction_capture_copy_q_w[1:0];
            end

            wire request_capture_w = request_roles_w[REQUEST_LEAVES+9] && request_slot_w == SLOT;
            localparam REQUEST_CAPTURE_LEAVES = 32;
            wire [63:0] request_capture_regions_w;
            assign request_capture_regions_w[0] = 1'b0;
            assign request_capture_regions_w[1] = request_capture_w;
            wire unused_request_capture_regions_w = ^request_capture_regions_w;
            genvar request_capture_node;
            for (request_capture_node=1; request_capture_node<32;
                request_capture_node=request_capture_node+1) begin : g_request_capture_regions
                wire [7:0] request_capture_copy_q_w;
                wire unused_request_capture_copy_w = ^(request_capture_copy_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_request_capture_copy (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{request_capture_regions_w[request_capture_node]}}}),
                    .data1_i({{6{1'b0}}, {2{request_capture_regions_w[request_capture_node]}}}),
                    .select_i(1'b0),
                    .data_o(request_capture_copy_q_w)
                );
                assign request_capture_regions_w[2*request_capture_node +: 2] =
                    request_capture_copy_q_w[1:0];
            end

            genvar top_half;
            for (top_half = 0; top_half < 2; top_half = top_half + 1) begin : g_ras_top
                reg [15:0] data_r;
                always @(posedge clk_i) begin
                    if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+0+top_half])
                        data_r <= fast0_ras_top_w[16*top_half +: 16];
                end
                assign saved_ras_top_w[32*slot+16*top_half +: 16] = data_r;
            end

            wire [32-1:0] base_pc_r;
            wire [32-1:0] base_pc_capture_w;
            assign base_pc_capture_w = query_pc_w;
            genvar base_pc_part;
            for (base_pc_part = 0; base_pc_part < (32+15)/16;
                base_pc_part = base_pc_part + 1) begin : g_base_pc_slice
                localparam WIDTH = (32-16*base_pc_part < 16) ?
                    32-16*base_pc_part : 16;
                reg [WIDTH-1:0] data_r;
                always @(posedge clk_i) begin
                    if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+2+base_pc_part])
                        data_r <= base_pc_capture_w[16*base_pc_part +: WIDTH];
                end
                assign base_pc_r[16*base_pc_part +: WIDTH] = data_r;
            end
            assign saved_base_pc_w[32*slot +: 32] = base_pc_r;
            reg [1-1:0] skip_r;
            always @(posedge clk_i) begin
                if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+4])
                    skip_r <= query_skip_w;
            end
            assign saved_skip_w[1*slot +: 1] = skip_r;
            wire [32-1:0] fast_next_r;
            wire [32-1:0] fast_next_capture_w;
            assign fast_next_capture_w = fast_next_pc_w;
            genvar fast_next_part;
            for (fast_next_part = 0; fast_next_part < (32+15)/16;
                fast_next_part = fast_next_part + 1) begin : g_fast_next_slice
                localparam WIDTH = (32-16*fast_next_part < 16) ?
                    32-16*fast_next_part : 16;
                reg [WIDTH-1:0] data_r;
                always @(posedge clk_i) begin
                    if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+5+fast_next_part])
                        data_r <= fast_next_capture_w[16*fast_next_part +: WIDTH];
                end
                assign fast_next_r[16*fast_next_part +: WIDTH] = data_r;
            end
            assign saved_fast_next_w[32*slot +: 32] = fast_next_r;
            reg [1-1:0] word0_hit_r;
            always @(posedge clk_i) begin
                if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+7])
                    word0_hit_r <= fast0_hit_w;
            end
            assign saved_0_hit_w[1*slot +: 1] = word0_hit_r;
            reg [1-1:0] word0_taken_r;
            always @(posedge clk_i) begin
                if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+8])
                    word0_taken_r <= fast0_taken_w;
            end
            assign saved_0_taken_w[1*slot +: 1] = word0_taken_r;
            wire [32-1:0] word0_target_r;
            wire [32-1:0] word0_target_capture_w;
            assign word0_target_capture_w = fast0_target_w;
            genvar word0_target_part;
            for (word0_target_part = 0; word0_target_part < (32+15)/16;
                word0_target_part = word0_target_part + 1) begin : g_word0_target_slice
                localparam WIDTH = (32-16*word0_target_part < 16) ?
                    32-16*word0_target_part : 16;
                reg [WIDTH-1:0] data_r;
                always @(posedge clk_i) begin
                    if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+9+word0_target_part])
                        data_r <= word0_target_capture_w[16*word0_target_part +: WIDTH];
                end
                assign word0_target_r[16*word0_target_part +: WIDTH] = data_r;
            end
            assign saved_0_target_w[32*slot +: 32] = word0_target_r;
            reg [3-1:0] word0_type_r;
            always @(posedge clk_i) begin
                if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+11])
                    word0_type_r <= fast0_type_w;
            end
            assign saved_0_type_w[3*slot +: 3] = word0_type_r;
            reg [12-1:0] word0_fast_index_r;
            always @(posedge clk_i) begin
                if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+12])
                    word0_fast_index_r <= fast0_fast_index_w;
            end
            assign saved_0_fast_index_w[12*slot +: 12] = word0_fast_index_r;
            wire [RAS_PTR_BITS-1:0] word0_ras_ptr_r;
            wire [RAS_PTR_BITS-1:0] word0_ras_ptr_capture_w;
            assign word0_ras_ptr_capture_w = fast0_ras_ptr_w;
            genvar word0_ras_ptr_part;
            for (word0_ras_ptr_part = 0; word0_ras_ptr_part < (RAS_PTR_BITS+15)/16;
                word0_ras_ptr_part = word0_ras_ptr_part + 1) begin : g_word0_ras_ptr_slice
                localparam WIDTH = (RAS_PTR_BITS-16*word0_ras_ptr_part < 16) ?
                    RAS_PTR_BITS-16*word0_ras_ptr_part : 16;
                reg [WIDTH-1:0] data_r;
                always @(posedge clk_i) begin
                    if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+13+word0_ras_ptr_part])
                        data_r <= word0_ras_ptr_capture_w[16*word0_ras_ptr_part +: WIDTH];
                end
                assign word0_ras_ptr_r[16*word0_ras_ptr_part +: WIDTH] = data_r;
            end
            assign saved_0_ras_ptr_w[RAS_PTR_BITS*slot +: RAS_PTR_BITS] = word0_ras_ptr_r;
            wire [RAS_COUNT_BITS-1:0] word0_ras_count_r;
            wire [RAS_COUNT_BITS-1:0] word0_ras_count_capture_w;
            assign word0_ras_count_capture_w = fast0_ras_count_w;
            genvar word0_ras_count_part;
            for (word0_ras_count_part = 0; word0_ras_count_part < (RAS_COUNT_BITS+15)/16;
                word0_ras_count_part = word0_ras_count_part + 1) begin : g_word0_ras_count_slice
                localparam WIDTH = (RAS_COUNT_BITS-16*word0_ras_count_part < 16) ?
                    RAS_COUNT_BITS-16*word0_ras_count_part : 16;
                reg [WIDTH-1:0] data_r;
                always @(posedge clk_i) begin
                    if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+14+word0_ras_count_part])
                        data_r <= word0_ras_count_capture_w[16*word0_ras_count_part +: WIDTH];
                end
                assign word0_ras_count_r[16*word0_ras_count_part +: WIDTH] = data_r;
            end
            assign saved_0_ras_count_w[RAS_COUNT_BITS*slot +: RAS_COUNT_BITS] = word0_ras_count_r;
            reg [1-1:0] word0_tage_prediction_r;
            always @(posedge clk_i) begin
                if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+0])
                    word0_tage_prediction_r <= tage_prediction_w[1*0 +: 1];
            end
            assign saved_0_tage_prediction_w[1*slot +: 1] = word0_tage_prediction_r;
            reg [1-1:0] word0_tage_alternate_r;
            always @(posedge clk_i) begin
                if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+1])
                    word0_tage_alternate_r <= tage_alternate_w[1*0 +: 1];
            end
            assign saved_0_tage_alternate_w[1*slot +: 1] = word0_tage_alternate_r;
            reg [3-1:0] word0_tage_provider_r;
            always @(posedge clk_i) begin
                if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+2])
                    word0_tage_provider_r <= tage_provider_w[3*0 +: 3];
            end
            assign saved_0_tage_provider_w[3*slot +: 3] = word0_tage_provider_r;
            wire [36-1:0] word0_tage_indices_r;
            wire [36-1:0] word0_tage_indices_capture_w;
            assign word0_tage_indices_capture_w = tage_indices_w[36*0 +: 36];
            genvar word0_tage_indices_part;
            for (word0_tage_indices_part = 0; word0_tage_indices_part < (36+15)/16;
                word0_tage_indices_part = word0_tage_indices_part + 1) begin :
                    g_word0_tage_indices_slice
                localparam WIDTH = (36-16*word0_tage_indices_part < 16) ?
                    36-16*word0_tage_indices_part : 16;
                reg [WIDTH-1:0] data_r;
                always @(posedge clk_i) begin
                    if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+3+
                        word0_tage_indices_part])
                        data_r <= word0_tage_indices_capture_w[16*word0_tage_indices_part +: WIDTH];
                end
                assign word0_tage_indices_r[16*word0_tage_indices_part +: WIDTH] = data_r;
            end
            assign saved_0_tage_indices_w[36*slot +: 36] = word0_tage_indices_r;
            wire [40-1:0] word0_tage_tags_r;
            wire [40-1:0] word0_tage_tags_capture_w;
            assign word0_tage_tags_capture_w = tage_tags_w[40*0 +: 40];
            genvar word0_tage_tags_part;
            for (word0_tage_tags_part = 0; word0_tage_tags_part < (40+15)/16;
                word0_tage_tags_part = word0_tage_tags_part + 1) begin : g_word0_tage_tags_slice
                localparam WIDTH = (40-16*word0_tage_tags_part < 16) ?
                    40-16*word0_tage_tags_part : 16;
                reg [WIDTH-1:0] data_r;
                always @(posedge clk_i) begin
                    if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+6+
                        word0_tage_tags_part])
                        data_r <= word0_tage_tags_capture_w[16*word0_tage_tags_part +: WIDTH];
                end
                assign word0_tage_tags_r[16*word0_tage_tags_part +: WIDTH] = data_r;
            end
            assign saved_0_tage_tags_w[40*slot +: 40] = word0_tage_tags_r;
            reg [12-1:0] word0_tage_base_r;
            always @(posedge clk_i) begin
                if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+9])
                    word0_tage_base_r <= tage_base_w[12*0 +: 12];
            end
            assign saved_0_tage_base_w[12*slot +: 12] = word0_tage_base_r;
            reg [1-1:0] word1_hit_r;
            always @(posedge clk_i) begin
                if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+15])
                    word1_hit_r <= fast1_hit_w;
            end
            assign saved_1_hit_w[1*slot +: 1] = word1_hit_r;
            reg [1-1:0] word1_taken_r;
            always @(posedge clk_i) begin
                if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+16])
                    word1_taken_r <= fast1_taken_w;
            end
            assign saved_1_taken_w[1*slot +: 1] = word1_taken_r;
            wire [32-1:0] word1_target_r;
            wire [32-1:0] word1_target_capture_w;
            assign word1_target_capture_w = fast1_target_w;
            genvar word1_target_part;
            for (word1_target_part = 0; word1_target_part < (32+15)/16;
                word1_target_part = word1_target_part + 1) begin : g_word1_target_slice
                localparam WIDTH = (32-16*word1_target_part < 16) ?
                    32-16*word1_target_part : 16;
                reg [WIDTH-1:0] data_r;
                always @(posedge clk_i) begin
                    if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+17+word1_target_part])
                        data_r <= word1_target_capture_w[16*word1_target_part +: WIDTH];
                end
                assign word1_target_r[16*word1_target_part +: WIDTH] = data_r;
            end
            assign saved_1_target_w[32*slot +: 32] = word1_target_r;
            reg [3-1:0] word1_type_r;
            always @(posedge clk_i) begin
                if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+19])
                    word1_type_r <= fast1_type_w;
            end
            assign saved_1_type_w[3*slot +: 3] = word1_type_r;
            reg [12-1:0] word1_fast_index_r;
            always @(posedge clk_i) begin
                if (request_capture_regions_w[REQUEST_CAPTURE_LEAVES+20])
                    word1_fast_index_r <= fast1_fast_index_w;
            end
            assign saved_1_fast_index_w[12*slot +: 12] = word1_fast_index_r;
            reg [1-1:0] word1_tage_prediction_r;
            always @(posedge clk_i) begin
                if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+10])
                    word1_tage_prediction_r <= tage_prediction_w[1*1 +: 1];
            end
            assign saved_1_tage_prediction_w[1*slot +: 1] = word1_tage_prediction_r;
            reg [1-1:0] word1_tage_alternate_r;
            always @(posedge clk_i) begin
                if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+11])
                    word1_tage_alternate_r <= tage_alternate_w[1*1 +: 1];
            end
            assign saved_1_tage_alternate_w[1*slot +: 1] = word1_tage_alternate_r;
            reg [3-1:0] word1_tage_provider_r;
            always @(posedge clk_i) begin
                if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+12])
                    word1_tage_provider_r <= tage_provider_w[3*1 +: 3];
            end
            assign saved_1_tage_provider_w[3*slot +: 3] = word1_tage_provider_r;
            wire [36-1:0] word1_tage_indices_r;
            wire [36-1:0] word1_tage_indices_capture_w;
            assign word1_tage_indices_capture_w = tage_indices_w[36*1 +: 36];
            genvar word1_tage_indices_part;
            for (word1_tage_indices_part = 0; word1_tage_indices_part < (36+15)/16;
                word1_tage_indices_part = word1_tage_indices_part + 1) begin :
                    g_word1_tage_indices_slice
                localparam WIDTH = (36-16*word1_tage_indices_part < 16) ?
                    36-16*word1_tage_indices_part : 16;
                reg [WIDTH-1:0] data_r;
                always @(posedge clk_i) begin
                    if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+13+
                        word1_tage_indices_part])
                        data_r <= word1_tage_indices_capture_w[16*word1_tage_indices_part +: WIDTH];
                end
                assign word1_tage_indices_r[16*word1_tage_indices_part +: WIDTH] = data_r;
            end
            assign saved_1_tage_indices_w[36*slot +: 36] = word1_tage_indices_r;
            wire [40-1:0] word1_tage_tags_r;
            wire [40-1:0] word1_tage_tags_capture_w;
            assign word1_tage_tags_capture_w = tage_tags_w[40*1 +: 40];
            genvar word1_tage_tags_part;
            for (word1_tage_tags_part = 0; word1_tage_tags_part < (40+15)/16;
                word1_tage_tags_part = word1_tage_tags_part + 1) begin : g_word1_tage_tags_slice
                localparam WIDTH = (40-16*word1_tage_tags_part < 16) ?
                    40-16*word1_tage_tags_part : 16;
                reg [WIDTH-1:0] data_r;
                always @(posedge clk_i) begin
                    if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+16+
                        word1_tage_tags_part])
                        data_r <= word1_tage_tags_capture_w[16*word1_tage_tags_part +: WIDTH];
                end
                assign word1_tage_tags_r[16*word1_tage_tags_part +: WIDTH] = data_r;
            end
            assign saved_1_tage_tags_w[40*slot +: 40] = word1_tage_tags_r;
            reg [12-1:0] word1_tage_base_r;
            always @(posedge clk_i) begin
                if (prediction_capture_regions_w[PREDICTION_CAPTURE_LEAVES+19])
                    word1_tage_base_r <= tage_base_w[12*1 +: 12];
            end
            assign saved_1_tage_base_w[12*slot +: 12] = word1_tage_base_r;
        end
    endgenerate
    wire [1:0] way0_regions_w;
    wire [1:0] fetch_way0_w;
    wire [7:0] way0_regions_q_w;
    wire unused_way0_regions_w = ^(way0_regions_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_way0_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ic_resp_bank0_way_hit_i[1]}}}),
        .data1_i({{6{1'b0}}, {2{ic_resp_bank0_way_hit_i[1]}}}),
        .select_i(1'b0),
        .data_o(way0_regions_q_w)
    );
    assign way0_regions_w = way0_regions_q_w[1:0];
    assign fetch_way0_w = {way0_regions_w[0],ic_resp_bank0_way_hit_i[0]};
    wire [1:0] way1_regions_w;
    wire [1:0] fetch_way1_w;
    wire [7:0] way1_regions_q_w;
    wire unused_way1_regions_w = ^(way1_regions_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_way1_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ic_resp_bank1_way_hit_i[1]}}}),
        .data1_i({{6{1'b0}}, {2{ic_resp_bank1_way_hit_i[1]}}}),
        .select_i(1'b0),
        .data_o(way1_regions_q_w)
    );
    assign way1_regions_w = way1_regions_q_w[1:0];
    assign fetch_way1_w = {way1_regions_w[0],ic_resp_bank1_way_hit_i[0]};
    // Decode a direct JAL before ID captures the F2 result (model d_penalty=1).
    wire [31:0] physical0_instr_w;
    wire [1:0] direct_phys0_copies_w;
    wire [7:0] direct_phys0_copy_q_w;
    wire unused_direct_phys0_copy_w = ^(direct_phys0_copy_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_phys0_copy (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{way0_regions_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{way0_regions_w[1]}}}),
        .select_i(1'b0),
        .data_o(direct_phys0_copy_q_w)
    );
    assign direct_phys0_copies_w = direct_phys0_copy_q_w[1:0];
    wire [7:0] direct_phys00_q_w;
    wire unused_direct_phys00_w = ^(direct_phys00_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_phys00 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ic_resp_bank0_way0_instr_i[7:0]}),
        .data1_i({{0{1'b0}}, ic_resp_bank0_way1_instr_i[7:0]}),
        .select_i(direct_phys0_copies_w[0]),
        .data_o(direct_phys00_q_w)
    );
    assign physical0_instr_w[7:0] = direct_phys00_q_w[7:0];
    wire [7:0] direct_phys08_q_w;
    wire unused_direct_phys08_w = ^(direct_phys08_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_phys08 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ic_resp_bank0_way0_instr_i[15:8]}),
        .data1_i({{0{1'b0}}, ic_resp_bank0_way1_instr_i[15:8]}),
        .select_i(direct_phys0_copies_w[0]),
        .data_o(direct_phys08_q_w)
    );
    assign physical0_instr_w[15:8] = direct_phys08_q_w[7:0];
    wire [7:0] direct_phys016_q_w;
    wire unused_direct_phys016_w = ^(direct_phys016_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_phys016 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ic_resp_bank0_way0_instr_i[23:16]}),
        .data1_i({{0{1'b0}}, ic_resp_bank0_way1_instr_i[23:16]}),
        .select_i(direct_phys0_copies_w[1]),
        .data_o(direct_phys016_q_w)
    );
    assign physical0_instr_w[23:16] = direct_phys016_q_w[7:0];
    wire [7:0] direct_phys024_q_w;
    wire unused_direct_phys024_w = ^(direct_phys024_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_phys024 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ic_resp_bank0_way0_instr_i[31:24]}),
        .data1_i({{0{1'b0}}, ic_resp_bank0_way1_instr_i[31:24]}),
        .select_i(direct_phys0_copies_w[1]),
        .data_o(direct_phys024_q_w)
    );
    assign physical0_instr_w[31:24] = direct_phys024_q_w[7:0];

    wire [31:0] physical1_instr_w;
    wire [1:0] direct_phys1_copies_w;
    wire [7:0] direct_phys1_copy_q_w;
    wire unused_direct_phys1_copy_w = ^(direct_phys1_copy_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_phys1_copy (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{way1_regions_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{way1_regions_w[1]}}}),
        .select_i(1'b0),
        .data_o(direct_phys1_copy_q_w)
    );
    assign direct_phys1_copies_w = direct_phys1_copy_q_w[1:0];
    wire [7:0] direct_phys10_q_w;
    wire unused_direct_phys10_w = ^(direct_phys10_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_phys10 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ic_resp_bank1_way0_instr_i[7:0]}),
        .data1_i({{0{1'b0}}, ic_resp_bank1_way1_instr_i[7:0]}),
        .select_i(direct_phys1_copies_w[0]),
        .data_o(direct_phys10_q_w)
    );
    assign physical1_instr_w[7:0] = direct_phys10_q_w[7:0];
    wire [7:0] direct_phys18_q_w;
    wire unused_direct_phys18_w = ^(direct_phys18_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_phys18 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ic_resp_bank1_way0_instr_i[15:8]}),
        .data1_i({{0{1'b0}}, ic_resp_bank1_way1_instr_i[15:8]}),
        .select_i(direct_phys1_copies_w[0]),
        .data_o(direct_phys18_q_w)
    );
    assign physical1_instr_w[15:8] = direct_phys18_q_w[7:0];
    wire [7:0] direct_phys116_q_w;
    wire unused_direct_phys116_w = ^(direct_phys116_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_phys116 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ic_resp_bank1_way0_instr_i[23:16]}),
        .data1_i({{0{1'b0}}, ic_resp_bank1_way1_instr_i[23:16]}),
        .select_i(direct_phys1_copies_w[1]),
        .data_o(direct_phys116_q_w)
    );
    assign physical1_instr_w[23:16] = direct_phys116_q_w[7:0];
    wire [7:0] direct_phys124_q_w;
    wire unused_direct_phys124_w = ^(direct_phys124_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_phys124 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ic_resp_bank1_way0_instr_i[31:24]}),
        .data1_i({{0{1'b0}}, ic_resp_bank1_way1_instr_i[31:24]}),
        .select_i(direct_phys1_copies_w[1]),
        .data_o(direct_phys124_q_w)
    );
    assign physical1_instr_w[31:24] = direct_phys124_q_w[7:0];

    wire [63:0] decoded_instr_w;
    generate
        wire [63:0] direct_order_a_w = {{0{1'b0}}, {physical1_instr_w,physical0_instr_w}};
        wire [63:0] direct_order_b_w = {{0{1'b0}}, {physical0_instr_w,physical1_instr_w}};
        wire [63:0] direct_order_q_w;
        wire unused_direct_order_w = ^(direct_order_q_w >> 64);
        genvar direct_order_part;
        for (direct_order_part = 0; direct_order_part < 4; direct_order_part =
            direct_order_part+1) begin : g_direct_order
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(direct_order_a_w[16*direct_order_part +: 16]),
                .data1_i(direct_order_b_w[16*direct_order_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i(context_base_pc_w[2]),
                .data_o(direct_order_q_w[16*direct_order_part +: 16])
            );
        end
        assign decoded_instr_w = direct_order_q_w[63:0];
    endgenerate

    wire [1:0] direct_jal_w;
    wire [3:0] direct_jal_regions_w;
    wire [1:0] raw_jal_w;
    wire [1:0] direct_hit_w = {context_1_hit_w, context_0_hit_w};
    wire [63:0] direct_target_w;
    wire [5:0] decoded_type_w;
    genvar decode_word;
    generate
        for (decode_word = 0; decode_word < 2; decode_word = decode_word+1) begin : g_direct
            wire [31:0] instr_w;
            wire [31:0] pc_w;
            wire link_w;
            assign instr_w = decoded_instr_w[32*decode_word +: 32];
            assign pc_w = context_base_pc_w + 4*decode_word;
            wire [7:0] jal_unequal_w = {1'b0, (instr_w[6:0] ^ 7'b1101111)} + 8'h7f;
            wire unused_jal_w = ^jal_unequal_w[6:0];
            assign raw_jal_w[decode_word] = !jal_unequal_w[7];
            wire [7:0] direct_jal_q_w;
            wire unused_direct_jal_w = ^(direct_jal_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_direct_jal (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{raw_jal_w[decode_word]}}}),
                .data1_i({{6{1'b0}}, 2'b00}),
                .select_i(direct_hit_w[decode_word]),
                .data_o(direct_jal_q_w)
            );
            assign direct_jal_regions_w[2*decode_word +: 2] = direct_jal_q_w[1:0];
            assign direct_jal_w[decode_word] = direct_jal_regions_w[2*decode_word+1];

            assign link_w = instr_w[11:7] == 5'd1 || instr_w[11:7] == 5'd5;
            assign decoded_type_w[3*decode_word +: 3] = link_w ? 3'd3 : 3'd1;
            assign direct_target_w[32*decode_word +: 32] = pc_w +
                {{11{instr_w[31]}}, instr_w[31], instr_w[19:12], instr_w[20],
                instr_w[30:21], 1'b0};
        end
    endgenerate
    assign context0_pc_w = context_base_pc_w;
    generate
        wire [7:0] pred_taken0_q_w;
        wire unused_pred_taken0_w = ^(pred_taken0_q_w >> 1);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_taken0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{7{1'b0}}, 1'b0}),
            .data1_i({{7{1'b0}}, (context0_raw_taken_w || direct_jal_w[0])}),
            .select_i(word0_control_w),
            .data_o(pred_taken0_q_w)
        );
        assign context0_predict_taken_w = pred_taken0_q_w[0:0];
    endgenerate

    assign context0_raw_taken_w = (context_0_hit_w && context_0_type_w == 3'd0) ?
    current0_prediction_w : context_0_taken_w;
    wire [31:0] direct_target0_word_w = direct_target_w[0 +: 32];
    wire [1:0] pred_target_raw0_copies_w;
    wire [7:0] pred_target_raw0_copy_q_w;
    wire unused_pred_target_raw0_copy_w = ^(pred_target_raw0_copy_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_target_raw0_copy (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{direct_jal_regions_w[0]}}}),
        .data1_i({{6{1'b0}}, {2{direct_jal_regions_w[0]}}}),
        .select_i(1'b0),
        .data_o(pred_target_raw0_copy_q_w)
    );
    assign pred_target_raw0_copies_w = pred_target_raw0_copy_q_w[1:0];
    wire [7:0] pred_target_raw00_q_w;
    wire unused_pred_target_raw00_w = ^(pred_target_raw00_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_target_raw00 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, context_0_target_w[7:0]}),
        .data1_i({{0{1'b0}}, direct_target0_word_w[7:0]}),
        .select_i(pred_target_raw0_copies_w[0]),
        .data_o(pred_target_raw00_q_w)
    );
    assign context0_predict_target_w[7:0] = pred_target_raw00_q_w[7:0];
    wire [7:0] pred_target_raw08_q_w;
    wire unused_pred_target_raw08_w = ^(pred_target_raw08_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_target_raw08 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, context_0_target_w[15:8]}),
        .data1_i({{0{1'b0}}, direct_target0_word_w[15:8]}),
        .select_i(pred_target_raw0_copies_w[0]),
        .data_o(pred_target_raw08_q_w)
    );
    assign context0_predict_target_w[15:8] = pred_target_raw08_q_w[7:0];
    wire [7:0] pred_target_raw016_q_w;
    wire unused_pred_target_raw016_w = ^(pred_target_raw016_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_target_raw016 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, context_0_target_w[23:16]}),
        .data1_i({{0{1'b0}}, direct_target0_word_w[23:16]}),
        .select_i(pred_target_raw0_copies_w[1]),
        .data_o(pred_target_raw016_q_w)
    );
    assign context0_predict_target_w[23:16] = pred_target_raw016_q_w[7:0];
    wire [7:0] pred_target_raw024_q_w;
    wire unused_pred_target_raw024_w = ^(pred_target_raw024_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_target_raw024 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, context_0_target_w[31:24]}),
        .data1_i({{0{1'b0}}, direct_target0_word_w[31:24]}),
        .select_i(pred_target_raw0_copies_w[1]),
        .data_o(pred_target_raw024_q_w)
    );
    assign context0_predict_target_w[31:24] = pred_target_raw024_q_w[7:0];

    assign context0_predict_token_w = context_0_hit_w && context_0_type_w
        == 3'd0;
    assign context0_predict_provider_w = current0_provider_w;
    assign context0_predict_alternate_w = current0_alternate_w;
    assign context0_predict_index0_w = current0_indices_w[0 +: 9];
    assign context0_predict_index1_w = current0_indices_w[9 +: 9];
    assign context0_predict_index2_w = current0_indices_w[18 +: 9];
    assign context0_predict_index3_w = current0_indices_w[27 +: 9];
    assign context0_predict_tag0_w = current0_tags_w[0 +: 10];
    assign context0_predict_tag1_w = current0_tags_w[10 +: 10];
    assign context0_predict_tag2_w = current0_tags_w[20 +: 10];
    assign context0_predict_tag3_w = current0_tags_w[30 +: 10];
    assign context0_predict_base_index_w = current0_base_w;
    assign context0_predict_fast_index_w = context_0_fast_index_w;
    assign context0_ras_ptr_w = context_0_ras_ptr_w;
    assign context0_ras_count_w = context_0_ras_count_w;






    assign context1_pc_w = context_base_pc_w + 32'd4;
    generate
        wire [7:0] pred_taken1_q_w;
        wire unused_pred_taken1_w = ^(pred_taken1_q_w >> 1);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_taken1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{7{1'b0}}, 1'b0}),
            .data1_i({{7{1'b0}}, (context1_raw_taken_w || direct_jal_w[1])}),
            .select_i(word1_control_w),
            .data_o(pred_taken1_q_w)
        );
        assign context1_predict_taken_w = pred_taken1_q_w[0:0];
    endgenerate

    assign context1_raw_taken_w = (context_1_hit_w && context_1_type_w == 3'd0) ?
    current1_prediction_w : context_1_taken_w;
    wire [31:0] context1_saved_target_w;
    generate
        wire [31:0] return_target1_a_w = {{0{1'b0}}, context_1_target_w};
        wire [31:0] return_target1_b_w = {{0{1'b0}}, context_ras_top_w};
        wire [31:0] return_target1_q_w;
        wire unused_return_target1_w = ^(return_target1_q_w >> 32);
        genvar return_target1_part;
        for (return_target1_part = 0; return_target1_part < 2; return_target1_part =
            return_target1_part+1) begin : g_return_target1
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_mux (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(return_target1_a_w[16*return_target1_part +: 16]),
                .data1_i(return_target1_b_w[16*return_target1_part +: 16]),
                .live_i(1'b1),
                .known_way1_i(1'b0),
                .late_way1_i((context_1_type_w == 3'd4 || context_1_type_w == 3'd5) &&
                    context_0_ras_count_w != 0),
                .data_o(return_target1_q_w[16*return_target1_part +: 16])
            );
        end
        assign context1_saved_target_w = return_target1_q_w[31:0];
    endgenerate
    wire [31:0] direct_target1_word_w = direct_target_w[32 +: 32];
    wire [1:0] pred_target_raw1_copies_w;
    wire [7:0] pred_target_raw1_copy_q_w;
    wire unused_pred_target_raw1_copy_w = ^(pred_target_raw1_copy_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_target_raw1_copy (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{direct_jal_regions_w[2]}}}),
        .data1_i({{6{1'b0}}, {2{direct_jal_regions_w[2]}}}),
        .select_i(1'b0),
        .data_o(pred_target_raw1_copy_q_w)
    );
    assign pred_target_raw1_copies_w = pred_target_raw1_copy_q_w[1:0];
    wire [7:0] pred_target_raw10_q_w;
    wire unused_pred_target_raw10_w = ^(pred_target_raw10_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_target_raw10 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, context1_saved_target_w[7:0]}),
        .data1_i({{0{1'b0}}, direct_target1_word_w[7:0]}),
        .select_i(pred_target_raw1_copies_w[0]),
        .data_o(pred_target_raw10_q_w)
    );
    assign context1_predict_target_w[7:0] = pred_target_raw10_q_w[7:0];
    wire [7:0] pred_target_raw18_q_w;
    wire unused_pred_target_raw18_w = ^(pred_target_raw18_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_target_raw18 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, context1_saved_target_w[15:8]}),
        .data1_i({{0{1'b0}}, direct_target1_word_w[15:8]}),
        .select_i(pred_target_raw1_copies_w[0]),
        .data_o(pred_target_raw18_q_w)
    );
    assign context1_predict_target_w[15:8] = pred_target_raw18_q_w[7:0];
    wire [7:0] pred_target_raw116_q_w;
    wire unused_pred_target_raw116_w = ^(pred_target_raw116_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_target_raw116 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, context1_saved_target_w[23:16]}),
        .data1_i({{0{1'b0}}, direct_target1_word_w[23:16]}),
        .select_i(pred_target_raw1_copies_w[1]),
        .data_o(pred_target_raw116_q_w)
    );
    assign context1_predict_target_w[23:16] = pred_target_raw116_q_w[7:0];
    wire [7:0] pred_target_raw124_q_w;
    wire unused_pred_target_raw124_w = ^(pred_target_raw124_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pred_target_raw124 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, context1_saved_target_w[31:24]}),
        .data1_i({{0{1'b0}}, direct_target1_word_w[31:24]}),
        .select_i(pred_target_raw1_copies_w[1]),
        .data_o(pred_target_raw124_q_w)
    );
    assign context1_predict_target_w[31:24] = pred_target_raw124_q_w[7:0];

    assign context1_predict_token_w = context_1_hit_w && context_1_type_w
        == 3'd0;
    assign context1_predict_provider_w = current1_provider_w;
    assign context1_predict_alternate_w = current1_alternate_w;
    assign context1_predict_index0_w = current1_indices_w[0 +: 9];
    assign context1_predict_index1_w = current1_indices_w[9 +: 9];
    assign context1_predict_index2_w = current1_indices_w[18 +: 9];
    assign context1_predict_index3_w = current1_indices_w[27 +: 9];
    assign context1_predict_tag0_w = current1_tags_w[0 +: 10];
    assign context1_predict_tag1_w = current1_tags_w[10 +: 10];
    assign context1_predict_tag2_w = current1_tags_w[20 +: 10];
    assign context1_predict_tag3_w = current1_tags_w[30 +: 10];
    assign context1_predict_base_index_w = current1_base_w;
    assign context1_predict_fast_index_w = context_1_fast_index_w;






    // Reuse the F1 RAS read at F2; no late pointer-to-eight-word mux is added.

    wire [7:0] oldest_taken_q_w;
    wire unused_oldest_taken_w = ^(oldest_taken_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_oldest_taken (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, !context_skip_w}),
        .select_i(context0_predict_taken_w),
        .data_o(oldest_taken_q_w)
    );
    assign oldest_taken_w = oldest_taken_q_w[0:0];

    wire [7:0] youngest_taken_q_w;
    wire unused_youngest_taken_w = ^(youngest_taken_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_youngest_taken (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, context1_predict_taken_w}),
        .data1_i({{7{1'b0}}, 1'b0}),
        .select_i(oldest_taken_w),
        .data_o(youngest_taken_q_w)
    );
    assign youngest_taken_w = youngest_taken_q_w[0:0];

    wire context_single_w;
    wire [1:0] context_single_regions_w;
    assign context_single_w = context_single_regions_w[0];
    generate
        wire [7:0] context_single_regions_q_w;
        wire unused_context_single_regions_w = ^(context_single_regions_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_context_single_regions (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{context_skip_w}}}),
            .data1_i({{6{1'b0}}, {2{context_skip_w || context0_raw_taken_w || direct_jal_w[0]}}}),
            .select_i(word0_control_w),
            .data_o(context_single_regions_q_w)
        );
        assign context_single_regions_w = context_single_regions_q_w[1:0];
    endgenerate
    assign context_count_w = { !context_single_w, context_single_w };
    wire [31:0] f2_sequential_pc_w = context_base_pc_w + 32'd8;
    wire [31:0] f2_young_pc_w;
    generate
        wire [31:0] f2_young_pc_a_w = f2_sequential_pc_w;
        wire [31:0] f2_young_pc_b_w = context1_predict_target_w;
        wire [3:0] f2_young_pc_select_w;
        assign f2_young_pc_select_w[1] = youngest_taken_w;
        wire [7:0] f2_young_pc_copy1_q_w;
        wire unused_f2_young_pc_copy1_w = ^(f2_young_pc_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_young_pc_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{f2_young_pc_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{f2_young_pc_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(f2_young_pc_copy1_q_w)
        );
        assign f2_young_pc_select_w[2 +: 2] = f2_young_pc_copy1_q_w[1:0];
        wire [7:0] f2_young_pc0_q_w;
        wire unused_f2_young_pc0_w = ^(f2_young_pc0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_young_pc0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_young_pc_a_w[7:0]}),
            .data1_i({{0{1'b0}}, f2_young_pc_b_w[7:0]}),
            .select_i(f2_young_pc_select_w[2]),
            .data_o(f2_young_pc0_q_w)
        );
        assign f2_young_pc_w[7:0] = f2_young_pc0_q_w[7:0];
        wire [7:0] f2_young_pc8_q_w;
        wire unused_f2_young_pc8_w = ^(f2_young_pc8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_young_pc8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_young_pc_a_w[15:8]}),
            .data1_i({{0{1'b0}}, f2_young_pc_b_w[15:8]}),
            .select_i(f2_young_pc_select_w[2]),
            .data_o(f2_young_pc8_q_w)
        );
        assign f2_young_pc_w[15:8] = f2_young_pc8_q_w[7:0];
        wire [7:0] f2_young_pc16_q_w;
        wire unused_f2_young_pc16_w = ^(f2_young_pc16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_young_pc16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_young_pc_a_w[23:16]}),
            .data1_i({{0{1'b0}}, f2_young_pc_b_w[23:16]}),
            .select_i(f2_young_pc_select_w[3]),
            .data_o(f2_young_pc16_q_w)
        );
        assign f2_young_pc_w[23:16] = f2_young_pc16_q_w[7:0];
        wire [7:0] f2_young_pc24_q_w;
        wire unused_f2_young_pc24_w = ^(f2_young_pc24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_young_pc24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_young_pc_a_w[31:24]}),
            .data1_i({{0{1'b0}}, f2_young_pc_b_w[31:24]}),
            .select_i(f2_young_pc_select_w[3]),
            .data_o(f2_young_pc24_q_w)
        );
        assign f2_young_pc_w[31:24] = f2_young_pc24_q_w[7:0];
        wire unused_f2_young_pc_select_w = ^f2_young_pc_select_w;
        assign f2_young_pc_select_w[0] = 1'b0;
        wire [31:0] f2_old_pc_a_w = f2_young_pc_w;
        wire [31:0] f2_old_pc_b_w = context0_predict_target_w;
        wire [3:0] f2_old_pc_select_w;
        assign f2_old_pc_select_w[1] = oldest_taken_w;
        wire [7:0] f2_old_pc_copy1_q_w;
        wire unused_f2_old_pc_copy1_w = ^(f2_old_pc_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_old_pc_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{f2_old_pc_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{f2_old_pc_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(f2_old_pc_copy1_q_w)
        );
        assign f2_old_pc_select_w[2 +: 2] = f2_old_pc_copy1_q_w[1:0];
        wire [7:0] f2_old_pc0_q_w;
        wire unused_f2_old_pc0_w = ^(f2_old_pc0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_old_pc0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_old_pc_a_w[7:0]}),
            .data1_i({{0{1'b0}}, f2_old_pc_b_w[7:0]}),
            .select_i(f2_old_pc_select_w[2]),
            .data_o(f2_old_pc0_q_w)
        );
        assign final_next_pc_w[7:0] = f2_old_pc0_q_w[7:0];
        wire [7:0] f2_old_pc8_q_w;
        wire unused_f2_old_pc8_w = ^(f2_old_pc8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_old_pc8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_old_pc_a_w[15:8]}),
            .data1_i({{0{1'b0}}, f2_old_pc_b_w[15:8]}),
            .select_i(f2_old_pc_select_w[2]),
            .data_o(f2_old_pc8_q_w)
        );
        assign final_next_pc_w[15:8] = f2_old_pc8_q_w[7:0];
        wire [7:0] f2_old_pc16_q_w;
        wire unused_f2_old_pc16_w = ^(f2_old_pc16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_old_pc16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_old_pc_a_w[23:16]}),
            .data1_i({{0{1'b0}}, f2_old_pc_b_w[23:16]}),
            .select_i(f2_old_pc_select_w[3]),
            .data_o(f2_old_pc16_q_w)
        );
        assign final_next_pc_w[23:16] = f2_old_pc16_q_w[7:0];
        wire [7:0] f2_old_pc24_q_w;
        wire unused_f2_old_pc24_w = ^(f2_old_pc24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_old_pc24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_old_pc_a_w[31:24]}),
            .data1_i({{0{1'b0}}, f2_old_pc_b_w[31:24]}),
            .select_i(f2_old_pc_select_w[3]),
            .data_o(f2_old_pc24_q_w)
        );
        assign final_next_pc_w[31:24] = f2_old_pc24_q_w[7:0];
        wire unused_f2_old_pc_select_w = ^f2_old_pc_select_w;
        assign f2_old_pc_select_w[0] = 1'b0;
    endgenerate

    wire [2:0] f2_taken_any_w = {1'b0,oldest_taken_w,youngest_taken_w} + 3'd3;
    wire unused_f2_taken_w = ^f2_taken_any_w[1:0];
    assign final_taken_w = f2_taken_any_w[2];

    wire [2:0] f2_old_type_w;
    wire [2:0] f2_young_type_w;
    wire [7:0] f2_old_type_q_w;
    wire unused_f2_old_type_w = ^(f2_old_type_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_old_type (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, context_0_type_w}),
        .data1_i({{5{1'b0}}, decoded_type_w[0 +: 3]}),
        .select_i(direct_jal_w[0]),
        .data_o(f2_old_type_q_w)
    );
    assign f2_old_type_w = f2_old_type_q_w[2:0];
    wire [7:0] f2_young_type_q_w;
    wire unused_f2_young_type_w = ^(f2_young_type_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_young_type (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, context_1_type_w}),
        .data1_i({{5{1'b0}}, decoded_type_w[3 +: 3]}),
        .select_i(direct_jal_w[1]),
        .data_o(f2_young_type_q_w)
    );
    assign f2_young_type_w = f2_young_type_q_w[2:0];
    wire [7:0] f2_type_q_w;
    wire unused_f2_type_w = ^(f2_type_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_type (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, f2_young_type_w}),
        .data1_i({{5{1'b0}}, f2_old_type_w}),
        .select_i(oldest_taken_w),
        .data_o(f2_type_q_w)
    );
    assign final_type_w = f2_type_q_w[2:0];

    generate
        wire [31:0] f2_link_pc_a_w = context1_pc_w;
        wire [31:0] f2_link_pc_b_w = context0_pc_w;
        wire [3:0] f2_link_pc_select_w;
        assign f2_link_pc_select_w[1] = oldest_taken_w;
        wire [7:0] f2_link_pc_copy1_q_w;
        wire unused_f2_link_pc_copy1_w = ^(f2_link_pc_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_link_pc_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{f2_link_pc_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{f2_link_pc_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(f2_link_pc_copy1_q_w)
        );
        assign f2_link_pc_select_w[2 +: 2] = f2_link_pc_copy1_q_w[1:0];
        wire [7:0] f2_link_pc0_q_w;
        wire unused_f2_link_pc0_w = ^(f2_link_pc0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_link_pc0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_link_pc_a_w[7:0]}),
            .data1_i({{0{1'b0}}, f2_link_pc_b_w[7:0]}),
            .select_i(f2_link_pc_select_w[2]),
            .data_o(f2_link_pc0_q_w)
        );
        assign final_pc_w[7:0] = f2_link_pc0_q_w[7:0];
        wire [7:0] f2_link_pc8_q_w;
        wire unused_f2_link_pc8_w = ^(f2_link_pc8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_link_pc8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_link_pc_a_w[15:8]}),
            .data1_i({{0{1'b0}}, f2_link_pc_b_w[15:8]}),
            .select_i(f2_link_pc_select_w[2]),
            .data_o(f2_link_pc8_q_w)
        );
        assign final_pc_w[15:8] = f2_link_pc8_q_w[7:0];
        wire [7:0] f2_link_pc16_q_w;
        wire unused_f2_link_pc16_w = ^(f2_link_pc16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_link_pc16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_link_pc_a_w[23:16]}),
            .data1_i({{0{1'b0}}, f2_link_pc_b_w[23:16]}),
            .select_i(f2_link_pc_select_w[3]),
            .data_o(f2_link_pc16_q_w)
        );
        assign final_pc_w[23:16] = f2_link_pc16_q_w[7:0];
        wire [7:0] f2_link_pc24_q_w;
        wire unused_f2_link_pc24_w = ^(f2_link_pc24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_link_pc24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, f2_link_pc_a_w[31:24]}),
            .data1_i({{0{1'b0}}, f2_link_pc_b_w[31:24]}),
            .select_i(f2_link_pc_select_w[3]),
            .data_o(f2_link_pc24_q_w)
        );
        assign final_pc_w[31:24] = f2_link_pc24_q_w[7:0];
        wire unused_f2_link_pc_select_w = ^f2_link_pc_select_w;
        assign f2_link_pc_select_w[0] = 1'b0;
    endgenerate

    wire f2_pop_type_w;
    wire [2:0] f2_pop_type_flags_w = {1'b0,!(final_type_w[2]),!(!final_type_w[1])} + {1'b0,
        {2{1'b1}}};
    wire unused_f2_pop_type_w = ^f2_pop_type_flags_w[1:0];
    assign f2_pop_type_w = !f2_pop_type_flags_w[2];

    wire [7:0] f2_pop_q_w;
    wire unused_f2_pop_w = ^(f2_pop_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_pop (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, f2_pop_type_w}),
        .select_i(final_taken_w),
        .data_o(f2_pop_q_w)
    );
    assign final_pop_w = f2_pop_q_w[0:0];

    wire f2_push_type_w;
    wire f2_push_class_w;
    wire [7:0] f2_push_class_q_w;
    wire unused_f2_push_class_w = ^(f2_push_class_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_push_class (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, final_type_w[1]}),
        .data1_i({{7{1'b0}}, !final_type_w[1]}),
        .select_i(final_type_w[2]),
        .data_o(f2_push_class_q_w)
    );
    assign f2_push_class_w = f2_push_class_q_w[0:0];
    wire [2:0] f2_push_type_flags_w = {1'b0,!(final_type_w[0]),!(f2_push_class_w)} + {1'b0,
        {2{1'b1}}};
    wire unused_f2_push_type_w = ^f2_push_type_flags_w[1:0];
    assign f2_push_type_w = !f2_push_type_flags_w[2];

    wire [7:0] f2_push_q_w;
    wire unused_f2_push_w = ^(f2_push_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_f2_push (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, f2_push_type_w}),
        .select_i(final_taken_w),
        .data_o(f2_push_q_w)
    );
    assign final_push_w = f2_push_q_w[0:0];

    assign final_link_w = final_pc_w + 32'd4;
    edrv32_cpu2_fetch #(
        .ISSUE_WIDTH(ISSUE_WIDTH)
    ) u_fetch (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .ic_resp_valid_i(fetch_response_w),
        .ic_resp_ready_o(fetch_ready_w),
        .word0_control_o(word0_control_w),
        .word1_control_o(word1_control_w),
        .ic_resp_bank0_way0_instr_i(ic_resp_bank0_way0_instr_i),
        .ic_resp_bank0_way0_control_i(ic_resp_bank0_way0_control_i),
        .ic_resp_bank0_way1_instr_i(ic_resp_bank0_way1_instr_i),
        .ic_resp_bank0_way1_control_i(ic_resp_bank0_way1_control_i),
        .ic_resp_bank1_way0_instr_i(ic_resp_bank1_way0_instr_i),
        .ic_resp_bank1_way0_control_i(ic_resp_bank1_way0_control_i),
        .ic_resp_bank1_way1_instr_i(ic_resp_bank1_way1_instr_i),
        .ic_resp_bank1_way1_control_i(ic_resp_bank1_way1_control_i),
        .ic_resp_bank0_way_hit_i(fetch_way0_w),
        .ic_resp_bank0_error_i(ic_resp_bank0_error_i),
        .ic_resp_bank1_way_hit_i(fetch_way1_w),
        .ic_resp_bank1_error_i(ic_resp_bank1_error_i),
        .context_valid_i(contexts_r != 2'd0),
        .context_count_i(context_count_w),
        .context_skip0_i(context_skip_w),
        .context_parity_i(context_base_pc_w[2]),
        .context0_pc_i(context0_pc_w),
        .context0_predict_taken_i(context0_predict_taken_w),
        .context0_predict_target_i(context0_predict_target_w),
        .context0_predict_token_i(context0_predict_token_w),
        .context0_predict_provider_i(context0_predict_provider_w),
        .context0_predict_alternate_i(context0_predict_alternate_w),
        .context0_predict_index0_i(context0_predict_index0_w),
        .context0_predict_index1_i(context0_predict_index1_w),
        .context0_predict_index2_i(context0_predict_index2_w),
        .context0_predict_index3_i(context0_predict_index3_w),
        .context0_predict_tag0_i(context0_predict_tag0_w),
        .context0_predict_tag1_i(context0_predict_tag1_w),
        .context0_predict_tag2_i(context0_predict_tag2_w),
        .context0_predict_tag3_i(context0_predict_tag3_w),
        .context0_predict_base_index_i(context0_predict_base_index_w),
        .context0_predict_fast_index_i(context0_predict_fast_index_w),
        .context1_pc_i(context1_pc_w),
        .context1_predict_taken_i(context1_predict_taken_w),
        .context1_predict_target_i(context1_predict_target_w),
        .context1_predict_token_i(context1_predict_token_w),
        .context1_predict_provider_i(context1_predict_provider_w),
        .context1_predict_alternate_i(context1_predict_alternate_w),
        .context1_predict_index0_i(context1_predict_index0_w),
        .context1_predict_index1_i(context1_predict_index1_w),
        .context1_predict_index2_i(context1_predict_index2_w),
        .context1_predict_index3_i(context1_predict_index3_w),
        .context1_predict_tag0_i(context1_predict_tag0_w),
        .context1_predict_tag1_i(context1_predict_tag1_w),
        .context1_predict_tag2_i(context1_predict_tag2_w),
        .context1_predict_tag3_i(context1_predict_tag3_w),
        .context1_predict_base_index_i(context1_predict_base_index_w),
        .context1_predict_fast_index_i(context1_predict_fast_index_w),
        .lvt_i(lvt_i),
        .wb0_valid_i(wb0_valid_i),
        .wb0_rd_i(wb0_rd_i),
        .wb1_valid_i(wb1_valid_i),
        .wb1_rd_i(wb1_rd_i),
        .wb0_valid_copy_i(wb0_valid_copy_i),
        .wb0_rd_copy_i(wb0_rd_copy_i),
        .wb1_valid_copy_i(wb1_valid_copy_i),
        .wb1_rd_copy_i(wb1_rd_copy_i),
        .fetch_push_valid_o(push_valid_w),
        .fetch_push_ready_i(push_ready_w),
        .fetch_push_count_o(push_count_w),
        .fetch_push0_pc_o(push0_pc_w),
        .fetch_push0_instr_o(push0_instr_w),
        .fetch_push0_control_o(push0_control_w),
        .fetch_push0_error_o(push0_error_w),
        .fetch_push0_candidates_o(push0_candidates_w),
        .fetch_push0_predict_taken_o(push0_predict_taken_w),
        .fetch_push0_predict_target_o(push0_predict_target_w),
        .fetch_push0_predict_token_o(push0_predict_token_w),
        .fetch_push0_predict_provider_o(push0_predict_provider_w),
        .fetch_push0_predict_alternate_o(push0_predict_alternate_w),
        .fetch_push0_predict_index0_o(push0_predict_index0_w),
        .fetch_push0_predict_index1_o(push0_predict_index1_w),
        .fetch_push0_predict_index2_o(push0_predict_index2_w),
        .fetch_push0_predict_index3_o(push0_predict_index3_w),
        .fetch_push0_predict_tag0_o(push0_predict_tag0_w),
        .fetch_push0_predict_tag1_o(push0_predict_tag1_w),
        .fetch_push0_predict_tag2_o(push0_predict_tag2_w),
        .fetch_push0_predict_tag3_o(push0_predict_tag3_w),
        .fetch_push0_predict_base_index_o(push0_predict_base_index_w),
        .fetch_push0_predict_fast_index_o(push0_predict_fast_index_w),
        .fetch_push1_pc_o(push1_pc_w),
        .fetch_push1_instr_o(push1_instr_w),
        .fetch_push1_control_o(push1_control_w),
        .fetch_push1_error_o(push1_error_w),
        .fetch_push1_candidates_o(push1_candidates_w),
        .fetch_push1_predict_taken_o(push1_predict_taken_w),
        .fetch_push1_predict_target_o(push1_predict_target_w),
        .fetch_push1_predict_token_o(push1_predict_token_w),
        .fetch_push1_predict_provider_o(push1_predict_provider_w),
        .fetch_push1_predict_alternate_o(push1_predict_alternate_w),
        .fetch_push1_predict_index0_o(push1_predict_index0_w),
        .fetch_push1_predict_index1_o(push1_predict_index1_w),
        .fetch_push1_predict_index2_o(push1_predict_index2_w),
        .fetch_push1_predict_index3_o(push1_predict_index3_w),
        .fetch_push1_predict_tag0_o(push1_predict_tag0_w),
        .fetch_push1_predict_tag1_o(push1_predict_tag1_w),
        .fetch_push1_predict_tag2_o(push1_predict_tag2_w),
        .fetch_push1_predict_tag3_o(push1_predict_tag3_w),
        .fetch_push1_predict_base_index_o(push1_predict_base_index_w),
        .fetch_push1_predict_fast_index_o(push1_predict_fast_index_w)
    );
    edrv32_cpu2_snapshot #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_snapshot (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .write_valid_i(response_roles_w[RESPONSE_LEAVES+19]),
        .retire_group_count_i(snapshot_retire_group_count_i),
        .cancel_valid_i(snapshot_cancel_valid_i),
        .cancel_all_i(snapshot_cancel_all_i),
        .cancel_gid_i(snapshot_cancel_gid_i),
        .cancel_keep_group_i(snapshot_cancel_keep_group_i),
        .write0_sid_o(snapshot_write0_sid_w),
        .write1_sid_o(snapshot_write1_sid_w),
        .credit_o(unused_snapshot_credit_w),
        .write_ras_top_i(context_ras_top_w),
        .write_ras_ptr_i(context0_ras_ptr_w),
        .write_ras_count_i(context0_ras_count_w),
        .restore_sid_i(branch_redirect_sid_i),
        .restore_ras_top_o(snapshot_ras_top_w),
        .restore_ras_ptr_o(snapshot_ras_ptr_w),
        .restore_ras_count_o(snapshot_ras_count_w),
        .write0_token_i(push0_predict_token_w),
        .write0_provider_i(push0_predict_provider_w),
        .write0_alternate_i(push0_predict_alternate_w),
        .write0_index0_i(push0_predict_index0_w),
        .write0_index1_i(push0_predict_index1_w),
        .write0_index2_i(push0_predict_index2_w),
        .write0_index3_i(push0_predict_index3_w),
        .write0_tag0_i(push0_predict_tag0_w),
        .write0_tag1_i(push0_predict_tag1_w),
        .write0_tag2_i(push0_predict_tag2_w),
        .write0_tag3_i(push0_predict_tag3_w),
        .write0_base_index_i(push0_predict_base_index_w),
        .write0_fast_index_i(push0_predict_fast_index_w),
        .write1_token_i(push1_predict_token_w),
        .write1_provider_i(push1_predict_provider_w),
        .write1_alternate_i(push1_predict_alternate_w),
        .write1_index0_i(push1_predict_index0_w),
        .write1_index1_i(push1_predict_index1_w),
        .write1_index2_i(push1_predict_index2_w),
        .write1_index3_i(push1_predict_index3_w),
        .write1_tag0_i(push1_predict_tag0_w),
        .write1_tag1_i(push1_predict_tag1_w),
        .write1_tag2_i(push1_predict_tag2_w),
        .write1_tag3_i(push1_predict_tag3_w),
        .write1_base_index_i(push1_predict_base_index_w),
        .write1_fast_index_i(push1_predict_fast_index_w),
        .ex_sid_i(snapshot_ex_sid_i),
        .ex_token_o(snapshot_ex_token_w),
        .ex_provider_o(snapshot_ex_provider_w),
        .ex_alternate_o(snapshot_ex_alternate_w),
        .ex_index0_o(snapshot_ex_index0_w),
        .ex_index1_o(snapshot_ex_index1_w),
        .ex_index2_o(snapshot_ex_index2_w),
        .ex_index3_o(snapshot_ex_index3_w),
        .ex_tag0_o(snapshot_ex_tag0_w),
        .ex_tag1_o(snapshot_ex_tag1_w),
        .ex_tag2_o(snapshot_ex_tag2_w),
        .ex_tag3_o(snapshot_ex_tag3_w),
        .ex_base_index_o(snapshot_ex_base_index_w),
        .ex_fast_index_o(snapshot_ex_fast_index_w),
        .mem_sid_i(snapshot_mem_sid_i),
        .mem_token_o(snapshot_mem_token_w),
        .mem_provider_o(snapshot_mem_provider_w),
        .mem_alternate_o(snapshot_mem_alternate_w),
        .mem_index0_o(snapshot_mem_index0_w),
        .mem_index1_o(snapshot_mem_index1_w),
        .mem_index2_o(snapshot_mem_index2_w),
        .mem_index3_o(snapshot_mem_index3_w),
        .mem_tag0_o(snapshot_mem_tag0_w),
        .mem_tag1_o(snapshot_mem_tag1_w),
        .mem_tag2_o(snapshot_mem_tag2_w),
        .mem_tag3_o(snapshot_mem_tag3_w),
        .mem_base_index_o(snapshot_mem_base_index_w),
        .mem_fast_index_o(snapshot_mem_fast_index_w)
    );
    wire ib_lookup_miss_w;
    wire [7:0] ib_lookup_miss_q_w;
    wire unused_ib_lookup_miss_w = ^(ib_lookup_miss_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ib_lookup_miss (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, (fetch_response_w && contexts_r != 0)}),
        .select_i(ic_resp_lookup_miss_i),
        .data_o(ib_lookup_miss_q_w)
    );
    assign ib_lookup_miss_w = ib_lookup_miss_q_w[0:0];
    edrv32_cpu2_ib #(
        .ISSUE_WIDTH(ISSUE_WIDTH)
    ) u_ib (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .fetch_push_valid_i(push_valid_w),
        .fetch_push_miss_i(ib_lookup_miss_w),
        .fetch_push_ready_o(push_ready_w),
        .fetch_push_count_i(push_count_w),
        .fetch_push0_pc_i(push0_pc_w),
        .fetch_push0_instr_i(push0_instr_w),
        .fetch_push0_control_i(push0_control_w),
        .fetch_push0_error_i(push0_error_w),
        .fetch_push0_candidates_i(push0_candidates_w),
        .fetch_push0_predict_taken_i(push0_predict_taken_w),
        .fetch_push0_predict_target_i(push0_predict_target_w),
        .fetch_push0_sid_i(snapshot_write0_sid_w),
        .fetch_push0_group_last_i(context_single_regions_w[1]),
        .fetch_push1_pc_i(push1_pc_w),
        .fetch_push1_instr_i(push1_instr_w),
        .fetch_push1_control_i(push1_control_w),
        .fetch_push1_error_i(push1_error_w),
        .fetch_push1_candidates_i(push1_candidates_w),
        .fetch_push1_predict_taken_i(push1_predict_taken_w),
        .fetch_push1_predict_target_i(push1_predict_target_w),
        .fetch_push1_sid_i(snapshot_write1_sid_w),
        .fetch_push1_group_last_i(1'b1),
        .ib_remove_count_i(ib_remove_count_i),
        .ib_credit_o(credit_w),
        .frontend_flush_i(flush_w),
        .reserve_valid_i(request_roles_w[REQUEST_LEAVES+10]),
        .reserve_cancel_count_i(correction_r ? contexts_r : 2'd0),
        .wb0_valid_i(wb0_valid_i),
        .wb0_rd_i(wb0_rd_i),
        .wb1_valid_i(wb1_valid_i),
        .wb1_rd_i(wb1_rd_i),
        .wb0_valid_copy_i(wb0_valid_copy_i),
        .wb0_rd_copy_i(wb0_rd_copy_i),
        .wb1_valid_copy_i(wb1_valid_copy_i),
        .wb1_rd_copy_i(wb1_rd_copy_i),
        .ib_head0_valid_o(ib_head0_valid_o),
        .ib_head1_valid_o(ib_head1_valid_o),
        .ib_head0_pc_o(ib_head0_pc_o),
        .ib_head0_instr_o(ib_head0_instr_o),
        .ib_head0_control_o(ib_head0_control_o),
        .ib_head0_error_o(ib_head0_error_o),
        .ib_head0_candidates_o(ib_head0_candidates_o),
        .ib_head0_predict_taken_o(ib_head0_predict_taken_o),
        .ib_head0_predict_target_o(ib_head0_predict_target_o),
        .ib_head0_sid_o(ib_head0_sid_o),
        .ib_head0_group_last_o(ib_head0_group_last_o),
        .ib_head1_pc_o(ib_head1_pc_o),
        .ib_head1_instr_o(ib_head1_instr_o),
        .ib_head1_control_o(ib_head1_control_o),
        .ib_head1_error_o(ib_head1_error_o),
        .ib_head1_candidates_o(ib_head1_candidates_o),
        .ib_head1_predict_taken_o(ib_head1_predict_taken_o),
        .ib_head1_predict_target_o(ib_head1_predict_target_o),
        .ib_head1_sid_o(ib_head1_sid_o),
        .ib_head1_group_last_o(ib_head1_group_last_o),
        .ib_count_o(ib_count_o)
    );
    assign unused_w = ^{branch_redirect_tag_i, tage_valid_w, correction_cause_r,
        ex_predict_train_token_r, ex_predict_train_provider_r,
            ex_predict_train_prediction_r, ex_predict_train_alternate_r,
            ex_predict_train_index0_r, ex_predict_train_index1_r, ex_predict_train_index2_r,
            ex_predict_train_index3_r, ex_predict_train_tag0_r, ex_predict_train_tag1_r,
            ex_predict_train_tag2_r, ex_predict_train_tag3_r, ex_predict_train_base_index_r,
            mem_predict_train_token_r, mem_predict_train_provider_r,
            mem_predict_train_prediction_r, mem_predict_train_alternate_r,
            mem_predict_train_index0_r, mem_predict_train_index1_r, mem_predict_train_index2_r,
            mem_predict_train_index3_r, mem_predict_train_tag0_r, mem_predict_train_tag1_r,
            mem_predict_train_tag2_r, mem_predict_train_tag3_r, mem_predict_train_base_index_r};
endmodule
