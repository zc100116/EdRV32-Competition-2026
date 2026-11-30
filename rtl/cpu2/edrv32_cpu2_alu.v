// File: edrv32_cpu2_alu.v
// Spec: cpu-v2-spec 5.2/5.3; backend microarchitecture 6 (R1).
// Description: Registered-source operand selection, early/late arithmetic and fixed MEM writes.
// Load-data waits capture only the async and pipeline0 MEM/WB result registers.
// Clock domain: clk_sys.
module edrv32_cpu2_alu #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    input wire clk_i,
    input wire rst_n_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] age_head_i,
    input wire cancel_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] cancel_tag_i,
    output wire pipeline_stall_o,
    input wire div_req_ready_i,
    input wire early_resp_valid_i,
    input wire early_resp_hit_i,
    input wire [32-1:0] early_resp_data_i,
    input wire mul_forward_valid_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] mul_forward_data_i,
    input wire async_forward_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] async_forward_tag_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] async_forward_data_i,
    input wire [32-1:0] ex_branch_target_i,
    input wire [32-1:0] ex_branch_link_i,
    input wire ex_branch_exception_i,
    input wire mem_branch_exception_i,
    input wire [1:0] lsu_mem_context_i,
    input wire [1:0] memory_match_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_mem_load0_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_mem_load1_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_mem_store_data_i,
    input wire lsu_mem_store_i,
    input wire lsu_mem_load_i,
    input wire [1:0] lsu_mem_select_i,
    input wire lsu_mem_exception_i,
    input wire [4-1:0] lsu_mem_cause_i,
    input wire [32-1:0] lsu_mem_tval_i,
    input wire csr_complete_valid_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] csr_complete_data_i,
    input wire csr_complete_exception_i,
    input wire [4-1:0] csr_complete_cause_i,
    input wire [32-1:0] csr_complete_tval_i,
    input wire execute0_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute0_tag_i,
    input wire id0_valid_i,
    input wire id0_slot_i,
    input wire [31:0] id0_pc_i,
    output wire [31:0] ex0_pc_o,
    input wire [16:0] execute0_control_i,
    input wire [3-1:0] execute0_class_i,
    input wire [32-1:0] execute0_imm_i,
    input wire execute0_late_i,
    input wire execute0_load_i,
    input wire execute0_store_i,
    input wire execute0_early_i,
    input wire execute0_exception_i,
    input wire [4-1:0] execute0_cause_i,
    input wire [32-1:0] execute0_tval_i,
    input wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source1_data_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute0_source1_tag_i,
    input wire [6-1:0] execute0_source1_select_i,
    input wire [5-1:0] execute0_source1_mem_select_i,
    input wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source2_data_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute0_source2_tag_i,
    input wire [6-1:0] execute0_source2_select_i,
    input wire [5-1:0] execute0_source2_mem_select_i,
    output wire ex0_fire_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] ex0_src1_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] ex0_src2_o,
    output wire [32-1:0] ex0_addr_o,
    output wire [2:0] ex0_compare_o,
    output wire mem0_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mem0_tag_o,
    output wire [3-1:0] mem0_class_o,
    output wire mem0_load_o,
    output wire mem0_memory_o,
    output wire mem0_late_o,
    output wire mem0_branch_ready_o,
    output wire [32-1:0] mem0_src1_o,
    output wire [32-1:0] mem0_src2_o,
    output wire [32-1:0] mem0_branch_target_o,
    output wire [2:0] mem0_compare_o,
    output wire exmem0_forward_valid_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] exmem0_forward_data_o,
    output wire memwb0_forward_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] memwb0_forward_tag_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] memwb0_forward_data_o,
    output wire pipeline0_complete_valid_o,
    output wire [1:0] pipeline0_complete_context_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] pipeline0_complete_tag_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] pipeline0_complete_data_o,
    output wire pipeline0_complete_exception_o,
    output wire [4-1:0] pipeline0_complete_cause_o,
    output wire [32-1:0] pipeline0_complete_tval_o,
    input wire execute1_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute1_tag_i,
    input wire id1_valid_i,
    input wire id1_slot_i,
    input wire [31:0] id1_pc_i,
    output wire [31:0] ex1_pc_o,
    input wire [16:0] execute1_control_i,
    input wire [3-1:0] execute1_class_i,
    input wire [32-1:0] execute1_imm_i,
    input wire execute1_late_i,
    input wire execute1_exception_i,
    input wire [4-1:0] execute1_cause_i,
    input wire [32-1:0] execute1_tval_i,
    input wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id1_source1_data_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute1_source1_tag_i,
    input wire [6-1:0] execute1_source1_select_i,
    input wire [5-1:0] execute1_source1_mem_select_i,
    input wire [2*(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id1_source2_data_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute1_source2_tag_i,
    input wire [6-1:0] execute1_source2_select_i,
    input wire [5-1:0] execute1_source2_mem_select_i,
    output wire ex1_fire_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] ex1_src1_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] ex1_src2_o,
    output wire [32-1:0] ex1_addr_o,
    output wire [2:0] ex1_compare_o,
    output wire mem1_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mem1_tag_o,
    output wire [3-1:0] mem1_class_o,
    output wire mem1_load_o,
    output wire mem1_memory_o,
    output wire mem1_late_o,
    output wire mem1_branch_ready_o,
    output wire [32-1:0] mem1_src1_o,
    output wire [32-1:0] mem1_src2_o,
    output wire [32-1:0] mem1_branch_target_o,
    output wire [2:0] mem1_compare_o,
    output wire exmem1_forward_valid_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] exmem1_forward_data_o,
    output wire memwb1_forward_valid_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] memwb1_forward_tag_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] memwb1_forward_data_o,
    output wire pipeline1_complete_valid_o,
    output wire [1:0] pipeline1_complete_context_o,
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] pipeline1_complete_tag_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] pipeline1_complete_data_o,
    output wire pipeline1_complete_exception_o,
    output wire [4-1:0] pipeline1_complete_cause_o,
    output wire [32-1:0] pipeline1_complete_tval_o,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source3_data_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute0_source3_tag_i,
    input wire [6-1:0] execute0_source3_select_i,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] ex0_src3_o
);
    localparam T = ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3;
    localparam B = FPU_FORMAT == "FD" ? 64 : 32;
    wire [T-1:0] cancel_age_w = cancel_tag_i-age_head_i;
    wire [1:0] ex_block_w;
    wire [1:0] mem_block_w;
    wire [1:0] exmem_valid_w;
    wire [B-1:0] exmem_data_w [0:1];
    wire [1:0] memwb_valid_w;
    wire [T-1:0] memwb_tag_w [0:1];
    wire [B-1:0] memwb_data_w [0:1];
    wire [5:0] forward_valid_w = {mul_forward_valid_i, memwb_valid_w[1],
        memwb_valid_w[0], exmem_valid_w[1], exmem_valid_w[0], 1'b1};
    wire [B-1:0] forward_data_w [1:5];
    assign forward_data_w[1] = exmem_data_w[0];
    assign forward_data_w[2] = exmem_data_w[1];
    assign forward_data_w[3] = memwb_data_w[0];
    assign forward_data_w[4] = memwb_data_w[1];
    assign forward_data_w[5] = mul_forward_data_i;
    assign pipeline_stall_o = |ex_block_w || |mem_block_w;
    generate
        if (0 < ISSUE_WIDTH) begin : g_pipe0
            wire [T-1:0] ex_tag_r = execute0_tag_i;
            reg [31:0] ex_pc_r;
            assign ex0_pc_o = ex_pc_r;
            always @(posedge clk_i) begin
                if (id0_valid_i) ex_pc_r <= id0_pc_i;
            end
            wire [1:0] ex_operand_ready_w;
            wire [1:0] ex_async_hit_w;
            wire [1:0] ex_memwb_hit_w;
            wire [16:0] ex_control_r = execute0_control_i;
            wire unused_ex_control_w = ^{ex_control_r[16],ex_operand_ready_w,
                ex_async_hit_w,ex_memwb_hit_w};
            wire [3-1:0] ex_class_w = execute0_class_i;
            wire [32-1:0] ex_imm_r = execute0_imm_i;
            wire ex_late_w = ISSUE_WIDTH == 2 && execute0_late_i;
            wire ex_load_w = execute0_load_i;
            wire ex_store_w = execute0_store_i;
            wire ex_early_w = execute0_early_i;
            wire ex_exception_w = execute0_exception_i;
            wire [4-1:0] ex_cause_w = execute0_cause_i;
            wire [32-1:0] ex_tval_w = execute0_tval_i;
            wire ex_valid_w = execute0_valid_i;
            wire ex_cancel_w = cancel_valid_i &&
                (ex_tag_r-age_head_i) >= cancel_age_w;
            wire ex_memory_w = ex_load_w || ex_store_w;
            reg ex_hold_r;
            wire ex_stall_w = ISSUE_WIDTH == 2 ?
                ex_block_w[0] || mem_block_w[0] : pipeline_stall_o;
            // Regional copies drive four bits; W2 operand2 uses two-bit leaves.
            // Eight equal state copies share each local next-state root.
            localparam HOLD_COPIES = (FPU_FORMAT == "NONE" ? 2 : 3)*B/4 +
                (ISSUE_WIDTH == 2 ? B/4 : 0);
            wire [HOLD_COPIES-1:0] hold_copy_w;
            genvar hold_part;
            for (hold_part = 0; hold_part < HOLD_COPIES;
                hold_part = hold_part+1) begin : g_hold_copy
                localparam GROUP = (hold_part/8)*8;
                wire next_hold_w = ex_cancel_w || ex0_fire_o ? 1'b0 :
                    ex_valid_w && ex_stall_w ? 1'b1 : hold_copy_w[GROUP];
                if (1) begin : g_positive
                    (* keep = "true", syn_preserve = 1, syn_keep = 1 *) reg hold_r;
                    (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                        if (!rst_n_i)
                            hold_r <= 1'b0;
                        else
                            hold_r <= next_hold_w;
                    end
                    assign hold_copy_w[hold_part] = hold_r;
                end
            end

            wire [2:0] ex_ready_w;
            wire [B-1:0] ex_data_w [1:3];
            wire [4:0] mem_select_w [1:2];
            wire [B-1:0] mem_base_w [1:2];
            wire [1:0] mem_base_ready_w;
            if (1) begin : g_operand1
                wire [5:0] select_w = execute0_source1_select_i;
                wire [T-1:0] tag_w = execute0_source1_tag_i;
                reg [B-1:0] held_data_r;
                wire [6*B-1:0] term_w;
                genvar part;
                for (part = 0; part < B/4; part = part+1) begin : g_select_part
                    wire hold_w = hold_copy_w[0*B/4+part];
                    wire [7:0] source_term0_q_w;
                    wire unused_source_term0_w = ^(source_term0_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term0 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, held_data_r[4*part +: 4]}),
                        .select_i(select_w[0] || hold_w),
                        .data_o(source_term0_q_w)
                    );
                    assign term_w[4*part +: 4] = source_term0_q_w[4-1:0];

                    wire [7:0] source_term1_q_w;
                    wire unused_source_term1_w = ^(source_term1_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term1 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[1][4*part +: 4]}),
                        .select_i(select_w[1] && !hold_w),
                        .data_o(source_term1_q_w)
                    );
                    assign term_w[1*B+4*part +: 4] = source_term1_q_w[4-1:0];

                    wire [7:0] source_term2_q_w;
                    wire unused_source_term2_w = ^(source_term2_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term2 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[2][4*part +: 4]}),
                        .select_i(select_w[2] && !hold_w),
                        .data_o(source_term2_q_w)
                    );
                    assign term_w[2*B+4*part +: 4] = source_term2_q_w[4-1:0];

                    wire [7:0] source_term3_q_w;
                    wire unused_source_term3_w = ^(source_term3_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term3 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[3][4*part +: 4]}),
                        .select_i(select_w[3] && !hold_w),
                        .data_o(source_term3_q_w)
                    );
                    assign term_w[3*B+4*part +: 4] = source_term3_q_w[4-1:0];

                    wire [7:0] source_term4_q_w;
                    wire unused_source_term4_w = ^(source_term4_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term4 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[4][4*part +: 4]}),
                        .select_i(select_w[4] && !hold_w),
                        .data_o(source_term4_q_w)
                    );
                    assign term_w[4*B+4*part +: 4] = source_term4_q_w[4-1:0];

                    wire [7:0] source_term5_q_w;
                    wire unused_source_term5_w = ^(source_term5_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term5 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[5][4*part +: 4]}),
                        .select_i(select_w[5] && !hold_w),
                        .data_o(source_term5_q_w)
                    );
                    assign term_w[5*B+4*part +: 4] = source_term5_q_w[4-1:0];

                end
                wire [B-1:0] selected_w;
                genvar selected_bit;
                for (selected_bit=0; selected_bit<B;
                    selected_bit=selected_bit+1) begin : g_selected_or
                    wire [6:0] selected_or_flags_w = {1'b0,(term_w[0*B+selected_bit]),(
                        term_w[1*B+selected_bit]),(term_w[2*B+selected_bit]),(
                        term_w[3*B+selected_bit]),(term_w[4*B+selected_bit]),(
                        term_w[5*B+selected_bit])} + {1'b0,{6{1'b1}}};
                    wire unused_selected_or_w = ^selected_or_flags_w[5:0];
                    assign selected_w[selected_bit] = selected_or_flags_w[6];
                end

                wire [2:0] ready_pairs_w;
                assign ready_pairs_w[0] = (select_w[0] && forward_valid_w[0]) ||
                (select_w[1] && forward_valid_w[1]);
                assign ready_pairs_w[1] = (select_w[2] && forward_valid_w[2]) ||
                (select_w[3] && forward_valid_w[3]);
                assign ready_pairs_w[2] = (select_w[4] && forward_valid_w[4]) ||
                (select_w[5] && forward_valid_w[5]);
                wire [3:0] ready_flags_w = {1'b0,ready_pairs_w} + 4'd7;
                wire unused_ready_flags_w = ^ready_flags_w[2:0];
                wire selected_ready_w = ready_flags_w[3];
                reg held_ready_r;
                wire async_hit_w = async_forward_valid_i && async_forward_tag_i == tag_w;
                wire memwb_hit_w = memwb_valid_w[0] && memwb_tag_w[0] == tag_w;
                wire capture_w = async_hit_w || memwb_hit_w;
                wire [4:0] late_select_w = execute0_source1_mem_select_i;
                wire future_w = ex_late_w && |late_select_w[4:1];
                wire ready_w = ex_hold_r ? held_ready_r :
                    (!future_w && selected_ready_w);
                wire [B-1:0] data_w = selected_w;
                assign mem_base_w[1] = selected_w;
                assign ex_operand_ready_w[0] = ready_w;
                assign ex_async_hit_w[0] = async_hit_w;
                assign ex_memwb_hit_w[0] = memwb_hit_w;
                assign mem_base_ready_w[0] = ready_w || capture_w;
                assign mem_select_w[1] = future_w && (ready_w || capture_w) ?
                    5'b00001 : late_select_w;
                assign ex_data_w[1] = data_w;
                wire [7:0] ex_ready_select_q_w;
                wire unused_ex_ready_select_w = ^(ex_ready_select_q_w >> 1);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_ex_ready_select (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, selected_ready_w}),
                    .data1_i({{7{1'b0}}, held_ready_r}),
                    .select_i(ex_hold_r),
                    .data_o(ex_ready_select_q_w)
                );
                assign ex_ready_w[0] = ex_ready_select_q_w[0:0];

                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        held_ready_r <= 1'b0;
                    else if (ex_valid_w && !ex_hold_r && ex_stall_w)
                        held_ready_r <= (!future_w && selected_ready_w) || capture_w;
                    else if (ex_hold_r && !held_ready_r && capture_w)
                        held_ready_r <= 1'b1;
                end
                wire lock_w = ex_valid_w && !ex_hold_r && ex_stall_w;
                wire selected_have_w = !future_w && selected_ready_w;
                wire take_selected_w = lock_w && (selected_have_w || !capture_w);
                wire [B-1:0] id_value_w = id0_slot_i ?
                    id0_source1_data_i[2*B-1:B] : id0_source1_data_i[B-1:0];
                wire [1:0] write_source_w = id0_valid_i ? 2'd0 :
                    take_selected_w ? 2'd1 : async_hit_w ? 2'd2 : 2'd3;
                reg [B-1:0] next_operand_w;
                always @(*) begin
                    case (write_source_w)
                        2'd0: next_operand_w = id_value_w;
                        2'd1: next_operand_w = selected_w;
                        2'd2: next_operand_w = async_forward_data_i;
                        default: next_operand_w = memwb_data_w[0];
                    endcase
                end
                always @(posedge clk_i) begin
                    if (id0_valid_i || lock_w || (ex_hold_r && !held_ready_r && capture_w))
                        held_data_r <= next_operand_w;
                end
            end else begin : g_no_operand1
                assign ex_data_w[1] = {B{1'b0}};
                assign ex_ready_w[0] = 1'b1;
            end
            if (1) begin : g_operand2
                localparam HOLD_BITS = ISSUE_WIDTH == 2 ? 2 : 4;
                wire [5:0] select_w = execute0_source2_select_i;
                wire [T-1:0] tag_w = execute0_source2_tag_i;
                reg [B-1:0] held_data_r;
                wire [6*B-1:0] term_w;
                genvar part;
                for (part = 0; part < B/HOLD_BITS; part = part+1) begin : g_select_part
                    wire hold_w = hold_copy_w[B/4+part];
                    wire [7:0] source_term0_q_w;
                    wire unused_source_term0_w = ^(source_term0_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term0 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}}, held_data_r[HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[0] || hold_w),
                        .data_o(source_term0_q_w)
                    );
                    assign term_w[HOLD_BITS*part +: HOLD_BITS] = source_term0_q_w[HOLD_BITS-1:0];

                    wire [7:0] source_term1_q_w;
                    wire unused_source_term1_w = ^(source_term1_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term1 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}},
                            forward_data_w[1][HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[1] && !hold_w),
                        .data_o(source_term1_q_w)
                    );
                    assign term_w[1*B+HOLD_BITS*part +: HOLD_BITS] =
                        source_term1_q_w[HOLD_BITS-1:0];

                    wire [7:0] source_term2_q_w;
                    wire unused_source_term2_w = ^(source_term2_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term2 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}},
                            forward_data_w[2][HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[2] && !hold_w),
                        .data_o(source_term2_q_w)
                    );
                    assign term_w[2*B+HOLD_BITS*part +: HOLD_BITS] =
                        source_term2_q_w[HOLD_BITS-1:0];

                    wire [7:0] source_term3_q_w;
                    wire unused_source_term3_w = ^(source_term3_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term3 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}},
                            forward_data_w[3][HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[3] && !hold_w),
                        .data_o(source_term3_q_w)
                    );
                    assign term_w[3*B+HOLD_BITS*part +: HOLD_BITS] =
                        source_term3_q_w[HOLD_BITS-1:0];

                    wire [7:0] source_term4_q_w;
                    wire unused_source_term4_w = ^(source_term4_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term4 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}},
                            forward_data_w[4][HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[4] && !hold_w),
                        .data_o(source_term4_q_w)
                    );
                    assign term_w[4*B+HOLD_BITS*part +: HOLD_BITS] =
                        source_term4_q_w[HOLD_BITS-1:0];

                    wire [7:0] source_term5_q_w;
                    wire unused_source_term5_w = ^(source_term5_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term5 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}},
                            forward_data_w[5][HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[5] && !hold_w),
                        .data_o(source_term5_q_w)
                    );
                    assign term_w[5*B+HOLD_BITS*part +: HOLD_BITS] =
                        source_term5_q_w[HOLD_BITS-1:0];

                end
                wire [B-1:0] selected_w;
                genvar selected_bit;
                for (selected_bit=0; selected_bit<B;
                    selected_bit=selected_bit+1) begin : g_selected_or
                    wire [6:0] selected_or_flags_w = {1'b0,(term_w[0*B+selected_bit]),(
                        term_w[1*B+selected_bit]),(term_w[2*B+selected_bit]),(
                        term_w[3*B+selected_bit]),(term_w[4*B+selected_bit]),(
                        term_w[5*B+selected_bit])} + {1'b0,{6{1'b1}}};
                    wire unused_selected_or_w = ^selected_or_flags_w[5:0];
                    assign selected_w[selected_bit] = selected_or_flags_w[6];
                end

                wire [2:0] ready_pairs_w;
                assign ready_pairs_w[0] = (select_w[0] && forward_valid_w[0]) ||
                (select_w[1] && forward_valid_w[1]);
                assign ready_pairs_w[1] = (select_w[2] && forward_valid_w[2]) ||
                (select_w[3] && forward_valid_w[3]);
                assign ready_pairs_w[2] = (select_w[4] && forward_valid_w[4]) ||
                (select_w[5] && forward_valid_w[5]);
                wire [3:0] ready_flags_w = {1'b0,ready_pairs_w} + 4'd7;
                wire unused_ready_flags_w = ^ready_flags_w[2:0];
                wire selected_ready_w = ready_flags_w[3];
                reg held_ready_r;
                wire async_hit_w = async_forward_valid_i && async_forward_tag_i == tag_w;
                wire memwb_hit_w = memwb_valid_w[0] && memwb_tag_w[0] == tag_w;
                wire capture_w = async_hit_w || memwb_hit_w;
                wire [4:0] late_select_w = execute0_source2_mem_select_i;
                wire future_w = ex_late_w && |late_select_w[4:1];
                wire ready_w = ex_hold_r ? held_ready_r :
                    (!future_w && selected_ready_w);
                wire [B-1:0] data_w = selected_w;
                assign mem_base_w[2] = selected_w;
                assign ex_operand_ready_w[1] = ready_w;
                assign ex_async_hit_w[1] = async_hit_w;
                assign ex_memwb_hit_w[1] = memwb_hit_w;
                assign mem_base_ready_w[1] = ready_w || capture_w;
                assign mem_select_w[2] = future_w && (ready_w || capture_w) ?
                    5'b00001 : late_select_w;
                assign ex_data_w[2] = data_w;
                wire [7:0] ex_ready_select_q_w;
                wire unused_ex_ready_select_w = ^(ex_ready_select_q_w >> 1);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_ex_ready_select (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, selected_ready_w}),
                    .data1_i({{7{1'b0}}, held_ready_r}),
                    .select_i(ex_hold_r),
                    .data_o(ex_ready_select_q_w)
                );
                assign ex_ready_w[1] = ex_ready_select_q_w[0:0];

                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        held_ready_r <= 1'b0;
                    else if (ex_valid_w && !ex_hold_r && ex_stall_w)
                        held_ready_r <= (!future_w && selected_ready_w) || capture_w;
                    else if (ex_hold_r && !held_ready_r && capture_w)
                        held_ready_r <= 1'b1;
                end
                wire lock_w = ex_valid_w && !ex_hold_r && ex_stall_w;
                wire selected_have_w = !future_w && selected_ready_w;
                wire take_selected_w = lock_w && (selected_have_w || !capture_w);
                wire [B-1:0] id_value_w = id0_slot_i ?
                    id0_source2_data_i[2*B-1:B] : id0_source2_data_i[B-1:0];
                wire [1:0] write_source_w = id0_valid_i ? 2'd0 :
                    take_selected_w ? 2'd1 : async_hit_w ? 2'd2 : 2'd3;
                reg [B-1:0] next_operand_w;
                always @(*) begin
                    case (write_source_w)
                        2'd0: next_operand_w = id_value_w;
                        2'd1: next_operand_w = selected_w;
                        2'd2: next_operand_w = async_forward_data_i;
                        default: next_operand_w = memwb_data_w[0];
                    endcase
                end
                always @(posedge clk_i) begin
                    if (id0_valid_i || lock_w || (ex_hold_r && !held_ready_r && capture_w))
                        held_data_r <= next_operand_w;
                end
            end else begin : g_no_operand2
                assign ex_data_w[2] = {B{1'b0}};
                assign ex_ready_w[1] = 1'b1;
            end
            if (1 && FPU_FORMAT != "NONE") begin : g_operand3
                wire [5:0] select_w = execute0_source3_select_i;
                wire [T-1:0] tag_w = execute0_source3_tag_i;
                reg [B-1:0] held_data_r;
                wire [6*B-1:0] term_w;
                genvar part;
                for (part = 0; part < B/4; part = part+1) begin : g_select_part
                    wire hold_w = hold_copy_w[(ISSUE_WIDTH == 2 ? 3 : 2)*B/4+part];
                    wire [7:0] source_term0_q_w;
                    wire unused_source_term0_w = ^(source_term0_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term0 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, held_data_r[4*part +: 4]}),
                        .select_i(select_w[0] || hold_w),
                        .data_o(source_term0_q_w)
                    );
                    assign term_w[4*part +: 4] = source_term0_q_w[4-1:0];

                    wire [7:0] source_term1_q_w;
                    wire unused_source_term1_w = ^(source_term1_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term1 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[1][4*part +: 4]}),
                        .select_i(select_w[1] && !hold_w),
                        .data_o(source_term1_q_w)
                    );
                    assign term_w[1*B+4*part +: 4] = source_term1_q_w[4-1:0];

                    wire [7:0] source_term2_q_w;
                    wire unused_source_term2_w = ^(source_term2_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term2 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[2][4*part +: 4]}),
                        .select_i(select_w[2] && !hold_w),
                        .data_o(source_term2_q_w)
                    );
                    assign term_w[2*B+4*part +: 4] = source_term2_q_w[4-1:0];

                    wire [7:0] source_term3_q_w;
                    wire unused_source_term3_w = ^(source_term3_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term3 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[3][4*part +: 4]}),
                        .select_i(select_w[3] && !hold_w),
                        .data_o(source_term3_q_w)
                    );
                    assign term_w[3*B+4*part +: 4] = source_term3_q_w[4-1:0];

                    wire [7:0] source_term4_q_w;
                    wire unused_source_term4_w = ^(source_term4_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term4 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[4][4*part +: 4]}),
                        .select_i(select_w[4] && !hold_w),
                        .data_o(source_term4_q_w)
                    );
                    assign term_w[4*B+4*part +: 4] = source_term4_q_w[4-1:0];

                    wire [7:0] source_term5_q_w;
                    wire unused_source_term5_w = ^(source_term5_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term5 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[5][4*part +: 4]}),
                        .select_i(select_w[5] && !hold_w),
                        .data_o(source_term5_q_w)
                    );
                    assign term_w[5*B+4*part +: 4] = source_term5_q_w[4-1:0];

                end
                wire [B-1:0] selected_w;
                genvar selected_bit;
                for (selected_bit=0; selected_bit<B;
                    selected_bit=selected_bit+1) begin : g_selected_or
                    wire [6:0] selected_or_flags_w = {1'b0,(term_w[0*B+selected_bit]),(
                        term_w[1*B+selected_bit]),(term_w[2*B+selected_bit]),(
                        term_w[3*B+selected_bit]),(term_w[4*B+selected_bit]),(
                        term_w[5*B+selected_bit])} + {1'b0,{6{1'b1}}};
                    wire unused_selected_or_w = ^selected_or_flags_w[5:0];
                    assign selected_w[selected_bit] = selected_or_flags_w[6];
                end

                wire [2:0] ready_pairs_w;
                assign ready_pairs_w[0] = (select_w[0] && forward_valid_w[0]) ||
                (select_w[1] && forward_valid_w[1]);
                assign ready_pairs_w[1] = (select_w[2] && forward_valid_w[2]) ||
                (select_w[3] && forward_valid_w[3]);
                assign ready_pairs_w[2] = (select_w[4] && forward_valid_w[4]) ||
                (select_w[5] && forward_valid_w[5]);
                wire [3:0] ready_flags_w = {1'b0,ready_pairs_w} + 4'd7;
                wire unused_ready_flags_w = ^ready_flags_w[2:0];
                wire selected_ready_w = ready_flags_w[3];
                reg held_ready_r;
                wire async_hit_w = async_forward_valid_i && async_forward_tag_i == tag_w;
                wire memwb_hit_w = memwb_valid_w[0] && memwb_tag_w[0] == tag_w;
                wire capture_w = async_hit_w || memwb_hit_w;
                wire future_w = 1'b0;
                wire ready_w;
                wire [7:0] ex_ready_select_q_w;
                wire unused_ex_ready_select_w = ^(ex_ready_select_q_w >> 1);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_ex_ready_select (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, selected_ready_w}),
                    .data1_i({{7{1'b0}}, held_ready_r}),
                    .select_i(ex_hold_r),
                    .data_o(ex_ready_select_q_w)
                );
                assign ready_w = ex_ready_select_q_w[0:0];

                assign ex_data_w[3] = selected_w;
                assign ex_ready_w[2] = ready_w;
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        held_ready_r <= 1'b0;
                    else if (ex_valid_w && !ex_hold_r && ex_stall_w)
                        held_ready_r <= (!future_w && selected_ready_w) || capture_w;
                    else if (ex_hold_r && !held_ready_r && capture_w)
                        held_ready_r <= 1'b1;
                end
                wire lock_w = ex_valid_w && !ex_hold_r && ex_stall_w;
                wire selected_have_w = !future_w && selected_ready_w;
                wire take_selected_w = lock_w && (selected_have_w || !capture_w);
                wire [1:0] write_source_w = id0_valid_i ? 2'd0 :
                    take_selected_w ? 2'd1 : async_hit_w ? 2'd2 : 2'd3;
                reg [B-1:0] next_operand_w;
                always @(*) begin
                    next_operand_w = id0_source3_data_i;
                    case (write_source_w)
                        2'd0: next_operand_w = id0_source3_data_i;
                        2'd1: next_operand_w = selected_w;
                        2'd2: next_operand_w = async_forward_data_i;
                        default: next_operand_w = memwb_data_w[0];
                    endcase
                end
                always @(posedge clk_i) begin
                    if (id0_valid_i || lock_w || (ex_hold_r && !held_ready_r && capture_w))
                        held_data_r <= next_operand_w;
                end
            end else begin : g_no_operand3
                assign ex_data_w[3] = {B{1'b0}};
                assign ex_ready_w[2] = 1'b1;
            end
            assign ex_block_w[0] = ex_valid_w &&
                ((!ex_late_w && !(&ex_ready_w)) || (ex_class_w == 5 && !div_req_ready_i));
            wire [3:0] ex_fire_flags_w = {1'b0,!ex_valid_w,ex_cancel_w,ex_stall_w} + 4'd7;
            wire unused_ex_fire_flags_w = ^ex_fire_flags_w[2:0];
            assign ex0_fire_o = !ex_fire_flags_w[3];
            wire [B-1:0] ex_src1_full_w = ex_data_w[1];
            wire [B-1:0] ex_src2_full_w = ex_data_w[2];
            assign ex0_src1_o = ex_src1_full_w;
            assign ex0_src2_o = ex_src2_full_w;
            wire [31:0] ex_src1_r = ex_src1_full_w[31:0];
            wire [31:0] ex_src2_r = ex_src2_full_w[31:0];
            assign ex0_src3_o = ex_data_w[3];
            (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    ex_hold_r <= 1'b0;
                else if (ex_cancel_w || ex0_fire_o)
                    ex_hold_r <= 1'b0;
                else if (ex_valid_w && ex_stall_w)
                    ex_hold_r <= 1'b1;
            end
            wire [31:0] ex_b_w;
            wire [31:0] ex_b_a_w = ex_src2_r;
            wire [31:0] ex_b_b_w = ex_imm_r;
            wire [3:0] ex_b_select_w;
            assign ex_b_select_w[1] = ex_control_r[11];
            wire [7:0] ex_b_copy1_q_w;
            wire unused_ex_b_copy1_w = ^(ex_b_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_b_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_b_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_b_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_b_copy1_q_w)
            );
            assign ex_b_select_w[2 +: 2] = ex_b_copy1_q_w[1:0];
            wire [7:0] ex_b0_q_w;
            wire unused_ex_b0_w = ^(ex_b0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_b0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_b_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_b_b_w[7:0]}),
                .select_i(ex_b_select_w[2]),
                .data_o(ex_b0_q_w)
            );
            assign ex_b_w[7:0] = ex_b0_q_w[7:0];
            wire [7:0] ex_b8_q_w;
            wire unused_ex_b8_w = ^(ex_b8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_b8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_b_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_b_b_w[15:8]}),
                .select_i(ex_b_select_w[2]),
                .data_o(ex_b8_q_w)
            );
            assign ex_b_w[15:8] = ex_b8_q_w[7:0];
            wire [7:0] ex_b16_q_w;
            wire unused_ex_b16_w = ^(ex_b16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_b16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_b_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_b_b_w[23:16]}),
                .select_i(ex_b_select_w[3]),
                .data_o(ex_b16_q_w)
            );
            assign ex_b_w[23:16] = ex_b16_q_w[7:0];
            wire [7:0] ex_b24_q_w;
            wire unused_ex_b24_w = ^(ex_b24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_b24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_b_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_b_b_w[31:24]}),
                .select_i(ex_b_select_w[3]),
                .data_o(ex_b24_q_w)
            );
            assign ex_b_w[31:24] = ex_b24_q_w[7:0];
            wire unused_ex_b_select_w = ^ex_b_select_w;
            assign ex_b_select_w[0] = 1'b0;

            wire [31:0] ex_a_w;
            wire [31:0] ex_a0_w;
            wire [31:0] ex_a0_a_w = 32'd0;
            wire [31:0] ex_a0_b_w = ex_src1_r;
            wire [3:0] ex_a0_select_w;
            assign ex_a0_select_w[1] = ex_control_r[6];
            wire [7:0] ex_a0_copy1_q_w;
            wire unused_ex_a0_copy1_w = ^(ex_a0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_a0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_a0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_a0_copy1_q_w)
            );
            assign ex_a0_select_w[2 +: 2] = ex_a0_copy1_q_w[1:0];
            wire [7:0] ex_a00_q_w;
            wire unused_ex_a00_w = ^(ex_a00_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_a0_b_w[7:0]}),
                .select_i(ex_a0_select_w[2]),
                .data_o(ex_a00_q_w)
            );
            assign ex_a0_w[7:0] = ex_a00_q_w[7:0];
            wire [7:0] ex_a08_q_w;
            wire unused_ex_a08_w = ^(ex_a08_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_a0_b_w[15:8]}),
                .select_i(ex_a0_select_w[2]),
                .data_o(ex_a08_q_w)
            );
            assign ex_a0_w[15:8] = ex_a08_q_w[7:0];
            wire [7:0] ex_a016_q_w;
            wire unused_ex_a016_w = ^(ex_a016_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_a0_b_w[23:16]}),
                .select_i(ex_a0_select_w[3]),
                .data_o(ex_a016_q_w)
            );
            assign ex_a0_w[23:16] = ex_a016_q_w[7:0];
            wire [7:0] ex_a024_q_w;
            wire unused_ex_a024_w = ^(ex_a024_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_a0_b_w[31:24]}),
                .select_i(ex_a0_select_w[3]),
                .data_o(ex_a024_q_w)
            );
            assign ex_a0_w[31:24] = ex_a024_q_w[7:0];
            wire unused_ex_a0_select_w = ^ex_a0_select_w;
            assign ex_a0_select_w[0] = 1'b0;
            wire [31:0] ex_a1_w;
            wire [31:0] ex_a1_a_w = 32'd0;
            wire [31:0] ex_a1_b_w = ex_pc_r;
            wire [3:0] ex_a1_select_w;
            assign ex_a1_select_w[1] = ex_control_r[7];
            wire [7:0] ex_a1_copy1_q_w;
            wire unused_ex_a1_copy1_w = ^(ex_a1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_a1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_a1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_a1_copy1_q_w)
            );
            assign ex_a1_select_w[2 +: 2] = ex_a1_copy1_q_w[1:0];
            wire [7:0] ex_a10_q_w;
            wire unused_ex_a10_w = ^(ex_a10_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_a1_b_w[7:0]}),
                .select_i(ex_a1_select_w[2]),
                .data_o(ex_a10_q_w)
            );
            assign ex_a1_w[7:0] = ex_a10_q_w[7:0];
            wire [7:0] ex_a18_q_w;
            wire unused_ex_a18_w = ^(ex_a18_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_a1_b_w[15:8]}),
                .select_i(ex_a1_select_w[2]),
                .data_o(ex_a18_q_w)
            );
            assign ex_a1_w[15:8] = ex_a18_q_w[7:0];
            wire [7:0] ex_a116_q_w;
            wire unused_ex_a116_w = ^(ex_a116_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_a1_b_w[23:16]}),
                .select_i(ex_a1_select_w[3]),
                .data_o(ex_a116_q_w)
            );
            assign ex_a1_w[23:16] = ex_a116_q_w[7:0];
            wire [7:0] ex_a124_q_w;
            wire unused_ex_a124_w = ^(ex_a124_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_a1_b_w[31:24]}),
                .select_i(ex_a1_select_w[3]),
                .data_o(ex_a124_q_w)
            );
            assign ex_a1_w[31:24] = ex_a124_q_w[7:0];
            wire unused_ex_a1_select_w = ^ex_a1_select_w;
            assign ex_a1_select_w[0] = 1'b0;
            wire [31:0] ex_a2_w;
            wire [31:0] ex_a2_a_w = 32'd0;
            wire [31:0] ex_a2_b_w = {ex_src1_r[30:0],1'd0};
            wire [3:0] ex_a2_select_w;
            assign ex_a2_select_w[1] = ex_control_r[8];
            wire [7:0] ex_a2_copy1_q_w;
            wire unused_ex_a2_copy1_w = ^(ex_a2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_a2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_a2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_a2_copy1_q_w)
            );
            assign ex_a2_select_w[2 +: 2] = ex_a2_copy1_q_w[1:0];
            wire [7:0] ex_a20_q_w;
            wire unused_ex_a20_w = ^(ex_a20_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_a2_b_w[7:0]}),
                .select_i(ex_a2_select_w[2]),
                .data_o(ex_a20_q_w)
            );
            assign ex_a2_w[7:0] = ex_a20_q_w[7:0];
            wire [7:0] ex_a28_q_w;
            wire unused_ex_a28_w = ^(ex_a28_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_a2_b_w[15:8]}),
                .select_i(ex_a2_select_w[2]),
                .data_o(ex_a28_q_w)
            );
            assign ex_a2_w[15:8] = ex_a28_q_w[7:0];
            wire [7:0] ex_a216_q_w;
            wire unused_ex_a216_w = ^(ex_a216_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a216 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a2_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_a2_b_w[23:16]}),
                .select_i(ex_a2_select_w[3]),
                .data_o(ex_a216_q_w)
            );
            assign ex_a2_w[23:16] = ex_a216_q_w[7:0];
            wire [7:0] ex_a224_q_w;
            wire unused_ex_a224_w = ^(ex_a224_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a224 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a2_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_a2_b_w[31:24]}),
                .select_i(ex_a2_select_w[3]),
                .data_o(ex_a224_q_w)
            );
            assign ex_a2_w[31:24] = ex_a224_q_w[7:0];
            wire unused_ex_a2_select_w = ^ex_a2_select_w;
            assign ex_a2_select_w[0] = 1'b0;
            wire [31:0] ex_a3_w;
            wire [31:0] ex_a3_a_w = 32'd0;
            wire [31:0] ex_a3_b_w = {ex_src1_r[29:0],2'd0};
            wire [3:0] ex_a3_select_w;
            assign ex_a3_select_w[1] = ex_control_r[9];
            wire [7:0] ex_a3_copy1_q_w;
            wire unused_ex_a3_copy1_w = ^(ex_a3_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a3_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_a3_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_a3_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_a3_copy1_q_w)
            );
            assign ex_a3_select_w[2 +: 2] = ex_a3_copy1_q_w[1:0];
            wire [7:0] ex_a30_q_w;
            wire unused_ex_a30_w = ^(ex_a30_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a30 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a3_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_a3_b_w[7:0]}),
                .select_i(ex_a3_select_w[2]),
                .data_o(ex_a30_q_w)
            );
            assign ex_a3_w[7:0] = ex_a30_q_w[7:0];
            wire [7:0] ex_a38_q_w;
            wire unused_ex_a38_w = ^(ex_a38_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a38 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a3_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_a3_b_w[15:8]}),
                .select_i(ex_a3_select_w[2]),
                .data_o(ex_a38_q_w)
            );
            assign ex_a3_w[15:8] = ex_a38_q_w[7:0];
            wire [7:0] ex_a316_q_w;
            wire unused_ex_a316_w = ^(ex_a316_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a316 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a3_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_a3_b_w[23:16]}),
                .select_i(ex_a3_select_w[3]),
                .data_o(ex_a316_q_w)
            );
            assign ex_a3_w[23:16] = ex_a316_q_w[7:0];
            wire [7:0] ex_a324_q_w;
            wire unused_ex_a324_w = ^(ex_a324_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a324 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a3_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_a3_b_w[31:24]}),
                .select_i(ex_a3_select_w[3]),
                .data_o(ex_a324_q_w)
            );
            assign ex_a3_w[31:24] = ex_a324_q_w[7:0];
            wire unused_ex_a3_select_w = ^ex_a3_select_w;
            assign ex_a3_select_w[0] = 1'b0;
            wire [31:0] ex_a4_w;
            wire [31:0] ex_a4_a_w = 32'd0;
            wire [31:0] ex_a4_b_w = {ex_src1_r[28:0],3'd0};
            wire [3:0] ex_a4_select_w;
            assign ex_a4_select_w[1] = ex_control_r[10];
            wire [7:0] ex_a4_copy1_q_w;
            wire unused_ex_a4_copy1_w = ^(ex_a4_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a4_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_a4_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_a4_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_a4_copy1_q_w)
            );
            assign ex_a4_select_w[2 +: 2] = ex_a4_copy1_q_w[1:0];
            wire [7:0] ex_a40_q_w;
            wire unused_ex_a40_w = ^(ex_a40_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a40 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a4_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_a4_b_w[7:0]}),
                .select_i(ex_a4_select_w[2]),
                .data_o(ex_a40_q_w)
            );
            assign ex_a4_w[7:0] = ex_a40_q_w[7:0];
            wire [7:0] ex_a48_q_w;
            wire unused_ex_a48_w = ^(ex_a48_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a48 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a4_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_a4_b_w[15:8]}),
                .select_i(ex_a4_select_w[2]),
                .data_o(ex_a48_q_w)
            );
            assign ex_a4_w[15:8] = ex_a48_q_w[7:0];
            wire [7:0] ex_a416_q_w;
            wire unused_ex_a416_w = ^(ex_a416_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a416 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a4_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_a4_b_w[23:16]}),
                .select_i(ex_a4_select_w[3]),
                .data_o(ex_a416_q_w)
            );
            assign ex_a4_w[23:16] = ex_a416_q_w[7:0];
            wire [7:0] ex_a424_q_w;
            wire unused_ex_a424_w = ^(ex_a424_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a424 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a4_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_a4_b_w[31:24]}),
                .select_i(ex_a4_select_w[3]),
                .data_o(ex_a424_q_w)
            );
            assign ex_a4_w[31:24] = ex_a424_q_w[7:0];
            wire unused_ex_a4_select_w = ^ex_a4_select_w;
            assign ex_a4_select_w[0] = 1'b0;
            genvar ex_a_bit;
            for (ex_a_bit=0;ex_a_bit<32;ex_a_bit=ex_a_bit+1) begin : g_ex_a_or
                wire [5:0] ex_a_or_flags_w = {1'b0,(ex_a0_w[ex_a_bit]),(ex_a1_w[ex_a_bit]),(
                    ex_a2_w[ex_a_bit]),(ex_a3_w[ex_a_bit]),(ex_a4_w[ex_a_bit])} + {1'b0,{5{1'b1}}};
                wire unused_ex_a_or_w = ^ex_a_or_flags_w[4:0];
                assign ex_a_w[ex_a_bit] = ex_a_or_flags_w[5];
            end

            wire ex_subtract_w = ex_control_r[12];
            wire [32:0] ex_sum_w = {1'b0, ex_a_w} +
                {1'b0, ex_b_w ^ {32{ex_subtract_w}}} + {32'd0, ex_subtract_w};
            wire ex_less_signed_w = ex_src1_r[31] == ex_b_w[31] ?
                ex_sum_w[31] : ex_src1_r[31];
            wire ex_less_unsigned_w = !ex_sum_w[32];
            wire ex_left_w = ex_control_r[13];
            wire ex_arithmetic_w = ex_control_r[14];
            wire [31:0] ex_shift_input_w;
            wire [31:0] ex_shift_result_w;
            wire signed [32:0] ex_shift_extended_w =
                {ex_arithmetic_w && ex_src1_r[31], ex_shift_input_w};
            wire signed [32:0] ex_right_w = ex_shift_extended_w >>> ex_b_w[4:0];
            wire unused_shift_sign_w = ex_right_w[32];
            genvar bit_index;
            for (bit_index=0; bit_index<32; bit_index=bit_index+1) begin : g_reverse
                assign ex_shift_input_w[bit_index] = ex_left_w ?
                    ex_src1_r[31-bit_index] : ex_src1_r[bit_index];
                assign ex_shift_result_w[bit_index] = ex_left_w ?
                    ex_right_w[31-bit_index] : ex_right_w[bit_index];
            end
            wire [31:0] ex_result_w =
                ({32{ex_control_r[0]}} & ex_sum_w[31:0]) |
                ({32{ex_control_r[1]}} & ex_shift_result_w) |
                ({32{ex_control_r[2]}} & (ex_src1_r ^ ex_b_w)) |
                ({32{ex_control_r[3]}} & (ex_src1_r | ex_b_w)) |
                ({32{ex_control_r[4]}} & (ex_src1_r & ex_b_w)) |
                {31'd0, ex_control_r[5] &&
                    (ex_control_r[15] ? ex_less_unsigned_w : ex_less_signed_w)};
            assign ex0_compare_o = {ex_less_unsigned_w,
                ex_less_signed_w, !(|(ex_src1_r ^ ex_src2_r))};
            // The LSU consumes this port only for load/store address addition.
            assign ex0_addr_o = ex_sum_w[31:0];
            reg mem_valid_r;
            reg [T-1:0] mem_tag_r;
            reg [2:0] mem_class_r;
            reg [3:0] mem_result_select_r;
            // Card122 E: the shared MEM type bit has PDS fanout 233 before
            // EX forwarding and the barrel shifter. Two same-edge local copies
            // qualify just the two halves of this existing forwarding bus.
            (* keep = "true", syn_preserve = 1, syn_keep = 1 *)
                reg [1:0] mem_forward_memory_r;
            wire mem_memory_r = mem_result_select_r[2];
            reg mem_load_r;
            reg mem_early_r;
            reg mem_late_r;
            reg mem_exception_r;
            reg [3:0] mem_cause_r;
            reg [31:0] mem_result_r;
            wire mem_cancel_w = cancel_valid_i &&
                (mem_tag_r-age_head_i) >= cancel_age_w;
            wire [B-1:0] mem_data_w [1:2];
            wire [1:0] mem_ready_w;
            wire mem_hold_r;
            wire mem_wait_w = mem_valid_r &&
                mem_late_r && !(&mem_ready_w);
            assign mem_block_w[0] = mem_wait_w;
            wire mem_consume_w = mem_valid_r && !mem_wait_w && !mem_cancel_w;
            wire ex_branch_w = ex_class_w == 3'd1 || ex_class_w == 3'd2;
            wire ex_target_select_w = ex_branch_w && (ex_late_w || ex_branch_exception_i);
            wire [31:0] ex_payload_w =
                ({32{ex_exception_w}} & ex_tval_w) |
                ({32{!ex_exception_w && ex_target_select_w}} & ex_branch_target_i) |
                ({32{!ex_exception_w && ex_branch_w && !ex_target_select_w}} & ex_branch_link_i) |
                ({32{!ex_exception_w && !ex_branch_w}} & ex_result_w);
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    mem_valid_r <= 1'b0;
                else if (ex0_fire_o)
                    mem_valid_r <= 1'b1;
                else if (mem_consume_w || mem_cancel_w)
                    mem_valid_r <= 1'b0;
            end
            always @(posedge clk_i) begin
                if (ex0_fire_o) begin
                    mem_tag_r <= ex_tag_r;
                    mem_class_r <= ex_class_w;
                    mem_result_select_r <= ex_memory_w ? 4'b0100 :
                        ex_class_w == 7 && !ex_exception_w ? 4'b0010 :
                        ex_late_w && !ex_branch_w ? 4'b0001 : 4'b1000;
                    mem_forward_memory_r <= {2{ex_memory_w}};
                    mem_load_r <= ex_load_w;
                    mem_early_r <= ex_early_w;
                    mem_late_r <= (ISSUE_WIDTH == 2) && ex_late_w;
                    mem_exception_r <= ex_exception_w ||
                        (ex_branch_w && !ex_late_w && ex_branch_exception_i);
                    mem_cause_r <= ex_exception_w ? ex_cause_w : 4'd0;
                    mem_result_r <= ex_payload_w;
                end
            end
            wire [31:0] late_result_w;
            if (ISSUE_WIDTH == 2) begin : g_late
                reg hold_r;
                // One copy drives four bits of each local late operand mux.
                localparam MEM_HOLD_COPIES = 2*B/4;
                wire [MEM_HOLD_COPIES-1:0] mem_hold_copy_w;
                genvar mem_hold_part;
                for (mem_hold_part = 0; mem_hold_part < MEM_HOLD_COPIES;
                    mem_hold_part = mem_hold_part+1) begin : g_hold_copy
                    localparam GROUP = (mem_hold_part/8)*8;
                    wire next_hold_w = ex0_fire_o || mem_consume_w || mem_cancel_w ?
                        1'b0 : mem_wait_w ? 1'b1 : mem_hold_copy_w[GROUP];
                    if (1) begin : g_positive
                        (* keep = "true", syn_preserve = 1, syn_keep = 1 *) reg copy_r;
                        (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                            if (!rst_n_i) copy_r <= 1'b0;
                            else copy_r <= next_hold_w;
                        end
                        assign mem_hold_copy_w[mem_hold_part] = copy_r;
                    end
                end

                assign mem_hold_r = hold_r;
                reg [4:0] result_select_r;
                reg [3:0] shift_select_r;
                reg subtract_r;
                reg unsigned_r;
                wire [31:0] operand1_w;
                wire [31:0] operand2_w;
                wire [B-1:0] full1_w = mem_data_w[1];
                wire [B-1:0] full2_w = mem_data_w[2];
                wire unused_integer_upper_w = ^{full1_w,full2_w};
                assign operand1_w = full1_w[31:0];
                assign operand2_w = full2_w[31:0];
                wire [31:0] a_w =
                    ({32{shift_select_r[0]}} & operand1_w) |
                    ({32{shift_select_r[1]}} & {operand1_w[30:0],1'b0}) |
                    ({32{shift_select_r[2]}} & {operand1_w[29:0],2'b0}) |
                    ({32{shift_select_r[3]}} & {operand1_w[28:0],3'b0});
                wire [32:0] sum_w = {1'b0, a_w} +
                    {1'b0, operand2_w ^ {32{subtract_r}}} + {32'd0, subtract_r};
                wire less_signed_w = a_w[31] == operand2_w[31] ? sum_w[31] : a_w[31];
                wire less_unsigned_w = !sum_w[32];
                wire [31:0] result_w =
                    ({32{result_select_r[0]}} & sum_w[31:0]) |
                    ({32{result_select_r[1]}} & (a_w ^ operand2_w)) |
                    ({32{result_select_r[2]}} & (a_w | operand2_w)) |
                    ({32{result_select_r[3]}} & (a_w & operand2_w)) |
                    {31'd0, result_select_r[4] &&
                        (unsigned_r ? less_unsigned_w : less_signed_w)};
                assign mem0_compare_o = {less_unsigned_w,
                    less_signed_w, !(|(operand1_w ^ operand2_w))};
                always @(posedge clk_i) begin
                    if (ex0_fire_o) begin
                        result_select_r <= {ex_control_r[5:2],ex_control_r[0]};
                        shift_select_r <= {ex_control_r[10:8],ex_control_r[6]};
                        subtract_r <= ex_subtract_w;
                        unsigned_r <= ex_control_r[15];
                    end
                end
                begin : g_operand1
                    reg [B-1:0] base_r;
                    reg base_ready_r;
                    reg [4:0] select_r;
                    reg [T-1:0] tag_r;
                    reg held_ready_r;
                    wire [5*B-1:0] term_w;
                    genvar part;
                    for (part = 0; part < B/4; part = part+1) begin : g_select_part
                        wire hold_w = mem_hold_copy_w[0*B/4+part];
                        assign term_w[4*part +: 4] =
                            {4{select_r[0] || hold_w}} & base_r[4*part +: 4];
                        assign term_w[1*B+4*part +: 4] =
                            {4{select_r[1] && !hold_w}} &
                            forward_data_w[1][4*part +: 4];
                        assign term_w[2*B+4*part +: 4] =
                            {4{select_r[2] && !hold_w}} &
                            forward_data_w[2][4*part +: 4];
                        assign term_w[3*B+4*part +: 4] =
                            {4{select_r[3] && !hold_w}} &
                            forward_data_w[3][4*part +: 4];
                        assign term_w[4*B+4*part +: 4] =
                            {4{select_r[4] && !hold_w}} &
                            forward_data_w[4][4*part +: 4];
                    end
                    wire [B-1:0] selected_w = term_w[0 +: B] |
                        term_w[B +: B] | term_w[2*B +: B] |
                        term_w[3*B +: B] | term_w[4*B +: B];
                    wire selected_ready_w = (select_r[0] && base_ready_r) ||
                        |(select_r[4:1] & forward_valid_w[4:1]);
                    wire async_hit_w = async_forward_valid_i && async_forward_tag_i == tag_r;
                    wire memwb_hit_w = memwb_valid_w[0] && memwb_tag_w[0] == tag_r;
                    wire capture_w = async_hit_w || memwb_hit_w;
                    assign mem_data_w[1] = selected_w;
                    assign mem_ready_w[0] = mem_hold_r ? held_ready_r : selected_ready_w;
                    always @(posedge clk_i or negedge rst_n_i) begin
                        if (!rst_n_i)
                            held_ready_r <= 1'b0;
                        else if (mem_wait_w && !mem_hold_r)
                            held_ready_r <= selected_ready_w || capture_w;
                        else if (mem_hold_r && !held_ready_r && capture_w)
                            held_ready_r <= 1'b1;
                    end
                    wire immediate_w = ex_control_r[16] && 1 == 2;
                    wire lock_w = mem_wait_w && !mem_hold_r;
                    wire take_selected_w = !ex0_fire_o && lock_w &&
                        (selected_ready_w || !capture_w);
                    wire ex_capture_w = !ex_operand_ready_w[0] &&
                        (ex_async_hit_w[0] || ex_memwb_hit_w[0]);
                    wire ex_async_w = ex_async_hit_w[0];
                    wire [2:0] write_source_w = ex0_fire_o ?
                        (immediate_w ? 3'd1 : !ex_capture_w ? 3'd0 : ex_async_w ? 3'd3 : 3'd4) :
                        take_selected_w ? 3'd2 : async_hit_w ? 3'd3 : 3'd4;
                    reg [B-1:0] next_base_w;
                    always @(*) begin
                        next_base_w = mem_base_w[1];
                        case (write_source_w)
                            3'd0: next_base_w = mem_base_w[1];
                            3'd1: next_base_w = {{(B-32){1'b0}}, ex_imm_r};
                            3'd2: next_base_w = selected_w;
                            3'd3: next_base_w = async_forward_data_i;
                            default: next_base_w = memwb_data_w[0];
                        endcase
                    end
                    always @(posedge clk_i) begin
                        if (ex0_fire_o || lock_w || (mem_hold_r && !held_ready_r && capture_w))
                            base_r <= next_base_w;
                        if (ex0_fire_o) begin
                            base_ready_r <= mem_base_ready_w[0];
                            select_r <= mem_select_w[1];
                            tag_r <= execute0_source1_tag_i;
                        end
                    end
                end
                begin : g_operand2
                    reg [B-1:0] base_r;
                    reg base_ready_r;
                    reg [4:0] select_r;
                    reg [T-1:0] tag_r;
                    reg held_ready_r;
                    wire [5*B-1:0] term_w;
                    genvar part;
                    for (part = 0; part < B/4; part = part+1) begin : g_select_part
                        wire hold_w = mem_hold_copy_w[1*B/4+part];
                        assign term_w[4*part +: 4] =
                            {4{select_r[0] || hold_w}} & base_r[4*part +: 4];
                        assign term_w[1*B+4*part +: 4] =
                            {4{select_r[1] && !hold_w}} &
                            forward_data_w[1][4*part +: 4];
                        assign term_w[2*B+4*part +: 4] =
                            {4{select_r[2] && !hold_w}} &
                            forward_data_w[2][4*part +: 4];
                        assign term_w[3*B+4*part +: 4] =
                            {4{select_r[3] && !hold_w}} &
                            forward_data_w[3][4*part +: 4];
                        assign term_w[4*B+4*part +: 4] =
                            {4{select_r[4] && !hold_w}} &
                            forward_data_w[4][4*part +: 4];
                    end
                    wire [B-1:0] selected_w = term_w[0 +: B] |
                        term_w[B +: B] | term_w[2*B +: B] |
                        term_w[3*B +: B] | term_w[4*B +: B];
                    wire selected_ready_w = (select_r[0] && base_ready_r) ||
                        |(select_r[4:1] & forward_valid_w[4:1]);
                    wire async_hit_w = async_forward_valid_i && async_forward_tag_i == tag_r;
                    wire memwb_hit_w = memwb_valid_w[0] && memwb_tag_w[0] == tag_r;
                    wire capture_w = async_hit_w || memwb_hit_w;
                    assign mem_data_w[2] = selected_w;
                    assign mem_ready_w[1] = mem_hold_r ? held_ready_r : selected_ready_w;
                    always @(posedge clk_i or negedge rst_n_i) begin
                        if (!rst_n_i)
                            held_ready_r <= 1'b0;
                        else if (mem_wait_w && !mem_hold_r)
                            held_ready_r <= selected_ready_w || capture_w;
                        else if (mem_hold_r && !held_ready_r && capture_w)
                            held_ready_r <= 1'b1;
                    end
                    wire immediate_w = ex_control_r[16] && 2 == 2;
                    wire lock_w = mem_wait_w && !mem_hold_r;
                    wire take_selected_w = !ex0_fire_o && lock_w &&
                        (selected_ready_w || !capture_w);
                    wire ex_capture_w = !ex_operand_ready_w[1] &&
                        (ex_async_hit_w[1] || ex_memwb_hit_w[1]);
                    wire ex_async_w = ex_async_hit_w[1];
                    wire [2:0] write_source_w = ex0_fire_o ?
                        (immediate_w ? 3'd1 : !ex_capture_w ? 3'd0 : ex_async_w ? 3'd3 : 3'd4) :
                        take_selected_w ? 3'd2 : async_hit_w ? 3'd3 : 3'd4;
                    reg [B-1:0] next_base_w;
                    always @(*) begin
                        next_base_w = mem_base_w[2];
                        case (write_source_w)
                            3'd0: next_base_w = mem_base_w[2];
                            3'd1: next_base_w = {{(B-32){1'b0}}, ex_imm_r};
                            3'd2: next_base_w = selected_w;
                            3'd3: next_base_w = async_forward_data_i;
                            default: next_base_w = memwb_data_w[0];
                        endcase
                    end
                    always @(posedge clk_i) begin
                        if (ex0_fire_o || lock_w || (mem_hold_r && !held_ready_r && capture_w))
                            base_r <= next_base_w;
                        if (ex0_fire_o) begin
                            base_ready_r <= mem_base_ready_w[1];
                            select_r <= mem_select_w[2];
                            tag_r <= execute0_source2_tag_i;
                        end
                    end
                end
                (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        hold_r <= 1'b0;
                    else if (ex0_fire_o || mem_consume_w || mem_cancel_w)
                        hold_r <= 1'b0;
                    else if (mem_wait_w)
                        hold_r <= 1'b1;
                end
                assign mem0_src1_o = operand1_w;
                assign mem0_src2_o = operand2_w;
                assign late_result_w = result_w;
            end else begin : g_no_late
                wire unused_late_w = ^{mem_select_w[1], mem_select_w[2],
                    mem_base_w[1], mem_base_w[2], mem_base_ready_w,
                    mem_data_w[1], mem_data_w[2], mem_hold_r};
                assign mem_ready_w = 2'b11;
                assign mem_data_w[1] = {B{1'b0}};
                assign mem_data_w[2] = {B{1'b0}};
                assign mem_hold_r = 1'b0;
                assign mem0_compare_o = 3'd0;
                assign mem0_src1_o = 32'd0;
                assign mem0_src2_o = 32'd0;
                assign late_result_w = 32'd0;
            end
            wire branch_w = mem_class_r == 1 || mem_class_r == 2;
            wire csr_w = mem_result_select_r[1];
            wire ordinary_w = mem_class_r == 0 || branch_w || mem_exception_r;
            wire [1:0] result_context_w;
            assign result_context_w[0] = mem_consume_w &&
                (ordinary_w || (mem_memory_r && lsu_mem_context_i[0]) ||
                (csr_w && csr_complete_valid_i));
            assign result_context_w[1] = mem_consume_w && mem_memory_r &&
                lsu_mem_context_i[1];
            wire result_valid_w = result_context_w[0] ||
                (result_context_w[1] && |memory_match_i);
            wire branch_exception_w = branch_w && mem_late_r && mem_branch_exception_i;
            wire result_exception_w = mem_exception_r || branch_exception_w ||
                (mem_memory_r && lsu_mem_exception_i) ||
                (csr_w && csr_complete_exception_i);
            wire [3:0] result_cause_w = mem_memory_r ? lsu_mem_cause_i :
                csr_w ? csr_complete_cause_i : mem_cause_r;
            wire [31:0] result_tval_w = mem_memory_r ? lsu_mem_tval_i :
                csr_w ? csr_complete_tval_i : mem_result_r;
            wire [B-1:0] result_data_w;
            wire [B-1:0] nonmemory_data_w =
                ({B{mem_result_select_r[1]}} & csr_complete_data_i) |
                ({B{mem_result_select_r[0]}} & {{(B-32){1'b0}},late_result_w}) |
                ({B{mem_result_select_r[3]}} & {{(B-32){1'b0}},mem_result_r});
            wire [B-1:0] common_data_w;
            wire [B-1:0] candidate0_w;
            wire [B-1:0] candidate1_w;
            genvar payload_part;
            for (payload_part = 0; payload_part < B/16;
                payload_part = payload_part+1) begin : g_payload
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_store (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(nonmemory_data_w[16*payload_part +: 16]),
                    .data1_i(lsu_mem_store_data_i[16*payload_part +: 16]),
                    .live_i(mem_memory_r),
                    .known_way1_i(1'b0),
                    .late_way1_i(lsu_mem_store_i),
                    .data_o(common_data_w[16*payload_part +: 16])
                );
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_load0 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(common_data_w[16*payload_part +: 16]),
                    .data1_i(lsu_mem_load0_i[16*payload_part +: 16]),
                    .live_i(mem_memory_r),
                    .known_way1_i(1'b0),
                    .late_way1_i(lsu_mem_load_i),
                    .data_o(candidate0_w[16*payload_part +: 16])
                );
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_load1 (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(common_data_w[16*payload_part +: 16]),
                    .data1_i(lsu_mem_load1_i[16*payload_part +: 16]),
                    .live_i(mem_memory_r),
                    .known_way1_i(1'b0),
                    .late_way1_i(lsu_mem_load_i),
                    .data_o(candidate1_w[16*payload_part +: 16])
                );
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_payload_leaf16 u_way (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i(candidate0_w[16*payload_part +: 16]),
                    .data1_i(candidate1_w[16*payload_part +: 16]),
                    .live_i(lsu_mem_select_i[1]),
                    .known_way1_i(lsu_mem_select_i[0]),
                    .late_way1_i(memory_match_i[1]),
                    .data_o(result_data_w[16*payload_part +: 16])
                );
            end
            reg wb_valid_r;
            reg [T-1:0] wb_tag_r;
            reg [B-1:0] wb_data_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    wb_valid_r <= 1'b0;
                else
                    wb_valid_r <= result_valid_w;
            end
            always @(posedge clk_i) begin
                if (mem_consume_w) begin
                    wb_tag_r <= mem_tag_r;
                    wb_data_r <= result_data_w;
                end
            end
            assign memwb_valid_w[0] = wb_valid_r;
            assign memwb_tag_w[0] = wb_tag_r;
            assign memwb_data_w[0] = wb_data_r;
            assign exmem_valid_w[0] = mem_valid_r && !mem_late_r &&
                (mem_class_r == 0 || branch_w ||
                (mem_memory_r && mem_load_r && mem_early_r &&
                early_resp_valid_i && early_resp_hit_i));
            wire [B-1:0] forward_memory_data_w =
                {{(B-32){mem_class_r == 6}}, early_resp_data_i};
            wire [B-1:0] forward_result_data_w = {{(B-32){1'b0}}, mem_result_r};
            genvar forward_half;
            for (forward_half = 0; forward_half < 2; forward_half = forward_half+1) begin :
                g_forward_memory
                assign exmem_data_w[0][B/2*forward_half +: B/2] =
                    mem_forward_memory_r[forward_half] ?
                    forward_memory_data_w[B/2*forward_half +: B/2] :
                    forward_result_data_w[B/2*forward_half +: B/2];
            end
            assign mem0_valid_o = mem_valid_r;
            assign mem0_tag_o = mem_tag_r;
            assign mem0_class_o = mem_class_r;
            assign mem0_load_o = mem_load_r;
            assign mem0_memory_o = mem_memory_r;
            assign mem0_late_o = mem_late_r;
            assign mem0_branch_ready_o = mem_consume_w && branch_w && mem_late_r;
            assign mem0_branch_target_o = mem_result_r;
            assign pipeline0_complete_valid_o = result_valid_w;
            assign pipeline0_complete_context_o = result_context_w;
            assign pipeline0_complete_tag_o = mem_tag_r;
            assign pipeline0_complete_data_o = result_data_w;
            assign pipeline0_complete_exception_o = result_exception_w;
            assign pipeline0_complete_cause_o = result_cause_w;
            assign pipeline0_complete_tval_o = result_tval_w;
        end else begin : g_no_pipe0
            assign ex0_pc_o = 32'd0;
            assign ex_block_w[0] = 1'b0;
            assign mem_block_w[0] = 1'b0;
            assign exmem_valid_w[0] = 1'b0;
            assign exmem_data_w[0] = {B{1'b0}};
            assign memwb_valid_w[0] = 1'b0;
            assign memwb_tag_w[0] = {T{1'b0}};
            assign memwb_data_w[0] = {B{1'b0}};
            assign ex0_fire_o = 1'b0;
            assign ex0_src1_o = {B{1'b0}};
            assign ex0_src2_o = {B{1'b0}};
            assign ex0_addr_o = {32{1'b0}};
            assign ex0_compare_o = 3'd0;
            assign mem0_compare_o = 3'd0;
            assign mem0_valid_o = 1'b0;
            assign mem0_tag_o = {T{1'b0}};
            assign mem0_class_o = {3{1'b0}};
            assign mem0_load_o = 1'b0;
            assign mem0_memory_o = 1'b0;
            assign mem0_late_o = 1'b0;
            assign mem0_branch_ready_o = 1'b0;
            assign mem0_src1_o = {32{1'b0}};
            assign mem0_src2_o = {32{1'b0}};
            assign mem0_branch_target_o = {32{1'b0}};
            assign pipeline0_complete_valid_o = 1'b0;
            assign pipeline0_complete_context_o = 2'b00;
            assign pipeline0_complete_tag_o = {T{1'b0}};
            assign pipeline0_complete_data_o = {B{1'b0}};
            assign pipeline0_complete_exception_o = 1'b0;
            assign pipeline0_complete_cause_o = {4{1'b0}};
            assign pipeline0_complete_tval_o = {32{1'b0}};
            assign ex0_src3_o = {B{1'b0}};
        end
    endgenerate
    assign exmem0_forward_valid_o = exmem_valid_w[0];
    assign exmem0_forward_data_o = exmem_data_w[0];
    assign memwb0_forward_valid_o = memwb_valid_w[0];
    assign memwb0_forward_tag_o = memwb_tag_w[0];
    assign memwb0_forward_data_o = memwb_data_w[0];
    generate
        if (1 < ISSUE_WIDTH) begin : g_pipe1
            wire [T-1:0] ex_tag_r = execute1_tag_i;
            reg [31:0] ex_pc_r;
            assign ex1_pc_o = ex_pc_r;
            always @(posedge clk_i) begin
                if (id1_valid_i) ex_pc_r <= id1_pc_i;
            end
            wire [1:0] ex_operand_ready_w;
            wire [1:0] ex_async_hit_w;
            wire [1:0] ex_memwb_hit_w;
            wire [16:0] ex_control_r = execute1_control_i;
            wire unused_ex_control_w = ^{ex_control_r[16],ex_operand_ready_w,
                ex_async_hit_w,ex_memwb_hit_w};
            wire [3-1:0] ex_class_w = execute1_class_i;
            wire [32-1:0] ex_imm_r = execute1_imm_i;
            wire ex_late_w = execute1_late_i;
            wire ex_load_w = 1'b0;
            wire ex_early_w = 1'b0;
            wire ex_exception_w = execute1_exception_i;
            wire [4-1:0] ex_cause_w = execute1_cause_i;
            wire [32-1:0] ex_tval_w = execute1_tval_i;
            wire ex_valid_w = execute1_valid_i;
            wire ex_cancel_w = cancel_valid_i &&
                (ex_tag_r-age_head_i) >= cancel_age_w;
            reg ex_hold_r;
            wire ex_stall_w = ISSUE_WIDTH == 2 ?
                ex_block_w[1] || mem_block_w[1] : pipeline_stall_o;
            // Regional copies drive four bits; W2 operand2 uses two-bit leaves.
            // Eight equal state copies share each local next-state root.
            localparam HOLD_COPIES = 2*B/4 + (ISSUE_WIDTH == 2 ? B/4 : 0);
            wire [HOLD_COPIES-1:0] hold_copy_w;
            genvar hold_part;
            for (hold_part = 0; hold_part < HOLD_COPIES;
                hold_part = hold_part+1) begin : g_hold_copy
                localparam GROUP = (hold_part/8)*8;
                wire next_hold_w = ex_cancel_w || ex1_fire_o ? 1'b0 :
                    ex_valid_w && ex_stall_w ? 1'b1 : hold_copy_w[GROUP];
                if (1) begin : g_positive
                    (* keep = "true", syn_preserve = 1, syn_keep = 1 *) reg hold_r;
                    (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                        if (!rst_n_i)
                            hold_r <= 1'b0;
                        else
                            hold_r <= next_hold_w;
                    end
                    assign hold_copy_w[hold_part] = hold_r;
                end
            end

            wire [2:0] ex_ready_w;
            wire [B-1:0] ex_data_w [1:3];
            wire [4:0] mem_select_w [1:2];
            wire [B-1:0] mem_base_w [1:2];
            wire [1:0] mem_base_ready_w;
            if (1) begin : g_operand1
                wire [5:0] select_w = execute1_source1_select_i;
                wire [T-1:0] tag_w = execute1_source1_tag_i;
                reg [B-1:0] held_data_r;
                wire [6*B-1:0] term_w;
                genvar part;
                for (part = 0; part < B/4; part = part+1) begin : g_select_part
                    wire hold_w = hold_copy_w[0*B/4+part];
                    wire [7:0] source_term0_q_w;
                    wire unused_source_term0_w = ^(source_term0_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term0 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, held_data_r[4*part +: 4]}),
                        .select_i(select_w[0] || hold_w),
                        .data_o(source_term0_q_w)
                    );
                    assign term_w[4*part +: 4] = source_term0_q_w[4-1:0];

                    wire [7:0] source_term1_q_w;
                    wire unused_source_term1_w = ^(source_term1_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term1 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[1][4*part +: 4]}),
                        .select_i(select_w[1] && !hold_w),
                        .data_o(source_term1_q_w)
                    );
                    assign term_w[1*B+4*part +: 4] = source_term1_q_w[4-1:0];

                    wire [7:0] source_term2_q_w;
                    wire unused_source_term2_w = ^(source_term2_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term2 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[2][4*part +: 4]}),
                        .select_i(select_w[2] && !hold_w),
                        .data_o(source_term2_q_w)
                    );
                    assign term_w[2*B+4*part +: 4] = source_term2_q_w[4-1:0];

                    wire [7:0] source_term3_q_w;
                    wire unused_source_term3_w = ^(source_term3_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term3 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[3][4*part +: 4]}),
                        .select_i(select_w[3] && !hold_w),
                        .data_o(source_term3_q_w)
                    );
                    assign term_w[3*B+4*part +: 4] = source_term3_q_w[4-1:0];

                    wire [7:0] source_term4_q_w;
                    wire unused_source_term4_w = ^(source_term4_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term4 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[4][4*part +: 4]}),
                        .select_i(select_w[4] && !hold_w),
                        .data_o(source_term4_q_w)
                    );
                    assign term_w[4*B+4*part +: 4] = source_term4_q_w[4-1:0];

                    wire [7:0] source_term5_q_w;
                    wire unused_source_term5_w = ^(source_term5_q_w >> 4);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term5 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-4){1'b0}}, forward_data_w[5][4*part +: 4]}),
                        .select_i(select_w[5] && !hold_w),
                        .data_o(source_term5_q_w)
                    );
                    assign term_w[5*B+4*part +: 4] = source_term5_q_w[4-1:0];

                end
                wire [B-1:0] selected_w;
                genvar selected_bit;
                for (selected_bit=0; selected_bit<B;
                    selected_bit=selected_bit+1) begin : g_selected_or
                    wire [6:0] selected_or_flags_w = {1'b0,(term_w[0*B+selected_bit]),(
                        term_w[1*B+selected_bit]),(term_w[2*B+selected_bit]),(
                        term_w[3*B+selected_bit]),(term_w[4*B+selected_bit]),(
                        term_w[5*B+selected_bit])} + {1'b0,{6{1'b1}}};
                    wire unused_selected_or_w = ^selected_or_flags_w[5:0];
                    assign selected_w[selected_bit] = selected_or_flags_w[6];
                end

                wire [2:0] ready_pairs_w;
                assign ready_pairs_w[0] = (select_w[0] && forward_valid_w[0]) ||
                (select_w[1] && forward_valid_w[1]);
                assign ready_pairs_w[1] = (select_w[2] && forward_valid_w[2]) ||
                (select_w[3] && forward_valid_w[3]);
                assign ready_pairs_w[2] = (select_w[4] && forward_valid_w[4]) ||
                (select_w[5] && forward_valid_w[5]);
                wire [3:0] ready_flags_w = {1'b0,ready_pairs_w} + 4'd7;
                wire unused_ready_flags_w = ^ready_flags_w[2:0];
                wire selected_ready_w = ready_flags_w[3];
                reg held_ready_r;
                wire async_hit_w = async_forward_valid_i && async_forward_tag_i == tag_w;
                wire memwb_hit_w = memwb_valid_w[0] && memwb_tag_w[0] == tag_w;
                wire capture_w = async_hit_w || memwb_hit_w;
                wire [4:0] late_select_w = execute1_source1_mem_select_i;
                wire future_w = ex_late_w && |late_select_w[4:1];
                wire ready_w = ex_hold_r ? held_ready_r :
                    (!future_w && selected_ready_w);
                wire [B-1:0] data_w = selected_w;
                assign mem_base_w[1] = selected_w;
                assign ex_operand_ready_w[0] = ready_w;
                assign ex_async_hit_w[0] = async_hit_w;
                assign ex_memwb_hit_w[0] = memwb_hit_w;
                assign mem_base_ready_w[0] = ready_w || capture_w;
                assign mem_select_w[1] = future_w && (ready_w || capture_w) ?
                    5'b00001 : late_select_w;
                assign ex_data_w[1] = data_w;
                wire [7:0] ex_ready_select_q_w;
                wire unused_ex_ready_select_w = ^(ex_ready_select_q_w >> 1);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_ex_ready_select (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, selected_ready_w}),
                    .data1_i({{7{1'b0}}, held_ready_r}),
                    .select_i(ex_hold_r),
                    .data_o(ex_ready_select_q_w)
                );
                assign ex_ready_w[0] = ex_ready_select_q_w[0:0];

                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        held_ready_r <= 1'b0;
                    else if (ex_valid_w && !ex_hold_r && ex_stall_w)
                        held_ready_r <= (!future_w && selected_ready_w) || capture_w;
                    else if (ex_hold_r && !held_ready_r && capture_w)
                        held_ready_r <= 1'b1;
                end
                wire lock_w = ex_valid_w && !ex_hold_r && ex_stall_w;
                wire selected_have_w = !future_w && selected_ready_w;
                wire take_selected_w = lock_w && (selected_have_w || !capture_w);
                wire [B-1:0] id_value_w = id1_slot_i ?
                    id1_source1_data_i[2*B-1:B] : id1_source1_data_i[B-1:0];
                wire [1:0] write_source_w = id1_valid_i ? 2'd0 :
                    take_selected_w ? 2'd1 : async_hit_w ? 2'd2 : 2'd3;
                reg [B-1:0] next_operand_w;
                always @(*) begin
                    case (write_source_w)
                        2'd0: next_operand_w = id_value_w;
                        2'd1: next_operand_w = selected_w;
                        2'd2: next_operand_w = async_forward_data_i;
                        default: next_operand_w = memwb_data_w[0];
                    endcase
                end
                always @(posedge clk_i) begin
                    if (id1_valid_i || lock_w || (ex_hold_r && !held_ready_r && capture_w))
                        held_data_r <= next_operand_w;
                end
            end else begin : g_no_operand1
                assign ex_data_w[1] = {B{1'b0}};
                assign ex_ready_w[0] = 1'b1;
            end
            if (1) begin : g_operand2
                localparam HOLD_BITS = ISSUE_WIDTH == 2 ? 2 : 4;
                wire [5:0] select_w = execute1_source2_select_i;
                wire [T-1:0] tag_w = execute1_source2_tag_i;
                reg [B-1:0] held_data_r;
                wire [6*B-1:0] term_w;
                genvar part;
                for (part = 0; part < B/HOLD_BITS; part = part+1) begin : g_select_part
                    wire hold_w = hold_copy_w[B/4+part];
                    wire [7:0] source_term0_q_w;
                    wire unused_source_term0_w = ^(source_term0_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term0 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}}, held_data_r[HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[0] || hold_w),
                        .data_o(source_term0_q_w)
                    );
                    assign term_w[HOLD_BITS*part +: HOLD_BITS] = source_term0_q_w[HOLD_BITS-1:0];

                    wire [7:0] source_term1_q_w;
                    wire unused_source_term1_w = ^(source_term1_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term1 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}},
                            forward_data_w[1][HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[1] && !hold_w),
                        .data_o(source_term1_q_w)
                    );
                    assign term_w[1*B+HOLD_BITS*part +: HOLD_BITS] =
                        source_term1_q_w[HOLD_BITS-1:0];

                    wire [7:0] source_term2_q_w;
                    wire unused_source_term2_w = ^(source_term2_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term2 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}},
                            forward_data_w[2][HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[2] && !hold_w),
                        .data_o(source_term2_q_w)
                    );
                    assign term_w[2*B+HOLD_BITS*part +: HOLD_BITS] =
                        source_term2_q_w[HOLD_BITS-1:0];

                    wire [7:0] source_term3_q_w;
                    wire unused_source_term3_w = ^(source_term3_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term3 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}},
                            forward_data_w[3][HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[3] && !hold_w),
                        .data_o(source_term3_q_w)
                    );
                    assign term_w[3*B+HOLD_BITS*part +: HOLD_BITS] =
                        source_term3_q_w[HOLD_BITS-1:0];

                    wire [7:0] source_term4_q_w;
                    wire unused_source_term4_w = ^(source_term4_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term4 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}},
                            forward_data_w[4][HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[4] && !hold_w),
                        .data_o(source_term4_q_w)
                    );
                    assign term_w[4*B+HOLD_BITS*part +: HOLD_BITS] =
                        source_term4_q_w[HOLD_BITS-1:0];

                    wire [7:0] source_term5_q_w;
                    wire unused_source_term5_w = ^(source_term5_q_w >> HOLD_BITS);
                    (* keep = "true", keep_hierarchy =
                        "yes" *) edrv32_cpu2_late_mux8 u_source_term5 (
                        .clk_i(clk_i),
                        .rst_n_i(rst_n_i),
                        .data0_i(8'd0),
                        .data1_i({{(8-HOLD_BITS){1'b0}},
                            forward_data_w[5][HOLD_BITS*part +: HOLD_BITS]}),
                        .select_i(select_w[5] && !hold_w),
                        .data_o(source_term5_q_w)
                    );
                    assign term_w[5*B+HOLD_BITS*part +: HOLD_BITS] =
                        source_term5_q_w[HOLD_BITS-1:0];

                end
                wire [B-1:0] selected_w;
                genvar selected_bit;
                for (selected_bit=0; selected_bit<B;
                    selected_bit=selected_bit+1) begin : g_selected_or
                    wire [6:0] selected_or_flags_w = {1'b0,(term_w[0*B+selected_bit]),(
                        term_w[1*B+selected_bit]),(term_w[2*B+selected_bit]),(
                        term_w[3*B+selected_bit]),(term_w[4*B+selected_bit]),(
                        term_w[5*B+selected_bit])} + {1'b0,{6{1'b1}}};
                    wire unused_selected_or_w = ^selected_or_flags_w[5:0];
                    assign selected_w[selected_bit] = selected_or_flags_w[6];
                end

                wire [2:0] ready_pairs_w;
                assign ready_pairs_w[0] = (select_w[0] && forward_valid_w[0]) ||
                (select_w[1] && forward_valid_w[1]);
                assign ready_pairs_w[1] = (select_w[2] && forward_valid_w[2]) ||
                (select_w[3] && forward_valid_w[3]);
                assign ready_pairs_w[2] = (select_w[4] && forward_valid_w[4]) ||
                (select_w[5] && forward_valid_w[5]);
                wire [3:0] ready_flags_w = {1'b0,ready_pairs_w} + 4'd7;
                wire unused_ready_flags_w = ^ready_flags_w[2:0];
                wire selected_ready_w = ready_flags_w[3];
                reg held_ready_r;
                wire async_hit_w = async_forward_valid_i && async_forward_tag_i == tag_w;
                wire memwb_hit_w = memwb_valid_w[0] && memwb_tag_w[0] == tag_w;
                wire capture_w = async_hit_w || memwb_hit_w;
                wire [4:0] late_select_w = execute1_source2_mem_select_i;
                wire future_w = ex_late_w && |late_select_w[4:1];
                wire ready_w = ex_hold_r ? held_ready_r :
                    (!future_w && selected_ready_w);
                wire [B-1:0] data_w = selected_w;
                assign mem_base_w[2] = selected_w;
                assign ex_operand_ready_w[1] = ready_w;
                assign ex_async_hit_w[1] = async_hit_w;
                assign ex_memwb_hit_w[1] = memwb_hit_w;
                assign mem_base_ready_w[1] = ready_w || capture_w;
                assign mem_select_w[2] = future_w && (ready_w || capture_w) ?
                    5'b00001 : late_select_w;
                assign ex_data_w[2] = data_w;
                wire [7:0] ex_ready_select_q_w;
                wire unused_ex_ready_select_w = ^(ex_ready_select_q_w >> 1);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_ex_ready_select (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, selected_ready_w}),
                    .data1_i({{7{1'b0}}, held_ready_r}),
                    .select_i(ex_hold_r),
                    .data_o(ex_ready_select_q_w)
                );
                assign ex_ready_w[1] = ex_ready_select_q_w[0:0];

                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        held_ready_r <= 1'b0;
                    else if (ex_valid_w && !ex_hold_r && ex_stall_w)
                        held_ready_r <= (!future_w && selected_ready_w) || capture_w;
                    else if (ex_hold_r && !held_ready_r && capture_w)
                        held_ready_r <= 1'b1;
                end
                wire lock_w = ex_valid_w && !ex_hold_r && ex_stall_w;
                wire selected_have_w = !future_w && selected_ready_w;
                wire take_selected_w = lock_w && (selected_have_w || !capture_w);
                wire [B-1:0] id_value_w = id1_slot_i ?
                    id1_source2_data_i[2*B-1:B] : id1_source2_data_i[B-1:0];
                wire [1:0] write_source_w = id1_valid_i ? 2'd0 :
                    take_selected_w ? 2'd1 : async_hit_w ? 2'd2 : 2'd3;
                reg [B-1:0] next_operand_w;
                always @(*) begin
                    case (write_source_w)
                        2'd0: next_operand_w = id_value_w;
                        2'd1: next_operand_w = selected_w;
                        2'd2: next_operand_w = async_forward_data_i;
                        default: next_operand_w = memwb_data_w[0];
                    endcase
                end
                always @(posedge clk_i) begin
                    if (id1_valid_i || lock_w || (ex_hold_r && !held_ready_r && capture_w))
                        held_data_r <= next_operand_w;
                end
            end else begin : g_no_operand2
                assign ex_data_w[2] = {B{1'b0}};
                assign ex_ready_w[1] = 1'b1;
            end
            assign ex_ready_w[2] = 1'b1;
            assign ex_data_w[3] = {B{1'b0}};
            assign ex_block_w[1] = ex_valid_w && !ex_late_w &&
                !(&ex_ready_w);
            wire [3:0] ex_fire_flags_w = {1'b0,!ex_valid_w,ex_cancel_w,ex_stall_w} + 4'd7;
            wire unused_ex_fire_flags_w = ^ex_fire_flags_w[2:0];
            assign ex1_fire_o = !ex_fire_flags_w[3];
            wire [B-1:0] ex_src1_full_w = ex_data_w[1];
            wire [B-1:0] ex_src2_full_w = ex_data_w[2];
            assign ex1_src1_o = ex_src1_full_w;
            assign ex1_src2_o = ex_src2_full_w;
            wire [31:0] ex_src1_r = ex_src1_full_w[31:0];
            wire [31:0] ex_src2_r = ex_src2_full_w[31:0];
            (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    ex_hold_r <= 1'b0;
                else if (ex_cancel_w || ex1_fire_o)
                    ex_hold_r <= 1'b0;
                else if (ex_valid_w && ex_stall_w)
                    ex_hold_r <= 1'b1;
            end
            wire [31:0] ex_b_w;
            wire [31:0] ex_b_a_w = ex_src2_r;
            wire [31:0] ex_b_b_w = ex_imm_r;
            wire [3:0] ex_b_select_w;
            assign ex_b_select_w[1] = ex_control_r[11];
            wire [7:0] ex_b_copy1_q_w;
            wire unused_ex_b_copy1_w = ^(ex_b_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_b_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_b_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_b_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_b_copy1_q_w)
            );
            assign ex_b_select_w[2 +: 2] = ex_b_copy1_q_w[1:0];
            wire [7:0] ex_b0_q_w;
            wire unused_ex_b0_w = ^(ex_b0_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_b0 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_b_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_b_b_w[7:0]}),
                .select_i(ex_b_select_w[2]),
                .data_o(ex_b0_q_w)
            );
            assign ex_b_w[7:0] = ex_b0_q_w[7:0];
            wire [7:0] ex_b8_q_w;
            wire unused_ex_b8_w = ^(ex_b8_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_b8 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_b_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_b_b_w[15:8]}),
                .select_i(ex_b_select_w[2]),
                .data_o(ex_b8_q_w)
            );
            assign ex_b_w[15:8] = ex_b8_q_w[7:0];
            wire [7:0] ex_b16_q_w;
            wire unused_ex_b16_w = ^(ex_b16_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_b16 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_b_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_b_b_w[23:16]}),
                .select_i(ex_b_select_w[3]),
                .data_o(ex_b16_q_w)
            );
            assign ex_b_w[23:16] = ex_b16_q_w[7:0];
            wire [7:0] ex_b24_q_w;
            wire unused_ex_b24_w = ^(ex_b24_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_b24 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_b_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_b_b_w[31:24]}),
                .select_i(ex_b_select_w[3]),
                .data_o(ex_b24_q_w)
            );
            assign ex_b_w[31:24] = ex_b24_q_w[7:0];
            wire unused_ex_b_select_w = ^ex_b_select_w;
            assign ex_b_select_w[0] = 1'b0;

            wire [31:0] ex_a_w;
            wire [31:0] ex_a0_w;
            wire [31:0] ex_a0_a_w = 32'd0;
            wire [31:0] ex_a0_b_w = ex_src1_r;
            wire [3:0] ex_a0_select_w;
            assign ex_a0_select_w[1] = ex_control_r[6];
            wire [7:0] ex_a0_copy1_q_w;
            wire unused_ex_a0_copy1_w = ^(ex_a0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_a0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_a0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_a0_copy1_q_w)
            );
            assign ex_a0_select_w[2 +: 2] = ex_a0_copy1_q_w[1:0];
            wire [7:0] ex_a00_q_w;
            wire unused_ex_a00_w = ^(ex_a00_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_a0_b_w[7:0]}),
                .select_i(ex_a0_select_w[2]),
                .data_o(ex_a00_q_w)
            );
            assign ex_a0_w[7:0] = ex_a00_q_w[7:0];
            wire [7:0] ex_a08_q_w;
            wire unused_ex_a08_w = ^(ex_a08_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_a0_b_w[15:8]}),
                .select_i(ex_a0_select_w[2]),
                .data_o(ex_a08_q_w)
            );
            assign ex_a0_w[15:8] = ex_a08_q_w[7:0];
            wire [7:0] ex_a016_q_w;
            wire unused_ex_a016_w = ^(ex_a016_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a016 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a0_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_a0_b_w[23:16]}),
                .select_i(ex_a0_select_w[3]),
                .data_o(ex_a016_q_w)
            );
            assign ex_a0_w[23:16] = ex_a016_q_w[7:0];
            wire [7:0] ex_a024_q_w;
            wire unused_ex_a024_w = ^(ex_a024_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a024 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a0_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_a0_b_w[31:24]}),
                .select_i(ex_a0_select_w[3]),
                .data_o(ex_a024_q_w)
            );
            assign ex_a0_w[31:24] = ex_a024_q_w[7:0];
            wire unused_ex_a0_select_w = ^ex_a0_select_w;
            assign ex_a0_select_w[0] = 1'b0;
            wire [31:0] ex_a1_w;
            wire [31:0] ex_a1_a_w = 32'd0;
            wire [31:0] ex_a1_b_w = ex_pc_r;
            wire [3:0] ex_a1_select_w;
            assign ex_a1_select_w[1] = ex_control_r[7];
            wire [7:0] ex_a1_copy1_q_w;
            wire unused_ex_a1_copy1_w = ^(ex_a1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_a1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_a1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_a1_copy1_q_w)
            );
            assign ex_a1_select_w[2 +: 2] = ex_a1_copy1_q_w[1:0];
            wire [7:0] ex_a10_q_w;
            wire unused_ex_a10_w = ^(ex_a10_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_a1_b_w[7:0]}),
                .select_i(ex_a1_select_w[2]),
                .data_o(ex_a10_q_w)
            );
            assign ex_a1_w[7:0] = ex_a10_q_w[7:0];
            wire [7:0] ex_a18_q_w;
            wire unused_ex_a18_w = ^(ex_a18_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_a1_b_w[15:8]}),
                .select_i(ex_a1_select_w[2]),
                .data_o(ex_a18_q_w)
            );
            assign ex_a1_w[15:8] = ex_a18_q_w[7:0];
            wire [7:0] ex_a116_q_w;
            wire unused_ex_a116_w = ^(ex_a116_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a116 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a1_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_a1_b_w[23:16]}),
                .select_i(ex_a1_select_w[3]),
                .data_o(ex_a116_q_w)
            );
            assign ex_a1_w[23:16] = ex_a116_q_w[7:0];
            wire [7:0] ex_a124_q_w;
            wire unused_ex_a124_w = ^(ex_a124_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a124 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a1_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_a1_b_w[31:24]}),
                .select_i(ex_a1_select_w[3]),
                .data_o(ex_a124_q_w)
            );
            assign ex_a1_w[31:24] = ex_a124_q_w[7:0];
            wire unused_ex_a1_select_w = ^ex_a1_select_w;
            assign ex_a1_select_w[0] = 1'b0;
            wire [31:0] ex_a2_w;
            wire [31:0] ex_a2_a_w = 32'd0;
            wire [31:0] ex_a2_b_w = {ex_src1_r[30:0],1'd0};
            wire [3:0] ex_a2_select_w;
            assign ex_a2_select_w[1] = ex_control_r[8];
            wire [7:0] ex_a2_copy1_q_w;
            wire unused_ex_a2_copy1_w = ^(ex_a2_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a2_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_a2_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_a2_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_a2_copy1_q_w)
            );
            assign ex_a2_select_w[2 +: 2] = ex_a2_copy1_q_w[1:0];
            wire [7:0] ex_a20_q_w;
            wire unused_ex_a20_w = ^(ex_a20_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a20 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a2_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_a2_b_w[7:0]}),
                .select_i(ex_a2_select_w[2]),
                .data_o(ex_a20_q_w)
            );
            assign ex_a2_w[7:0] = ex_a20_q_w[7:0];
            wire [7:0] ex_a28_q_w;
            wire unused_ex_a28_w = ^(ex_a28_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a28 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a2_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_a2_b_w[15:8]}),
                .select_i(ex_a2_select_w[2]),
                .data_o(ex_a28_q_w)
            );
            assign ex_a2_w[15:8] = ex_a28_q_w[7:0];
            wire [7:0] ex_a216_q_w;
            wire unused_ex_a216_w = ^(ex_a216_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a216 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a2_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_a2_b_w[23:16]}),
                .select_i(ex_a2_select_w[3]),
                .data_o(ex_a216_q_w)
            );
            assign ex_a2_w[23:16] = ex_a216_q_w[7:0];
            wire [7:0] ex_a224_q_w;
            wire unused_ex_a224_w = ^(ex_a224_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a224 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a2_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_a2_b_w[31:24]}),
                .select_i(ex_a2_select_w[3]),
                .data_o(ex_a224_q_w)
            );
            assign ex_a2_w[31:24] = ex_a224_q_w[7:0];
            wire unused_ex_a2_select_w = ^ex_a2_select_w;
            assign ex_a2_select_w[0] = 1'b0;
            wire [31:0] ex_a3_w;
            wire [31:0] ex_a3_a_w = 32'd0;
            wire [31:0] ex_a3_b_w = {ex_src1_r[29:0],2'd0};
            wire [3:0] ex_a3_select_w;
            assign ex_a3_select_w[1] = ex_control_r[9];
            wire [7:0] ex_a3_copy1_q_w;
            wire unused_ex_a3_copy1_w = ^(ex_a3_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a3_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_a3_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_a3_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_a3_copy1_q_w)
            );
            assign ex_a3_select_w[2 +: 2] = ex_a3_copy1_q_w[1:0];
            wire [7:0] ex_a30_q_w;
            wire unused_ex_a30_w = ^(ex_a30_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a30 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a3_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_a3_b_w[7:0]}),
                .select_i(ex_a3_select_w[2]),
                .data_o(ex_a30_q_w)
            );
            assign ex_a3_w[7:0] = ex_a30_q_w[7:0];
            wire [7:0] ex_a38_q_w;
            wire unused_ex_a38_w = ^(ex_a38_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a38 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a3_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_a3_b_w[15:8]}),
                .select_i(ex_a3_select_w[2]),
                .data_o(ex_a38_q_w)
            );
            assign ex_a3_w[15:8] = ex_a38_q_w[7:0];
            wire [7:0] ex_a316_q_w;
            wire unused_ex_a316_w = ^(ex_a316_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a316 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a3_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_a3_b_w[23:16]}),
                .select_i(ex_a3_select_w[3]),
                .data_o(ex_a316_q_w)
            );
            assign ex_a3_w[23:16] = ex_a316_q_w[7:0];
            wire [7:0] ex_a324_q_w;
            wire unused_ex_a324_w = ^(ex_a324_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a324 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a3_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_a3_b_w[31:24]}),
                .select_i(ex_a3_select_w[3]),
                .data_o(ex_a324_q_w)
            );
            assign ex_a3_w[31:24] = ex_a324_q_w[7:0];
            wire unused_ex_a3_select_w = ^ex_a3_select_w;
            assign ex_a3_select_w[0] = 1'b0;
            wire [31:0] ex_a4_w;
            wire [31:0] ex_a4_a_w = 32'd0;
            wire [31:0] ex_a4_b_w = {ex_src1_r[28:0],3'd0};
            wire [3:0] ex_a4_select_w;
            assign ex_a4_select_w[1] = ex_control_r[10];
            wire [7:0] ex_a4_copy1_q_w;
            wire unused_ex_a4_copy1_w = ^(ex_a4_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a4_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{ex_a4_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{ex_a4_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(ex_a4_copy1_q_w)
            );
            assign ex_a4_select_w[2 +: 2] = ex_a4_copy1_q_w[1:0];
            wire [7:0] ex_a40_q_w;
            wire unused_ex_a40_w = ^(ex_a40_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a40 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a4_a_w[7:0]}),
                .data1_i({{0{1'b0}}, ex_a4_b_w[7:0]}),
                .select_i(ex_a4_select_w[2]),
                .data_o(ex_a40_q_w)
            );
            assign ex_a4_w[7:0] = ex_a40_q_w[7:0];
            wire [7:0] ex_a48_q_w;
            wire unused_ex_a48_w = ^(ex_a48_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a48 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a4_a_w[15:8]}),
                .data1_i({{0{1'b0}}, ex_a4_b_w[15:8]}),
                .select_i(ex_a4_select_w[2]),
                .data_o(ex_a48_q_w)
            );
            assign ex_a4_w[15:8] = ex_a48_q_w[7:0];
            wire [7:0] ex_a416_q_w;
            wire unused_ex_a416_w = ^(ex_a416_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a416 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a4_a_w[23:16]}),
                .data1_i({{0{1'b0}}, ex_a4_b_w[23:16]}),
                .select_i(ex_a4_select_w[3]),
                .data_o(ex_a416_q_w)
            );
            assign ex_a4_w[23:16] = ex_a416_q_w[7:0];
            wire [7:0] ex_a424_q_w;
            wire unused_ex_a424_w = ^(ex_a424_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_ex_a424 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, ex_a4_a_w[31:24]}),
                .data1_i({{0{1'b0}}, ex_a4_b_w[31:24]}),
                .select_i(ex_a4_select_w[3]),
                .data_o(ex_a424_q_w)
            );
            assign ex_a4_w[31:24] = ex_a424_q_w[7:0];
            wire unused_ex_a4_select_w = ^ex_a4_select_w;
            assign ex_a4_select_w[0] = 1'b0;
            genvar ex_a_bit;
            for (ex_a_bit=0;ex_a_bit<32;ex_a_bit=ex_a_bit+1) begin : g_ex_a_or
                wire [5:0] ex_a_or_flags_w = {1'b0,(ex_a0_w[ex_a_bit]),(ex_a1_w[ex_a_bit]),(
                    ex_a2_w[ex_a_bit]),(ex_a3_w[ex_a_bit]),(ex_a4_w[ex_a_bit])} + {1'b0,{5{1'b1}}};
                wire unused_ex_a_or_w = ^ex_a_or_flags_w[4:0];
                assign ex_a_w[ex_a_bit] = ex_a_or_flags_w[5];
            end

            wire ex_subtract_w = ex_control_r[12];
            wire [32:0] ex_sum_w = {1'b0, ex_a_w} +
                {1'b0, ex_b_w ^ {32{ex_subtract_w}}} + {32'd0, ex_subtract_w};
            wire ex_less_signed_w = ex_src1_r[31] == ex_b_w[31] ?
                ex_sum_w[31] : ex_src1_r[31];
            wire ex_less_unsigned_w = !ex_sum_w[32];
            wire ex_left_w = ex_control_r[13];
            wire ex_arithmetic_w = ex_control_r[14];
            wire [31:0] ex_shift_input_w;
            wire [31:0] ex_shift_result_w;
            wire signed [32:0] ex_shift_extended_w =
                {ex_arithmetic_w && ex_src1_r[31], ex_shift_input_w};
            wire signed [32:0] ex_right_w = ex_shift_extended_w >>> ex_b_w[4:0];
            wire unused_shift_sign_w = ex_right_w[32];
            genvar bit_index;
            for (bit_index=0; bit_index<32; bit_index=bit_index+1) begin : g_reverse
                assign ex_shift_input_w[bit_index] = ex_left_w ?
                    ex_src1_r[31-bit_index] : ex_src1_r[bit_index];
                assign ex_shift_result_w[bit_index] = ex_left_w ?
                    ex_right_w[31-bit_index] : ex_right_w[bit_index];
            end
            wire [31:0] ex_result_w =
                ({32{ex_control_r[0]}} & ex_sum_w[31:0]) |
                ({32{ex_control_r[1]}} & ex_shift_result_w) |
                ({32{ex_control_r[2]}} & (ex_src1_r ^ ex_b_w)) |
                ({32{ex_control_r[3]}} & (ex_src1_r | ex_b_w)) |
                ({32{ex_control_r[4]}} & (ex_src1_r & ex_b_w)) |
                {31'd0, ex_control_r[5] &&
                    (ex_control_r[15] ? ex_less_unsigned_w : ex_less_signed_w)};
            assign ex1_compare_o = {ex_less_unsigned_w,
                ex_less_signed_w, !(|(ex_src1_r ^ ex_src2_r))};
            assign ex1_addr_o = ex_sum_w[31:0];
            reg mem_valid_r;
            reg [T-1:0] mem_tag_r;
            reg [2:0] mem_class_r;
            reg [3:0] mem_result_select_r;
            wire mem_memory_r = mem_result_select_r[2];
            reg mem_load_r;
            reg mem_early_r;
            reg mem_late_r;
            reg mem_exception_r;
            reg [3:0] mem_cause_r;
            reg [31:0] mem_result_r;
            wire mem_cancel_w = cancel_valid_i &&
                (mem_tag_r-age_head_i) >= cancel_age_w;
            wire [B-1:0] mem_data_w [1:2];
            wire [1:0] mem_ready_w;
            wire mem_hold_r;
            wire mem_wait_w = mem_valid_r &&
                mem_late_r && !(&mem_ready_w);
            assign mem_block_w[1] = mem_wait_w;
            wire mem_consume_w = mem_valid_r && !mem_wait_w && !mem_cancel_w;
            wire ex_branch_w = ex_class_w == 3'd1 || ex_class_w == 3'd2;
            wire ex_target_select_w = ex_branch_w && (ex_late_w || ex_branch_exception_i);
            wire [31:0] ex_payload_w =
                ({32{ex_exception_w}} & ex_tval_w) |
                ({32{!ex_exception_w && ex_target_select_w}} & ex_branch_target_i) |
                ({32{!ex_exception_w && ex_branch_w && !ex_target_select_w}} & ex_branch_link_i) |
                ({32{!ex_exception_w && !ex_branch_w}} & ex_result_w);
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    mem_valid_r <= 1'b0;
                else if (ex1_fire_o)
                    mem_valid_r <= 1'b1;
                else if (mem_consume_w || mem_cancel_w)
                    mem_valid_r <= 1'b0;
            end
            always @(posedge clk_i) begin
                if (ex1_fire_o) begin
                    mem_tag_r <= ex_tag_r;
                    mem_class_r <= ex_class_w;
                    mem_result_select_r <= ex_late_w && !ex_branch_w ?
                        4'b0001 : 4'b1000;
                    mem_load_r <= ex_load_w;
                    mem_early_r <= ex_early_w;
                    mem_late_r <= (ISSUE_WIDTH == 2) && ex_late_w;
                    mem_exception_r <= ex_exception_w ||
                        (ex_branch_w && !ex_late_w && ex_branch_exception_i);
                    mem_cause_r <= ex_exception_w ? ex_cause_w : 4'd0;
                    mem_result_r <= ex_payload_w;
                end
            end
            wire [31:0] late_result_w;
            if (ISSUE_WIDTH == 2) begin : g_late
                reg hold_r;
                // One copy drives four bits of each local late operand mux.
                localparam MEM_HOLD_COPIES = 2*B/4;
                wire [MEM_HOLD_COPIES-1:0] mem_hold_copy_w;
                genvar mem_hold_part;
                for (mem_hold_part = 0; mem_hold_part < MEM_HOLD_COPIES;
                    mem_hold_part = mem_hold_part+1) begin : g_hold_copy
                    localparam GROUP = (mem_hold_part/8)*8;
                    wire next_hold_w = ex1_fire_o || mem_consume_w || mem_cancel_w ?
                        1'b0 : mem_wait_w ? 1'b1 : mem_hold_copy_w[GROUP];
                    if (1) begin : g_positive
                        (* keep = "true", syn_preserve = 1, syn_keep = 1 *) reg copy_r;
                        (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                            if (!rst_n_i) copy_r <= 1'b0;
                            else copy_r <= next_hold_w;
                        end
                        assign mem_hold_copy_w[mem_hold_part] = copy_r;
                    end
                end

                assign mem_hold_r = hold_r;
                reg [4:0] result_select_r;
                reg [3:0] shift_select_r;
                reg subtract_r;
                reg unsigned_r;
                wire [31:0] operand1_w;
                wire [31:0] operand2_w;
                wire [B-1:0] full1_w = mem_data_w[1];
                wire [B-1:0] full2_w = mem_data_w[2];
                wire unused_integer_upper_w = ^{full1_w,full2_w};
                assign operand1_w = full1_w[31:0];
                assign operand2_w = full2_w[31:0];
                wire [31:0] a_w =
                    ({32{shift_select_r[0]}} & operand1_w) |
                    ({32{shift_select_r[1]}} & {operand1_w[30:0],1'b0}) |
                    ({32{shift_select_r[2]}} & {operand1_w[29:0],2'b0}) |
                    ({32{shift_select_r[3]}} & {operand1_w[28:0],3'b0});
                wire [32:0] sum_w = {1'b0, a_w} +
                    {1'b0, operand2_w ^ {32{subtract_r}}} + {32'd0, subtract_r};
                wire less_signed_w = a_w[31] == operand2_w[31] ? sum_w[31] : a_w[31];
                wire less_unsigned_w = !sum_w[32];
                wire [31:0] result_w =
                    ({32{result_select_r[0]}} & sum_w[31:0]) |
                    ({32{result_select_r[1]}} & (a_w ^ operand2_w)) |
                    ({32{result_select_r[2]}} & (a_w | operand2_w)) |
                    ({32{result_select_r[3]}} & (a_w & operand2_w)) |
                    {31'd0, result_select_r[4] &&
                        (unsigned_r ? less_unsigned_w : less_signed_w)};
                assign mem1_compare_o = {less_unsigned_w,
                    less_signed_w, !(|(operand1_w ^ operand2_w))};
                always @(posedge clk_i) begin
                    if (ex1_fire_o) begin
                        result_select_r <= {ex_control_r[5:2],ex_control_r[0]};
                        shift_select_r <= {ex_control_r[10:8],ex_control_r[6]};
                        subtract_r <= ex_subtract_w;
                        unsigned_r <= ex_control_r[15];
                    end
                end
                begin : g_operand1
                    reg [B-1:0] base_r;
                    reg base_ready_r;
                    reg [4:0] select_r;
                    reg [T-1:0] tag_r;
                    reg held_ready_r;
                    wire [5*B-1:0] term_w;
                    genvar part;
                    for (part = 0; part < B/4; part = part+1) begin : g_select_part
                        wire hold_w = mem_hold_copy_w[0*B/4+part];
                        assign term_w[4*part +: 4] =
                            {4{select_r[0] || hold_w}} & base_r[4*part +: 4];
                        assign term_w[1*B+4*part +: 4] =
                            {4{select_r[1] && !hold_w}} &
                            forward_data_w[1][4*part +: 4];
                        assign term_w[2*B+4*part +: 4] =
                            {4{select_r[2] && !hold_w}} &
                            forward_data_w[2][4*part +: 4];
                        assign term_w[3*B+4*part +: 4] =
                            {4{select_r[3] && !hold_w}} &
                            forward_data_w[3][4*part +: 4];
                        assign term_w[4*B+4*part +: 4] =
                            {4{select_r[4] && !hold_w}} &
                            forward_data_w[4][4*part +: 4];
                    end
                    wire [B-1:0] selected_w = term_w[0 +: B] |
                        term_w[B +: B] | term_w[2*B +: B] |
                        term_w[3*B +: B] | term_w[4*B +: B];
                    wire selected_ready_w = (select_r[0] && base_ready_r) ||
                        |(select_r[4:1] & forward_valid_w[4:1]);
                    wire async_hit_w = async_forward_valid_i && async_forward_tag_i == tag_r;
                    wire memwb_hit_w = memwb_valid_w[0] && memwb_tag_w[0] == tag_r;
                    wire capture_w = async_hit_w || memwb_hit_w;
                    assign mem_data_w[1] = selected_w;
                    assign mem_ready_w[0] = mem_hold_r ? held_ready_r : selected_ready_w;
                    always @(posedge clk_i or negedge rst_n_i) begin
                        if (!rst_n_i)
                            held_ready_r <= 1'b0;
                        else if (mem_wait_w && !mem_hold_r)
                            held_ready_r <= selected_ready_w || capture_w;
                        else if (mem_hold_r && !held_ready_r && capture_w)
                            held_ready_r <= 1'b1;
                    end
                    wire immediate_w = ex_control_r[16] && 1 == 2;
                    wire lock_w = mem_wait_w && !mem_hold_r;
                    wire take_selected_w = !ex1_fire_o && lock_w &&
                        (selected_ready_w || !capture_w);
                    wire ex_capture_w = !ex_operand_ready_w[0] &&
                        (ex_async_hit_w[0] || ex_memwb_hit_w[0]);
                    wire ex_async_w = ex_async_hit_w[0];
                    wire [2:0] write_source_w = ex1_fire_o ?
                        (immediate_w ? 3'd1 : !ex_capture_w ? 3'd0 : ex_async_w ? 3'd3 : 3'd4) :
                        take_selected_w ? 3'd2 : async_hit_w ? 3'd3 : 3'd4;
                    reg [B-1:0] next_base_w;
                    always @(*) begin
                        next_base_w = mem_base_w[1];
                        case (write_source_w)
                            3'd0: next_base_w = mem_base_w[1];
                            3'd1: next_base_w = {{(B-32){1'b0}}, ex_imm_r};
                            3'd2: next_base_w = selected_w;
                            3'd3: next_base_w = async_forward_data_i;
                            default: next_base_w = memwb_data_w[0];
                        endcase
                    end
                    always @(posedge clk_i) begin
                        if (ex1_fire_o || lock_w || (mem_hold_r && !held_ready_r && capture_w))
                            base_r <= next_base_w;
                        if (ex1_fire_o) begin
                            base_ready_r <= mem_base_ready_w[0];
                            select_r <= mem_select_w[1];
                            tag_r <= execute1_source1_tag_i;
                        end
                    end
                end
                begin : g_operand2
                    reg [B-1:0] base_r;
                    reg base_ready_r;
                    reg [4:0] select_r;
                    reg [T-1:0] tag_r;
                    reg held_ready_r;
                    wire [5*B-1:0] term_w;
                    genvar part;
                    for (part = 0; part < B/4; part = part+1) begin : g_select_part
                        wire hold_w = mem_hold_copy_w[1*B/4+part];
                        assign term_w[4*part +: 4] =
                            {4{select_r[0] || hold_w}} & base_r[4*part +: 4];
                        assign term_w[1*B+4*part +: 4] =
                            {4{select_r[1] && !hold_w}} &
                            forward_data_w[1][4*part +: 4];
                        assign term_w[2*B+4*part +: 4] =
                            {4{select_r[2] && !hold_w}} &
                            forward_data_w[2][4*part +: 4];
                        assign term_w[3*B+4*part +: 4] =
                            {4{select_r[3] && !hold_w}} &
                            forward_data_w[3][4*part +: 4];
                        assign term_w[4*B+4*part +: 4] =
                            {4{select_r[4] && !hold_w}} &
                            forward_data_w[4][4*part +: 4];
                    end
                    wire [B-1:0] selected_w = term_w[0 +: B] |
                        term_w[B +: B] | term_w[2*B +: B] |
                        term_w[3*B +: B] | term_w[4*B +: B];
                    wire selected_ready_w = (select_r[0] && base_ready_r) ||
                        |(select_r[4:1] & forward_valid_w[4:1]);
                    wire async_hit_w = async_forward_valid_i && async_forward_tag_i == tag_r;
                    wire memwb_hit_w = memwb_valid_w[0] && memwb_tag_w[0] == tag_r;
                    wire capture_w = async_hit_w || memwb_hit_w;
                    assign mem_data_w[2] = selected_w;
                    assign mem_ready_w[1] = mem_hold_r ? held_ready_r : selected_ready_w;
                    always @(posedge clk_i or negedge rst_n_i) begin
                        if (!rst_n_i)
                            held_ready_r <= 1'b0;
                        else if (mem_wait_w && !mem_hold_r)
                            held_ready_r <= selected_ready_w || capture_w;
                        else if (mem_hold_r && !held_ready_r && capture_w)
                            held_ready_r <= 1'b1;
                    end
                    wire immediate_w = ex_control_r[16] && 2 == 2;
                    wire lock_w = mem_wait_w && !mem_hold_r;
                    wire take_selected_w = !ex1_fire_o && lock_w &&
                        (selected_ready_w || !capture_w);
                    wire ex_capture_w = !ex_operand_ready_w[1] &&
                        (ex_async_hit_w[1] || ex_memwb_hit_w[1]);
                    wire ex_async_w = ex_async_hit_w[1];
                    wire [2:0] write_source_w = ex1_fire_o ?
                        (immediate_w ? 3'd1 : !ex_capture_w ? 3'd0 : ex_async_w ? 3'd3 : 3'd4) :
                        take_selected_w ? 3'd2 : async_hit_w ? 3'd3 : 3'd4;
                    reg [B-1:0] next_base_w;
                    always @(*) begin
                        next_base_w = mem_base_w[2];
                        case (write_source_w)
                            3'd0: next_base_w = mem_base_w[2];
                            3'd1: next_base_w = {{(B-32){1'b0}}, ex_imm_r};
                            3'd2: next_base_w = selected_w;
                            3'd3: next_base_w = async_forward_data_i;
                            default: next_base_w = memwb_data_w[0];
                        endcase
                    end
                    always @(posedge clk_i) begin
                        if (ex1_fire_o || lock_w || (mem_hold_r && !held_ready_r && capture_w))
                            base_r <= next_base_w;
                        if (ex1_fire_o) begin
                            base_ready_r <= mem_base_ready_w[1];
                            select_r <= mem_select_w[2];
                            tag_r <= execute1_source2_tag_i;
                        end
                    end
                end
                (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        hold_r <= 1'b0;
                    else if (ex1_fire_o || mem_consume_w || mem_cancel_w)
                        hold_r <= 1'b0;
                    else if (mem_wait_w)
                        hold_r <= 1'b1;
                end
                assign mem1_src1_o = operand1_w;
                assign mem1_src2_o = operand2_w;
                assign late_result_w = result_w;
            end else begin : g_no_late
                wire unused_late_w = ^{mem_select_w[1], mem_select_w[2],
                    mem_base_w[1], mem_base_w[2], mem_base_ready_w,
                    mem_data_w[1], mem_data_w[2], mem_hold_r};
                assign mem_ready_w = 2'b11;
                assign mem_data_w[1] = {B{1'b0}};
                assign mem_data_w[2] = {B{1'b0}};
                assign mem_hold_r = 1'b0;
                assign mem1_compare_o = 3'd0;
                assign mem1_src1_o = 32'd0;
                assign mem1_src2_o = 32'd0;
                assign late_result_w = 32'd0;
            end
            wire branch_w = mem_class_r == 1 || mem_class_r == 2;
            wire csr_w = mem_result_select_r[1];
            wire ordinary_w = mem_class_r == 0 || branch_w || mem_exception_r;
            wire [1:0] result_context_w;
            assign result_context_w[0] = mem_consume_w &&
                (ordinary_w || (mem_memory_r && lsu_mem_context_i[0]) ||
                (csr_w && csr_complete_valid_i));
            assign result_context_w[1] = mem_consume_w && mem_memory_r &&
                lsu_mem_context_i[1];
            wire result_valid_w = result_context_w[0] ||
                (result_context_w[1] && |memory_match_i);
            wire branch_exception_w = branch_w && mem_late_r && mem_branch_exception_i;
            wire result_exception_w = mem_exception_r || branch_exception_w ||
                (mem_memory_r && lsu_mem_exception_i) ||
                (csr_w && csr_complete_exception_i);
            wire [3:0] result_cause_w = mem_memory_r ? lsu_mem_cause_i :
                csr_w ? csr_complete_cause_i : mem_cause_r;
            wire [31:0] result_tval_w = mem_memory_r ? lsu_mem_tval_i :
                csr_w ? csr_complete_tval_i : mem_result_r;
            wire [B-1:0] result_data_w =
                ({B{mem_result_select_r[1]}} & csr_complete_data_i) |
                ({B{mem_result_select_r[0]}} & {{(B-32){1'b0}},late_result_w}) |
                ({B{mem_result_select_r[3]}} & {{(B-32){1'b0}},mem_result_r});
            reg wb_valid_r;
            reg [T-1:0] wb_tag_r;
            reg [B-1:0] wb_data_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    wb_valid_r <= 1'b0;
                else
                    wb_valid_r <= result_valid_w;
            end
            always @(posedge clk_i) begin
                if (mem_consume_w) begin
                    wb_tag_r <= mem_tag_r;
                    wb_data_r <= result_data_w;
                end
            end
            assign memwb_valid_w[1] = wb_valid_r;
            assign memwb_tag_w[1] = wb_tag_r;
            assign memwb_data_w[1] = wb_data_r;
            assign exmem_valid_w[1] = mem_valid_r && !mem_late_r &&
                (mem_class_r == 0 || branch_w ||
                (mem_memory_r && mem_load_r && mem_early_r &&
                early_resp_valid_i && early_resp_hit_i));
            assign exmem_data_w[1] = mem_memory_r ?
                {{(B-32){1'b0}}, early_resp_data_i} : {{(B-32){1'b0}}, mem_result_r};
            assign mem1_valid_o = mem_valid_r;
            assign mem1_tag_o = mem_tag_r;
            assign mem1_class_o = mem_class_r;
            assign mem1_load_o = mem_load_r;
            assign mem1_memory_o = mem_memory_r;
            assign mem1_late_o = mem_late_r;
            assign mem1_branch_ready_o = mem_consume_w && branch_w && mem_late_r;
            assign mem1_branch_target_o = mem_result_r;
            assign pipeline1_complete_valid_o = result_valid_w;
            assign pipeline1_complete_context_o = result_context_w;
            assign pipeline1_complete_tag_o = mem_tag_r;
            assign pipeline1_complete_data_o = result_data_w;
            assign pipeline1_complete_exception_o = result_exception_w;
            assign pipeline1_complete_cause_o = result_cause_w;
            assign pipeline1_complete_tval_o = result_tval_w;
        end else begin : g_no_pipe1
            assign ex1_pc_o = 32'd0;
            assign ex_block_w[1] = 1'b0;
            assign mem_block_w[1] = 1'b0;
            assign exmem_valid_w[1] = 1'b0;
            assign exmem_data_w[1] = {B{1'b0}};
            assign memwb_valid_w[1] = 1'b0;
            assign memwb_tag_w[1] = {T{1'b0}};
            assign memwb_data_w[1] = {B{1'b0}};
            assign ex1_fire_o = 1'b0;
            assign ex1_src1_o = {B{1'b0}};
            assign ex1_src2_o = {B{1'b0}};
            assign ex1_addr_o = {32{1'b0}};
            assign ex1_compare_o = 3'd0;
            assign mem1_compare_o = 3'd0;
            assign mem1_valid_o = 1'b0;
            assign mem1_tag_o = {T{1'b0}};
            assign mem1_class_o = {3{1'b0}};
            assign mem1_load_o = 1'b0;
            assign mem1_memory_o = 1'b0;
            assign mem1_late_o = 1'b0;
            assign mem1_branch_ready_o = 1'b0;
            assign mem1_src1_o = {32{1'b0}};
            assign mem1_src2_o = {32{1'b0}};
            assign mem1_branch_target_o = {32{1'b0}};
            assign pipeline1_complete_valid_o = 1'b0;
            assign pipeline1_complete_context_o = 2'b00;
            assign pipeline1_complete_tag_o = {T{1'b0}};
            assign pipeline1_complete_data_o = {B{1'b0}};
            assign pipeline1_complete_exception_o = 1'b0;
            assign pipeline1_complete_cause_o = {4{1'b0}};
            assign pipeline1_complete_tval_o = {32{1'b0}};
        end
    endgenerate
    assign exmem1_forward_valid_o = exmem_valid_w[1];
    assign exmem1_forward_data_o = exmem_data_w[1];
    assign memwb1_forward_valid_o = memwb_valid_w[1];
    assign memwb1_forward_tag_o = memwb_tag_w[1];
    assign memwb1_forward_data_o = memwb_data_w[1];
    wire unused_configuration_w = ^{id0_slot_i,id1_slot_i,
        rst_n_i, age_head_i, cancel_valid_i,
        cancel_tag_i, early_resp_valid_i, early_resp_hit_i,
        early_resp_data_i, mul_forward_valid_i, mul_forward_data_i,
        async_forward_valid_i, async_forward_tag_i, async_forward_data_i,
        ex_branch_target_i, ex_branch_link_i, ex_branch_exception_i,
        mem_branch_exception_i, lsu_mem_context_i, memory_match_i,
        lsu_mem_load0_i, lsu_mem_load1_i, lsu_mem_store_data_i,
        lsu_mem_store_i, lsu_mem_load_i, lsu_mem_select_i,
        lsu_mem_exception_i, lsu_mem_cause_i, lsu_mem_tval_i,
        csr_complete_valid_i, csr_complete_data_i, csr_complete_exception_i,
        csr_complete_cause_i, csr_complete_tval_i, execute0_valid_i,
        execute0_tag_i, id0_valid_i, id0_pc_i, execute0_control_i,
        execute0_class_i, execute0_imm_i, execute0_late_i,
        execute0_load_i, execute0_store_i, execute0_early_i,
        execute0_exception_i, execute0_cause_i, execute0_tval_i,
        id0_source1_data_i, execute0_source1_tag_i, execute0_source1_select_i,
        execute0_source1_mem_select_i, id0_source2_data_i, execute0_source2_tag_i,
        execute0_source2_select_i, execute0_source2_mem_select_i, execute1_valid_i,
        execute1_tag_i, id1_valid_i, id1_pc_i, execute1_control_i,
        execute1_class_i, execute1_imm_i, execute1_late_i,

        execute1_exception_i, execute1_cause_i, execute1_tval_i,
        id1_source1_data_i, execute1_source1_tag_i, execute1_source1_select_i,
        execute1_source1_mem_select_i, id1_source2_data_i, execute1_source2_tag_i,
        execute1_source2_select_i, execute1_source2_mem_select_i, id0_source3_data_i,
        execute0_source3_tag_i, execute0_source3_select_i};
endmodule
