// File: edrv32_cpu2_predictor.v
// Spec: cpu-v2-spec 3.3, 5.4, 5.5 and interface-freeze RAS recovery supplement.
// Description: Fixed gshare4096, grouped/word-indexed BTB and speculative top-only-restore RAS.
// Private fast outputs are the F1 context; restore applies pop before push.
// Clock domain: clk_sys.
module edrv32_cpu2_predictor #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    clk_i,
    rst_n_i,
    predict_req_valid_i,
    predict_req_pc_i,
    query_skip0_i,
    clear0_valid_i,
    clear0_pc_i,
    clear1_valid_i,
    clear1_pc_i,
    fast0_hit_o,
    fast0_taken_o,
    fast0_target_o,
    fast0_type_o,
    fast0_fast_index_o,
    fast0_ras_ptr_o,
    fast0_ras_count_o,
    fast0_ras_top_o,
    fast1_hit_o,
    fast1_taken_o,
    fast1_target_o,
    fast1_type_o,
    fast1_fast_index_o,
    ras_restore_valid_i,
    ras_restore_top_i,
    ras_restore_ptr_i,
    ras_restore_count_i,
    ras_restore_pop_i,
    ras_restore_push_i,
    ras_restore_link_i,
    ex_predict_train_valid_i,
    ex_predict_train_tag_i,
    ex_predict_train_pc_i,
    ex_predict_train_taken_i,
    ex_predict_train_target_i,
    ex_predict_train_type_i,
    ex_predict_train_fast_index_i,
    mem_predict_train_valid_i,
    mem_predict_train_tag_i,
    mem_predict_train_pc_i,
    mem_predict_train_taken_i,
    mem_predict_train_target_i,
    mem_predict_train_type_i,
    mem_predict_train_fast_index_i,
    age_head_i,
    cancel_valid_i,
    cancel_tag_i
);
    localparam TAG_BITS = (ISSUE_WIDTH == 2 || FPU_FORMAT == "FD") ? 4 : 3;
    localparam RAS_DEPTH = 8;
    localparam RAS_BITS = 32*RAS_DEPTH;
    localparam RAS_PTR_BITS = 3;
    localparam RAS_COUNT_BITS = RAS_PTR_BITS+1;
    localparam [RAS_COUNT_BITS-1:0] RAS_LIMIT = {1'b1, {RAS_PTR_BITS{1'b0}}};

    // Clock and control reset; counter RAMs retain their initialized contents on reset.
    input wire clk_i;
    input wire rst_n_i;

    // Private F1: valid is an accepted I$ request, fast snapshots are combinational.
    // fast1_taken is raw direction; only the oldest taken word advances speculative RAS.
    input wire predict_req_valid_i;
    input wire [32-1:0] predict_req_pc_i;

    // Skip the lower word of an aligned single-issue group whose first PC is the upper word.
    input wire query_skip0_i;
    // Private F2 non-control BTB invalidation, after registered prefix selection.
    input wire clear0_valid_i;
    input wire [31:0] clear0_pc_i;
    input wire clear1_valid_i;
    input wire [31:0] clear1_pc_i;
    output wire fast0_hit_o;
    output wire fast0_taken_o;
    output wire [32-1:0] fast0_target_o;
    output wire [3-1:0] fast0_type_o;
    output wire [12-1:0] fast0_fast_index_o;
    output wire [RAS_PTR_BITS-1:0] fast0_ras_ptr_o;
    output wire [RAS_COUNT_BITS-1:0] fast0_ras_count_o;
    output wire [31:0] fast0_ras_top_o;
    output wire fast1_hit_o;
    output wire fast1_taken_o;
    output wire [32-1:0] fast1_target_o;
    output wire [3-1:0] fast1_type_o;
    output wire [12-1:0] fast1_fast_index_o;

    // Private recovery restores top/ptr/count, then pop before push; F1 follows recovery.
    input wire ras_restore_valid_i;
    input wire [31:0] ras_restore_top_i;
    input wire [RAS_PTR_BITS-1:0] ras_restore_ptr_i;
    input wire [RAS_COUNT_BITS-1:0] ras_restore_count_i;
    input wire ras_restore_pop_i;
    input wire ras_restore_push_i;
    input wire [32-1:0] ras_restore_link_i;

    // Clean EX/MEM resolution pulses, in increasing age within the same cycle.
    input wire ex_predict_train_valid_i;
    input wire [TAG_BITS-1:0] ex_predict_train_tag_i;
    input wire [32-1:0] ex_predict_train_pc_i;
    input wire ex_predict_train_taken_i;
    input wire [32-1:0] ex_predict_train_target_i;
    input wire [3-1:0] ex_predict_train_type_i;
    input wire [12-1:0] ex_predict_train_fast_index_i;
    input wire mem_predict_train_valid_i;
    input wire [TAG_BITS-1:0] mem_predict_train_tag_i;
    input wire [32-1:0] mem_predict_train_pc_i;
    input wire mem_predict_train_taken_i;
    input wire [32-1:0] mem_predict_train_target_i;
    input wire [3-1:0] mem_predict_train_type_i;
    input wire [12-1:0] mem_predict_train_fast_index_i;
    input wire [TAG_BITS-1:0] age_head_i;
    input wire cancel_valid_i;
    input wire [TAG_BITS-1:0] cancel_tag_i;

    localparam RESTORE_PUSH_EVENT_LEAVES = 32;
    wire [63:0] restore_push_event_roles_w;
    assign restore_push_event_roles_w[0] = 1'b0;
    assign restore_push_event_roles_w[1] = ras_restore_push_i;
    wire unused_restore_push_event_roles_w = ^restore_push_event_roles_w;
    genvar restore_push_event_node;
    generate
        for (restore_push_event_node=1;restore_push_event_node<32;
            restore_push_event_node=restore_push_event_node+1) begin : g_restore_push_event_roles
            wire [7:0] role_copy_q_w;
            wire unused_role_copy_w = ^(role_copy_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_role_copy (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{restore_push_event_roles_w[restore_push_event_node]}}}),
                .data1_i({{6{1'b0}}, {2{restore_push_event_roles_w[restore_push_event_node]}}}),
                .select_i(1'b0),
                .data_o(role_copy_q_w)
            );
            assign restore_push_event_roles_w[2*restore_push_event_node +: 2] = role_copy_q_w[1:0];
        end
    endgenerate
    localparam RESTORE_EVENT_LEAVES = 32;
    wire [63:0] restore_event_roles_w;
    assign restore_event_roles_w[0] = 1'b0;
    assign restore_event_roles_w[1] = ras_restore_valid_i;
    wire unused_restore_event_roles_w = ^restore_event_roles_w;
    genvar restore_event_node;
    generate
        for (restore_event_node=1;restore_event_node<32;restore_event_node=restore_event_node+1)
            begin : g_restore_event_roles
            wire [7:0] role_copy_q_w;
            wire unused_role_copy_w = ^(role_copy_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_role_copy (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{restore_event_roles_w[restore_event_node]}}}),
                .data1_i({{6{1'b0}}, {2{restore_event_roles_w[restore_event_node]}}}),
                .select_i(1'b0),
                .data_o(role_copy_q_w)
            );
            assign restore_event_roles_w[2*restore_event_node +: 2] = role_copy_q_w[1:0];
        end
    endgenerate
    localparam PREDICT_EVENT_LEAVES = 32;
    wire [63:0] predict_event_roles_w;
    assign predict_event_roles_w[0] = 1'b0;
    assign predict_event_roles_w[1] = predict_req_valid_i;
    wire unused_predict_event_roles_w = ^predict_event_roles_w;
    genvar predict_event_node;
    generate
        for (predict_event_node=1;predict_event_node<32;predict_event_node=predict_event_node+1)
            begin : g_predict_event_roles
            wire [7:0] role_copy_q_w;
            wire unused_role_copy_w = ^(role_copy_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_role_copy (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{predict_event_roles_w[predict_event_node]}}}),
                .data1_i({{6{1'b0}}, {2{predict_event_roles_w[predict_event_node]}}}),
                .select_i(1'b0),
                .data_o(role_copy_q_w)
            );
            assign predict_event_roles_w[2*predict_event_node +: 2] = role_copy_q_w[1:0];
        end
    endgenerate


    reg [11:0] history_r;
    wire [31:0] query_pc_w [0:1];
    wire [11:0] query_index_w [0:1];
    wire [1:0] query_counter_w [0:1];
    wire [58:0] query_btb_w [0:1];
    wire [1:0] query_hit_w;
    wire [23:0] query_tag_w [0:1];
    wire [3:0] fast_data_w;
    wire [3:0] train_data_w;
    wire [1:0] unused_fast_current_w;
    wire [1:0] unused_train_current_w;
    wire ex_update_w;
    wire ex_table_update_w;
    wire mem_update_w;
    wire [TAG_BITS-1:0] ex_age_w;
    wire [TAG_BITS-1:0] mem_age_w;
    wire [TAG_BITS-1:0] cancel_age_w;
    reg pending_valid_r;
    reg fast_pending_valid_r;
    wire fast_mem_update_w;
    wire fast_ex_update_w;
    wire fast_ex_table_update_w;
    wire fast_write_valid_w;
    reg [31:0] pending_pc_r;
    reg [31:0] pending_target_r;
    reg [2:0] pending_type_r;
    reg [11:0] fast_pending_index_r;
    reg [1:0] fast_pending_counter_r;
    wire write_valid_w;
    wire [31:0] write_pc_w;
    wire [31:0] write_target_w;
    wire [2:0] write_type_w;
    wire [11:0] write_index_w;
    wire [1:0] write_counter_w;
    wire [1:0] ex_counter_w;
    wire [1:0] mem_counter_w;
    wire [1:0] ex_old_counter_w;
    wire [1:0] mem_old_counter_w;
    genvar word;
    wire [117:0] bank_data_w;
    wire [1:0] bank_valid_w;
    wire [RAS_BITS-1:0] ras_data_r;
    reg [RAS_PTR_BITS-1:0] ras_ptr_r;
    reg [RAS_COUNT_BITS-1:0] ras_count_r;
    wire [RAS_BITS-1:0] ras_data0_w;
    wire [RAS_PTR_BITS-1:0] ras_ptr0_w;
    wire [RAS_COUNT_BITS-1:0] ras_count0_w;
    wire taken0_w;
    wire [63:0] target_w;
    wire restore_pop_w;
    wire [RAS_PTR_BITS-1:0] restore_write_ptr_w;
    wire [RAS_PTR_BITS-1:0] restore_top_ptr_w;
    assign restore_top_ptr_w = ras_restore_ptr_i - 1'b1;
    genvar ras_entry;
    wire [RAS_BITS-1:0] ras_data_w_out;
    wire unused_w;





    wire [31:0] pending_pc_capture_w;
    wire [31:0] pending_target_capture_w;
    wire [2:0] pending_type_capture_w;
    wire [11:0] pending_index_capture_w;
    wire [1:0] pending_counter_capture_w;
    generate
        if (ISSUE_WIDTH == 2) begin : g_pending_capture
            wire [31:0] pending_pc_capture_a_w = mem_predict_train_pc_i;
            wire [31:0] pending_pc_capture_b_w = ex_predict_train_pc_i;
            wire [3:0] pending_pc_capture_select_w;
            assign pending_pc_capture_select_w[1] = ex_table_update_w;
            wire [7:0] pending_pc_capture_copy1_q_w;
            wire unused_pending_pc_capture_copy1_w = ^(pending_pc_capture_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_pc_capture_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{pending_pc_capture_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{pending_pc_capture_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(pending_pc_capture_copy1_q_w)
            );
            assign pending_pc_capture_select_w[2 +: 2] = pending_pc_capture_copy1_q_w[1:0];
            wire [7:0] pending_pc_capture0_q_w;
            wire unused_pending_pc_capture0_w = ^(pending_pc_capture0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_pc_capture0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, pending_pc_capture_a_w[7:0]}),
                .data1_i({{0{1'b0}}, pending_pc_capture_b_w[7:0]}),
                .select_i(pending_pc_capture_select_w[2]),
                .data_o(pending_pc_capture0_q_w)
            );
            assign pending_pc_capture_w[7:0] = pending_pc_capture0_q_w[7:0];
            wire [7:0] pending_pc_capture8_q_w;
            wire unused_pending_pc_capture8_w = ^(pending_pc_capture8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_pc_capture8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, pending_pc_capture_a_w[15:8]}),
                .data1_i({{0{1'b0}}, pending_pc_capture_b_w[15:8]}),
                .select_i(pending_pc_capture_select_w[2]),
                .data_o(pending_pc_capture8_q_w)
            );
            assign pending_pc_capture_w[15:8] = pending_pc_capture8_q_w[7:0];
            wire [7:0] pending_pc_capture16_q_w;
            wire unused_pending_pc_capture16_w = ^(pending_pc_capture16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_pc_capture16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, pending_pc_capture_a_w[23:16]}),
                .data1_i({{0{1'b0}}, pending_pc_capture_b_w[23:16]}),
                .select_i(pending_pc_capture_select_w[3]),
                .data_o(pending_pc_capture16_q_w)
            );
            assign pending_pc_capture_w[23:16] = pending_pc_capture16_q_w[7:0];
            wire [7:0] pending_pc_capture24_q_w;
            wire unused_pending_pc_capture24_w = ^(pending_pc_capture24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_pc_capture24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, pending_pc_capture_a_w[31:24]}),
                .data1_i({{0{1'b0}}, pending_pc_capture_b_w[31:24]}),
                .select_i(pending_pc_capture_select_w[3]),
                .data_o(pending_pc_capture24_q_w)
            );
            assign pending_pc_capture_w[31:24] = pending_pc_capture24_q_w[7:0];
            wire unused_pending_pc_capture_select_w = ^pending_pc_capture_select_w;
            assign pending_pc_capture_select_w[0] = 1'b0;
            wire [31:0] pending_target_capture_a_w = mem_predict_train_target_i;
            wire [31:0] pending_target_capture_b_w = ex_predict_train_target_i;
            wire [3:0] pending_target_capture_select_w;
            assign pending_target_capture_select_w[1] = ex_table_update_w;
            wire [7:0] pending_target_capture_copy1_q_w;
            wire unused_pending_target_capture_copy1_w = ^(pending_target_capture_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_target_capture_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{pending_target_capture_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{pending_target_capture_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(pending_target_capture_copy1_q_w)
            );
            assign pending_target_capture_select_w[2 +: 2] = pending_target_capture_copy1_q_w[1:0];
            wire [7:0] pending_target_capture0_q_w;
            wire unused_pending_target_capture0_w = ^(pending_target_capture0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_target_capture0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, pending_target_capture_a_w[7:0]}),
                .data1_i({{0{1'b0}}, pending_target_capture_b_w[7:0]}),
                .select_i(pending_target_capture_select_w[2]),
                .data_o(pending_target_capture0_q_w)
            );
            assign pending_target_capture_w[7:0] = pending_target_capture0_q_w[7:0];
            wire [7:0] pending_target_capture8_q_w;
            wire unused_pending_target_capture8_w = ^(pending_target_capture8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_target_capture8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, pending_target_capture_a_w[15:8]}),
                .data1_i({{0{1'b0}}, pending_target_capture_b_w[15:8]}),
                .select_i(pending_target_capture_select_w[2]),
                .data_o(pending_target_capture8_q_w)
            );
            assign pending_target_capture_w[15:8] = pending_target_capture8_q_w[7:0];
            wire [7:0] pending_target_capture16_q_w;
            wire unused_pending_target_capture16_w = ^(pending_target_capture16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_target_capture16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, pending_target_capture_a_w[23:16]}),
                .data1_i({{0{1'b0}}, pending_target_capture_b_w[23:16]}),
                .select_i(pending_target_capture_select_w[3]),
                .data_o(pending_target_capture16_q_w)
            );
            assign pending_target_capture_w[23:16] = pending_target_capture16_q_w[7:0];
            wire [7:0] pending_target_capture24_q_w;
            wire unused_pending_target_capture24_w = ^(pending_target_capture24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_target_capture24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, pending_target_capture_a_w[31:24]}),
                .data1_i({{0{1'b0}}, pending_target_capture_b_w[31:24]}),
                .select_i(pending_target_capture_select_w[3]),
                .data_o(pending_target_capture24_q_w)
            );
            assign pending_target_capture_w[31:24] = pending_target_capture24_q_w[7:0];
            wire unused_pending_target_capture_select_w = ^pending_target_capture_select_w;
            assign pending_target_capture_select_w[0] = 1'b0;
            wire [7:0] pending_type_capture_q_w;
            wire unused_pending_type_capture_w = ^(pending_type_capture_q_w >> 3);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_type_capture (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{5{1'b0}}, mem_predict_train_type_i}),
                .data1_i({{5{1'b0}}, ex_predict_train_type_i}),
                .select_i(ex_table_update_w),
                .data_o(pending_type_capture_q_w)
            );
            assign pending_type_capture_w = pending_type_capture_q_w[2:0];
            wire [11:0] pending_index_capture_a_w = mem_predict_train_fast_index_i;
            wire [11:0] pending_index_capture_b_w = ex_predict_train_fast_index_i;
            wire [3:0] pending_index_capture_select_w;
            assign pending_index_capture_select_w[1] = fast_ex_table_update_w;
            wire [7:0] pending_index_capture_copy1_q_w;
            wire unused_pending_index_capture_copy1_w = ^(pending_index_capture_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_index_capture_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{pending_index_capture_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{pending_index_capture_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(pending_index_capture_copy1_q_w)
            );
            assign pending_index_capture_select_w[2 +: 2] = pending_index_capture_copy1_q_w[1:0];
            wire [7:0] pending_index_capture0_q_w;
            wire unused_pending_index_capture0_w = ^(pending_index_capture0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_index_capture0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, pending_index_capture_a_w[7:0]}),
                .data1_i({{0{1'b0}}, pending_index_capture_b_w[7:0]}),
                .select_i(pending_index_capture_select_w[2]),
                .data_o(pending_index_capture0_q_w)
            );
            assign pending_index_capture_w[7:0] = pending_index_capture0_q_w[7:0];
            wire [7:0] pending_index_capture8_q_w;
            wire unused_pending_index_capture8_w = ^(pending_index_capture8_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_index_capture8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, pending_index_capture_a_w[11:8]}),
                .data1_i({{4{1'b0}}, pending_index_capture_b_w[11:8]}),
                .select_i(pending_index_capture_select_w[2]),
                .data_o(pending_index_capture8_q_w)
            );
            assign pending_index_capture_w[11:8] = pending_index_capture8_q_w[3:0];
            wire unused_pending_index_capture_select_w = ^pending_index_capture_select_w;
            assign pending_index_capture_select_w[0] = 1'b0;
            wire [7:0] pending_counter_capture_q_w;
            wire unused_pending_counter_capture_w = ^(pending_counter_capture_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_pending_counter_capture (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, mem_counter_w}),
                .data1_i({{6{1'b0}}, ex_counter_w}),
                .select_i(fast_ex_table_update_w),
                .data_o(pending_counter_capture_q_w)
            );
            assign pending_counter_capture_w = pending_counter_capture_q_w[1:0];
        end else begin : g_single_pending_capture
            assign pending_pc_capture_w = ex_table_update_w ? ex_predict_train_pc_i :
                mem_predict_train_pc_i;
            assign pending_target_capture_w = ex_table_update_w ? ex_predict_train_target_i :
                mem_predict_train_target_i;
            assign pending_type_capture_w = ex_table_update_w ? ex_predict_train_type_i :
                mem_predict_train_type_i;
            assign pending_index_capture_w = fast_ex_table_update_w ?
                ex_predict_train_fast_index_i : mem_predict_train_fast_index_i;
            assign pending_counter_capture_w = fast_ex_table_update_w ? ex_counter_w :
                mem_counter_w;
        end
    endgenerate

    wire [1:0] fast_write_valid_regions_w;
    wire [7:0] fast_write_valid_regions_q_w;
    wire unused_fast_write_valid_regions_w = ^(fast_write_valid_regions_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_fast_write_valid_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{fast_write_valid_w}}}),
        .data1_i({{6{1'b0}}, {2{fast_write_valid_w}}}),
        .select_i(1'b0),
        .data_o(fast_write_valid_regions_q_w)
    );
    assign fast_write_valid_regions_w = fast_write_valid_regions_q_w[1:0];
    wire [23:0] fast_write_index_regions_w;
    wire [3:0] fast_write_counter_regions_w;
    wire [23:0] fast_write_index_regions_a_w = {write_index_w,write_index_w};
    wire [23:0] fast_write_index_regions_b_w = {write_index_w,write_index_w};
    wire [3:0] fast_write_index_regions_select_w;
    assign fast_write_index_regions_select_w[1] = 1'b0;
    wire [7:0] fast_write_index_regions_copy1_q_w;
    wire unused_fast_write_index_regions_copy1_w = ^(fast_write_index_regions_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *)
        edrv32_cpu2_late_mux8 u_fast_write_index_regions_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{fast_write_index_regions_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{fast_write_index_regions_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(fast_write_index_regions_copy1_q_w)
    );
    assign fast_write_index_regions_select_w[2 +: 2] = fast_write_index_regions_copy1_q_w[1:0];
    wire [7:0] fast_write_index_regions0_q_w;
    wire unused_fast_write_index_regions0_w = ^(fast_write_index_regions0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_fast_write_index_regions0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, fast_write_index_regions_a_w[7:0]}),
        .data1_i({{0{1'b0}}, fast_write_index_regions_b_w[7:0]}),
        .select_i(fast_write_index_regions_select_w[2]),
        .data_o(fast_write_index_regions0_q_w)
    );
    assign fast_write_index_regions_w[7:0] = fast_write_index_regions0_q_w[7:0];
    wire [7:0] fast_write_index_regions8_q_w;
    wire unused_fast_write_index_regions8_w = ^(fast_write_index_regions8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_fast_write_index_regions8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, fast_write_index_regions_a_w[15:8]}),
        .data1_i({{0{1'b0}}, fast_write_index_regions_b_w[15:8]}),
        .select_i(fast_write_index_regions_select_w[2]),
        .data_o(fast_write_index_regions8_q_w)
    );
    assign fast_write_index_regions_w[15:8] = fast_write_index_regions8_q_w[7:0];
    wire [7:0] fast_write_index_regions16_q_w;
    wire unused_fast_write_index_regions16_w = ^(fast_write_index_regions16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_fast_write_index_regions16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, fast_write_index_regions_a_w[23:16]}),
        .data1_i({{0{1'b0}}, fast_write_index_regions_b_w[23:16]}),
        .select_i(fast_write_index_regions_select_w[3]),
        .data_o(fast_write_index_regions16_q_w)
    );
    assign fast_write_index_regions_w[23:16] = fast_write_index_regions16_q_w[7:0];
    wire unused_fast_write_index_regions_select_w = ^fast_write_index_regions_select_w;
    assign fast_write_index_regions_select_w[0] = 1'b0;
    wire [7:0] fast_write_counter_regions_q_w;
    wire unused_fast_write_counter_regions_w = ^(fast_write_counter_regions_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_fast_write_counter_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, {write_counter_w,write_counter_w}}),
        .data1_i({{4{1'b0}}, {write_counter_w,write_counter_w}}),
        .select_i(1'b0),
        .data_o(fast_write_counter_regions_q_w)
    );
    assign fast_write_counter_regions_w = fast_write_counter_regions_q_w[3:0];
    wire [11:0] history0_w;
    wire [11:0] history_next_w;
    wire [11:0] history_ex_a_w = history_r;
    wire [11:0] history_ex_b_w = {history_r[10:0],ex_predict_train_taken_i};
    wire [3:0] history_ex_select_w;
    assign history_ex_select_w[1] = fast_ex_update_w;
    wire [7:0] history_ex_copy1_q_w;
    wire unused_history_ex_copy1_w = ^(history_ex_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_history_ex_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{history_ex_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{history_ex_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(history_ex_copy1_q_w)
    );
    assign history_ex_select_w[2 +: 2] = history_ex_copy1_q_w[1:0];
    wire [7:0] history_ex0_q_w;
    wire unused_history_ex0_w = ^(history_ex0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_history_ex0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, history_ex_a_w[7:0]}),
        .data1_i({{0{1'b0}}, history_ex_b_w[7:0]}),
        .select_i(history_ex_select_w[2]),
        .data_o(history_ex0_q_w)
    );
    assign history0_w[7:0] = history_ex0_q_w[7:0];
    wire [7:0] history_ex8_q_w;
    wire unused_history_ex8_w = ^(history_ex8_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_history_ex8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, history_ex_a_w[11:8]}),
        .data1_i({{4{1'b0}}, history_ex_b_w[11:8]}),
        .select_i(history_ex_select_w[2]),
        .data_o(history_ex8_q_w)
    );
    assign history0_w[11:8] = history_ex8_q_w[3:0];
    wire unused_history_ex_select_w = ^history_ex_select_w;
    assign history_ex_select_w[0] = 1'b0;
    generate
        if (ISSUE_WIDTH == 2) begin : g_history_mem
            wire [11:0] history1_w;
            wire [11:0] history_both_a_w = {history_r[10:0],mem_predict_train_taken_i};
            wire [11:0] history_both_b_w = {history_r[9:0],mem_predict_train_taken_i,
                ex_predict_train_taken_i};
            wire [3:0] history_both_select_w;
            assign history_both_select_w[1] = fast_ex_update_w;
            wire [7:0] history_both_copy1_q_w;
            wire unused_history_both_copy1_w = ^(history_both_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_history_both_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{history_both_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{history_both_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(history_both_copy1_q_w)
            );
            assign history_both_select_w[2 +: 2] = history_both_copy1_q_w[1:0];
            wire [7:0] history_both0_q_w;
            wire unused_history_both0_w = ^(history_both0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_history_both0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, history_both_a_w[7:0]}),
                .data1_i({{0{1'b0}}, history_both_b_w[7:0]}),
                .select_i(history_both_select_w[2]),
                .data_o(history_both0_q_w)
            );
            assign history1_w[7:0] = history_both0_q_w[7:0];
            wire [7:0] history_both8_q_w;
            wire unused_history_both8_w = ^(history_both8_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_history_both8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, history_both_a_w[11:8]}),
                .data1_i({{4{1'b0}}, history_both_b_w[11:8]}),
                .select_i(history_both_select_w[2]),
                .data_o(history_both8_q_w)
            );
            assign history1_w[11:8] = history_both8_q_w[3:0];
            wire unused_history_both_select_w = ^history_both_select_w;
            assign history_both_select_w[0] = 1'b0;
            wire [11:0] history_mem_a_w = history0_w;
            wire [11:0] history_mem_b_w = history1_w;
            wire [3:0] history_mem_select_w;
            assign history_mem_select_w[1] = fast_mem_update_w;
            wire [7:0] history_mem_copy1_q_w;
            wire unused_history_mem_copy1_w = ^(history_mem_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_history_mem_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{history_mem_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{history_mem_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(history_mem_copy1_q_w)
            );
            assign history_mem_select_w[2 +: 2] = history_mem_copy1_q_w[1:0];
            wire [7:0] history_mem0_q_w;
            wire unused_history_mem0_w = ^(history_mem0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_history_mem0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, history_mem_a_w[7:0]}),
                .data1_i({{0{1'b0}}, history_mem_b_w[7:0]}),
                .select_i(history_mem_select_w[2]),
                .data_o(history_mem0_q_w)
            );
            assign history_next_w[7:0] = history_mem0_q_w[7:0];
            wire [7:0] history_mem8_q_w;
            wire unused_history_mem8_w = ^(history_mem8_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_history_mem8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, history_mem_a_w[11:8]}),
                .data1_i({{4{1'b0}}, history_mem_b_w[11:8]}),
                .select_i(history_mem_select_w[2]),
                .data_o(history_mem8_q_w)
            );
            assign history_next_w[11:8] = history_mem8_q_w[3:0];
            wire unused_history_mem_select_w = ^history_mem_select_w;
            assign history_mem_select_w[0] = 1'b0;
        end else begin : g_single_history_mem
            assign history_next_w = history0_w;
        end
    endgenerate

    // Age comparisons are unchanged. Type and pending eligibility are
    // computed in parallel from the registered event before the late filter.
    wire [1:0] cancel_regions_w;
    wire ex_conditional_w = ex_predict_train_type_i == 3'd0;
    wire ex_cancel_ge_w = ex_age_w >= cancel_age_w;
    wire [3:0] ex_eligible_w = {
    ex_predict_train_valid_i && ex_conditional_w && !fast_pending_valid_r,
    ex_predict_train_valid_i && !pending_valid_r,
    ex_predict_train_valid_i && ex_conditional_w,
    ex_predict_train_valid_i};
    wire [3:0] ex_kept_w;
    wire [3:0] ex_allowed_w;
    wire [7:0] cancel_regions_q_w;
    wire unused_cancel_regions_w = ^(cancel_regions_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_cancel_regions (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{cancel_valid_i}}}),
        .data1_i({{6{1'b0}}, {2{cancel_valid_i}}}),
        .select_i(1'b0),
        .data_o(cancel_regions_q_w)
    );
    assign cancel_regions_w = cancel_regions_q_w[1:0];
    wire [7:0] ex_age_filter_q_w;
    wire unused_ex_age_filter_w = ^(ex_age_filter_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_age_filter (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, ex_eligible_w}),
        .data1_i({{4{1'b0}}, 4'd0}),
        .select_i(ex_cancel_ge_w),
        .data_o(ex_age_filter_q_w)
    );
    assign ex_kept_w = ex_age_filter_q_w[3:0];
    wire [7:0] ex_cancel_filter_q_w;
    wire unused_ex_cancel_filter_w = ^(ex_cancel_filter_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_cancel_filter (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, ex_eligible_w}),
        .data1_i({{4{1'b0}}, ex_kept_w}),
        .select_i(cancel_regions_w[0]),
        .data_o(ex_cancel_filter_q_w)
    );
    assign ex_allowed_w = ex_cancel_filter_q_w[3:0];
    assign ex_update_w = ex_allowed_w[0];
    assign fast_ex_update_w = ex_allowed_w[1];
    generate
        if (ISSUE_WIDTH == 2) begin : g_mem_cancel
            wire mem_conditional_w = mem_predict_train_type_i == 3'd0;
            wire mem_cancel_ge_w = mem_age_w >= cancel_age_w;
            wire [1:0] mem_eligible_w = {
            mem_predict_train_valid_i && mem_conditional_w,mem_predict_train_valid_i};
            wire [1:0] mem_kept_w;
            wire [1:0] mem_allowed_w;
            wire [7:0] mem_age_filter_q_w;
            wire unused_mem_age_filter_w = ^(mem_age_filter_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_mem_age_filter (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, mem_eligible_w}),
                .data1_i({{6{1'b0}}, 2'd0}),
                .select_i(mem_cancel_ge_w),
                .data_o(mem_age_filter_q_w)
            );
            assign mem_kept_w = mem_age_filter_q_w[1:0];
            wire [7:0] mem_cancel_filter_q_w;
            wire unused_mem_cancel_filter_w = ^(mem_cancel_filter_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_mem_cancel_filter (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, mem_eligible_w}),
                .data1_i({{6{1'b0}}, mem_kept_w}),
                .select_i(cancel_regions_w[1]),
                .data_o(mem_cancel_filter_q_w)
            );
            assign mem_allowed_w = mem_cancel_filter_q_w[1:0];
            assign mem_update_w = mem_allowed_w[0];
            assign fast_mem_update_w = mem_allowed_w[1];
        end else begin : g_single_mem_cancel
            assign mem_update_w = 1'b0;
            assign fast_mem_update_w = 1'b0;
        end
    endgenerate
    wire [7:0] ex_table_event_q_w;
    wire unused_ex_table_event_w = ^(ex_table_event_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_table_event (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, ex_allowed_w[0]}),
        .data1_i({{7{1'b0}}, ex_allowed_w[2]}),
        .select_i(mem_update_w),
        .data_o(ex_table_event_q_w)
    );
    assign ex_table_update_w = ex_table_event_q_w[0:0];
    wire [7:0] fast_ex_table_event_q_w;
    wire unused_fast_ex_table_event_w = ^(fast_ex_table_event_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_fast_ex_table_event (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, ex_allowed_w[1]}),
        .data1_i({{7{1'b0}}, ex_allowed_w[3]}),
        .select_i(fast_mem_update_w),
        .data_o(fast_ex_table_event_q_w)
    );
    assign fast_ex_table_update_w = fast_ex_table_event_q_w[0:0];
    wire [3:0] write_events_w =
    {1'b0,pending_valid_r,mem_update_w,ex_table_update_w} + 4'h7;
    wire [3:0] fast_write_events_w =
    {1'b0,fast_pending_valid_r,fast_mem_update_w,fast_ex_table_update_w} + 4'h7;
    wire unused_write_events_w = ^{write_events_w[2:0],fast_write_events_w[2:0]};
    assign write_valid_w = write_events_w[3];
    assign fast_write_valid_w = fast_write_events_w[3];
    assign ex_age_w = ex_predict_train_tag_i - age_head_i;
    assign mem_age_w = mem_predict_train_tag_i - age_head_i;
    assign cancel_age_w = cancel_tag_i - age_head_i;

    // spec 5.4: table contention drops EX data, but never its conditional GHR bit.


    function [1:0] step_counter;
        input [1:0] value_i;
        input taken_i;
        begin
            step_counter = taken_i ? (value_i == 2'd3 ? value_i : value_i + 2'd1) :
                (value_i == 2'd0 ? value_i : value_i - 2'd1);
        end
    endfunction
    // BTB and fast each own one pending entry; non-conditional BTB writes do not occupy fast.




    generate
        if (ISSUE_WIDTH == 2) begin : g_counter_base
            wire mem_pending_match_w = fast_pending_valid_r &&
            fast_pending_index_r == mem_predict_train_fast_index_i;
            wire ex_pending_match_w = fast_pending_valid_r &&
            fast_pending_index_r == ex_predict_train_fast_index_i;
            wire ex_mem_match_w = fast_mem_update_w &&
            mem_predict_train_fast_index_i == ex_predict_train_fast_index_i;
            wire [1:0] ex_pending_base_w;
            wire [7:0] mem_counter_base_q_w;
            wire unused_mem_counter_base_w = ^(mem_counter_base_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_mem_counter_base (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, train_data_w[1:0]}),
                .data1_i({{6{1'b0}}, fast_pending_counter_r}),
                .select_i(mem_pending_match_w),
                .data_o(mem_counter_base_q_w)
            );
            assign mem_old_counter_w = mem_counter_base_q_w[1:0];
            wire [7:0] ex_pending_base_q_w;
            wire unused_ex_pending_base_w = ^(ex_pending_base_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_pending_base (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, train_data_w[3:2]}),
                .data1_i({{6{1'b0}}, fast_pending_counter_r}),
                .select_i(ex_pending_match_w),
                .data_o(ex_pending_base_q_w)
            );
            assign ex_pending_base_w = ex_pending_base_q_w[1:0];
            wire [7:0] ex_counter_base_q_w;
            wire unused_ex_counter_base_w = ^(ex_counter_base_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_counter_base (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, ex_pending_base_w}),
                .data1_i({{6{1'b0}}, mem_counter_w}),
                .select_i(ex_mem_match_w),
                .data_o(ex_counter_base_q_w)
            );
            assign ex_old_counter_w = ex_counter_base_q_w[1:0];
        end else begin : g_single_counter_base
            assign mem_old_counter_w = train_data_w[1:0];
            assign ex_old_counter_w = train_data_w[3:2];
        end
    endgenerate



    generate
        if (ISSUE_WIDTH == 2) begin : g_mem_step
            wire [3:0] mem_step_by_low_w;
            wire [1:0] mem_step_up_w;
            wire [1:0] mem_step_down_w;
            wire [7:0] mem_step_low_q_w;
            wire unused_mem_step_low_w = ^(mem_step_low_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_mem_step_low (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, 4'b0101}),
                .data1_i({{4{1'b0}}, 4'b1010}),
                .select_i(mem_old_counter_w[0]),
                .data_o(mem_step_low_q_w)
            );
            assign mem_step_by_low_w = mem_step_low_q_w[3:0];
            wire [7:0] mem_step_up_q_w;
            wire unused_mem_step_up_w = ^(mem_step_up_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_mem_step_up (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, mem_step_by_low_w[3:2]}),
                .data1_i({{6{1'b0}}, 2'd3}),
                .select_i(mem_old_counter_w[1]),
                .data_o(mem_step_up_q_w)
            );
            assign mem_step_up_w = mem_step_up_q_w[1:0];
            wire [7:0] mem_step_down_q_w;
            wire unused_mem_step_down_w = ^(mem_step_down_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_mem_step_down (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, 2'd0}),
                .data1_i({{6{1'b0}}, mem_step_by_low_w[1:0]}),
                .select_i(mem_old_counter_w[1]),
                .data_o(mem_step_down_q_w)
            );
            assign mem_step_down_w = mem_step_down_q_w[1:0];
            wire [7:0] mem_step_direction_q_w;
            wire unused_mem_step_direction_w = ^(mem_step_direction_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_mem_step_direction (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, mem_step_down_w}),
                .data1_i({{6{1'b0}}, mem_step_up_w}),
                .select_i(mem_predict_train_taken_i),
                .data_o(mem_step_direction_q_w)
            );
            assign mem_counter_w = mem_step_direction_q_w[1:0];

        end else begin : g_single_mem_step
            assign mem_counter_w = step_counter(mem_old_counter_w,mem_predict_train_taken_i);
        end
    endgenerate

    wire [3:0] ex_step_by_low_w;
    wire [1:0] ex_step_up_w;
    wire [1:0] ex_step_down_w;
    wire [7:0] ex_step_low_q_w;
    wire unused_ex_step_low_w = ^(ex_step_low_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_step_low (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, 4'b0101}),
        .data1_i({{4{1'b0}}, 4'b1010}),
        .select_i(ex_old_counter_w[0]),
        .data_o(ex_step_low_q_w)
    );
    assign ex_step_by_low_w = ex_step_low_q_w[3:0];
    wire [7:0] ex_step_up_q_w;
    wire unused_ex_step_up_w = ^(ex_step_up_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_step_up (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, ex_step_by_low_w[3:2]}),
        .data1_i({{6{1'b0}}, 2'd3}),
        .select_i(ex_old_counter_w[1]),
        .data_o(ex_step_up_q_w)
    );
    assign ex_step_up_w = ex_step_up_q_w[1:0];
    wire [7:0] ex_step_down_q_w;
    wire unused_ex_step_down_w = ^(ex_step_down_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_step_down (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, 2'd0}),
        .data1_i({{6{1'b0}}, ex_step_by_low_w[1:0]}),
        .select_i(ex_old_counter_w[1]),
        .data_o(ex_step_down_q_w)
    );
    assign ex_step_down_w = ex_step_down_q_w[1:0];
    wire [7:0] ex_step_direction_q_w;
    wire unused_ex_step_direction_w = ^(ex_step_direction_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_step_direction (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, ex_step_down_w}),
        .data1_i({{6{1'b0}}, ex_step_up_w}),
        .select_i(ex_predict_train_taken_i),
        .data_o(ex_step_direction_q_w)
    );
    assign ex_counter_w = ex_step_direction_q_w[1:0];



    generate
        if (ISSUE_WIDTH == 2) begin : g_write_pc
            wire [31:0] write_pc_selected_w;
            wire [31:0] write_pc_current_a_w = ex_predict_train_pc_i;
            wire [31:0] write_pc_current_b_w = mem_predict_train_pc_i;
            wire [3:0] write_pc_current_select_w;
            assign write_pc_current_select_w[1] = mem_update_w;
            wire [7:0] write_pc_current_copy1_q_w;
            wire unused_write_pc_current_copy1_w = ^(write_pc_current_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_pc_current_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{write_pc_current_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{write_pc_current_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(write_pc_current_copy1_q_w)
            );
            assign write_pc_current_select_w[2 +: 2] = write_pc_current_copy1_q_w[1:0];
            wire [7:0] write_pc_current0_q_w;
            wire unused_write_pc_current0_w = ^(write_pc_current0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_pc_current0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_pc_current_a_w[7:0]}),
                .data1_i({{0{1'b0}}, write_pc_current_b_w[7:0]}),
                .select_i(write_pc_current_select_w[2]),
                .data_o(write_pc_current0_q_w)
            );
            assign write_pc_selected_w[7:0] = write_pc_current0_q_w[7:0];
            wire [7:0] write_pc_current8_q_w;
            wire unused_write_pc_current8_w = ^(write_pc_current8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_pc_current8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_pc_current_a_w[15:8]}),
                .data1_i({{0{1'b0}}, write_pc_current_b_w[15:8]}),
                .select_i(write_pc_current_select_w[2]),
                .data_o(write_pc_current8_q_w)
            );
            assign write_pc_selected_w[15:8] = write_pc_current8_q_w[7:0];
            wire [7:0] write_pc_current16_q_w;
            wire unused_write_pc_current16_w = ^(write_pc_current16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_pc_current16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_pc_current_a_w[23:16]}),
                .data1_i({{0{1'b0}}, write_pc_current_b_w[23:16]}),
                .select_i(write_pc_current_select_w[3]),
                .data_o(write_pc_current16_q_w)
            );
            assign write_pc_selected_w[23:16] = write_pc_current16_q_w[7:0];
            wire [7:0] write_pc_current24_q_w;
            wire unused_write_pc_current24_w = ^(write_pc_current24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_pc_current24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_pc_current_a_w[31:24]}),
                .data1_i({{0{1'b0}}, write_pc_current_b_w[31:24]}),
                .select_i(write_pc_current_select_w[3]),
                .data_o(write_pc_current24_q_w)
            );
            assign write_pc_selected_w[31:24] = write_pc_current24_q_w[7:0];
            wire unused_write_pc_current_select_w = ^write_pc_current_select_w;
            assign write_pc_current_select_w[0] = 1'b0;
            wire [31:0] write_pc_pending_a_w = write_pc_selected_w;
            wire [31:0] write_pc_pending_b_w = pending_pc_r;
            wire [3:0] write_pc_pending_select_w;
            assign write_pc_pending_select_w[1] = pending_valid_r;
            wire [7:0] write_pc_pending_copy1_q_w;
            wire unused_write_pc_pending_copy1_w = ^(write_pc_pending_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_pc_pending_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{write_pc_pending_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{write_pc_pending_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(write_pc_pending_copy1_q_w)
            );
            assign write_pc_pending_select_w[2 +: 2] = write_pc_pending_copy1_q_w[1:0];
            wire [7:0] write_pc_pending0_q_w;
            wire unused_write_pc_pending0_w = ^(write_pc_pending0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_pc_pending0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_pc_pending_a_w[7:0]}),
                .data1_i({{0{1'b0}}, write_pc_pending_b_w[7:0]}),
                .select_i(write_pc_pending_select_w[2]),
                .data_o(write_pc_pending0_q_w)
            );
            assign write_pc_w[7:0] = write_pc_pending0_q_w[7:0];
            wire [7:0] write_pc_pending8_q_w;
            wire unused_write_pc_pending8_w = ^(write_pc_pending8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_pc_pending8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_pc_pending_a_w[15:8]}),
                .data1_i({{0{1'b0}}, write_pc_pending_b_w[15:8]}),
                .select_i(write_pc_pending_select_w[2]),
                .data_o(write_pc_pending8_q_w)
            );
            assign write_pc_w[15:8] = write_pc_pending8_q_w[7:0];
            wire [7:0] write_pc_pending16_q_w;
            wire unused_write_pc_pending16_w = ^(write_pc_pending16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_pc_pending16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_pc_pending_a_w[23:16]}),
                .data1_i({{0{1'b0}}, write_pc_pending_b_w[23:16]}),
                .select_i(write_pc_pending_select_w[3]),
                .data_o(write_pc_pending16_q_w)
            );
            assign write_pc_w[23:16] = write_pc_pending16_q_w[7:0];
            wire [7:0] write_pc_pending24_q_w;
            wire unused_write_pc_pending24_w = ^(write_pc_pending24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_pc_pending24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_pc_pending_a_w[31:24]}),
                .data1_i({{0{1'b0}}, write_pc_pending_b_w[31:24]}),
                .select_i(write_pc_pending_select_w[3]),
                .data_o(write_pc_pending24_q_w)
            );
            assign write_pc_w[31:24] = write_pc_pending24_q_w[7:0];
            wire unused_write_pc_pending_select_w = ^write_pc_pending_select_w;
            assign write_pc_pending_select_w[0] = 1'b0;
        end else begin : g_single_write_pc
            assign write_pc_w = ex_predict_train_pc_i;
        end
    endgenerate


    generate
        if (ISSUE_WIDTH == 2) begin : g_write_target
            wire [31:0] write_target_selected_w;
            wire [31:0] write_target_current_a_w = ex_predict_train_target_i;
            wire [31:0] write_target_current_b_w = mem_predict_train_target_i;
            wire [3:0] write_target_current_select_w;
            assign write_target_current_select_w[1] = mem_update_w;
            wire [7:0] write_target_current_copy1_q_w;
            wire unused_write_target_current_copy1_w = ^(write_target_current_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_target_current_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{write_target_current_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{write_target_current_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(write_target_current_copy1_q_w)
            );
            assign write_target_current_select_w[2 +: 2] = write_target_current_copy1_q_w[1:0];
            wire [7:0] write_target_current0_q_w;
            wire unused_write_target_current0_w = ^(write_target_current0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_target_current0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_target_current_a_w[7:0]}),
                .data1_i({{0{1'b0}}, write_target_current_b_w[7:0]}),
                .select_i(write_target_current_select_w[2]),
                .data_o(write_target_current0_q_w)
            );
            assign write_target_selected_w[7:0] = write_target_current0_q_w[7:0];
            wire [7:0] write_target_current8_q_w;
            wire unused_write_target_current8_w = ^(write_target_current8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_target_current8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_target_current_a_w[15:8]}),
                .data1_i({{0{1'b0}}, write_target_current_b_w[15:8]}),
                .select_i(write_target_current_select_w[2]),
                .data_o(write_target_current8_q_w)
            );
            assign write_target_selected_w[15:8] = write_target_current8_q_w[7:0];
            wire [7:0] write_target_current16_q_w;
            wire unused_write_target_current16_w = ^(write_target_current16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_target_current16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_target_current_a_w[23:16]}),
                .data1_i({{0{1'b0}}, write_target_current_b_w[23:16]}),
                .select_i(write_target_current_select_w[3]),
                .data_o(write_target_current16_q_w)
            );
            assign write_target_selected_w[23:16] = write_target_current16_q_w[7:0];
            wire [7:0] write_target_current24_q_w;
            wire unused_write_target_current24_w = ^(write_target_current24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_target_current24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_target_current_a_w[31:24]}),
                .data1_i({{0{1'b0}}, write_target_current_b_w[31:24]}),
                .select_i(write_target_current_select_w[3]),
                .data_o(write_target_current24_q_w)
            );
            assign write_target_selected_w[31:24] = write_target_current24_q_w[7:0];
            wire unused_write_target_current_select_w = ^write_target_current_select_w;
            assign write_target_current_select_w[0] = 1'b0;
            wire [31:0] write_target_pending_a_w = write_target_selected_w;
            wire [31:0] write_target_pending_b_w = pending_target_r;
            wire [3:0] write_target_pending_select_w;
            assign write_target_pending_select_w[1] = pending_valid_r;
            wire [7:0] write_target_pending_copy1_q_w;
            wire unused_write_target_pending_copy1_w = ^(write_target_pending_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_target_pending_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{write_target_pending_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{write_target_pending_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(write_target_pending_copy1_q_w)
            );
            assign write_target_pending_select_w[2 +: 2] = write_target_pending_copy1_q_w[1:0];
            wire [7:0] write_target_pending0_q_w;
            wire unused_write_target_pending0_w = ^(write_target_pending0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_target_pending0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_target_pending_a_w[7:0]}),
                .data1_i({{0{1'b0}}, write_target_pending_b_w[7:0]}),
                .select_i(write_target_pending_select_w[2]),
                .data_o(write_target_pending0_q_w)
            );
            assign write_target_w[7:0] = write_target_pending0_q_w[7:0];
            wire [7:0] write_target_pending8_q_w;
            wire unused_write_target_pending8_w = ^(write_target_pending8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_target_pending8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_target_pending_a_w[15:8]}),
                .data1_i({{0{1'b0}}, write_target_pending_b_w[15:8]}),
                .select_i(write_target_pending_select_w[2]),
                .data_o(write_target_pending8_q_w)
            );
            assign write_target_w[15:8] = write_target_pending8_q_w[7:0];
            wire [7:0] write_target_pending16_q_w;
            wire unused_write_target_pending16_w = ^(write_target_pending16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_target_pending16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_target_pending_a_w[23:16]}),
                .data1_i({{0{1'b0}}, write_target_pending_b_w[23:16]}),
                .select_i(write_target_pending_select_w[3]),
                .data_o(write_target_pending16_q_w)
            );
            assign write_target_w[23:16] = write_target_pending16_q_w[7:0];
            wire [7:0] write_target_pending24_q_w;
            wire unused_write_target_pending24_w = ^(write_target_pending24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_target_pending24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_target_pending_a_w[31:24]}),
                .data1_i({{0{1'b0}}, write_target_pending_b_w[31:24]}),
                .select_i(write_target_pending_select_w[3]),
                .data_o(write_target_pending24_q_w)
            );
            assign write_target_w[31:24] = write_target_pending24_q_w[7:0];
            wire unused_write_target_pending_select_w = ^write_target_pending_select_w;
            assign write_target_pending_select_w[0] = 1'b0;
        end else begin : g_single_write_target
            assign write_target_w = ex_predict_train_target_i;
        end
    endgenerate


    generate
        if (ISSUE_WIDTH == 2) begin : g_write_type
            wire [2:0] write_type_selected_w;
            wire [7:0] write_type_current_q_w;
            wire unused_write_type_current_w = ^(write_type_current_q_w >> 3);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_type_current (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{5{1'b0}}, ex_predict_train_type_i}),
                .data1_i({{5{1'b0}}, mem_predict_train_type_i}),
                .select_i(mem_update_w),
                .data_o(write_type_current_q_w)
            );
            assign write_type_selected_w = write_type_current_q_w[2:0];
            wire [7:0] write_type_pending_q_w;
            wire unused_write_type_pending_w = ^(write_type_pending_q_w >> 3);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_write_type_pending (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{5{1'b0}}, write_type_selected_w}),
                .data1_i({{5{1'b0}}, pending_type_r}),
                .select_i(pending_valid_r),
                .data_o(write_type_pending_q_w)
            );
            assign write_type_w = write_type_pending_q_w[2:0];
        end else begin : g_single_write_type
            assign write_type_w = ex_predict_train_type_i;
        end
    endgenerate


    generate
        if (ISSUE_WIDTH == 2) begin : g_write_index
            wire [11:0] write_index_selected_w;
            wire [11:0] write_index_current_a_w = ex_predict_train_fast_index_i;
            wire [11:0] write_index_current_b_w = mem_predict_train_fast_index_i;
            wire [3:0] write_index_current_select_w;
            assign write_index_current_select_w[1] = fast_mem_update_w;
            wire [7:0] write_index_current_copy1_q_w;
            wire unused_write_index_current_copy1_w = ^(write_index_current_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_index_current_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{write_index_current_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{write_index_current_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(write_index_current_copy1_q_w)
            );
            assign write_index_current_select_w[2 +: 2] = write_index_current_copy1_q_w[1:0];
            wire [7:0] write_index_current0_q_w;
            wire unused_write_index_current0_w = ^(write_index_current0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_index_current0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_index_current_a_w[7:0]}),
                .data1_i({{0{1'b0}}, write_index_current_b_w[7:0]}),
                .select_i(write_index_current_select_w[2]),
                .data_o(write_index_current0_q_w)
            );
            assign write_index_selected_w[7:0] = write_index_current0_q_w[7:0];
            wire [7:0] write_index_current8_q_w;
            wire unused_write_index_current8_w = ^(write_index_current8_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_index_current8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, write_index_current_a_w[11:8]}),
                .data1_i({{4{1'b0}}, write_index_current_b_w[11:8]}),
                .select_i(write_index_current_select_w[2]),
                .data_o(write_index_current8_q_w)
            );
            assign write_index_selected_w[11:8] = write_index_current8_q_w[3:0];
            wire unused_write_index_current_select_w = ^write_index_current_select_w;
            assign write_index_current_select_w[0] = 1'b0;
            wire [11:0] write_index_pending_a_w = write_index_selected_w;
            wire [11:0] write_index_pending_b_w = fast_pending_index_r;
            wire [3:0] write_index_pending_select_w;
            assign write_index_pending_select_w[1] = fast_pending_valid_r;
            wire [7:0] write_index_pending_copy1_q_w;
            wire unused_write_index_pending_copy1_w = ^(write_index_pending_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_index_pending_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{write_index_pending_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{write_index_pending_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(write_index_pending_copy1_q_w)
            );
            assign write_index_pending_select_w[2 +: 2] = write_index_pending_copy1_q_w[1:0];
            wire [7:0] write_index_pending0_q_w;
            wire unused_write_index_pending0_w = ^(write_index_pending0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_index_pending0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, write_index_pending_a_w[7:0]}),
                .data1_i({{0{1'b0}}, write_index_pending_b_w[7:0]}),
                .select_i(write_index_pending_select_w[2]),
                .data_o(write_index_pending0_q_w)
            );
            assign write_index_w[7:0] = write_index_pending0_q_w[7:0];
            wire [7:0] write_index_pending8_q_w;
            wire unused_write_index_pending8_w = ^(write_index_pending8_q_w >> 4);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_index_pending8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{4{1'b0}}, write_index_pending_a_w[11:8]}),
                .data1_i({{4{1'b0}}, write_index_pending_b_w[11:8]}),
                .select_i(write_index_pending_select_w[2]),
                .data_o(write_index_pending8_q_w)
            );
            assign write_index_w[11:8] = write_index_pending8_q_w[3:0];
            wire unused_write_index_pending_select_w = ^write_index_pending_select_w;
            assign write_index_pending_select_w[0] = 1'b0;
        end else begin : g_single_write_index
            assign write_index_w = ex_predict_train_fast_index_i;
        end
    endgenerate


    generate
        if (ISSUE_WIDTH == 2) begin : g_write_counter
            wire [1:0] write_counter_selected_w;
            wire [7:0] write_counter_current_q_w;
            wire unused_write_counter_current_w = ^(write_counter_current_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_counter_current (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, ex_counter_w}),
                .data1_i({{6{1'b0}}, mem_counter_w}),
                .select_i(fast_mem_update_w),
                .data_o(write_counter_current_q_w)
            );
            assign write_counter_selected_w = write_counter_current_q_w[1:0];
            wire [7:0] write_counter_pending_q_w;
            wire unused_write_counter_pending_w = ^(write_counter_pending_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *)
                edrv32_cpu2_late_mux8 u_write_counter_pending (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, write_counter_selected_w}),
                .data1_i({{6{1'b0}}, fast_pending_counter_r}),
                .select_i(fast_pending_valid_r),
                .data_o(write_counter_pending_q_w)
            );
            assign write_counter_w = write_counter_pending_q_w[1:0];
        end else begin : g_single_write_counter
            assign write_counter_w = ex_counter_w;
        end
    endgenerate


    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            history_r <= 12'd0;
            pending_valid_r <= 1'b0;
            fast_pending_valid_r <= 1'b0;
        end else begin
            pending_valid_r <= pending_valid_r ? (mem_update_w || ex_table_update_w) :
                (mem_update_w && ex_table_update_w);
            fast_pending_valid_r <= fast_pending_valid_r ?
                (fast_mem_update_w || fast_ex_table_update_w) :
                (fast_mem_update_w && fast_ex_table_update_w);
            if (fast_mem_update_w || fast_ex_update_w) history_r <= history_next_w;
        end
    end
    always @(posedge clk_i) begin
        pending_pc_r <= pending_pc_capture_w;
        pending_target_r <= pending_target_capture_w;
        pending_type_r <= pending_type_capture_w;
        fast_pending_index_r <= pending_index_capture_w;
        fast_pending_counter_r <= pending_counter_capture_w;
    end
    // Two F1 reads plus two independent current-counter training reads.
    edrv32_ram_cpu2_fast u_fast (
        .clk_i(clk_i),
        .wr_en_i(fast_write_valid_regions_w[0]),
        .wr_addr_i(fast_write_index_regions_w[0 +: 12]),
        .wr_data_i(fast_write_counter_regions_w[0 +: 2]),
        .rd_addr_i({query_index_w[1], query_index_w[0]}),
        .rd_data_o(fast_data_w),
        .update_data_o(unused_fast_current_w)
    );
    edrv32_ram_cpu2_fast u_fast_training (
        .clk_i(clk_i),
        .wr_en_i(fast_write_valid_regions_w[1]),
        .wr_addr_i(fast_write_index_regions_w[12 +: 12]),
        .wr_data_i(fast_write_counter_regions_w[2 +: 2]),
        .rd_addr_i({ex_predict_train_fast_index_i, mem_predict_train_fast_index_i}),
        .rd_data_o(train_data_w),
        .update_data_o(unused_train_current_w)
    );
    assign query_pc_w[0] = predict_req_pc_i;
    assign query_pc_w[1] = predict_req_pc_i + 32'd4;
    generate
        for (word = 0; word < 2; word = word + 1) begin : g_word
            wire [31:0] pc_w;
            wire [58:0] data_w;
            wire [5:0] read_addr_w;
            wire [5:0] write_addr_w;
            wire [23:0] tag_w;
            wire [23:0] write_tag_w;
            wire bank_write_w;
            wire valid_w;
            wire [58:0] selected_data_w;
            wire selected_valid_w;
            assign pc_w = query_pc_w[word];
            assign query_index_w[word] = pc_w[13:2] ^ history_r;
            if (ISSUE_WIDTH == 2) begin : g_query_pending_counter
                wire pending_match_w = fast_pending_valid_r &&
                    fast_pending_index_r == query_index_w[word];
                wire [7:0] query_counter_q_w;
                wire unused_query_counter_w = ^(query_counter_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_query_counter (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, fast_data_w[2*word +: 2]}),
                    .data1_i({{6{1'b0}}, fast_pending_counter_r}),
                    .select_i(pending_match_w),
                    .data_o(query_counter_q_w)
                );
                assign query_counter_w[word] = query_counter_q_w[1:0];
            end else begin : g_single_query_counter
                assign query_counter_w[word] = fast_data_w[2*word +: 2];
            end

            // The two logical words read opposite physical parity banks.
            wire [7:0] btb_read_addr_q_w;
            wire unused_btb_read_addr_w = ^(btb_read_addr_q_w >> 6);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_btb_read_addr (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{2{1'b0}}, query_pc_w[1-word][8:3]}),
                .data1_i({{2{1'b0}}, pc_w[8:3]}),
                .select_i(pc_w[2] == (word != 0)),
                .data_o(btb_read_addr_q_w)
            );
            assign read_addr_w = btb_read_addr_q_w[5:0];

            assign write_addr_w = write_pc_w[8:3];
            assign write_tag_w = {1'b0, write_pc_w[31:9]};
            assign bank_write_w = write_valid_w && write_pc_w[2] == (word != 0);
            assign tag_w = {1'b0, pc_w[31:9]};
            edrv32_ram_cpu2_btb u_btb (
                .clk_i(clk_i),
                .wr_en_i(bank_write_w),
                .wr_addr_i(write_addr_w),
                .wr_data_i({write_tag_w, write_type_w, write_target_w}),
                .rd_addr_i(read_addr_w),
                .rd_data_o(data_w)
            );
            wire [63:0] valid_bits_w;
            begin : g_valid
                reg [63:0] valid_r;
                wire clear_w;
                wire [5:0] clear_addr_w;
                assign clear_w = (clear0_valid_i && clear0_pc_i[2] == (word != 0)) ||
                    (clear1_valid_i && clear1_pc_i[2] == (word != 0));
                assign clear_addr_w = clear0_pc_i[2] == (word != 0) ?
                    clear0_pc_i[8:3] : clear1_pc_i[8:3];
                // The same two indexed-write decoders are explicit before
                // the existing clear-after-write priority selectors.
                wire [63:0] write_values_w;
                wire [63:0] clear_values_w;
                wire [63:0] write_clear_values_w;
                wire [127:0] write_cofactors_w;
                wire [63:0] valid_next_w;
                genvar valid_bit;
                for (valid_bit=0; valid_bit<64; valid_bit=valid_bit+1) begin : g_valid_next
                    localparam [5:0] VALID_BIT = valid_bit;
                    wire write_match_w = write_addr_w == VALID_BIT;
                    wire clear_match_w = clear_addr_w == VALID_BIT;
                    assign write_values_w[valid_bit] = valid_r[valid_bit] || write_match_w;
                    assign clear_values_w[valid_bit] = valid_r[valid_bit] && !clear_match_w;
                    assign write_clear_values_w[valid_bit] = write_values_w[valid_bit] &&
                        !clear_match_w;
                end
                wire [127:0] valid_write_a_w = {clear_values_w,valid_r};
                wire [127:0] valid_write_b_w = {write_clear_values_w,write_values_w};
                wire [15:0] valid_write_select_w;
                assign valid_write_select_w[1] = bank_write_w;
                wire [7:0] valid_write_copy1_q_w;
                wire unused_valid_write_copy1_w = ^(valid_write_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_valid_write_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{valid_write_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{valid_write_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(valid_write_copy1_q_w)
                );
                assign valid_write_select_w[2 +: 2] = valid_write_copy1_q_w[1:0];
                wire [7:0] valid_write_copy2_q_w;
                wire unused_valid_write_copy2_w = ^(valid_write_copy2_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_valid_write_copy2 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{valid_write_select_w[2]}}}),
                    .data1_i({{6{1'b0}}, {2{valid_write_select_w[2]}}}),
                    .select_i(1'b0),
                    .data_o(valid_write_copy2_q_w)
                );
                assign valid_write_select_w[4 +: 2] = valid_write_copy2_q_w[1:0];
                wire [7:0] valid_write_copy3_q_w;
                wire unused_valid_write_copy3_w = ^(valid_write_copy3_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_valid_write_copy3 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{valid_write_select_w[3]}}}),
                    .data1_i({{6{1'b0}}, {2{valid_write_select_w[3]}}}),
                    .select_i(1'b0),
                    .data_o(valid_write_copy3_q_w)
                );
                assign valid_write_select_w[6 +: 2] = valid_write_copy3_q_w[1:0];
                wire [7:0] valid_write_copy4_q_w;
                wire unused_valid_write_copy4_w = ^(valid_write_copy4_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_valid_write_copy4 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{valid_write_select_w[4]}}}),
                    .data1_i({{6{1'b0}}, {2{valid_write_select_w[4]}}}),
                    .select_i(1'b0),
                    .data_o(valid_write_copy4_q_w)
                );
                assign valid_write_select_w[8 +: 2] = valid_write_copy4_q_w[1:0];
                wire [7:0] valid_write_copy5_q_w;
                wire unused_valid_write_copy5_w = ^(valid_write_copy5_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_valid_write_copy5 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{valid_write_select_w[5]}}}),
                    .data1_i({{6{1'b0}}, {2{valid_write_select_w[5]}}}),
                    .select_i(1'b0),
                    .data_o(valid_write_copy5_q_w)
                );
                assign valid_write_select_w[10 +: 2] = valid_write_copy5_q_w[1:0];
                wire [7:0] valid_write_copy6_q_w;
                wire unused_valid_write_copy6_w = ^(valid_write_copy6_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_valid_write_copy6 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{valid_write_select_w[6]}}}),
                    .data1_i({{6{1'b0}}, {2{valid_write_select_w[6]}}}),
                    .select_i(1'b0),
                    .data_o(valid_write_copy6_q_w)
                );
                assign valid_write_select_w[12 +: 2] = valid_write_copy6_q_w[1:0];
                wire [7:0] valid_write_copy7_q_w;
                wire unused_valid_write_copy7_w = ^(valid_write_copy7_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_valid_write_copy7 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{valid_write_select_w[7]}}}),
                    .data1_i({{6{1'b0}}, {2{valid_write_select_w[7]}}}),
                    .select_i(1'b0),
                    .data_o(valid_write_copy7_q_w)
                );
                assign valid_write_select_w[14 +: 2] = valid_write_copy7_q_w[1:0];
                wire [7:0] valid_write0_q_w;
                wire unused_valid_write0_w = ^(valid_write0_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[7:0]}),
                    .select_i(valid_write_select_w[8]),
                    .data_o(valid_write0_q_w)
                );
                assign write_cofactors_w[7:0] = valid_write0_q_w[7:0];
                wire [7:0] valid_write8_q_w;
                wire unused_valid_write8_w = ^(valid_write8_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[15:8]}),
                    .select_i(valid_write_select_w[8]),
                    .data_o(valid_write8_q_w)
                );
                assign write_cofactors_w[15:8] = valid_write8_q_w[7:0];
                wire [7:0] valid_write16_q_w;
                wire unused_valid_write16_w = ^(valid_write16_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write16 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[23:16]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[23:16]}),
                    .select_i(valid_write_select_w[9]),
                    .data_o(valid_write16_q_w)
                );
                assign write_cofactors_w[23:16] = valid_write16_q_w[7:0];
                wire [7:0] valid_write24_q_w;
                wire unused_valid_write24_w = ^(valid_write24_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write24 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[31:24]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[31:24]}),
                    .select_i(valid_write_select_w[9]),
                    .data_o(valid_write24_q_w)
                );
                assign write_cofactors_w[31:24] = valid_write24_q_w[7:0];
                wire [7:0] valid_write32_q_w;
                wire unused_valid_write32_w = ^(valid_write32_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write32 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[39:32]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[39:32]}),
                    .select_i(valid_write_select_w[10]),
                    .data_o(valid_write32_q_w)
                );
                assign write_cofactors_w[39:32] = valid_write32_q_w[7:0];
                wire [7:0] valid_write40_q_w;
                wire unused_valid_write40_w = ^(valid_write40_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write40 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[47:40]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[47:40]}),
                    .select_i(valid_write_select_w[10]),
                    .data_o(valid_write40_q_w)
                );
                assign write_cofactors_w[47:40] = valid_write40_q_w[7:0];
                wire [7:0] valid_write48_q_w;
                wire unused_valid_write48_w = ^(valid_write48_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write48 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[55:48]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[55:48]}),
                    .select_i(valid_write_select_w[11]),
                    .data_o(valid_write48_q_w)
                );
                assign write_cofactors_w[55:48] = valid_write48_q_w[7:0];
                wire [7:0] valid_write56_q_w;
                wire unused_valid_write56_w = ^(valid_write56_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write56 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[63:56]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[63:56]}),
                    .select_i(valid_write_select_w[11]),
                    .data_o(valid_write56_q_w)
                );
                assign write_cofactors_w[63:56] = valid_write56_q_w[7:0];
                wire [7:0] valid_write64_q_w;
                wire unused_valid_write64_w = ^(valid_write64_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write64 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[71:64]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[71:64]}),
                    .select_i(valid_write_select_w[12]),
                    .data_o(valid_write64_q_w)
                );
                assign write_cofactors_w[71:64] = valid_write64_q_w[7:0];
                wire [7:0] valid_write72_q_w;
                wire unused_valid_write72_w = ^(valid_write72_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write72 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[79:72]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[79:72]}),
                    .select_i(valid_write_select_w[12]),
                    .data_o(valid_write72_q_w)
                );
                assign write_cofactors_w[79:72] = valid_write72_q_w[7:0];
                wire [7:0] valid_write80_q_w;
                wire unused_valid_write80_w = ^(valid_write80_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write80 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[87:80]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[87:80]}),
                    .select_i(valid_write_select_w[13]),
                    .data_o(valid_write80_q_w)
                );
                assign write_cofactors_w[87:80] = valid_write80_q_w[7:0];
                wire [7:0] valid_write88_q_w;
                wire unused_valid_write88_w = ^(valid_write88_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write88 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[95:88]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[95:88]}),
                    .select_i(valid_write_select_w[13]),
                    .data_o(valid_write88_q_w)
                );
                assign write_cofactors_w[95:88] = valid_write88_q_w[7:0];
                wire [7:0] valid_write96_q_w;
                wire unused_valid_write96_w = ^(valid_write96_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write96 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[103:96]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[103:96]}),
                    .select_i(valid_write_select_w[14]),
                    .data_o(valid_write96_q_w)
                );
                assign write_cofactors_w[103:96] = valid_write96_q_w[7:0];
                wire [7:0] valid_write104_q_w;
                wire unused_valid_write104_w = ^(valid_write104_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write104 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[111:104]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[111:104]}),
                    .select_i(valid_write_select_w[14]),
                    .data_o(valid_write104_q_w)
                );
                assign write_cofactors_w[111:104] = valid_write104_q_w[7:0];
                wire [7:0] valid_write112_q_w;
                wire unused_valid_write112_w = ^(valid_write112_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write112 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[119:112]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[119:112]}),
                    .select_i(valid_write_select_w[15]),
                    .data_o(valid_write112_q_w)
                );
                assign write_cofactors_w[119:112] = valid_write112_q_w[7:0];
                wire [7:0] valid_write120_q_w;
                wire unused_valid_write120_w = ^(valid_write120_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_write120 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_write_a_w[127:120]}),
                    .data1_i({{0{1'b0}}, valid_write_b_w[127:120]}),
                    .select_i(valid_write_select_w[15]),
                    .data_o(valid_write120_q_w)
                );
                assign write_cofactors_w[127:120] = valid_write120_q_w[7:0];
                wire unused_valid_write_select_w = ^valid_write_select_w;
                assign valid_write_select_w[0] = 1'b0;
                wire [63:0] valid_clear_a_w = write_cofactors_w[63:0];
                wire [63:0] valid_clear_b_w = write_cofactors_w[127:64];
                wire [7:0] valid_clear_select_w;
                assign valid_clear_select_w[1] = clear_w;
                wire [7:0] valid_clear_copy1_q_w;
                wire unused_valid_clear_copy1_w = ^(valid_clear_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_valid_clear_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{valid_clear_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{valid_clear_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(valid_clear_copy1_q_w)
                );
                assign valid_clear_select_w[2 +: 2] = valid_clear_copy1_q_w[1:0];
                wire [7:0] valid_clear_copy2_q_w;
                wire unused_valid_clear_copy2_w = ^(valid_clear_copy2_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_valid_clear_copy2 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{valid_clear_select_w[2]}}}),
                    .data1_i({{6{1'b0}}, {2{valid_clear_select_w[2]}}}),
                    .select_i(1'b0),
                    .data_o(valid_clear_copy2_q_w)
                );
                assign valid_clear_select_w[4 +: 2] = valid_clear_copy2_q_w[1:0];
                wire [7:0] valid_clear_copy3_q_w;
                wire unused_valid_clear_copy3_w = ^(valid_clear_copy3_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_valid_clear_copy3 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{valid_clear_select_w[3]}}}),
                    .data1_i({{6{1'b0}}, {2{valid_clear_select_w[3]}}}),
                    .select_i(1'b0),
                    .data_o(valid_clear_copy3_q_w)
                );
                assign valid_clear_select_w[6 +: 2] = valid_clear_copy3_q_w[1:0];
                wire [7:0] valid_clear0_q_w;
                wire unused_valid_clear0_w = ^(valid_clear0_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_clear0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_clear_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, valid_clear_b_w[7:0]}),
                    .select_i(valid_clear_select_w[4]),
                    .data_o(valid_clear0_q_w)
                );
                assign valid_next_w[7:0] = valid_clear0_q_w[7:0];
                wire [7:0] valid_clear8_q_w;
                wire unused_valid_clear8_w = ^(valid_clear8_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_clear8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_clear_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, valid_clear_b_w[15:8]}),
                    .select_i(valid_clear_select_w[4]),
                    .data_o(valid_clear8_q_w)
                );
                assign valid_next_w[15:8] = valid_clear8_q_w[7:0];
                wire [7:0] valid_clear16_q_w;
                wire unused_valid_clear16_w = ^(valid_clear16_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_clear16 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_clear_a_w[23:16]}),
                    .data1_i({{0{1'b0}}, valid_clear_b_w[23:16]}),
                    .select_i(valid_clear_select_w[5]),
                    .data_o(valid_clear16_q_w)
                );
                assign valid_next_w[23:16] = valid_clear16_q_w[7:0];
                wire [7:0] valid_clear24_q_w;
                wire unused_valid_clear24_w = ^(valid_clear24_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_clear24 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_clear_a_w[31:24]}),
                    .data1_i({{0{1'b0}}, valid_clear_b_w[31:24]}),
                    .select_i(valid_clear_select_w[5]),
                    .data_o(valid_clear24_q_w)
                );
                assign valid_next_w[31:24] = valid_clear24_q_w[7:0];
                wire [7:0] valid_clear32_q_w;
                wire unused_valid_clear32_w = ^(valid_clear32_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_clear32 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_clear_a_w[39:32]}),
                    .data1_i({{0{1'b0}}, valid_clear_b_w[39:32]}),
                    .select_i(valid_clear_select_w[6]),
                    .data_o(valid_clear32_q_w)
                );
                assign valid_next_w[39:32] = valid_clear32_q_w[7:0];
                wire [7:0] valid_clear40_q_w;
                wire unused_valid_clear40_w = ^(valid_clear40_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_clear40 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_clear_a_w[47:40]}),
                    .data1_i({{0{1'b0}}, valid_clear_b_w[47:40]}),
                    .select_i(valid_clear_select_w[6]),
                    .data_o(valid_clear40_q_w)
                );
                assign valid_next_w[47:40] = valid_clear40_q_w[7:0];
                wire [7:0] valid_clear48_q_w;
                wire unused_valid_clear48_w = ^(valid_clear48_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_clear48 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_clear_a_w[55:48]}),
                    .data1_i({{0{1'b0}}, valid_clear_b_w[55:48]}),
                    .select_i(valid_clear_select_w[7]),
                    .data_o(valid_clear48_q_w)
                );
                assign valid_next_w[55:48] = valid_clear48_q_w[7:0];
                wire [7:0] valid_clear56_q_w;
                wire unused_valid_clear56_w = ^(valid_clear56_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_valid_clear56 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, valid_clear_a_w[63:56]}),
                    .data1_i({{0{1'b0}}, valid_clear_b_w[63:56]}),
                    .select_i(valid_clear_select_w[7]),
                    .data_o(valid_clear56_q_w)
                );
                assign valid_next_w[63:56] = valid_clear56_q_w[7:0];
                wire unused_valid_clear_select_w = ^valid_clear_select_w;
                assign valid_clear_select_w[0] = 1'b0;
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        valid_r <= 64'd0;
                    else
                    valid_r <= valid_next_w;
                end
                assign valid_bits_w = valid_r;
            end
            assign bank_data_w[59*word +: 59] = data_w;
            assign bank_valid_w[word] = valid_bits_w[read_addr_w];
            begin : g_route
                wire [58:0] btb_route_a_w = bank_data_w[0 +: 59];
                wire [58:0] btb_route_b_w = bank_data_w[59 +: 59];
                wire [7:0] btb_route_select_w;
                assign btb_route_select_w[1] = pc_w[2];
                wire [7:0] btb_route_copy1_q_w;
                wire unused_btb_route_copy1_w = ^(btb_route_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_btb_route_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{btb_route_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{btb_route_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(btb_route_copy1_q_w)
                );
                assign btb_route_select_w[2 +: 2] = btb_route_copy1_q_w[1:0];
                wire [7:0] btb_route_copy2_q_w;
                wire unused_btb_route_copy2_w = ^(btb_route_copy2_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_btb_route_copy2 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{btb_route_select_w[2]}}}),
                    .data1_i({{6{1'b0}}, {2{btb_route_select_w[2]}}}),
                    .select_i(1'b0),
                    .data_o(btb_route_copy2_q_w)
                );
                assign btb_route_select_w[4 +: 2] = btb_route_copy2_q_w[1:0];
                wire [7:0] btb_route_copy3_q_w;
                wire unused_btb_route_copy3_w = ^(btb_route_copy3_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_btb_route_copy3 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{btb_route_select_w[3]}}}),
                    .data1_i({{6{1'b0}}, {2{btb_route_select_w[3]}}}),
                    .select_i(1'b0),
                    .data_o(btb_route_copy3_q_w)
                );
                assign btb_route_select_w[6 +: 2] = btb_route_copy3_q_w[1:0];
                wire [7:0] btb_route0_q_w;
                wire unused_btb_route0_w = ^(btb_route0_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_btb_route0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, btb_route_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, btb_route_b_w[7:0]}),
                    .select_i(btb_route_select_w[4]),
                    .data_o(btb_route0_q_w)
                );
                assign selected_data_w[7:0] = btb_route0_q_w[7:0];
                wire [7:0] btb_route8_q_w;
                wire unused_btb_route8_w = ^(btb_route8_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_btb_route8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, btb_route_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, btb_route_b_w[15:8]}),
                    .select_i(btb_route_select_w[4]),
                    .data_o(btb_route8_q_w)
                );
                assign selected_data_w[15:8] = btb_route8_q_w[7:0];
                wire [7:0] btb_route16_q_w;
                wire unused_btb_route16_w = ^(btb_route16_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_btb_route16 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, btb_route_a_w[23:16]}),
                    .data1_i({{0{1'b0}}, btb_route_b_w[23:16]}),
                    .select_i(btb_route_select_w[5]),
                    .data_o(btb_route16_q_w)
                );
                assign selected_data_w[23:16] = btb_route16_q_w[7:0];
                wire [7:0] btb_route24_q_w;
                wire unused_btb_route24_w = ^(btb_route24_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_btb_route24 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, btb_route_a_w[31:24]}),
                    .data1_i({{0{1'b0}}, btb_route_b_w[31:24]}),
                    .select_i(btb_route_select_w[5]),
                    .data_o(btb_route24_q_w)
                );
                assign selected_data_w[31:24] = btb_route24_q_w[7:0];
                wire [7:0] btb_route32_q_w;
                wire unused_btb_route32_w = ^(btb_route32_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_btb_route32 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, btb_route_a_w[39:32]}),
                    .data1_i({{0{1'b0}}, btb_route_b_w[39:32]}),
                    .select_i(btb_route_select_w[6]),
                    .data_o(btb_route32_q_w)
                );
                assign selected_data_w[39:32] = btb_route32_q_w[7:0];
                wire [7:0] btb_route40_q_w;
                wire unused_btb_route40_w = ^(btb_route40_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_btb_route40 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, btb_route_a_w[47:40]}),
                    .data1_i({{0{1'b0}}, btb_route_b_w[47:40]}),
                    .select_i(btb_route_select_w[6]),
                    .data_o(btb_route40_q_w)
                );
                assign selected_data_w[47:40] = btb_route40_q_w[7:0];
                wire [7:0] btb_route48_q_w;
                wire unused_btb_route48_w = ^(btb_route48_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_btb_route48 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, btb_route_a_w[55:48]}),
                    .data1_i({{0{1'b0}}, btb_route_b_w[55:48]}),
                    .select_i(btb_route_select_w[7]),
                    .data_o(btb_route48_q_w)
                );
                assign selected_data_w[55:48] = btb_route48_q_w[7:0];
                wire [7:0] btb_route56_q_w;
                wire unused_btb_route56_w = ^(btb_route56_q_w >> 3);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_btb_route56 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{5{1'b0}}, btb_route_a_w[58:56]}),
                    .data1_i({{5{1'b0}}, btb_route_b_w[58:56]}),
                    .select_i(btb_route_select_w[7]),
                    .data_o(btb_route56_q_w)
                );
                assign selected_data_w[58:56] = btb_route56_q_w[2:0];
                wire unused_btb_route_select_w = ^btb_route_select_w;
                assign btb_route_select_w[0] = 1'b0;

                wire [7:0] btb_valid_q_w;
                wire unused_btb_valid_w = ^(btb_valid_q_w >> 1);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_btb_valid (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, bank_valid_w[0]}),
                    .data1_i({{7{1'b0}}, bank_valid_w[1]}),
                    .select_i(pc_w[2]),
                    .data_o(btb_valid_q_w)
                );
                assign selected_valid_w = btb_valid_q_w[0:0];

            end
            wire [23:0] pending_tag_w;
            wire pending_hit_w;
            assign pending_tag_w = {1'b0, pending_pc_r[31:9]};
            // F1 reads the state preceding this edge; only registered pending writes bypass.
            assign pending_hit_w = pending_valid_r && pending_pc_r[8:2] == pc_w[8:2];
            if (ISSUE_WIDTH == 2) begin : g_pending_bypass
                wire [58:0] pending_bypass_a_w = selected_data_w;
                wire [58:0] pending_bypass_b_w = {pending_tag_w,pending_type_r,pending_target_r};
                wire [7:0] pending_bypass_select_w;
                assign pending_bypass_select_w[1] = pending_hit_w;
                wire [7:0] pending_bypass_copy1_q_w;
                wire unused_pending_bypass_copy1_w = ^(pending_bypass_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{pending_bypass_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{pending_bypass_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(pending_bypass_copy1_q_w)
                );
                assign pending_bypass_select_w[2 +: 2] = pending_bypass_copy1_q_w[1:0];
                wire [7:0] pending_bypass_copy2_q_w;
                wire unused_pending_bypass_copy2_w = ^(pending_bypass_copy2_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass_copy2 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{pending_bypass_select_w[2]}}}),
                    .data1_i({{6{1'b0}}, {2{pending_bypass_select_w[2]}}}),
                    .select_i(1'b0),
                    .data_o(pending_bypass_copy2_q_w)
                );
                assign pending_bypass_select_w[4 +: 2] = pending_bypass_copy2_q_w[1:0];
                wire [7:0] pending_bypass_copy3_q_w;
                wire unused_pending_bypass_copy3_w = ^(pending_bypass_copy3_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass_copy3 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{pending_bypass_select_w[3]}}}),
                    .data1_i({{6{1'b0}}, {2{pending_bypass_select_w[3]}}}),
                    .select_i(1'b0),
                    .data_o(pending_bypass_copy3_q_w)
                );
                assign pending_bypass_select_w[6 +: 2] = pending_bypass_copy3_q_w[1:0];
                wire [7:0] pending_bypass0_q_w;
                wire unused_pending_bypass0_w = ^(pending_bypass0_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, pending_bypass_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, pending_bypass_b_w[7:0]}),
                    .select_i(pending_bypass_select_w[4]),
                    .data_o(pending_bypass0_q_w)
                );
                assign query_btb_w[word][7:0] = pending_bypass0_q_w[7:0];
                wire [7:0] pending_bypass8_q_w;
                wire unused_pending_bypass8_w = ^(pending_bypass8_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, pending_bypass_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, pending_bypass_b_w[15:8]}),
                    .select_i(pending_bypass_select_w[4]),
                    .data_o(pending_bypass8_q_w)
                );
                assign query_btb_w[word][15:8] = pending_bypass8_q_w[7:0];
                wire [7:0] pending_bypass16_q_w;
                wire unused_pending_bypass16_w = ^(pending_bypass16_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass16 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, pending_bypass_a_w[23:16]}),
                    .data1_i({{0{1'b0}}, pending_bypass_b_w[23:16]}),
                    .select_i(pending_bypass_select_w[5]),
                    .data_o(pending_bypass16_q_w)
                );
                assign query_btb_w[word][23:16] = pending_bypass16_q_w[7:0];
                wire [7:0] pending_bypass24_q_w;
                wire unused_pending_bypass24_w = ^(pending_bypass24_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass24 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, pending_bypass_a_w[31:24]}),
                    .data1_i({{0{1'b0}}, pending_bypass_b_w[31:24]}),
                    .select_i(pending_bypass_select_w[5]),
                    .data_o(pending_bypass24_q_w)
                );
                assign query_btb_w[word][31:24] = pending_bypass24_q_w[7:0];
                wire [7:0] pending_bypass32_q_w;
                wire unused_pending_bypass32_w = ^(pending_bypass32_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass32 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, pending_bypass_a_w[39:32]}),
                    .data1_i({{0{1'b0}}, pending_bypass_b_w[39:32]}),
                    .select_i(pending_bypass_select_w[6]),
                    .data_o(pending_bypass32_q_w)
                );
                assign query_btb_w[word][39:32] = pending_bypass32_q_w[7:0];
                wire [7:0] pending_bypass40_q_w;
                wire unused_pending_bypass40_w = ^(pending_bypass40_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass40 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, pending_bypass_a_w[47:40]}),
                    .data1_i({{0{1'b0}}, pending_bypass_b_w[47:40]}),
                    .select_i(pending_bypass_select_w[6]),
                    .data_o(pending_bypass40_q_w)
                );
                assign query_btb_w[word][47:40] = pending_bypass40_q_w[7:0];
                wire [7:0] pending_bypass48_q_w;
                wire unused_pending_bypass48_w = ^(pending_bypass48_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass48 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, pending_bypass_a_w[55:48]}),
                    .data1_i({{0{1'b0}}, pending_bypass_b_w[55:48]}),
                    .select_i(pending_bypass_select_w[7]),
                    .data_o(pending_bypass48_q_w)
                );
                assign query_btb_w[word][55:48] = pending_bypass48_q_w[7:0];
                wire [7:0] pending_bypass56_q_w;
                wire unused_pending_bypass56_w = ^(pending_bypass56_q_w >> 3);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_pending_bypass56 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{5{1'b0}}, pending_bypass_a_w[58:56]}),
                    .data1_i({{5{1'b0}}, pending_bypass_b_w[58:56]}),
                    .select_i(pending_bypass_select_w[7]),
                    .data_o(pending_bypass56_q_w)
                );
                assign query_btb_w[word][58:56] = pending_bypass56_q_w[2:0];
                wire unused_pending_bypass_select_w = ^pending_bypass_select_w;
                assign pending_bypass_select_w[0] = 1'b0;
            end else begin : g_single_pending_bypass
                assign query_btb_w[word] = selected_data_w;
            end


            wire [2:0] valid_flags_w = {1'b0,pending_hit_w,selected_valid_w} + 3'd3;
            wire unused_valid_flags_w = ^valid_flags_w[1:0];
            assign valid_w = valid_flags_w[2];
            assign query_tag_w[word] = tag_w;
            wire [58:0] selected_btb_w;
            assign selected_btb_w = query_btb_w[word];
            // Redirect-to-RAS includes this asynchronous BTB lookup. Keep tag
            // equality as a reduction instead of serializing it through carry.
            assign query_hit_w[word] = valid_w && selected_btb_w[58:35] == tag_w;
            wire unused_word_w;
            assign unused_word_w = ^{pending_tag_w, pc_w[1:0],
                selected_btb_w[34:0]};
        end
    endgenerate
    wire [RAS_BITS-1:0] restore_data_w;
    wire [RAS_PTR_BITS-1:0] restore_ptr_w;
    wire [RAS_COUNT_BITS-1:0] restore_count_w;
    // Derive emptiness alongside the count arithmetic. A push always leaves
    // a top; without a push only a pop of the sole item empties the stack.
    wire [RAS_COUNT_BITS:0] restore_nonzero_w = {1'b0,restore_count_w} + 5'h0f;
    wire [RAS_COUNT_BITS:0] current_nonzero_w = {1'b0,ras_count_r} + 5'h0f;
    wire unused_nonzero_w = ^{restore_nonzero_w[3:0],current_nonzero_w[3:0]};
    wire ras_nonempty_w;
    wire [7:0] ras_nonempty_q_w;
    wire unused_ras_nonempty_w = ^(ras_nonempty_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_nonempty (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, current_nonzero_w[4]}),
        .data1_i({{7{1'b0}}, restore_nonzero_w[4]}),
        .select_i(restore_event_roles_w[RESTORE_EVENT_LEAVES+16]),
        .data_o(ras_nonempty_q_w)
    );
    assign ras_nonempty_w = ras_nonempty_q_w[0:0];

    wire [255:0] ras_data0_a_w = ras_data_r;
    wire [255:0] ras_data0_b_w = restore_data_w;
    wire [31:0] ras_data0_select_w;
    assign ras_data0_select_w[1] = restore_event_roles_w[RESTORE_EVENT_LEAVES+17];
    wire [7:0] ras_data0_copy1_q_w;
    wire unused_ras_data0_copy1_w = ^(ras_data0_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy1_q_w)
    );
    assign ras_data0_select_w[2 +: 2] = ras_data0_copy1_q_w[1:0];
    wire [7:0] ras_data0_copy2_q_w;
    wire unused_ras_data0_copy2_w = ^(ras_data0_copy2_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy2 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[2]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[2]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy2_q_w)
    );
    assign ras_data0_select_w[4 +: 2] = ras_data0_copy2_q_w[1:0];
    wire [7:0] ras_data0_copy3_q_w;
    wire unused_ras_data0_copy3_w = ^(ras_data0_copy3_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy3 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[3]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[3]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy3_q_w)
    );
    assign ras_data0_select_w[6 +: 2] = ras_data0_copy3_q_w[1:0];
    wire [7:0] ras_data0_copy4_q_w;
    wire unused_ras_data0_copy4_w = ^(ras_data0_copy4_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy4 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[4]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[4]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy4_q_w)
    );
    assign ras_data0_select_w[8 +: 2] = ras_data0_copy4_q_w[1:0];
    wire [7:0] ras_data0_copy5_q_w;
    wire unused_ras_data0_copy5_w = ^(ras_data0_copy5_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy5 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[5]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[5]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy5_q_w)
    );
    assign ras_data0_select_w[10 +: 2] = ras_data0_copy5_q_w[1:0];
    wire [7:0] ras_data0_copy6_q_w;
    wire unused_ras_data0_copy6_w = ^(ras_data0_copy6_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy6 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[6]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[6]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy6_q_w)
    );
    assign ras_data0_select_w[12 +: 2] = ras_data0_copy6_q_w[1:0];
    wire [7:0] ras_data0_copy7_q_w;
    wire unused_ras_data0_copy7_w = ^(ras_data0_copy7_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy7 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[7]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[7]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy7_q_w)
    );
    assign ras_data0_select_w[14 +: 2] = ras_data0_copy7_q_w[1:0];
    wire [7:0] ras_data0_copy8_q_w;
    wire unused_ras_data0_copy8_w = ^(ras_data0_copy8_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[8]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[8]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy8_q_w)
    );
    assign ras_data0_select_w[16 +: 2] = ras_data0_copy8_q_w[1:0];
    wire [7:0] ras_data0_copy9_q_w;
    wire unused_ras_data0_copy9_w = ^(ras_data0_copy9_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy9 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[9]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[9]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy9_q_w)
    );
    assign ras_data0_select_w[18 +: 2] = ras_data0_copy9_q_w[1:0];
    wire [7:0] ras_data0_copy10_q_w;
    wire unused_ras_data0_copy10_w = ^(ras_data0_copy10_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy10 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[10]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[10]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy10_q_w)
    );
    assign ras_data0_select_w[20 +: 2] = ras_data0_copy10_q_w[1:0];
    wire [7:0] ras_data0_copy11_q_w;
    wire unused_ras_data0_copy11_w = ^(ras_data0_copy11_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy11 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[11]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[11]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy11_q_w)
    );
    assign ras_data0_select_w[22 +: 2] = ras_data0_copy11_q_w[1:0];
    wire [7:0] ras_data0_copy12_q_w;
    wire unused_ras_data0_copy12_w = ^(ras_data0_copy12_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy12 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[12]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[12]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy12_q_w)
    );
    assign ras_data0_select_w[24 +: 2] = ras_data0_copy12_q_w[1:0];
    wire [7:0] ras_data0_copy13_q_w;
    wire unused_ras_data0_copy13_w = ^(ras_data0_copy13_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy13 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[13]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[13]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy13_q_w)
    );
    assign ras_data0_select_w[26 +: 2] = ras_data0_copy13_q_w[1:0];
    wire [7:0] ras_data0_copy14_q_w;
    wire unused_ras_data0_copy14_w = ^(ras_data0_copy14_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy14 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[14]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[14]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy14_q_w)
    );
    assign ras_data0_select_w[28 +: 2] = ras_data0_copy14_q_w[1:0];
    wire [7:0] ras_data0_copy15_q_w;
    wire unused_ras_data0_copy15_w = ^(ras_data0_copy15_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0_copy15 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{ras_data0_select_w[15]}}}),
        .data1_i({{6{1'b0}}, {2{ras_data0_select_w[15]}}}),
        .select_i(1'b0),
        .data_o(ras_data0_copy15_q_w)
    );
    assign ras_data0_select_w[30 +: 2] = ras_data0_copy15_q_w[1:0];
    wire [7:0] ras_data00_q_w;
    wire unused_ras_data00_w = ^(ras_data00_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data00 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[7:0]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[7:0]}),
        .select_i(ras_data0_select_w[16]),
        .data_o(ras_data00_q_w)
    );
    assign ras_data0_w[7:0] = ras_data00_q_w[7:0];
    wire [7:0] ras_data08_q_w;
    wire unused_ras_data08_w = ^(ras_data08_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data08 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[15:8]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[15:8]}),
        .select_i(ras_data0_select_w[16]),
        .data_o(ras_data08_q_w)
    );
    assign ras_data0_w[15:8] = ras_data08_q_w[7:0];
    wire [7:0] ras_data016_q_w;
    wire unused_ras_data016_w = ^(ras_data016_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data016 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[23:16]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[23:16]}),
        .select_i(ras_data0_select_w[17]),
        .data_o(ras_data016_q_w)
    );
    assign ras_data0_w[23:16] = ras_data016_q_w[7:0];
    wire [7:0] ras_data024_q_w;
    wire unused_ras_data024_w = ^(ras_data024_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data024 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[31:24]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[31:24]}),
        .select_i(ras_data0_select_w[17]),
        .data_o(ras_data024_q_w)
    );
    assign ras_data0_w[31:24] = ras_data024_q_w[7:0];
    wire [7:0] ras_data032_q_w;
    wire unused_ras_data032_w = ^(ras_data032_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data032 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[39:32]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[39:32]}),
        .select_i(ras_data0_select_w[18]),
        .data_o(ras_data032_q_w)
    );
    assign ras_data0_w[39:32] = ras_data032_q_w[7:0];
    wire [7:0] ras_data040_q_w;
    wire unused_ras_data040_w = ^(ras_data040_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data040 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[47:40]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[47:40]}),
        .select_i(ras_data0_select_w[18]),
        .data_o(ras_data040_q_w)
    );
    assign ras_data0_w[47:40] = ras_data040_q_w[7:0];
    wire [7:0] ras_data048_q_w;
    wire unused_ras_data048_w = ^(ras_data048_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data048 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[55:48]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[55:48]}),
        .select_i(ras_data0_select_w[19]),
        .data_o(ras_data048_q_w)
    );
    assign ras_data0_w[55:48] = ras_data048_q_w[7:0];
    wire [7:0] ras_data056_q_w;
    wire unused_ras_data056_w = ^(ras_data056_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data056 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[63:56]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[63:56]}),
        .select_i(ras_data0_select_w[19]),
        .data_o(ras_data056_q_w)
    );
    assign ras_data0_w[63:56] = ras_data056_q_w[7:0];
    wire [7:0] ras_data064_q_w;
    wire unused_ras_data064_w = ^(ras_data064_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data064 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[71:64]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[71:64]}),
        .select_i(ras_data0_select_w[20]),
        .data_o(ras_data064_q_w)
    );
    assign ras_data0_w[71:64] = ras_data064_q_w[7:0];
    wire [7:0] ras_data072_q_w;
    wire unused_ras_data072_w = ^(ras_data072_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data072 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[79:72]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[79:72]}),
        .select_i(ras_data0_select_w[20]),
        .data_o(ras_data072_q_w)
    );
    assign ras_data0_w[79:72] = ras_data072_q_w[7:0];
    wire [7:0] ras_data080_q_w;
    wire unused_ras_data080_w = ^(ras_data080_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data080 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[87:80]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[87:80]}),
        .select_i(ras_data0_select_w[21]),
        .data_o(ras_data080_q_w)
    );
    assign ras_data0_w[87:80] = ras_data080_q_w[7:0];
    wire [7:0] ras_data088_q_w;
    wire unused_ras_data088_w = ^(ras_data088_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data088 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[95:88]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[95:88]}),
        .select_i(ras_data0_select_w[21]),
        .data_o(ras_data088_q_w)
    );
    assign ras_data0_w[95:88] = ras_data088_q_w[7:0];
    wire [7:0] ras_data096_q_w;
    wire unused_ras_data096_w = ^(ras_data096_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data096 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[103:96]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[103:96]}),
        .select_i(ras_data0_select_w[22]),
        .data_o(ras_data096_q_w)
    );
    assign ras_data0_w[103:96] = ras_data096_q_w[7:0];
    wire [7:0] ras_data0104_q_w;
    wire unused_ras_data0104_w = ^(ras_data0104_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0104 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[111:104]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[111:104]}),
        .select_i(ras_data0_select_w[22]),
        .data_o(ras_data0104_q_w)
    );
    assign ras_data0_w[111:104] = ras_data0104_q_w[7:0];
    wire [7:0] ras_data0112_q_w;
    wire unused_ras_data0112_w = ^(ras_data0112_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0112 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[119:112]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[119:112]}),
        .select_i(ras_data0_select_w[23]),
        .data_o(ras_data0112_q_w)
    );
    assign ras_data0_w[119:112] = ras_data0112_q_w[7:0];
    wire [7:0] ras_data0120_q_w;
    wire unused_ras_data0120_w = ^(ras_data0120_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0120 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[127:120]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[127:120]}),
        .select_i(ras_data0_select_w[23]),
        .data_o(ras_data0120_q_w)
    );
    assign ras_data0_w[127:120] = ras_data0120_q_w[7:0];
    wire [7:0] ras_data0128_q_w;
    wire unused_ras_data0128_w = ^(ras_data0128_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0128 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[135:128]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[135:128]}),
        .select_i(ras_data0_select_w[24]),
        .data_o(ras_data0128_q_w)
    );
    assign ras_data0_w[135:128] = ras_data0128_q_w[7:0];
    wire [7:0] ras_data0136_q_w;
    wire unused_ras_data0136_w = ^(ras_data0136_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0136 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[143:136]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[143:136]}),
        .select_i(ras_data0_select_w[24]),
        .data_o(ras_data0136_q_w)
    );
    assign ras_data0_w[143:136] = ras_data0136_q_w[7:0];
    wire [7:0] ras_data0144_q_w;
    wire unused_ras_data0144_w = ^(ras_data0144_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0144 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[151:144]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[151:144]}),
        .select_i(ras_data0_select_w[25]),
        .data_o(ras_data0144_q_w)
    );
    assign ras_data0_w[151:144] = ras_data0144_q_w[7:0];
    wire [7:0] ras_data0152_q_w;
    wire unused_ras_data0152_w = ^(ras_data0152_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0152 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[159:152]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[159:152]}),
        .select_i(ras_data0_select_w[25]),
        .data_o(ras_data0152_q_w)
    );
    assign ras_data0_w[159:152] = ras_data0152_q_w[7:0];
    wire [7:0] ras_data0160_q_w;
    wire unused_ras_data0160_w = ^(ras_data0160_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0160 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[167:160]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[167:160]}),
        .select_i(ras_data0_select_w[26]),
        .data_o(ras_data0160_q_w)
    );
    assign ras_data0_w[167:160] = ras_data0160_q_w[7:0];
    wire [7:0] ras_data0168_q_w;
    wire unused_ras_data0168_w = ^(ras_data0168_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0168 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[175:168]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[175:168]}),
        .select_i(ras_data0_select_w[26]),
        .data_o(ras_data0168_q_w)
    );
    assign ras_data0_w[175:168] = ras_data0168_q_w[7:0];
    wire [7:0] ras_data0176_q_w;
    wire unused_ras_data0176_w = ^(ras_data0176_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0176 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[183:176]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[183:176]}),
        .select_i(ras_data0_select_w[27]),
        .data_o(ras_data0176_q_w)
    );
    assign ras_data0_w[183:176] = ras_data0176_q_w[7:0];
    wire [7:0] ras_data0184_q_w;
    wire unused_ras_data0184_w = ^(ras_data0184_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0184 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[191:184]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[191:184]}),
        .select_i(ras_data0_select_w[27]),
        .data_o(ras_data0184_q_w)
    );
    assign ras_data0_w[191:184] = ras_data0184_q_w[7:0];
    wire [7:0] ras_data0192_q_w;
    wire unused_ras_data0192_w = ^(ras_data0192_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0192 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[199:192]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[199:192]}),
        .select_i(ras_data0_select_w[28]),
        .data_o(ras_data0192_q_w)
    );
    assign ras_data0_w[199:192] = ras_data0192_q_w[7:0];
    wire [7:0] ras_data0200_q_w;
    wire unused_ras_data0200_w = ^(ras_data0200_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0200 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[207:200]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[207:200]}),
        .select_i(ras_data0_select_w[28]),
        .data_o(ras_data0200_q_w)
    );
    assign ras_data0_w[207:200] = ras_data0200_q_w[7:0];
    wire [7:0] ras_data0208_q_w;
    wire unused_ras_data0208_w = ^(ras_data0208_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0208 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[215:208]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[215:208]}),
        .select_i(ras_data0_select_w[29]),
        .data_o(ras_data0208_q_w)
    );
    assign ras_data0_w[215:208] = ras_data0208_q_w[7:0];
    wire [7:0] ras_data0216_q_w;
    wire unused_ras_data0216_w = ^(ras_data0216_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0216 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[223:216]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[223:216]}),
        .select_i(ras_data0_select_w[29]),
        .data_o(ras_data0216_q_w)
    );
    assign ras_data0_w[223:216] = ras_data0216_q_w[7:0];
    wire [7:0] ras_data0224_q_w;
    wire unused_ras_data0224_w = ^(ras_data0224_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0224 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[231:224]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[231:224]}),
        .select_i(ras_data0_select_w[30]),
        .data_o(ras_data0224_q_w)
    );
    assign ras_data0_w[231:224] = ras_data0224_q_w[7:0];
    wire [7:0] ras_data0232_q_w;
    wire unused_ras_data0232_w = ^(ras_data0232_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0232 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[239:232]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[239:232]}),
        .select_i(ras_data0_select_w[30]),
        .data_o(ras_data0232_q_w)
    );
    assign ras_data0_w[239:232] = ras_data0232_q_w[7:0];
    wire [7:0] ras_data0240_q_w;
    wire unused_ras_data0240_w = ^(ras_data0240_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0240 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[247:240]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[247:240]}),
        .select_i(ras_data0_select_w[31]),
        .data_o(ras_data0240_q_w)
    );
    assign ras_data0_w[247:240] = ras_data0240_q_w[7:0];
    wire [7:0] ras_data0248_q_w;
    wire unused_ras_data0248_w = ^(ras_data0248_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_data0248 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, ras_data0_a_w[255:248]}),
        .data1_i({{0{1'b0}}, ras_data0_b_w[255:248]}),
        .select_i(ras_data0_select_w[31]),
        .data_o(ras_data0248_q_w)
    );
    assign ras_data0_w[255:248] = ras_data0248_q_w[7:0];
    wire unused_ras_data0_select_w = ^ras_data0_select_w;
    assign ras_data0_select_w[0] = 1'b0;

    wire [7:0] ras_ptr0_q_w;
    wire unused_ras_ptr0_w = ^(ras_ptr0_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_ptr0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, ras_ptr_r}),
        .data1_i({{5{1'b0}}, restore_ptr_w}),
        .select_i(restore_event_roles_w[RESTORE_EVENT_LEAVES+18]),
        .data_o(ras_ptr0_q_w)
    );
    assign ras_ptr0_w = ras_ptr0_q_w[2:0];

    wire [7:0] ras_count0_q_w;
    wire unused_ras_count0_w = ^(ras_count0_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ras_count0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, ras_count_r}),
        .data1_i({{4{1'b0}}, restore_count_w}),
        .select_i(restore_event_roles_w[RESTORE_EVENT_LEAVES+19]),
        .data_o(ras_count0_q_w)
    );
    assign ras_count0_w = ras_count0_q_w[3:0];

    wire [31:0] ras_words_w [0:RAS_DEPTH-1];
    wire [RAS_PTR_BITS-1:0] top_ptr_w;
    wire [31:0] top_w;
    wire [2:0] type0_w;
    wire [2:0] type1_w;
    wire raw_taken1_w;
    wire selected_pop_w;
    wire selected_push_w;
    wire [31:0] selected_link_w;
    wire [RAS_PTR_BITS-1:0] selected_write_ptr_w;
    wire [RAS_PTR_BITS-1:0] next_ptr_w;
    wire [RAS_COUNT_BITS-1:0] next_count_w;
    wire [RAS_BITS-1:0] next_data_w;
    wire [RAS_COUNT_BITS-1:0] restore_count_inc_w = ras_restore_count_i + 1'b1;
    wire [RAS_COUNT_BITS-1:0] restore_count_dec_w = ras_restore_count_i - 1'b1;
    wire [RAS_COUNT_BITS:0] restore_full_unequal_w = {1'b0, (ras_restore_count_i ^ RAS_LIMIT)} +
        5'h0f;
    wire unused_restore_full_w = ^restore_full_unequal_w[RAS_COUNT_BITS-1:0];
    wire restore_full_w = !restore_full_unequal_w[RAS_COUNT_BITS];
    wire [2:0] restore_hold_bits_w = {1'b0,restore_pop_w,restore_full_w} + 3'd3;
    wire restore_hold_increment_w = restore_hold_bits_w[2];
    wire unused_restore_hold_w = ^restore_hold_bits_w[1:0];
    wire [RAS_COUNT_BITS-1:0] restore_popped_w;
    wire [RAS_COUNT_BITS-1:0] restore_pushed_w;
    wire [7:0] restore_count_pop_q_w;
    wire unused_restore_count_pop_w = ^(restore_count_pop_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_count_pop (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, ras_restore_count_i}),
        .data1_i({{4{1'b0}}, restore_count_dec_w}),
        .select_i(restore_pop_w),
        .data_o(restore_count_pop_q_w)
    );
    assign restore_popped_w = restore_count_pop_q_w[3:0];
    wire [7:0] restore_count_push_q_w;
    wire unused_restore_count_push_w = ^(restore_count_push_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_count_push (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, restore_count_inc_w}),
        .data1_i({{4{1'b0}}, ras_restore_count_i}),
        .select_i(restore_hold_increment_w),
        .data_o(restore_count_push_q_w)
    );
    assign restore_pushed_w = restore_count_push_q_w[3:0];
    wire [7:0] restore_count_result_q_w;
    wire unused_restore_count_result_w = ^(restore_count_result_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_count_result (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, restore_popped_w}),
        .data1_i({{4{1'b0}}, restore_pushed_w}),
        .select_i(restore_push_event_roles_w[RESTORE_PUSH_EVENT_LEAVES+16]),
        .data_o(restore_count_result_q_w)
    );
    assign restore_count_w = restore_count_result_q_w[3:0];
    wire [RAS_COUNT_BITS-1:0] next_count_inc_w = ras_count0_w + 1'b1;
    wire [RAS_COUNT_BITS-1:0] next_count_dec_w = ras_count0_w - 1'b1;
    wire [RAS_COUNT_BITS:0] next_full_unequal_w = {1'b0, (ras_count0_w ^ RAS_LIMIT)} + 5'h0f;
    wire unused_next_full_w = ^next_full_unequal_w[RAS_COUNT_BITS-1:0];
    wire next_full_w = !next_full_unequal_w[RAS_COUNT_BITS];
    wire [2:0] next_hold_bits_w = {1'b0,selected_pop_w,next_full_w} + 3'd3;
    wire next_hold_increment_w = next_hold_bits_w[2];
    wire unused_next_hold_w = ^next_hold_bits_w[1:0];
    wire [RAS_COUNT_BITS-1:0] next_popped_w;
    wire [RAS_COUNT_BITS-1:0] next_pushed_w;
    wire [7:0] next_count_pop_q_w;
    wire unused_next_count_pop_w = ^(next_count_pop_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_count_pop (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, ras_count0_w}),
        .data1_i({{4{1'b0}}, next_count_dec_w}),
        .select_i(selected_pop_w),
        .data_o(next_count_pop_q_w)
    );
    assign next_popped_w = next_count_pop_q_w[3:0];
    wire [7:0] next_count_push_q_w;
    wire unused_next_count_push_w = ^(next_count_push_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_count_push (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, next_count_inc_w}),
        .data1_i({{4{1'b0}}, ras_count0_w}),
        .select_i(next_hold_increment_w),
        .data_o(next_count_push_q_w)
    );
    assign next_pushed_w = next_count_push_q_w[3:0];
    wire [7:0] next_count_result_q_w;
    wire unused_next_count_result_w = ^(next_count_result_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_count_result (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, next_popped_w}),
        .data1_i({{4{1'b0}}, next_pushed_w}),
        .select_i(selected_push_w),
        .data_o(next_count_result_q_w)
    );
    assign next_count_w = next_count_result_q_w[3:0];
    wire [RAS_PTR_BITS-1:0] restore_ptr_inc_w = ras_restore_ptr_i + 1'b1;
    wire [RAS_PTR_BITS-1:0] restore_ptr_dec_w = ras_restore_ptr_i - 1'b1;
    wire [RAS_PTR_BITS-1:0] restore_ptr_popped_w;
    wire [RAS_PTR_BITS-1:0] restore_ptr_pushed_w;
    wire [RAS_PTR_BITS-1:0] selected_ptr_dec_w = ras_ptr0_w - 1'b1;
    wire [RAS_PTR_BITS-1:0] selected_ptr_inc_w = selected_write_ptr_w + 1'b1;
    wire [7:0] restore_ptr_pop_q_w;
    wire unused_restore_ptr_pop_w = ^(restore_ptr_pop_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_ptr_pop (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, ras_restore_ptr_i}),
        .data1_i({{5{1'b0}}, restore_ptr_dec_w}),
        .select_i(restore_pop_w),
        .data_o(restore_ptr_pop_q_w)
    );
    assign restore_ptr_popped_w = restore_ptr_pop_q_w[2:0];
    wire [7:0] restore_ptr_push_q_w;
    wire unused_restore_ptr_push_w = ^(restore_ptr_push_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_ptr_push (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, restore_ptr_inc_w}),
        .data1_i({{5{1'b0}}, ras_restore_ptr_i}),
        .select_i(restore_pop_w),
        .data_o(restore_ptr_push_q_w)
    );
    assign restore_ptr_pushed_w = restore_ptr_push_q_w[2:0];
    wire [7:0] restore_ptr_result_q_w;
    wire unused_restore_ptr_result_w = ^(restore_ptr_result_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_ptr_result (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, restore_ptr_popped_w}),
        .data1_i({{5{1'b0}}, restore_ptr_pushed_w}),
        .select_i(restore_push_event_roles_w[RESTORE_PUSH_EVENT_LEAVES+17]),
        .data_o(restore_ptr_result_q_w)
    );
    assign restore_ptr_w = restore_ptr_result_q_w[2:0];
    wire pop0_w;
    wire pop0_type_w = (type0_w == 3'd4 || type0_w == 3'd5);
    wire [7:0] pop0_nonempty_q_w;
    wire unused_pop0_nonempty_w = ^(pop0_nonempty_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pop0_nonempty (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, pop0_type_w}),
        .select_i(ras_nonempty_w),
        .data_o(pop0_nonempty_q_w)
    );
    assign pop0_w = pop0_nonempty_q_w[0:0];

    wire pop1_w;
    wire pop1_type_w;
    wire pop1_type_predicate_w = type1_w == 3'd4 || type1_w == 3'd5;
    wire [7:0] pop1_type_qualify_q_w;
    wire unused_pop1_type_qualify_w = ^(pop1_type_qualify_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pop1_type_qualify (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, pop1_type_predicate_w}),
        .select_i(query_hit_w[1]),
        .data_o(pop1_type_qualify_q_w)
    );
    assign pop1_type_w = pop1_type_qualify_q_w[0:0];

    wire [7:0] pop1_nonempty_q_w;
    wire unused_pop1_nonempty_w = ^(pop1_nonempty_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_pop1_nonempty (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, pop1_type_w}),
        .select_i(ras_nonempty_w),
        .data_o(pop1_nonempty_q_w)
    );
    assign pop1_w = pop1_nonempty_q_w[0:0];

    wire push0_w = type0_w == 3'd3 || type0_w == 3'd5;
    wire push1_w;
    wire push1_predicate_w = type1_w == 3'd3 || type1_w == 3'd5;
    wire [7:0] push1_qualify_q_w;
    wire unused_push1_qualify_w = ^(push1_qualify_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_push1_qualify (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, push1_predicate_w}),
        .select_i(query_hit_w[1]),
        .data_o(push1_qualify_q_w)
    );
    assign push1_w = push1_qualify_q_w[0:0];

    assign type0_w = query_btb_w[0][34:32];
    assign type1_w = query_btb_w[1][34:32];
    wire taken0_zero_w;
    wire taken0_zero_predicate_w = !query_skip0_i && type0_w != 3'd0;
    wire [7:0] taken0_zero_qualify_q_w;
    wire unused_taken0_zero_qualify_w = ^(taken0_zero_qualify_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_taken0_zero_qualify (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, taken0_zero_predicate_w}),
        .select_i(query_hit_w[0]),
        .data_o(taken0_zero_qualify_q_w)
    );
    assign taken0_zero_w = taken0_zero_qualify_q_w[0:0];

    wire taken0_one_w;
    wire taken0_one_predicate_w = !query_skip0_i;
    wire [7:0] taken0_one_qualify_q_w;
    wire unused_taken0_one_qualify_w = ^(taken0_one_qualify_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_taken0_one_qualify (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, taken0_one_predicate_w}),
        .select_i(query_hit_w[0]),
        .data_o(taken0_one_qualify_q_w)
    );
    assign taken0_one_w = taken0_one_qualify_q_w[0:0];

    wire [7:0] taken0_q_w;
    wire unused_taken0_w = ^(taken0_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_taken0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, taken0_zero_w}),
        .data1_i({{7{1'b0}}, taken0_one_w}),
        .select_i(query_counter_w[0][1]),
        .data_o(taken0_q_w)
    );
    assign taken0_w = taken0_q_w[0:0];

    wire taken1_zero_w;
    wire taken1_zero_predicate_w = type1_w != 3'd0;
    wire [7:0] taken1_zero_qualify_q_w;
    wire unused_taken1_zero_qualify_w = ^(taken1_zero_qualify_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_taken1_zero_qualify (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, taken1_zero_predicate_w}),
        .select_i(query_hit_w[1]),
        .data_o(taken1_zero_qualify_q_w)
    );
    assign taken1_zero_w = taken1_zero_qualify_q_w[0:0];

    wire [7:0] taken1_q_w;
    wire unused_taken1_w = ^(taken1_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_taken1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, taken1_zero_w}),
        .data1_i({{7{1'b0}}, query_hit_w[1]}),
        .select_i(query_counter_w[1][1]),
        .data_o(taken1_q_w)
    );
    assign raw_taken1_w = taken1_q_w[0:0];

    wire [7:0] selected_pop_q_w;
    wire unused_selected_pop_w = ^(selected_pop_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_selected_pop (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, pop1_w}),
        .data1_i({{7{1'b0}}, pop0_w}),
        .select_i(taken0_w),
        .data_o(selected_pop_q_w)
    );
    assign selected_pop_w = selected_pop_q_w[0:0];

    wire [7:0] selected_push_q_w;
    wire unused_selected_push_w = ^(selected_push_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_selected_push (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, push1_w}),
        .data1_i({{7{1'b0}}, push0_w}),
        .select_i(taken0_w),
        .data_o(selected_push_q_w)
    );
    assign selected_push_w = selected_push_q_w[0:0];

    wire [31:0] selected_link_a_w = query_pc_w[1] + 32'd4;
    wire [31:0] selected_link_b_w = query_pc_w[1];
    wire [3:0] selected_link_select_w;
    assign selected_link_select_w[1] = taken0_w;
    wire [7:0] selected_link_copy1_q_w;
    wire unused_selected_link_copy1_w = ^(selected_link_copy1_q_w >> 2);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_selected_link_copy1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{6{1'b0}}, {2{selected_link_select_w[1]}}}),
        .data1_i({{6{1'b0}}, {2{selected_link_select_w[1]}}}),
        .select_i(1'b0),
        .data_o(selected_link_copy1_q_w)
    );
    assign selected_link_select_w[2 +: 2] = selected_link_copy1_q_w[1:0];
    wire [7:0] selected_link0_q_w;
    wire unused_selected_link0_w = ^(selected_link0_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_selected_link0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, selected_link_a_w[7:0]}),
        .data1_i({{0{1'b0}}, selected_link_b_w[7:0]}),
        .select_i(selected_link_select_w[2]),
        .data_o(selected_link0_q_w)
    );
    assign selected_link_w[7:0] = selected_link0_q_w[7:0];
    wire [7:0] selected_link8_q_w;
    wire unused_selected_link8_w = ^(selected_link8_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_selected_link8 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, selected_link_a_w[15:8]}),
        .data1_i({{0{1'b0}}, selected_link_b_w[15:8]}),
        .select_i(selected_link_select_w[2]),
        .data_o(selected_link8_q_w)
    );
    assign selected_link_w[15:8] = selected_link8_q_w[7:0];
    wire [7:0] selected_link16_q_w;
    wire unused_selected_link16_w = ^(selected_link16_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_selected_link16 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, selected_link_a_w[23:16]}),
        .data1_i({{0{1'b0}}, selected_link_b_w[23:16]}),
        .select_i(selected_link_select_w[3]),
        .data_o(selected_link16_q_w)
    );
    assign selected_link_w[23:16] = selected_link16_q_w[7:0];
    wire [7:0] selected_link24_q_w;
    wire unused_selected_link24_w = ^(selected_link24_q_w >> 8);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_selected_link24 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{0{1'b0}}, selected_link_a_w[31:24]}),
        .data1_i({{0{1'b0}}, selected_link_b_w[31:24]}),
        .select_i(selected_link_select_w[3]),
        .data_o(selected_link24_q_w)
    );
    assign selected_link_w[31:24] = selected_link24_q_w[7:0];
    wire unused_selected_link_select_w = ^selected_link_select_w;
    assign selected_link_select_w[0] = 1'b0;

    wire [7:0] selected_write_ptr_q_w;
    wire unused_selected_write_ptr_w = ^(selected_write_ptr_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_selected_write_ptr (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, ras_ptr0_w}),
        .data1_i({{5{1'b0}}, selected_ptr_dec_w}),
        .select_i(selected_pop_w),
        .data_o(selected_write_ptr_q_w)
    );
    assign selected_write_ptr_w = selected_write_ptr_q_w[2:0];

    wire [7:0] next_ptr_q_w;
    wire unused_next_ptr_w = ^(next_ptr_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_ptr (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, selected_write_ptr_w}),
        .data1_i({{5{1'b0}}, selected_ptr_inc_w}),
        .select_i(selected_push_w),
        .data_o(next_ptr_q_w)
    );
    assign next_ptr_w = next_ptr_q_w[2:0];


    wire [2:0] restored_top_ptr_w = ras_restore_ptr_i - 2'd2;
    wire [2:0] current_top_ptr_w = ras_ptr_r - 1'b1;
    wire [7:0] read_top_ptr_q_w;
    wire unused_read_top_ptr_w = ^(read_top_ptr_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_ptr (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, current_top_ptr_w}),
        .data1_i({{5{1'b0}}, restored_top_ptr_w}),
        .select_i(restore_event_roles_w[RESTORE_EVENT_LEAVES+20]),
        .data_o(read_top_ptr_q_w)
    );
    assign top_ptr_w = read_top_ptr_q_w[2:0];

    generate
        for (ras_entry = 0; ras_entry < RAS_DEPTH; ras_entry = ras_entry + 1) begin : g_top
            assign ras_words_w[ras_entry] = ras_data_r[32*ras_entry +: 32];
            wire [RAS_PTR_BITS:0] unequal_w =
            {1'b0, (selected_write_ptr_w ^ ras_entry[RAS_PTR_BITS-1:0])} + 4'h7;
            wire unused_unequal_w = ^unequal_w[RAS_PTR_BITS-1:0];
            wire [31:0] retained_w = ras_data0_w[32*ras_entry +: 32];
            wire [31:0] selected_w;
            wire [31:0] qualified_w;
            wire [31:0] next_entry_a_w = retained_w;
            wire [31:0] next_entry_b_w = selected_link_w;
            wire [3:0] next_entry_select_w;
            assign next_entry_select_w[1] = !unequal_w[RAS_PTR_BITS];
            wire [7:0] next_entry_copy1_q_w;
            wire unused_next_entry_copy1_w = ^(next_entry_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_entry_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{next_entry_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{next_entry_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(next_entry_copy1_q_w)
            );
            assign next_entry_select_w[2 +: 2] = next_entry_copy1_q_w[1:0];
            wire [7:0] next_entry0_q_w;
            wire unused_next_entry0_w = ^(next_entry0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_entry0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, next_entry_a_w[7:0]}),
                .data1_i({{0{1'b0}}, next_entry_b_w[7:0]}),
                .select_i(next_entry_select_w[2]),
                .data_o(next_entry0_q_w)
            );
            assign selected_w[7:0] = next_entry0_q_w[7:0];
            wire [7:0] next_entry8_q_w;
            wire unused_next_entry8_w = ^(next_entry8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_entry8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, next_entry_a_w[15:8]}),
                .data1_i({{0{1'b0}}, next_entry_b_w[15:8]}),
                .select_i(next_entry_select_w[2]),
                .data_o(next_entry8_q_w)
            );
            assign selected_w[15:8] = next_entry8_q_w[7:0];
            wire [7:0] next_entry16_q_w;
            wire unused_next_entry16_w = ^(next_entry16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_entry16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, next_entry_a_w[23:16]}),
                .data1_i({{0{1'b0}}, next_entry_b_w[23:16]}),
                .select_i(next_entry_select_w[3]),
                .data_o(next_entry16_q_w)
            );
            assign selected_w[23:16] = next_entry16_q_w[7:0];
            wire [7:0] next_entry24_q_w;
            wire unused_next_entry24_w = ^(next_entry24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_entry24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, next_entry_a_w[31:24]}),
                .data1_i({{0{1'b0}}, next_entry_b_w[31:24]}),
                .select_i(next_entry_select_w[3]),
                .data_o(next_entry24_q_w)
            );
            assign selected_w[31:24] = next_entry24_q_w[7:0];
            wire unused_next_entry_select_w = ^next_entry_select_w;
            assign next_entry_select_w[0] = 1'b0;
            wire [31:0] next_push_a_w = retained_w;
            wire [31:0] next_push_b_w = selected_w;
            wire [3:0] next_push_select_w;
            assign next_push_select_w[1] = selected_push_w;
            wire [7:0] next_push_copy1_q_w;
            wire unused_next_push_copy1_w = ^(next_push_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_push_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{next_push_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{next_push_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(next_push_copy1_q_w)
            );
            assign next_push_select_w[2 +: 2] = next_push_copy1_q_w[1:0];
            wire [7:0] next_push0_q_w;
            wire unused_next_push0_w = ^(next_push0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_push0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, next_push_a_w[7:0]}),
                .data1_i({{0{1'b0}}, next_push_b_w[7:0]}),
                .select_i(next_push_select_w[2]),
                .data_o(next_push0_q_w)
            );
            assign qualified_w[7:0] = next_push0_q_w[7:0];
            wire [7:0] next_push8_q_w;
            wire unused_next_push8_w = ^(next_push8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_push8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, next_push_a_w[15:8]}),
                .data1_i({{0{1'b0}}, next_push_b_w[15:8]}),
                .select_i(next_push_select_w[2]),
                .data_o(next_push8_q_w)
            );
            assign qualified_w[15:8] = next_push8_q_w[7:0];
            wire [7:0] next_push16_q_w;
            wire unused_next_push16_w = ^(next_push16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_push16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, next_push_a_w[23:16]}),
                .data1_i({{0{1'b0}}, next_push_b_w[23:16]}),
                .select_i(next_push_select_w[3]),
                .data_o(next_push16_q_w)
            );
            assign qualified_w[23:16] = next_push16_q_w[7:0];
            wire [7:0] next_push24_q_w;
            wire unused_next_push24_w = ^(next_push24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_next_push24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, next_push_a_w[31:24]}),
                .data1_i({{0{1'b0}}, next_push_b_w[31:24]}),
                .select_i(next_push_select_w[3]),
                .data_o(next_push24_q_w)
            );
            assign qualified_w[31:24] = next_push24_q_w[7:0];
            wire unused_next_push_select_w = ^next_push_select_w;
            assign next_push_select_w[0] = 1'b0;
            assign next_data_w[32*ras_entry +: 32] = qualified_w;
        end
    endgenerate
    wire [127:0] top_pairs_w;
    wire [63:0] top_quads_w;
    wire [31:0] top_word_w;
    generate
        wire [127:0] read_top_pairs_a_w = {ras_words_w[6],ras_words_w[4],ras_words_w[2],
            ras_words_w[0]};
        wire [127:0] read_top_pairs_b_w = {ras_words_w[7],ras_words_w[5],ras_words_w[3],
            ras_words_w[1]};
        wire [15:0] read_top_pairs_select_w;
        assign read_top_pairs_select_w[1] = top_ptr_w[0];
        wire [7:0] read_top_pairs_copy1_q_w;
        wire unused_read_top_pairs_copy1_w = ^(read_top_pairs_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_pairs_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_pairs_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(read_top_pairs_copy1_q_w)
        );
        assign read_top_pairs_select_w[2 +: 2] = read_top_pairs_copy1_q_w[1:0];
        wire [7:0] read_top_pairs_copy2_q_w;
        wire unused_read_top_pairs_copy2_w = ^(read_top_pairs_copy2_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs_copy2 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_pairs_select_w[2]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_pairs_select_w[2]}}}),
            .select_i(1'b0),
            .data_o(read_top_pairs_copy2_q_w)
        );
        assign read_top_pairs_select_w[4 +: 2] = read_top_pairs_copy2_q_w[1:0];
        wire [7:0] read_top_pairs_copy3_q_w;
        wire unused_read_top_pairs_copy3_w = ^(read_top_pairs_copy3_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs_copy3 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_pairs_select_w[3]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_pairs_select_w[3]}}}),
            .select_i(1'b0),
            .data_o(read_top_pairs_copy3_q_w)
        );
        assign read_top_pairs_select_w[6 +: 2] = read_top_pairs_copy3_q_w[1:0];
        wire [7:0] read_top_pairs_copy4_q_w;
        wire unused_read_top_pairs_copy4_w = ^(read_top_pairs_copy4_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs_copy4 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_pairs_select_w[4]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_pairs_select_w[4]}}}),
            .select_i(1'b0),
            .data_o(read_top_pairs_copy4_q_w)
        );
        assign read_top_pairs_select_w[8 +: 2] = read_top_pairs_copy4_q_w[1:0];
        wire [7:0] read_top_pairs_copy5_q_w;
        wire unused_read_top_pairs_copy5_w = ^(read_top_pairs_copy5_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs_copy5 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_pairs_select_w[5]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_pairs_select_w[5]}}}),
            .select_i(1'b0),
            .data_o(read_top_pairs_copy5_q_w)
        );
        assign read_top_pairs_select_w[10 +: 2] = read_top_pairs_copy5_q_w[1:0];
        wire [7:0] read_top_pairs_copy6_q_w;
        wire unused_read_top_pairs_copy6_w = ^(read_top_pairs_copy6_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs_copy6 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_pairs_select_w[6]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_pairs_select_w[6]}}}),
            .select_i(1'b0),
            .data_o(read_top_pairs_copy6_q_w)
        );
        assign read_top_pairs_select_w[12 +: 2] = read_top_pairs_copy6_q_w[1:0];
        wire [7:0] read_top_pairs_copy7_q_w;
        wire unused_read_top_pairs_copy7_w = ^(read_top_pairs_copy7_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs_copy7 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_pairs_select_w[7]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_pairs_select_w[7]}}}),
            .select_i(1'b0),
            .data_o(read_top_pairs_copy7_q_w)
        );
        assign read_top_pairs_select_w[14 +: 2] = read_top_pairs_copy7_q_w[1:0];
        wire [7:0] read_top_pairs0_q_w;
        wire unused_read_top_pairs0_w = ^(read_top_pairs0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[7:0]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[7:0]}),
            .select_i(read_top_pairs_select_w[8]),
            .data_o(read_top_pairs0_q_w)
        );
        assign top_pairs_w[7:0] = read_top_pairs0_q_w[7:0];
        wire [7:0] read_top_pairs8_q_w;
        wire unused_read_top_pairs8_w = ^(read_top_pairs8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[15:8]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[15:8]}),
            .select_i(read_top_pairs_select_w[8]),
            .data_o(read_top_pairs8_q_w)
        );
        assign top_pairs_w[15:8] = read_top_pairs8_q_w[7:0];
        wire [7:0] read_top_pairs16_q_w;
        wire unused_read_top_pairs16_w = ^(read_top_pairs16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[23:16]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[23:16]}),
            .select_i(read_top_pairs_select_w[9]),
            .data_o(read_top_pairs16_q_w)
        );
        assign top_pairs_w[23:16] = read_top_pairs16_q_w[7:0];
        wire [7:0] read_top_pairs24_q_w;
        wire unused_read_top_pairs24_w = ^(read_top_pairs24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[31:24]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[31:24]}),
            .select_i(read_top_pairs_select_w[9]),
            .data_o(read_top_pairs24_q_w)
        );
        assign top_pairs_w[31:24] = read_top_pairs24_q_w[7:0];
        wire [7:0] read_top_pairs32_q_w;
        wire unused_read_top_pairs32_w = ^(read_top_pairs32_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs32 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[39:32]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[39:32]}),
            .select_i(read_top_pairs_select_w[10]),
            .data_o(read_top_pairs32_q_w)
        );
        assign top_pairs_w[39:32] = read_top_pairs32_q_w[7:0];
        wire [7:0] read_top_pairs40_q_w;
        wire unused_read_top_pairs40_w = ^(read_top_pairs40_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs40 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[47:40]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[47:40]}),
            .select_i(read_top_pairs_select_w[10]),
            .data_o(read_top_pairs40_q_w)
        );
        assign top_pairs_w[47:40] = read_top_pairs40_q_w[7:0];
        wire [7:0] read_top_pairs48_q_w;
        wire unused_read_top_pairs48_w = ^(read_top_pairs48_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs48 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[55:48]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[55:48]}),
            .select_i(read_top_pairs_select_w[11]),
            .data_o(read_top_pairs48_q_w)
        );
        assign top_pairs_w[55:48] = read_top_pairs48_q_w[7:0];
        wire [7:0] read_top_pairs56_q_w;
        wire unused_read_top_pairs56_w = ^(read_top_pairs56_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs56 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[63:56]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[63:56]}),
            .select_i(read_top_pairs_select_w[11]),
            .data_o(read_top_pairs56_q_w)
        );
        assign top_pairs_w[63:56] = read_top_pairs56_q_w[7:0];
        wire [7:0] read_top_pairs64_q_w;
        wire unused_read_top_pairs64_w = ^(read_top_pairs64_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs64 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[71:64]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[71:64]}),
            .select_i(read_top_pairs_select_w[12]),
            .data_o(read_top_pairs64_q_w)
        );
        assign top_pairs_w[71:64] = read_top_pairs64_q_w[7:0];
        wire [7:0] read_top_pairs72_q_w;
        wire unused_read_top_pairs72_w = ^(read_top_pairs72_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs72 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[79:72]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[79:72]}),
            .select_i(read_top_pairs_select_w[12]),
            .data_o(read_top_pairs72_q_w)
        );
        assign top_pairs_w[79:72] = read_top_pairs72_q_w[7:0];
        wire [7:0] read_top_pairs80_q_w;
        wire unused_read_top_pairs80_w = ^(read_top_pairs80_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs80 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[87:80]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[87:80]}),
            .select_i(read_top_pairs_select_w[13]),
            .data_o(read_top_pairs80_q_w)
        );
        assign top_pairs_w[87:80] = read_top_pairs80_q_w[7:0];
        wire [7:0] read_top_pairs88_q_w;
        wire unused_read_top_pairs88_w = ^(read_top_pairs88_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs88 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[95:88]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[95:88]}),
            .select_i(read_top_pairs_select_w[13]),
            .data_o(read_top_pairs88_q_w)
        );
        assign top_pairs_w[95:88] = read_top_pairs88_q_w[7:0];
        wire [7:0] read_top_pairs96_q_w;
        wire unused_read_top_pairs96_w = ^(read_top_pairs96_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs96 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[103:96]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[103:96]}),
            .select_i(read_top_pairs_select_w[14]),
            .data_o(read_top_pairs96_q_w)
        );
        assign top_pairs_w[103:96] = read_top_pairs96_q_w[7:0];
        wire [7:0] read_top_pairs104_q_w;
        wire unused_read_top_pairs104_w = ^(read_top_pairs104_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs104 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[111:104]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[111:104]}),
            .select_i(read_top_pairs_select_w[14]),
            .data_o(read_top_pairs104_q_w)
        );
        assign top_pairs_w[111:104] = read_top_pairs104_q_w[7:0];
        wire [7:0] read_top_pairs112_q_w;
        wire unused_read_top_pairs112_w = ^(read_top_pairs112_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs112 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[119:112]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[119:112]}),
            .select_i(read_top_pairs_select_w[15]),
            .data_o(read_top_pairs112_q_w)
        );
        assign top_pairs_w[119:112] = read_top_pairs112_q_w[7:0];
        wire [7:0] read_top_pairs120_q_w;
        wire unused_read_top_pairs120_w = ^(read_top_pairs120_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_pairs120 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_pairs_a_w[127:120]}),
            .data1_i({{0{1'b0}}, read_top_pairs_b_w[127:120]}),
            .select_i(read_top_pairs_select_w[15]),
            .data_o(read_top_pairs120_q_w)
        );
        assign top_pairs_w[127:120] = read_top_pairs120_q_w[7:0];
        wire unused_read_top_pairs_select_w = ^read_top_pairs_select_w;
        assign read_top_pairs_select_w[0] = 1'b0;
        wire [63:0] read_top_quads_a_w = {top_pairs_w[95:64],top_pairs_w[31:0]};
        wire [63:0] read_top_quads_b_w = {top_pairs_w[127:96],top_pairs_w[63:32]};
        wire [7:0] read_top_quads_select_w;
        assign read_top_quads_select_w[1] = top_ptr_w[1];
        wire [7:0] read_top_quads_copy1_q_w;
        wire unused_read_top_quads_copy1_w = ^(read_top_quads_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_quads_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_quads_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(read_top_quads_copy1_q_w)
        );
        assign read_top_quads_select_w[2 +: 2] = read_top_quads_copy1_q_w[1:0];
        wire [7:0] read_top_quads_copy2_q_w;
        wire unused_read_top_quads_copy2_w = ^(read_top_quads_copy2_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads_copy2 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_quads_select_w[2]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_quads_select_w[2]}}}),
            .select_i(1'b0),
            .data_o(read_top_quads_copy2_q_w)
        );
        assign read_top_quads_select_w[4 +: 2] = read_top_quads_copy2_q_w[1:0];
        wire [7:0] read_top_quads_copy3_q_w;
        wire unused_read_top_quads_copy3_w = ^(read_top_quads_copy3_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads_copy3 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_quads_select_w[3]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_quads_select_w[3]}}}),
            .select_i(1'b0),
            .data_o(read_top_quads_copy3_q_w)
        );
        assign read_top_quads_select_w[6 +: 2] = read_top_quads_copy3_q_w[1:0];
        wire [7:0] read_top_quads0_q_w;
        wire unused_read_top_quads0_w = ^(read_top_quads0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_quads_a_w[7:0]}),
            .data1_i({{0{1'b0}}, read_top_quads_b_w[7:0]}),
            .select_i(read_top_quads_select_w[4]),
            .data_o(read_top_quads0_q_w)
        );
        assign top_quads_w[7:0] = read_top_quads0_q_w[7:0];
        wire [7:0] read_top_quads8_q_w;
        wire unused_read_top_quads8_w = ^(read_top_quads8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_quads_a_w[15:8]}),
            .data1_i({{0{1'b0}}, read_top_quads_b_w[15:8]}),
            .select_i(read_top_quads_select_w[4]),
            .data_o(read_top_quads8_q_w)
        );
        assign top_quads_w[15:8] = read_top_quads8_q_w[7:0];
        wire [7:0] read_top_quads16_q_w;
        wire unused_read_top_quads16_w = ^(read_top_quads16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_quads_a_w[23:16]}),
            .data1_i({{0{1'b0}}, read_top_quads_b_w[23:16]}),
            .select_i(read_top_quads_select_w[5]),
            .data_o(read_top_quads16_q_w)
        );
        assign top_quads_w[23:16] = read_top_quads16_q_w[7:0];
        wire [7:0] read_top_quads24_q_w;
        wire unused_read_top_quads24_w = ^(read_top_quads24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_quads_a_w[31:24]}),
            .data1_i({{0{1'b0}}, read_top_quads_b_w[31:24]}),
            .select_i(read_top_quads_select_w[5]),
            .data_o(read_top_quads24_q_w)
        );
        assign top_quads_w[31:24] = read_top_quads24_q_w[7:0];
        wire [7:0] read_top_quads32_q_w;
        wire unused_read_top_quads32_w = ^(read_top_quads32_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads32 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_quads_a_w[39:32]}),
            .data1_i({{0{1'b0}}, read_top_quads_b_w[39:32]}),
            .select_i(read_top_quads_select_w[6]),
            .data_o(read_top_quads32_q_w)
        );
        assign top_quads_w[39:32] = read_top_quads32_q_w[7:0];
        wire [7:0] read_top_quads40_q_w;
        wire unused_read_top_quads40_w = ^(read_top_quads40_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads40 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_quads_a_w[47:40]}),
            .data1_i({{0{1'b0}}, read_top_quads_b_w[47:40]}),
            .select_i(read_top_quads_select_w[6]),
            .data_o(read_top_quads40_q_w)
        );
        assign top_quads_w[47:40] = read_top_quads40_q_w[7:0];
        wire [7:0] read_top_quads48_q_w;
        wire unused_read_top_quads48_w = ^(read_top_quads48_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads48 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_quads_a_w[55:48]}),
            .data1_i({{0{1'b0}}, read_top_quads_b_w[55:48]}),
            .select_i(read_top_quads_select_w[7]),
            .data_o(read_top_quads48_q_w)
        );
        assign top_quads_w[55:48] = read_top_quads48_q_w[7:0];
        wire [7:0] read_top_quads56_q_w;
        wire unused_read_top_quads56_w = ^(read_top_quads56_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_quads56 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_quads_a_w[63:56]}),
            .data1_i({{0{1'b0}}, read_top_quads_b_w[63:56]}),
            .select_i(read_top_quads_select_w[7]),
            .data_o(read_top_quads56_q_w)
        );
        assign top_quads_w[63:56] = read_top_quads56_q_w[7:0];
        wire unused_read_top_quads_select_w = ^read_top_quads_select_w;
        assign read_top_quads_select_w[0] = 1'b0;
        wire [31:0] read_top_word_a_w = top_quads_w[31:0];
        wire [31:0] read_top_word_b_w = top_quads_w[63:32];
        wire [3:0] read_top_word_select_w;
        assign read_top_word_select_w[1] = top_ptr_w[2];
        wire [7:0] read_top_word_copy1_q_w;
        wire unused_read_top_word_copy1_w = ^(read_top_word_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_word_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{read_top_word_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{read_top_word_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(read_top_word_copy1_q_w)
        );
        assign read_top_word_select_w[2 +: 2] = read_top_word_copy1_q_w[1:0];
        wire [7:0] read_top_word0_q_w;
        wire unused_read_top_word0_w = ^(read_top_word0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_word0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_word_a_w[7:0]}),
            .data1_i({{0{1'b0}}, read_top_word_b_w[7:0]}),
            .select_i(read_top_word_select_w[2]),
            .data_o(read_top_word0_q_w)
        );
        assign top_word_w[7:0] = read_top_word0_q_w[7:0];
        wire [7:0] read_top_word8_q_w;
        wire unused_read_top_word8_w = ^(read_top_word8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_word8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_word_a_w[15:8]}),
            .data1_i({{0{1'b0}}, read_top_word_b_w[15:8]}),
            .select_i(read_top_word_select_w[2]),
            .data_o(read_top_word8_q_w)
        );
        assign top_word_w[15:8] = read_top_word8_q_w[7:0];
        wire [7:0] read_top_word16_q_w;
        wire unused_read_top_word16_w = ^(read_top_word16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_word16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_word_a_w[23:16]}),
            .data1_i({{0{1'b0}}, read_top_word_b_w[23:16]}),
            .select_i(read_top_word_select_w[3]),
            .data_o(read_top_word16_q_w)
        );
        assign top_word_w[23:16] = read_top_word16_q_w[7:0];
        wire [7:0] read_top_word24_q_w;
        wire unused_read_top_word24_w = ^(read_top_word24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_read_top_word24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, read_top_word_a_w[31:24]}),
            .data1_i({{0{1'b0}}, read_top_word_b_w[31:24]}),
            .select_i(read_top_word_select_w[3]),
            .data_o(read_top_word24_q_w)
        );
        assign top_word_w[31:24] = read_top_word24_q_w[7:0];
        wire unused_read_top_word_select_w = ^read_top_word_select_w;
        assign read_top_word_select_w[0] = 1'b0;
    endgenerate
    wire [31:0] restored_pop_top_w;
    wire [31:0] restored_selected_top_w;
    generate
        wire [31:0] restore_pop_top_a_w = ras_restore_top_i;
        wire [31:0] restore_pop_top_b_w = top_word_w;
        wire [3:0] restore_pop_top_select_w;
        assign restore_pop_top_select_w[1] = restore_pop_w;
        wire [7:0] restore_pop_top_copy1_q_w;
        wire unused_restore_pop_top_copy1_w = ^(restore_pop_top_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_pop_top_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{restore_pop_top_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{restore_pop_top_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(restore_pop_top_copy1_q_w)
        );
        assign restore_pop_top_select_w[2 +: 2] = restore_pop_top_copy1_q_w[1:0];
        wire [7:0] restore_pop_top0_q_w;
        wire unused_restore_pop_top0_w = ^(restore_pop_top0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_pop_top0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_pop_top_a_w[7:0]}),
            .data1_i({{0{1'b0}}, restore_pop_top_b_w[7:0]}),
            .select_i(restore_pop_top_select_w[2]),
            .data_o(restore_pop_top0_q_w)
        );
        assign restored_pop_top_w[7:0] = restore_pop_top0_q_w[7:0];
        wire [7:0] restore_pop_top8_q_w;
        wire unused_restore_pop_top8_w = ^(restore_pop_top8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_pop_top8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_pop_top_a_w[15:8]}),
            .data1_i({{0{1'b0}}, restore_pop_top_b_w[15:8]}),
            .select_i(restore_pop_top_select_w[2]),
            .data_o(restore_pop_top8_q_w)
        );
        assign restored_pop_top_w[15:8] = restore_pop_top8_q_w[7:0];
        wire [7:0] restore_pop_top16_q_w;
        wire unused_restore_pop_top16_w = ^(restore_pop_top16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_pop_top16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_pop_top_a_w[23:16]}),
            .data1_i({{0{1'b0}}, restore_pop_top_b_w[23:16]}),
            .select_i(restore_pop_top_select_w[3]),
            .data_o(restore_pop_top16_q_w)
        );
        assign restored_pop_top_w[23:16] = restore_pop_top16_q_w[7:0];
        wire [7:0] restore_pop_top24_q_w;
        wire unused_restore_pop_top24_w = ^(restore_pop_top24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_pop_top24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_pop_top_a_w[31:24]}),
            .data1_i({{0{1'b0}}, restore_pop_top_b_w[31:24]}),
            .select_i(restore_pop_top_select_w[3]),
            .data_o(restore_pop_top24_q_w)
        );
        assign restored_pop_top_w[31:24] = restore_pop_top24_q_w[7:0];
        wire unused_restore_pop_top_select_w = ^restore_pop_top_select_w;
        assign restore_pop_top_select_w[0] = 1'b0;
        wire [31:0] restore_push_top_a_w = restored_pop_top_w;
        wire [31:0] restore_push_top_b_w = ras_restore_link_i;
        wire [3:0] restore_push_top_select_w;
        assign restore_push_top_select_w[1] = restore_push_event_roles_w[RESTORE_PUSH_EVENT_LEAVES+
            18];
        wire [7:0] restore_push_top_copy1_q_w;
        wire unused_restore_push_top_copy1_w = ^(restore_push_top_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_push_top_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{restore_push_top_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{restore_push_top_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(restore_push_top_copy1_q_w)
        );
        assign restore_push_top_select_w[2 +: 2] = restore_push_top_copy1_q_w[1:0];
        wire [7:0] restore_push_top0_q_w;
        wire unused_restore_push_top0_w = ^(restore_push_top0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_push_top0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_push_top_a_w[7:0]}),
            .data1_i({{0{1'b0}}, restore_push_top_b_w[7:0]}),
            .select_i(restore_push_top_select_w[2]),
            .data_o(restore_push_top0_q_w)
        );
        assign restored_selected_top_w[7:0] = restore_push_top0_q_w[7:0];
        wire [7:0] restore_push_top8_q_w;
        wire unused_restore_push_top8_w = ^(restore_push_top8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_push_top8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_push_top_a_w[15:8]}),
            .data1_i({{0{1'b0}}, restore_push_top_b_w[15:8]}),
            .select_i(restore_push_top_select_w[2]),
            .data_o(restore_push_top8_q_w)
        );
        assign restored_selected_top_w[15:8] = restore_push_top8_q_w[7:0];
        wire [7:0] restore_push_top16_q_w;
        wire unused_restore_push_top16_w = ^(restore_push_top16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_push_top16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_push_top_a_w[23:16]}),
            .data1_i({{0{1'b0}}, restore_push_top_b_w[23:16]}),
            .select_i(restore_push_top_select_w[3]),
            .data_o(restore_push_top16_q_w)
        );
        assign restored_selected_top_w[23:16] = restore_push_top16_q_w[7:0];
        wire [7:0] restore_push_top24_q_w;
        wire unused_restore_push_top24_w = ^(restore_push_top24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_push_top24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_push_top_a_w[31:24]}),
            .data1_i({{0{1'b0}}, restore_push_top_b_w[31:24]}),
            .select_i(restore_push_top_select_w[3]),
            .data_o(restore_push_top24_q_w)
        );
        assign restored_selected_top_w[31:24] = restore_push_top24_q_w[7:0];
        wire unused_restore_push_top_select_w = ^restore_push_top_select_w;
        assign restore_push_top_select_w[0] = 1'b0;
        wire [31:0] restore_select_top_a_w = top_word_w;
        wire [31:0] restore_select_top_b_w = restored_selected_top_w;
        wire [3:0] restore_select_top_select_w;
        assign restore_select_top_select_w[1] = restore_event_roles_w[RESTORE_EVENT_LEAVES+21];
        wire [7:0] restore_select_top_copy1_q_w;
        wire unused_restore_select_top_copy1_w = ^(restore_select_top_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *)
            edrv32_cpu2_late_mux8 u_restore_select_top_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{restore_select_top_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{restore_select_top_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(restore_select_top_copy1_q_w)
        );
        assign restore_select_top_select_w[2 +: 2] = restore_select_top_copy1_q_w[1:0];
        wire [7:0] restore_select_top0_q_w;
        wire unused_restore_select_top0_w = ^(restore_select_top0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_select_top0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_select_top_a_w[7:0]}),
            .data1_i({{0{1'b0}}, restore_select_top_b_w[7:0]}),
            .select_i(restore_select_top_select_w[2]),
            .data_o(restore_select_top0_q_w)
        );
        assign top_w[7:0] = restore_select_top0_q_w[7:0];
        wire [7:0] restore_select_top8_q_w;
        wire unused_restore_select_top8_w = ^(restore_select_top8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_select_top8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_select_top_a_w[15:8]}),
            .data1_i({{0{1'b0}}, restore_select_top_b_w[15:8]}),
            .select_i(restore_select_top_select_w[2]),
            .data_o(restore_select_top8_q_w)
        );
        assign top_w[15:8] = restore_select_top8_q_w[7:0];
        wire [7:0] restore_select_top16_q_w;
        wire unused_restore_select_top16_w = ^(restore_select_top16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_select_top16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_select_top_a_w[23:16]}),
            .data1_i({{0{1'b0}}, restore_select_top_b_w[23:16]}),
            .select_i(restore_select_top_select_w[3]),
            .data_o(restore_select_top16_q_w)
        );
        assign top_w[23:16] = restore_select_top16_q_w[7:0];
        wire [7:0] restore_select_top24_q_w;
        wire unused_restore_select_top24_w = ^(restore_select_top24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_select_top24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, restore_select_top_a_w[31:24]}),
            .data1_i({{0{1'b0}}, restore_select_top_b_w[31:24]}),
            .select_i(restore_select_top_select_w[3]),
            .data_o(restore_select_top24_q_w)
        );
        assign top_w[31:24] = restore_select_top24_q_w[7:0];
        wire unused_restore_select_top_select_w = ^restore_select_top_select_w;
        assign restore_select_top_select_w[0] = 1'b0;
    endgenerate
    assign fast0_ras_top_o = top_w;
    wire target0_return_w;
    wire [7:0] target0_return_q_w;
    wire unused_target0_return_w = ^(target0_return_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target0_return (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, pop0_type_w}),
        .select_i(ras_nonempty_w),
        .data_o(target0_return_q_w)
    );
    assign target0_return_w = target0_return_q_w[0:0];
    generate
        wire [31:0] target0_source_a_w = query_btb_w[0][31:0];
        wire [31:0] target0_source_b_w = top_w;
        wire [3:0] target0_source_select_w;
        assign target0_source_select_w[1] = target0_return_w;
        wire [7:0] target0_source_copy1_q_w;
        wire unused_target0_source_copy1_w = ^(target0_source_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target0_source_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{target0_source_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{target0_source_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(target0_source_copy1_q_w)
        );
        assign target0_source_select_w[2 +: 2] = target0_source_copy1_q_w[1:0];
        wire [7:0] target0_source0_q_w;
        wire unused_target0_source0_w = ^(target0_source0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target0_source0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, target0_source_a_w[7:0]}),
            .data1_i({{0{1'b0}}, target0_source_b_w[7:0]}),
            .select_i(target0_source_select_w[2]),
            .data_o(target0_source0_q_w)
        );
        assign target_w[0 +: 8] = target0_source0_q_w[7:0];
        wire [7:0] target0_source8_q_w;
        wire unused_target0_source8_w = ^(target0_source8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target0_source8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, target0_source_a_w[15:8]}),
            .data1_i({{0{1'b0}}, target0_source_b_w[15:8]}),
            .select_i(target0_source_select_w[2]),
            .data_o(target0_source8_q_w)
        );
        assign target_w[8 +: 8] = target0_source8_q_w[7:0];
        wire [7:0] target0_source16_q_w;
        wire unused_target0_source16_w = ^(target0_source16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target0_source16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, target0_source_a_w[23:16]}),
            .data1_i({{0{1'b0}}, target0_source_b_w[23:16]}),
            .select_i(target0_source_select_w[3]),
            .data_o(target0_source16_q_w)
        );
        assign target_w[16 +: 8] = target0_source16_q_w[7:0];
        wire [7:0] target0_source24_q_w;
        wire unused_target0_source24_w = ^(target0_source24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target0_source24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, target0_source_a_w[31:24]}),
            .data1_i({{0{1'b0}}, target0_source_b_w[31:24]}),
            .select_i(target0_source_select_w[3]),
            .data_o(target0_source24_q_w)
        );
        assign target_w[24 +: 8] = target0_source24_q_w[7:0];
        wire unused_target0_source_select_w = ^target0_source_select_w;
        assign target0_source_select_w[0] = 1'b0;
    endgenerate

    wire target1_return_w;
    wire [7:0] target1_return_q_w;
    wire unused_target1_return_w = ^(target1_return_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target1_return (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, pop1_type_predicate_w}),
        .select_i(ras_nonempty_w),
        .data_o(target1_return_q_w)
    );
    assign target1_return_w = target1_return_q_w[0:0];
    generate
        wire [31:0] target1_source_a_w = query_btb_w[1][31:0];
        wire [31:0] target1_source_b_w = top_w;
        wire [3:0] target1_source_select_w;
        assign target1_source_select_w[1] = target1_return_w;
        wire [7:0] target1_source_copy1_q_w;
        wire unused_target1_source_copy1_w = ^(target1_source_copy1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target1_source_copy1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, {2{target1_source_select_w[1]}}}),
            .data1_i({{6{1'b0}}, {2{target1_source_select_w[1]}}}),
            .select_i(1'b0),
            .data_o(target1_source_copy1_q_w)
        );
        assign target1_source_select_w[2 +: 2] = target1_source_copy1_q_w[1:0];
        wire [7:0] target1_source0_q_w;
        wire unused_target1_source0_w = ^(target1_source0_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target1_source0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, target1_source_a_w[7:0]}),
            .data1_i({{0{1'b0}}, target1_source_b_w[7:0]}),
            .select_i(target1_source_select_w[2]),
            .data_o(target1_source0_q_w)
        );
        assign target_w[32 +: 8] = target1_source0_q_w[7:0];
        wire [7:0] target1_source8_q_w;
        wire unused_target1_source8_w = ^(target1_source8_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target1_source8 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, target1_source_a_w[15:8]}),
            .data1_i({{0{1'b0}}, target1_source_b_w[15:8]}),
            .select_i(target1_source_select_w[2]),
            .data_o(target1_source8_q_w)
        );
        assign target_w[40 +: 8] = target1_source8_q_w[7:0];
        wire [7:0] target1_source16_q_w;
        wire unused_target1_source16_w = ^(target1_source16_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target1_source16 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, target1_source_a_w[23:16]}),
            .data1_i({{0{1'b0}}, target1_source_b_w[23:16]}),
            .select_i(target1_source_select_w[3]),
            .data_o(target1_source16_q_w)
        );
        assign target_w[48 +: 8] = target1_source16_q_w[7:0];
        wire [7:0] target1_source24_q_w;
        wire unused_target1_source24_w = ^(target1_source24_q_w >> 8);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_target1_source24 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{0{1'b0}}, target1_source_a_w[31:24]}),
            .data1_i({{0{1'b0}}, target1_source_b_w[31:24]}),
            .select_i(target1_source_select_w[3]),
            .data_o(target1_source24_q_w)
        );
        assign target_w[56 +: 8] = target1_source24_q_w[7:0];
        wire unused_target1_source_select_w = ^target1_source_select_w;
        assign target1_source_select_w[0] = 1'b0;
    endgenerate

    wire [4:0] restore_original_nonzero_w = {1'b0,ras_restore_count_i} + 5'h0f;
    wire unused_original_nonzero_w = ^restore_original_nonzero_w[3:0];
    wire [7:0] restore_pop_q_w;
    wire unused_restore_pop_w = ^(restore_pop_q_w >> 1);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_pop (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{7{1'b0}}, 1'b0}),
        .data1_i({{7{1'b0}}, restore_original_nonzero_w[4]}),
        .select_i(ras_restore_pop_i),
        .data_o(restore_pop_q_w)
    );
    assign restore_pop_w = restore_pop_q_w[0:0];

    wire [7:0] restore_write_ptr_q_w;
    wire unused_restore_write_ptr_w = ^(restore_write_ptr_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_write_ptr (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, ras_restore_ptr_i}),
        .data1_i({{5{1'b0}}, restore_ptr_dec_w}),
        .select_i(restore_pop_w),
        .data_o(restore_write_ptr_q_w)
    );
    assign restore_write_ptr_w = restore_write_ptr_q_w[2:0];

    wire [RAS_PTR_BITS-1:0] captured_ptr_w;
    wire [RAS_COUNT_BITS-1:0] captured_count_w;
    wire [7:0] capture_ptr_q_w;
    wire unused_capture_ptr_w = ^(capture_ptr_q_w >> 3);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_capture_ptr (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{5{1'b0}}, restore_ptr_w}),
        .data1_i({{5{1'b0}}, next_ptr_w}),
        .select_i(predict_event_roles_w[PREDICT_EVENT_LEAVES+16]),
        .data_o(capture_ptr_q_w)
    );
    assign captured_ptr_w = capture_ptr_q_w[2:0];
    wire [7:0] capture_count_q_w;
    wire unused_capture_count_w = ^(capture_count_q_w >> 4);
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_capture_count (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({{4{1'b0}}, restore_count_w}),
        .data1_i({{4{1'b0}}, next_count_w}),
        .select_i(predict_event_roles_w[PREDICT_EVENT_LEAVES+17]),
        .data_o(capture_count_q_w)
    );
    assign captured_count_w = capture_count_q_w[3:0];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            ras_ptr_r <= {RAS_PTR_BITS{1'b0}};
            ras_count_r <= {RAS_COUNT_BITS{1'b0}};
        end else if (restore_event_roles_w[RESTORE_EVENT_LEAVES+22] ||
            predict_event_roles_w[PREDICT_EVENT_LEAVES+18]) begin
            ras_ptr_r <= captured_ptr_w;
            ras_count_r <= captured_count_w;
        end
    end
    generate
        for (ras_entry = 0; ras_entry < RAS_DEPTH; ras_entry = ras_entry + 1) begin : g_ras_data
            wire [RAS_BITS-1:0] advanced_w;
            wire unused_data_w;
            assign unused_data_w = ^advanced_w;
            assign advanced_w = next_data_w;
            genvar half;
            for (half = 0; half < 2; half = half + 1) begin : g_half
                reg [15:0] data_r;
                wire [RAS_PTR_BITS:0] write_unequal_w =
                {1'b0, (restore_write_ptr_w ^ ras_entry[RAS_PTR_BITS-1:0])} + 4'h7;
                wire [RAS_PTR_BITS:0] top_unequal_w =
                {1'b0, (restore_top_ptr_w ^ ras_entry[RAS_PTR_BITS-1:0])} + 4'h7;
                wire unused_unequal_w = ^{write_unequal_w[RAS_PTR_BITS-1:0],
                top_unequal_w[RAS_PTR_BITS-1:0]};
                wire [15:0] retained_w = ras_data_r[32*ras_entry+16*half +: 16];
                wire [15:0] restored_top_w;
                wire [15:0] known_top_w;
                wire [15:0] written_w;
                wire [15:0] restored_w;
                wire [15:0] advanced_half_w = advanced_w[32*ras_entry+16*half +: 16];
                wire [15:0] captured_w;
                wire [15:0] restore_top_a_w = retained_w;
                wire [15:0] restore_top_b_w = ras_restore_top_i[16*half +: 16];
                wire [3:0] restore_top_select_w;
                assign restore_top_select_w[1] = !top_unequal_w[RAS_PTR_BITS];
                wire [7:0] restore_top_copy1_q_w;
                wire unused_restore_top_copy1_w = ^(restore_top_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_restore_top_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{restore_top_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{restore_top_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(restore_top_copy1_q_w)
                );
                assign restore_top_select_w[2 +: 2] = restore_top_copy1_q_w[1:0];
                wire [7:0] restore_top0_q_w;
                wire unused_restore_top0_w = ^(restore_top0_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_top0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, restore_top_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, restore_top_b_w[7:0]}),
                    .select_i(restore_top_select_w[2]),
                    .data_o(restore_top0_q_w)
                );
                assign restored_top_w[7:0] = restore_top0_q_w[7:0];
                wire [7:0] restore_top8_q_w;
                wire unused_restore_top8_w = ^(restore_top8_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_top8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, restore_top_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, restore_top_b_w[15:8]}),
                    .select_i(restore_top_select_w[2]),
                    .data_o(restore_top8_q_w)
                );
                assign restored_top_w[15:8] = restore_top8_q_w[7:0];
                wire unused_restore_top_select_w = ^restore_top_select_w;
                assign restore_top_select_w[0] = 1'b0;
                wire [15:0] restore_nonempty_a_w = retained_w;
                wire [15:0] restore_nonempty_b_w = restored_top_w;
                wire [3:0] restore_nonempty_select_w;
                assign restore_nonempty_select_w[1] = ras_restore_count_i != 0;
                wire [7:0] restore_nonempty_copy1_q_w;
                wire unused_restore_nonempty_copy1_w = ^(restore_nonempty_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_restore_nonempty_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{restore_nonempty_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{restore_nonempty_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(restore_nonempty_copy1_q_w)
                );
                assign restore_nonempty_select_w[2 +: 2] = restore_nonempty_copy1_q_w[1:0];
                wire [7:0] restore_nonempty0_q_w;
                wire unused_restore_nonempty0_w = ^(restore_nonempty0_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_restore_nonempty0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, restore_nonempty_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, restore_nonempty_b_w[7:0]}),
                    .select_i(restore_nonempty_select_w[2]),
                    .data_o(restore_nonempty0_q_w)
                );
                assign known_top_w[7:0] = restore_nonempty0_q_w[7:0];
                wire [7:0] restore_nonempty8_q_w;
                wire unused_restore_nonempty8_w = ^(restore_nonempty8_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_restore_nonempty8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, restore_nonempty_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, restore_nonempty_b_w[15:8]}),
                    .select_i(restore_nonempty_select_w[2]),
                    .data_o(restore_nonempty8_q_w)
                );
                assign known_top_w[15:8] = restore_nonempty8_q_w[7:0];
                wire unused_restore_nonempty_select_w = ^restore_nonempty_select_w;
                assign restore_nonempty_select_w[0] = 1'b0;
                wire [15:0] restore_write_a_w = known_top_w;
                wire [15:0] restore_write_b_w = ras_restore_link_i[16*half +: 16];
                wire [3:0] restore_write_select_w;
                assign restore_write_select_w[1] = !write_unequal_w[RAS_PTR_BITS];
                wire [7:0] restore_write_copy1_q_w;
                wire unused_restore_write_copy1_w = ^(restore_write_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_restore_write_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{restore_write_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{restore_write_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(restore_write_copy1_q_w)
                );
                assign restore_write_select_w[2 +: 2] = restore_write_copy1_q_w[1:0];
                wire [7:0] restore_write0_q_w;
                wire unused_restore_write0_w = ^(restore_write0_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_write0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, restore_write_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, restore_write_b_w[7:0]}),
                    .select_i(restore_write_select_w[2]),
                    .data_o(restore_write0_q_w)
                );
                assign written_w[7:0] = restore_write0_q_w[7:0];
                wire [7:0] restore_write8_q_w;
                wire unused_restore_write8_w = ^(restore_write8_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_write8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, restore_write_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, restore_write_b_w[15:8]}),
                    .select_i(restore_write_select_w[2]),
                    .data_o(restore_write8_q_w)
                );
                assign written_w[15:8] = restore_write8_q_w[7:0];
                wire unused_restore_write_select_w = ^restore_write_select_w;
                assign restore_write_select_w[0] = 1'b0;
                wire [15:0] restore_push_a_w = known_top_w;
                wire [15:0] restore_push_b_w = written_w;
                wire [3:0] restore_push_select_w;
                assign restore_push_select_w[1] =
                    restore_push_event_roles_w[RESTORE_PUSH_EVENT_LEAVES+2*ras_entry+half];
                wire [7:0] restore_push_copy1_q_w;
                wire unused_restore_push_copy1_w = ^(restore_push_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_restore_push_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{restore_push_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{restore_push_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(restore_push_copy1_q_w)
                );
                assign restore_push_select_w[2 +: 2] = restore_push_copy1_q_w[1:0];
                wire [7:0] restore_push0_q_w;
                wire unused_restore_push0_w = ^(restore_push0_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_push0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, restore_push_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, restore_push_b_w[7:0]}),
                    .select_i(restore_push_select_w[2]),
                    .data_o(restore_push0_q_w)
                );
                assign restored_w[7:0] = restore_push0_q_w[7:0];
                wire [7:0] restore_push8_q_w;
                wire unused_restore_push8_w = ^(restore_push8_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_restore_push8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, restore_push_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, restore_push_b_w[15:8]}),
                    .select_i(restore_push_select_w[2]),
                    .data_o(restore_push8_q_w)
                );
                assign restored_w[15:8] = restore_push8_q_w[7:0];
                wire unused_restore_push_select_w = ^restore_push_select_w;
                assign restore_push_select_w[0] = 1'b0;
                wire [15:0] data_capture_a_w = restored_w;
                wire [15:0] data_capture_b_w = advanced_half_w;
                wire [3:0] data_capture_select_w;
                assign data_capture_select_w[1] = predict_event_roles_w[PREDICT_EVENT_LEAVES+
                    2*ras_entry+half];
                wire [7:0] data_capture_copy1_q_w;
                wire unused_data_capture_copy1_w = ^(data_capture_copy1_q_w >> 2);
                (* keep = "true", keep_hierarchy = "yes" *)
                    edrv32_cpu2_late_mux8 u_data_capture_copy1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, {2{data_capture_select_w[1]}}}),
                    .data1_i({{6{1'b0}}, {2{data_capture_select_w[1]}}}),
                    .select_i(1'b0),
                    .data_o(data_capture_copy1_q_w)
                );
                assign data_capture_select_w[2 +: 2] = data_capture_copy1_q_w[1:0];
                wire [7:0] data_capture0_q_w;
                wire unused_data_capture0_w = ^(data_capture0_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_data_capture0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, data_capture_a_w[7:0]}),
                    .data1_i({{0{1'b0}}, data_capture_b_w[7:0]}),
                    .select_i(data_capture_select_w[2]),
                    .data_o(data_capture0_q_w)
                );
                assign captured_w[7:0] = data_capture0_q_w[7:0];
                wire [7:0] data_capture8_q_w;
                wire unused_data_capture8_w = ^(data_capture8_q_w >> 8);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_data_capture8 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{0{1'b0}}, data_capture_a_w[15:8]}),
                    .data1_i({{0{1'b0}}, data_capture_b_w[15:8]}),
                    .select_i(data_capture_select_w[2]),
                    .data_o(data_capture8_q_w)
                );
                assign captured_w[15:8] = data_capture8_q_w[7:0];
                wire unused_data_capture_select_w = ^data_capture_select_w;
                assign data_capture_select_w[0] = 1'b0;
                assign restore_data_w[32*ras_entry+16*half +: 16] = restored_w;
                always @(posedge clk_i) begin
                    if (restore_event_roles_w[RESTORE_EVENT_LEAVES+2*ras_entry+half] ||
                        predict_event_roles_w[PREDICT_EVENT_LEAVES+2*ras_entry+half])
                    data_r <= captured_w;
                end
                assign ras_data_w_out[32*ras_entry+16*half +: 16] = data_r;
            end
        end
    endgenerate
    assign ras_data_r = ras_data_w_out;
    assign fast0_hit_o = query_hit_w[0];
    assign fast0_taken_o = taken0_w;
    assign fast0_target_o = target_w[0 +: 32];
    assign fast0_type_o = query_btb_w[0][34:32];
    assign fast0_fast_index_o = query_index_w[0];
    assign fast0_ras_ptr_o = ras_ptr0_w;
    assign fast0_ras_count_o = ras_count0_w;
    assign fast1_hit_o = query_hit_w[1];
    assign fast1_taken_o = raw_taken1_w;
    assign fast1_target_o = target_w[32 +: 32];
    assign fast1_type_o = query_btb_w[1][34:32];
    assign fast1_fast_index_o = query_index_w[1];
    assign unused_w = ^{mem_predict_train_valid_i,ex_update_w,pending_pc_r,pending_target_r,
        pending_type_r,fast_pending_index_r,fast_pending_counter_r,cancel_regions_w,mem_age_w,
        unused_fast_current_w, unused_train_current_w,
        fast_data_w[2], fast_data_w[0], query_tag_w[0], query_tag_w[1], write_pc_w[1:0],
            bank_data_w, bank_valid_w,
        clear0_pc_i, clear1_pc_i};
endmodule
