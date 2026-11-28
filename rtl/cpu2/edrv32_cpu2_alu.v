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
    input wire lsu_mem_valid_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_mem_data_i,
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
    input wire [31:0] id0_pc_i,
    output wire [31:0] ex0_pc_o,
    input wire [32-1:0] execute0_instr_i,
    input wire [3-1:0] execute0_class_i,
    input wire [32-1:0] execute0_imm_i,
    input wire execute0_late_i,
    input wire execute0_load_i,
    input wire execute0_store_i,
    input wire execute0_early_i,
    input wire execute0_exception_i,
    input wire [4-1:0] execute0_cause_i,
    input wire [32-1:0] execute0_tval_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source1_data_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute0_source1_tag_i,
    input wire [6-1:0] execute0_source1_select_i,
    input wire [5-1:0] execute0_source1_mem_select_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id0_source2_data_i,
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
    output wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] pipeline0_complete_tag_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] pipeline0_complete_data_o,
    output wire pipeline0_complete_exception_o,
    output wire [4-1:0] pipeline0_complete_cause_o,
    output wire [32-1:0] pipeline0_complete_tval_o,
    input wire execute1_valid_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute1_tag_i,
    input wire id1_valid_i,
    input wire [31:0] id1_pc_i,
    output wire [31:0] ex1_pc_o,
    input wire [32-1:0] execute1_instr_i,
    input wire [3-1:0] execute1_class_i,
    input wire [32-1:0] execute1_imm_i,
    input wire execute1_late_i,
    input wire execute1_load_i,
    input wire execute1_store_i,
    input wire execute1_early_i,
    input wire execute1_exception_i,
    input wire [4-1:0] execute1_cause_i,
    input wire [32-1:0] execute1_tval_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id1_source1_data_i,
    input wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] execute1_source1_tag_i,
    input wire [6-1:0] execute1_source1_select_i,
    input wire [5-1:0] execute1_source1_mem_select_i,
    input wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] id1_source2_data_i,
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
            wire [32-1:0] ex_instr_r = execute0_instr_i;
            wire unused_ex_instruction_w = ^{ex_instr_r[24:15], ex_instr_r[11:7],
                ex_operand_ready_w,ex_async_hit_w,ex_memwb_hit_w};
            wire [3-1:0] ex_class_w = execute0_class_i;
            wire [32-1:0] ex_imm_r = execute0_imm_i;
            wire ex_late_w = execute0_late_i;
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
            wire [2:0] ex_operation_w = ex_memory_w ? 3'd0 : ex_instr_r[14:12];
            reg ex_hold_r;
            wire [2:0] ex_ready_w;
            wire [B-1:0] ex_data_w [1:3];
            wire [4:0] mem_select_w [1:2];
            wire [B-1:0] mem_base_w [1:2];
            wire [1:0] mem_base_ready_w;
            if (1) begin : g_operand1
                wire [5:0] select_w = execute0_source1_select_i;
                wire [T-1:0] tag_w = execute0_source1_tag_i;
                reg [B-1:0] held_data_r;
                wire [B-1:0] term_w [0:5];
                assign term_w[0] = {B{select_w[0] || ex_hold_r}} & held_data_r;
                assign term_w[1] = {B{select_w[1] && !ex_hold_r}} & forward_data_w[1];
                assign term_w[2] = {B{select_w[2] && !ex_hold_r}} & forward_data_w[2];
                assign term_w[3] = {B{select_w[3] && !ex_hold_r}} & forward_data_w[3];
                assign term_w[4] = {B{select_w[4] && !ex_hold_r}} & forward_data_w[4];
                assign term_w[5] = {B{select_w[5] && !ex_hold_r}} & forward_data_w[5];
                wire [B-1:0] selected_w = term_w[0] | term_w[1] | term_w[2] |
                    term_w[3] | term_w[4] | term_w[5];
                wire selected_ready_w = |(select_w & forward_valid_w);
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
                assign ex_ready_w[0] = ex_hold_r ? held_ready_r : selected_ready_w;
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        held_ready_r <= 1'b0;
                    else if (ex_valid_w && !ex_hold_r && pipeline_stall_o)
                        held_ready_r <= (!future_w && selected_ready_w) || capture_w;
                    else if (ex_hold_r && !held_ready_r && capture_w)
                        held_ready_r <= 1'b1;
                end
                wire lock_w = ex_valid_w && !ex_hold_r && pipeline_stall_o;
                wire selected_have_w = !future_w && selected_ready_w;
                wire take_selected_w = lock_w && (selected_have_w || !capture_w);
                wire [1:0] write_source_w = id0_valid_i ? 2'd0 :
                    take_selected_w ? 2'd1 : async_hit_w ? 2'd2 : 2'd3;
                reg [B-1:0] next_operand_w;
                always @(*) begin
                    next_operand_w = id0_source1_data_i;
                    case (write_source_w)
                        2'd0: next_operand_w = id0_source1_data_i;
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
                wire [5:0] select_w = execute0_source2_select_i;
                wire [T-1:0] tag_w = execute0_source2_tag_i;
                reg [B-1:0] held_data_r;
                wire [B-1:0] term_w [0:5];
                assign term_w[0] = {B{select_w[0] || ex_hold_r}} & held_data_r;
                assign term_w[1] = {B{select_w[1] && !ex_hold_r}} & forward_data_w[1];
                assign term_w[2] = {B{select_w[2] && !ex_hold_r}} & forward_data_w[2];
                assign term_w[3] = {B{select_w[3] && !ex_hold_r}} & forward_data_w[3];
                assign term_w[4] = {B{select_w[4] && !ex_hold_r}} & forward_data_w[4];
                assign term_w[5] = {B{select_w[5] && !ex_hold_r}} & forward_data_w[5];
                wire [B-1:0] selected_w = term_w[0] | term_w[1] | term_w[2] |
                    term_w[3] | term_w[4] | term_w[5];
                wire selected_ready_w = |(select_w & forward_valid_w);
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
                assign ex_ready_w[1] = ex_hold_r ? held_ready_r : selected_ready_w;
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        held_ready_r <= 1'b0;
                    else if (ex_valid_w && !ex_hold_r && pipeline_stall_o)
                        held_ready_r <= (!future_w && selected_ready_w) || capture_w;
                    else if (ex_hold_r && !held_ready_r && capture_w)
                        held_ready_r <= 1'b1;
                end
                wire lock_w = ex_valid_w && !ex_hold_r && pipeline_stall_o;
                wire selected_have_w = !future_w && selected_ready_w;
                wire take_selected_w = lock_w && (selected_have_w || !capture_w);
                wire [1:0] write_source_w = id0_valid_i ? 2'd0 :
                    take_selected_w ? 2'd1 : async_hit_w ? 2'd2 : 2'd3;
                reg [B-1:0] next_operand_w;
                always @(*) begin
                    next_operand_w = id0_source2_data_i;
                    case (write_source_w)
                        2'd0: next_operand_w = id0_source2_data_i;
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
                wire [B-1:0] term_w [0:5];
                assign term_w[0] = {B{select_w[0] || ex_hold_r}} & held_data_r;
                assign term_w[1] = {B{select_w[1] && !ex_hold_r}} & forward_data_w[1];
                assign term_w[2] = {B{select_w[2] && !ex_hold_r}} & forward_data_w[2];
                assign term_w[3] = {B{select_w[3] && !ex_hold_r}} & forward_data_w[3];
                assign term_w[4] = {B{select_w[4] && !ex_hold_r}} & forward_data_w[4];
                assign term_w[5] = {B{select_w[5] && !ex_hold_r}} & forward_data_w[5];
                wire [B-1:0] selected_w = term_w[0] | term_w[1] | term_w[2] |
                    term_w[3] | term_w[4] | term_w[5];
                wire selected_ready_w = |(select_w & forward_valid_w);
                reg held_ready_r;
                wire async_hit_w = async_forward_valid_i && async_forward_tag_i == tag_w;
                wire memwb_hit_w = memwb_valid_w[0] && memwb_tag_w[0] == tag_w;
                wire capture_w = async_hit_w || memwb_hit_w;
                wire future_w = 1'b0;
                wire ready_w = ex_hold_r ? held_ready_r : selected_ready_w;
                assign ex_data_w[3] = selected_w;
                assign ex_ready_w[2] = ready_w;
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        held_ready_r <= 1'b0;
                    else if (ex_valid_w && !ex_hold_r && pipeline_stall_o)
                        held_ready_r <= (!future_w && selected_ready_w) || capture_w;
                    else if (ex_hold_r && !held_ready_r && capture_w)
                        held_ready_r <= 1'b1;
                end
                wire lock_w = ex_valid_w && !ex_hold_r && pipeline_stall_o;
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
            assign ex0_fire_o = ex_valid_w && !ex_cancel_w && !pipeline_stall_o;
            wire [B-1:0] ex_src1_full_w = ex_data_w[1];
            wire [B-1:0] ex_src2_full_w = ex_data_w[2];
            assign ex0_src1_o = ex_src1_full_w;
            assign ex0_src2_o = ex_src2_full_w;
            wire [31:0] ex_src1_r = ex_src1_full_w[31:0];
            wire [31:0] ex_src2_r = ex_src2_full_w[31:0];
            assign ex0_src3_o = ex_data_w[3];
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    ex_hold_r <= 1'b0;
                else if (ex_cancel_w || ex0_fire_o)
                    ex_hold_r <= 1'b0;
                else if (ex_valid_w && pipeline_stall_o)
                    ex_hold_r <= 1'b1;
            end
            wire [31:0] ex_b_w = (ex_memory_w || ex_instr_r[6:0] == 7'h13 ||
                ex_instr_r[6:0] == 7'h17 || ex_instr_r[6:0] == 7'h37) ?
                ex_imm_r : ex_src2_r;
            wire ex_zba_w = ex_instr_r[6:0] == 7'h33 && ex_instr_r[31:25] == 7'h10;
            wire ex_pc_class_w = ex_instr_r[6:0] == 7'h17;
            wire ex_upper_w = ex_instr_r[6:0] == 7'h37;
            wire [31:0] ex_a_w =
                ({32{!ex_zba_w && !ex_pc_class_w && !ex_upper_w}} & ex_src1_r) |
                ({32{ex_pc_class_w}} & ex_pc_r) |
                ({32{ex_zba_w && ex_instr_r[14:12] == 2}} & {ex_src1_r[30:0], 1'd0}) |
                ({32{ex_zba_w && ex_instr_r[14:12] == 4}} & {ex_src1_r[29:0], 2'd0}) |
                ({32{ex_zba_w && ex_instr_r[14:12] == 6}} & {ex_src1_r[28:0], 3'd0});
            wire ex_subtract_w = ex_instr_r[6:0] == 7'h63 || (!ex_memory_w && !ex_zba_w &&
                ex_instr_r[6:0] != 7'h17 && !ex_upper_w &&
                (ex_operation_w == 2 || ex_operation_w == 3 ||
                (ex_instr_r[6:0] == 7'h33 && ex_instr_r[30] && ex_operation_w == 0)));
            wire [32:0] ex_sum_w = {1'b0, ex_a_w} +
                {1'b0, ex_b_w ^ {32{ex_subtract_w}}} + {32'd0, ex_subtract_w};
            wire ex_less_signed_w = ex_src1_r[31] == ex_b_w[31] ?
                ex_sum_w[31] : ex_src1_r[31];
            wire ex_less_unsigned_w = !ex_sum_w[32];
            wire ex_left_w = ex_operation_w == 1;
            wire ex_arithmetic_w = !ex_left_w && ex_instr_r[30];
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
            wire [31:0] ex_logic_w =
                ({32{ex_operation_w == 4}} & (ex_src1_r ^ ex_b_w)) |
                ({32{ex_operation_w == 6}} & (ex_src1_r | ex_b_w)) |
                ({32{ex_operation_w == 7}} & (ex_src1_r & ex_b_w));
            wire ex_add_class_w = ex_memory_w || ex_zba_w || ex_operation_w == 0 ||
                ex_pc_class_w || ex_upper_w;
            wire ex_shift_class_w = !ex_add_class_w && !ex_memory_w && !ex_zba_w &&
                (ex_operation_w == 1 || ex_operation_w == 5);
            wire ex_compare_class_w = !ex_add_class_w && !ex_memory_w && !ex_zba_w &&
                (ex_operation_w == 2 || ex_operation_w == 3);
            wire [31:0] ex_result_w =
                ({32{ex_add_class_w}} & ex_sum_w[31:0]) |
                ({32{ex_shift_class_w}} & ex_shift_result_w) |
                ({32{!ex_add_class_w && !ex_shift_class_w && !ex_compare_class_w}} & ex_logic_w) |
                {31'd0, ex_compare_class_w &&
                    (ex_operation_w[0] ? ex_less_unsigned_w : ex_less_signed_w)};
            assign ex0_compare_o = {ex_less_unsigned_w,
                ex_less_signed_w, !(|(ex_src1_r ^ ex_src2_r))};
            assign ex0_addr_o = ex_result_w;
            reg mem_valid_r;
            reg [T-1:0] mem_tag_r;
            reg [2:0] mem_class_r;
            reg mem_memory_r;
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
                    mem_memory_r <= ex_memory_w;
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
                assign mem_hold_r = hold_r;
                reg [2:0] operation_r;
                reg subtract_r;
                reg [1:0] shift_r;
                wire zba_w = ex_instr_r[6:0] == 7'h33 && ex_instr_r[31:25] == 7'h10;
                wire [31:0] operand1_w;
                wire [31:0] operand2_w;
                wire [B-1:0] full1_w = mem_data_w[1];
                wire [B-1:0] full2_w = mem_data_w[2];
                wire unused_integer_upper_w = ^{full1_w,full2_w};
                assign operand1_w = full1_w[31:0];
                assign operand2_w = full2_w[31:0];
                wire [31:0] a_w = operand1_w << shift_r;
                wire [32:0] sum_w = {1'b0, a_w} +
                    {1'b0, operand2_w ^ {32{subtract_r}}} + {32'd0, subtract_r};
                wire less_signed_w = a_w[31] == operand2_w[31] ? sum_w[31] : a_w[31];
                wire less_unsigned_w = !sum_w[32];
                wire add_w = operation_r == 0;
                wire compare_w = operation_r == 2 || operation_r == 3;
                wire [31:0] logic_w =
                    ({32{operation_r == 4}} & (a_w ^ operand2_w)) |
                    ({32{operation_r == 6}} & (a_w | operand2_w)) |
                    ({32{operation_r == 7}} & (a_w & operand2_w));
                wire [31:0] result_w = ({32{add_w}} & sum_w[31:0]) |
                    ({32{!add_w && !compare_w}} & logic_w) |
                    {31'd0, compare_w && (operation_r[0] ? less_unsigned_w : less_signed_w)};
                assign mem0_compare_o = {less_unsigned_w,
                    less_signed_w, !(|(operand1_w ^ operand2_w))};
                always @(posedge clk_i) begin
                    if (ex0_fire_o) begin
                        operation_r <= zba_w ? 3'd0 : ex_instr_r[14:12];
                        subtract_r <= ex_subtract_w;
                        shift_r <= !zba_w ? 2'd0 : ex_instr_r[14:12] == 2 ? 2'd1 :
                            ex_instr_r[14:12] == 4 ? 2'd2 : 2'd3;
                    end
                end
                begin : g_operand1
                    reg [B-1:0] base_r;
                    reg base_ready_r;
                    reg [4:0] select_r;
                    reg [T-1:0] tag_r;
                    reg held_ready_r;
                    wire [B-1:0] term_w [0:4];
                    assign term_w[0] = {B{select_r[0] || mem_hold_r}} & base_r;
                    assign term_w[1] = {B{select_r[1] && !mem_hold_r}} & forward_data_w[1];
                    assign term_w[2] = {B{select_r[2] && !mem_hold_r}} & forward_data_w[2];
                    assign term_w[3] = {B{select_r[3] && !mem_hold_r}} & forward_data_w[3];
                    assign term_w[4] = {B{select_r[4] && !mem_hold_r}} & forward_data_w[4];
                    wire [B-1:0] selected_w = term_w[0] | term_w[1] | term_w[2] |
                        term_w[3] | term_w[4];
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
                    wire immediate_w = ex_instr_r[6:0] == 7'h13 && 1 == 2;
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
                    wire [B-1:0] term_w [0:4];
                    assign term_w[0] = {B{select_r[0] || mem_hold_r}} & base_r;
                    assign term_w[1] = {B{select_r[1] && !mem_hold_r}} & forward_data_w[1];
                    assign term_w[2] = {B{select_r[2] && !mem_hold_r}} & forward_data_w[2];
                    assign term_w[3] = {B{select_r[3] && !mem_hold_r}} & forward_data_w[3];
                    assign term_w[4] = {B{select_r[4] && !mem_hold_r}} & forward_data_w[4];
                    wire [B-1:0] selected_w = term_w[0] | term_w[1] | term_w[2] |
                        term_w[3] | term_w[4];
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
                    wire immediate_w = ex_instr_r[6:0] == 7'h13 && 2 == 2;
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
                always @(posedge clk_i or negedge rst_n_i) begin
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
            wire csr_w = mem_class_r == 7 && !mem_exception_r;
            wire ordinary_w = mem_class_r == 0 || branch_w || mem_exception_r;
            wire memory_complete_w = mem_memory_r && lsu_mem_valid_i;
            wire result_valid_w = mem_consume_w &&
                (ordinary_w || memory_complete_w || (csr_w && csr_complete_valid_i));
            wire branch_exception_w = branch_w && mem_late_r && mem_branch_exception_i;
            wire result_exception_w = mem_exception_r || branch_exception_w ||
                (memory_complete_w && lsu_mem_exception_i) ||
                (csr_w && csr_complete_exception_i);
            wire [3:0] result_cause_w = memory_complete_w ? lsu_mem_cause_i :
                csr_w ? csr_complete_cause_i : mem_cause_r;
            wire [31:0] result_tval_w = memory_complete_w ? lsu_mem_tval_i :
                csr_w ? csr_complete_tval_i : mem_result_r;
            wire [B-1:0] result_data_w = memory_complete_w ? lsu_mem_data_i :
                csr_w ? csr_complete_data_i :
                {{(B-32){1'b0}}, mem_late_r && !branch_w ? late_result_w : mem_result_r};
            reg wb_valid_r;
            reg [T-1:0] wb_tag_r;
            reg [B-1:0] wb_data_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    wb_valid_r <= 1'b0;
                else if (mem_consume_w)
                    wb_valid_r <= result_valid_w;
                else
                    wb_valid_r <= 1'b0;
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
            assign exmem_data_w[0] = mem_memory_r ?
                {{(B-32){mem_class_r == 6}}, early_resp_data_i} :
                {{(B-32){1'b0}}, mem_result_r};
            assign mem0_valid_o = mem_valid_r;
            assign mem0_tag_o = mem_tag_r;
            assign mem0_class_o = mem_class_r;
            assign mem0_load_o = mem_load_r;
            assign mem0_memory_o = mem_memory_r;
            assign mem0_late_o = mem_late_r;
            assign mem0_branch_ready_o = mem_consume_w && branch_w && mem_late_r;
            assign mem0_branch_target_o = mem_result_r;
            assign pipeline0_complete_valid_o = result_valid_w;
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
            wire [32-1:0] ex_instr_r = execute1_instr_i;
            wire unused_ex_instruction_w = ^{ex_instr_r[24:15], ex_instr_r[11:7],
                ex_operand_ready_w,ex_async_hit_w,ex_memwb_hit_w};
            wire [3-1:0] ex_class_w = execute1_class_i;
            wire [32-1:0] ex_imm_r = execute1_imm_i;
            wire ex_late_w = execute1_late_i;
            wire ex_load_w = execute1_load_i;
            wire ex_store_w = execute1_store_i;
            wire ex_early_w = execute1_early_i;
            wire ex_exception_w = execute1_exception_i;
            wire [4-1:0] ex_cause_w = execute1_cause_i;
            wire [32-1:0] ex_tval_w = execute1_tval_i;
            wire ex_valid_w = execute1_valid_i;
            wire ex_cancel_w = cancel_valid_i &&
                (ex_tag_r-age_head_i) >= cancel_age_w;
            wire ex_memory_w = ex_load_w || ex_store_w;
            wire [2:0] ex_operation_w = ex_memory_w ? 3'd0 : ex_instr_r[14:12];
            reg ex_hold_r;
            wire [2:0] ex_ready_w;
            wire [B-1:0] ex_data_w [1:3];
            wire [4:0] mem_select_w [1:2];
            wire [B-1:0] mem_base_w [1:2];
            wire [1:0] mem_base_ready_w;
            if (1) begin : g_operand1
                wire [5:0] select_w = execute1_source1_select_i;
                wire [T-1:0] tag_w = execute1_source1_tag_i;
                reg [B-1:0] held_data_r;
                wire [B-1:0] term_w [0:5];
                assign term_w[0] = {B{select_w[0] || ex_hold_r}} & held_data_r;
                assign term_w[1] = {B{select_w[1] && !ex_hold_r}} & forward_data_w[1];
                assign term_w[2] = {B{select_w[2] && !ex_hold_r}} & forward_data_w[2];
                assign term_w[3] = {B{select_w[3] && !ex_hold_r}} & forward_data_w[3];
                assign term_w[4] = {B{select_w[4] && !ex_hold_r}} & forward_data_w[4];
                assign term_w[5] = {B{select_w[5] && !ex_hold_r}} & forward_data_w[5];
                wire [B-1:0] selected_w = term_w[0] | term_w[1] | term_w[2] |
                    term_w[3] | term_w[4] | term_w[5];
                wire selected_ready_w = |(select_w & forward_valid_w);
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
                assign ex_ready_w[0] = ex_hold_r ? held_ready_r : selected_ready_w;
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        held_ready_r <= 1'b0;
                    else if (ex_valid_w && !ex_hold_r && pipeline_stall_o)
                        held_ready_r <= (!future_w && selected_ready_w) || capture_w;
                    else if (ex_hold_r && !held_ready_r && capture_w)
                        held_ready_r <= 1'b1;
                end
                wire lock_w = ex_valid_w && !ex_hold_r && pipeline_stall_o;
                wire selected_have_w = !future_w && selected_ready_w;
                wire take_selected_w = lock_w && (selected_have_w || !capture_w);
                wire [1:0] write_source_w = id1_valid_i ? 2'd0 :
                    take_selected_w ? 2'd1 : async_hit_w ? 2'd2 : 2'd3;
                reg [B-1:0] next_operand_w;
                always @(*) begin
                    next_operand_w = id1_source1_data_i;
                    case (write_source_w)
                        2'd0: next_operand_w = id1_source1_data_i;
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
                wire [5:0] select_w = execute1_source2_select_i;
                wire [T-1:0] tag_w = execute1_source2_tag_i;
                reg [B-1:0] held_data_r;
                wire [B-1:0] term_w [0:5];
                assign term_w[0] = {B{select_w[0] || ex_hold_r}} & held_data_r;
                assign term_w[1] = {B{select_w[1] && !ex_hold_r}} & forward_data_w[1];
                assign term_w[2] = {B{select_w[2] && !ex_hold_r}} & forward_data_w[2];
                assign term_w[3] = {B{select_w[3] && !ex_hold_r}} & forward_data_w[3];
                assign term_w[4] = {B{select_w[4] && !ex_hold_r}} & forward_data_w[4];
                assign term_w[5] = {B{select_w[5] && !ex_hold_r}} & forward_data_w[5];
                wire [B-1:0] selected_w = term_w[0] | term_w[1] | term_w[2] |
                    term_w[3] | term_w[4] | term_w[5];
                wire selected_ready_w = |(select_w & forward_valid_w);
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
                assign ex_ready_w[1] = ex_hold_r ? held_ready_r : selected_ready_w;
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i)
                        held_ready_r <= 1'b0;
                    else if (ex_valid_w && !ex_hold_r && pipeline_stall_o)
                        held_ready_r <= (!future_w && selected_ready_w) || capture_w;
                    else if (ex_hold_r && !held_ready_r && capture_w)
                        held_ready_r <= 1'b1;
                end
                wire lock_w = ex_valid_w && !ex_hold_r && pipeline_stall_o;
                wire selected_have_w = !future_w && selected_ready_w;
                wire take_selected_w = lock_w && (selected_have_w || !capture_w);
                wire [1:0] write_source_w = id1_valid_i ? 2'd0 :
                    take_selected_w ? 2'd1 : async_hit_w ? 2'd2 : 2'd3;
                reg [B-1:0] next_operand_w;
                always @(*) begin
                    next_operand_w = id1_source2_data_i;
                    case (write_source_w)
                        2'd0: next_operand_w = id1_source2_data_i;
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
            assign ex1_fire_o = ex_valid_w && !ex_cancel_w && !pipeline_stall_o;
            wire [B-1:0] ex_src1_full_w = ex_data_w[1];
            wire [B-1:0] ex_src2_full_w = ex_data_w[2];
            assign ex1_src1_o = ex_src1_full_w;
            assign ex1_src2_o = ex_src2_full_w;
            wire [31:0] ex_src1_r = ex_src1_full_w[31:0];
            wire [31:0] ex_src2_r = ex_src2_full_w[31:0];
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    ex_hold_r <= 1'b0;
                else if (ex_cancel_w || ex1_fire_o)
                    ex_hold_r <= 1'b0;
                else if (ex_valid_w && pipeline_stall_o)
                    ex_hold_r <= 1'b1;
            end
            wire [31:0] ex_b_w = (ex_memory_w || ex_instr_r[6:0] == 7'h13 ||
                ex_instr_r[6:0] == 7'h17 || ex_instr_r[6:0] == 7'h37) ?
                ex_imm_r : ex_src2_r;
            wire ex_zba_w = ex_instr_r[6:0] == 7'h33 && ex_instr_r[31:25] == 7'h10;
            wire ex_pc_class_w = ex_instr_r[6:0] == 7'h17;
            wire ex_upper_w = ex_instr_r[6:0] == 7'h37;
            wire [31:0] ex_a_w =
                ({32{!ex_zba_w && !ex_pc_class_w && !ex_upper_w}} & ex_src1_r) |
                ({32{ex_pc_class_w}} & ex_pc_r) |
                ({32{ex_zba_w && ex_instr_r[14:12] == 2}} & {ex_src1_r[30:0], 1'd0}) |
                ({32{ex_zba_w && ex_instr_r[14:12] == 4}} & {ex_src1_r[29:0], 2'd0}) |
                ({32{ex_zba_w && ex_instr_r[14:12] == 6}} & {ex_src1_r[28:0], 3'd0});
            wire ex_subtract_w = ex_instr_r[6:0] == 7'h63 || (!ex_memory_w && !ex_zba_w &&
                ex_instr_r[6:0] != 7'h17 && !ex_upper_w &&
                (ex_operation_w == 2 || ex_operation_w == 3 ||
                (ex_instr_r[6:0] == 7'h33 && ex_instr_r[30] && ex_operation_w == 0)));
            wire [32:0] ex_sum_w = {1'b0, ex_a_w} +
                {1'b0, ex_b_w ^ {32{ex_subtract_w}}} + {32'd0, ex_subtract_w};
            wire ex_less_signed_w = ex_src1_r[31] == ex_b_w[31] ?
                ex_sum_w[31] : ex_src1_r[31];
            wire ex_less_unsigned_w = !ex_sum_w[32];
            wire ex_left_w = ex_operation_w == 1;
            wire ex_arithmetic_w = !ex_left_w && ex_instr_r[30];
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
            wire [31:0] ex_logic_w =
                ({32{ex_operation_w == 4}} & (ex_src1_r ^ ex_b_w)) |
                ({32{ex_operation_w == 6}} & (ex_src1_r | ex_b_w)) |
                ({32{ex_operation_w == 7}} & (ex_src1_r & ex_b_w));
            wire ex_add_class_w = ex_memory_w || ex_zba_w || ex_operation_w == 0 ||
                ex_pc_class_w || ex_upper_w;
            wire ex_shift_class_w = !ex_add_class_w && !ex_memory_w && !ex_zba_w &&
                (ex_operation_w == 1 || ex_operation_w == 5);
            wire ex_compare_class_w = !ex_add_class_w && !ex_memory_w && !ex_zba_w &&
                (ex_operation_w == 2 || ex_operation_w == 3);
            wire [31:0] ex_result_w =
                ({32{ex_add_class_w}} & ex_sum_w[31:0]) |
                ({32{ex_shift_class_w}} & ex_shift_result_w) |
                ({32{!ex_add_class_w && !ex_shift_class_w && !ex_compare_class_w}} & ex_logic_w) |
                {31'd0, ex_compare_class_w &&
                    (ex_operation_w[0] ? ex_less_unsigned_w : ex_less_signed_w)};
            assign ex1_compare_o = {ex_less_unsigned_w,
                ex_less_signed_w, !(|(ex_src1_r ^ ex_src2_r))};
            assign ex1_addr_o = ex_result_w;
            reg mem_valid_r;
            reg [T-1:0] mem_tag_r;
            reg [2:0] mem_class_r;
            reg mem_memory_r;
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
                    mem_memory_r <= ex_memory_w;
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
                assign mem_hold_r = hold_r;
                reg [2:0] operation_r;
                reg subtract_r;
                reg [1:0] shift_r;
                wire zba_w = ex_instr_r[6:0] == 7'h33 && ex_instr_r[31:25] == 7'h10;
                wire [31:0] operand1_w;
                wire [31:0] operand2_w;
                wire [B-1:0] full1_w = mem_data_w[1];
                wire [B-1:0] full2_w = mem_data_w[2];
                wire unused_integer_upper_w = ^{full1_w,full2_w};
                assign operand1_w = full1_w[31:0];
                assign operand2_w = full2_w[31:0];
                wire [31:0] a_w = operand1_w << shift_r;
                wire [32:0] sum_w = {1'b0, a_w} +
                    {1'b0, operand2_w ^ {32{subtract_r}}} + {32'd0, subtract_r};
                wire less_signed_w = a_w[31] == operand2_w[31] ? sum_w[31] : a_w[31];
                wire less_unsigned_w = !sum_w[32];
                wire add_w = operation_r == 0;
                wire compare_w = operation_r == 2 || operation_r == 3;
                wire [31:0] logic_w =
                    ({32{operation_r == 4}} & (a_w ^ operand2_w)) |
                    ({32{operation_r == 6}} & (a_w | operand2_w)) |
                    ({32{operation_r == 7}} & (a_w & operand2_w));
                wire [31:0] result_w = ({32{add_w}} & sum_w[31:0]) |
                    ({32{!add_w && !compare_w}} & logic_w) |
                    {31'd0, compare_w && (operation_r[0] ? less_unsigned_w : less_signed_w)};
                assign mem1_compare_o = {less_unsigned_w,
                    less_signed_w, !(|(operand1_w ^ operand2_w))};
                always @(posedge clk_i) begin
                    if (ex1_fire_o) begin
                        operation_r <= zba_w ? 3'd0 : ex_instr_r[14:12];
                        subtract_r <= ex_subtract_w;
                        shift_r <= !zba_w ? 2'd0 : ex_instr_r[14:12] == 2 ? 2'd1 :
                            ex_instr_r[14:12] == 4 ? 2'd2 : 2'd3;
                    end
                end
                begin : g_operand1
                    reg [B-1:0] base_r;
                    reg base_ready_r;
                    reg [4:0] select_r;
                    reg [T-1:0] tag_r;
                    reg held_ready_r;
                    wire [B-1:0] term_w [0:4];
                    assign term_w[0] = {B{select_r[0] || mem_hold_r}} & base_r;
                    assign term_w[1] = {B{select_r[1] && !mem_hold_r}} & forward_data_w[1];
                    assign term_w[2] = {B{select_r[2] && !mem_hold_r}} & forward_data_w[2];
                    assign term_w[3] = {B{select_r[3] && !mem_hold_r}} & forward_data_w[3];
                    assign term_w[4] = {B{select_r[4] && !mem_hold_r}} & forward_data_w[4];
                    wire [B-1:0] selected_w = term_w[0] | term_w[1] | term_w[2] |
                        term_w[3] | term_w[4];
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
                    wire immediate_w = ex_instr_r[6:0] == 7'h13 && 1 == 2;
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
                    wire [B-1:0] term_w [0:4];
                    assign term_w[0] = {B{select_r[0] || mem_hold_r}} & base_r;
                    assign term_w[1] = {B{select_r[1] && !mem_hold_r}} & forward_data_w[1];
                    assign term_w[2] = {B{select_r[2] && !mem_hold_r}} & forward_data_w[2];
                    assign term_w[3] = {B{select_r[3] && !mem_hold_r}} & forward_data_w[3];
                    assign term_w[4] = {B{select_r[4] && !mem_hold_r}} & forward_data_w[4];
                    wire [B-1:0] selected_w = term_w[0] | term_w[1] | term_w[2] |
                        term_w[3] | term_w[4];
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
                    wire immediate_w = ex_instr_r[6:0] == 7'h13 && 2 == 2;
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
                always @(posedge clk_i or negedge rst_n_i) begin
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
            wire csr_w = mem_class_r == 7 && !mem_exception_r;
            wire ordinary_w = mem_class_r == 0 || branch_w || mem_exception_r;
            wire memory_complete_w = mem_memory_r && lsu_mem_valid_i;
            wire result_valid_w = mem_consume_w &&
                (ordinary_w || memory_complete_w || (csr_w && csr_complete_valid_i));
            wire branch_exception_w = branch_w && mem_late_r && mem_branch_exception_i;
            wire result_exception_w = mem_exception_r || branch_exception_w ||
                (memory_complete_w && lsu_mem_exception_i) ||
                (csr_w && csr_complete_exception_i);
            wire [3:0] result_cause_w = memory_complete_w ? lsu_mem_cause_i :
                csr_w ? csr_complete_cause_i : mem_cause_r;
            wire [31:0] result_tval_w = memory_complete_w ? lsu_mem_tval_i :
                csr_w ? csr_complete_tval_i : mem_result_r;
            wire [B-1:0] result_data_w = memory_complete_w ? lsu_mem_data_i :
                csr_w ? csr_complete_data_i :
                {{(B-32){1'b0}}, mem_late_r && !branch_w ? late_result_w : mem_result_r};
            reg wb_valid_r;
            reg [T-1:0] wb_tag_r;
            reg [B-1:0] wb_data_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i)
                    wb_valid_r <= 1'b0;
                else if (mem_consume_w)
                    wb_valid_r <= result_valid_w;
                else
                    wb_valid_r <= 1'b0;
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
    wire unused_configuration_w = ^{
        rst_n_i, age_head_i, cancel_valid_i,
        cancel_tag_i, early_resp_valid_i, early_resp_hit_i,
        early_resp_data_i, mul_forward_valid_i, mul_forward_data_i,
        async_forward_valid_i, async_forward_tag_i, async_forward_data_i,
        ex_branch_target_i, ex_branch_link_i, ex_branch_exception_i,
        mem_branch_exception_i, lsu_mem_valid_i, lsu_mem_data_i,
        lsu_mem_exception_i, lsu_mem_cause_i, lsu_mem_tval_i,
        csr_complete_valid_i, csr_complete_data_i, csr_complete_exception_i,
        csr_complete_cause_i, csr_complete_tval_i, execute0_valid_i,
        execute0_tag_i, id0_valid_i, id0_pc_i, execute0_instr_i,
        execute0_class_i, execute0_imm_i, execute0_late_i,
        execute0_load_i, execute0_store_i, execute0_early_i,
        execute0_exception_i, execute0_cause_i, execute0_tval_i,
        id0_source1_data_i, execute0_source1_tag_i, execute0_source1_select_i,
        execute0_source1_mem_select_i, id0_source2_data_i, execute0_source2_tag_i,
        execute0_source2_select_i, execute0_source2_mem_select_i, execute1_valid_i,
        execute1_tag_i, id1_valid_i, id1_pc_i, execute1_instr_i,
        execute1_class_i, execute1_imm_i, execute1_late_i,
        execute1_load_i, execute1_store_i, execute1_early_i,
        execute1_exception_i, execute1_cause_i, execute1_tval_i,
        id1_source1_data_i, execute1_source1_tag_i, execute1_source1_select_i,
        execute1_source1_mem_select_i, id1_source2_data_i, execute1_source2_tag_i,
        execute1_source2_select_i, execute1_source2_mem_select_i, id0_source3_data_i,
        execute0_source3_tag_i, execute0_source3_select_i};
endmodule
