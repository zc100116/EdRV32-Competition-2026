// CPU v2 R1 registered forwarding and load-wait oracle.
module tb #(parameter ISSUE_WIDTH=2, parameter [31:0] FPU_FORMAT="NONE");
    // Registered operation controls: result[5:0], A[10:6], immediate,
    // subtract, shift-left, arithmetic, unsigned-compare and late-immediate.
    function [16:0] alu_control;
        input [16:0] code_i;
        reg memory_op;
        reg zba;
        reg pc_op;
        reg upper_op;
        reg [2:0] operation;
        reg add_op;
        reg shift_op;
        reg compare_op;
        begin
            memory_op = code_i[6:0] == 7'h03 || code_i[6:0] == 7'h23 ||
                code_i[6:0] == 7'h07 || code_i[6:0] == 7'h27;
            zba = code_i[6:0] == 7'h33 && code_i[16:10] == 7'h10;
            pc_op = code_i[6:0] == 7'h17;
            upper_op = code_i[6:0] == 7'h37;
            operation = memory_op ? 3'd0 : code_i[9:7];
            add_op = memory_op || zba || operation == 0 || pc_op || upper_op;
            shift_op = !add_op && (operation == 1 || operation == 5);
            compare_op = !add_op && (operation == 2 || operation == 3);
            alu_control = 17'd0;
            alu_control[0] = add_op;
            alu_control[1] = shift_op;
            alu_control[2] = !add_op && !shift_op && !compare_op && operation == 4;
            alu_control[3] = !add_op && !shift_op && !compare_op && operation == 6;
            alu_control[4] = !add_op && !shift_op && !compare_op && operation == 7;
            alu_control[5] = compare_op;
            alu_control[6] = !zba && !pc_op && !upper_op;
            alu_control[7] = pc_op;
            alu_control[8] = zba && operation == 2;
            alu_control[9] = zba && operation == 4;
            alu_control[10] = zba && operation == 6;
            alu_control[11] = memory_op || code_i[6:0] == 7'h13 || pc_op || upper_op;
            alu_control[12] = code_i[6:0] == 7'h63 || (!memory_op && !zba &&
                !pc_op && !upper_op && (operation == 2 || operation == 3 ||
                (code_i[6:0] == 7'h33 && code_i[15] && operation == 0)));
            alu_control[13] = operation == 1;
            alu_control[14] = operation != 1 && code_i[15];
            alu_control[15] = operation[0];
            alu_control[16] = code_i[6:0] == 7'h13;
        end
    endfunction
    localparam T=ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3;
    localparam B=FPU_FORMAT=="FD"?64:32;
    logic clk_i;
    logic rst_n_i;
    logic [T-1:0] age_head_i;
    logic cancel_valid_i;
    logic [T-1:0] cancel_tag_i;
    wire pipeline_stall_o;
    logic div_req_ready_i = 1;
    logic early_resp_valid_i;
    logic early_resp_hit_i;
    logic [32-1:0] early_resp_data_i;
    logic mul_forward_valid_i;
    logic [B-1:0] mul_forward_data_i;
    logic async_forward_valid_i;
    logic [T-1:0] async_forward_tag_i;
    logic [B-1:0] async_forward_data_i;
    logic [32-1:0] ex_branch_target_i;
    logic [32-1:0] ex_branch_link_i;
    logic ex_branch_exception_i;
    logic mem_branch_exception_i;
    logic lsu_mem_valid_i;
    logic [B-1:0] lsu_mem_data_i;
    logic lsu_mem_exception_i;
    logic [4-1:0] lsu_mem_cause_i;
    logic [32-1:0] lsu_mem_tval_i;
    logic csr_complete_valid_i;
    logic [B-1:0] csr_complete_data_i;
    logic csr_complete_exception_i;
    logic [4-1:0] csr_complete_cause_i;
    logic [32-1:0] csr_complete_tval_i;
    logic execute0_valid_i;
    logic [T-1:0] execute0_tag_i;
    logic [32-1:0] id0_pc_i;
    logic id0_valid_i;
    wire [31:0] ex0_pc_o;
    logic [32-1:0] execute0_instr_i;
    logic [3-1:0] execute0_class_i;
    logic [32-1:0] execute0_imm_i;
    logic execute0_late_i;
    logic execute0_load_i;
    logic execute0_store_i;
    logic execute0_early_i;
    logic execute0_exception_i;
    logic [4-1:0] execute0_cause_i;
    logic [32-1:0] execute0_tval_i;
    logic [B-1:0] id0_source1_data_i;
    logic [T-1:0] execute0_source1_tag_i;
    logic [6-1:0] execute0_source1_select_i;
    logic [5-1:0] execute0_source1_mem_select_i;
    logic [B-1:0] id0_source2_data_i;
    logic [T-1:0] execute0_source2_tag_i;
    logic [6-1:0] execute0_source2_select_i;
    logic [5-1:0] execute0_source2_mem_select_i;
    wire ex0_fire_o;
    wire [B-1:0] ex0_src1_o;
    wire [B-1:0] ex0_src2_o;
    wire [32-1:0] ex0_addr_o;
    wire [2:0] ex0_compare_o;
    wire mem0_valid_o;
    wire [T-1:0] mem0_tag_o;
    wire [3-1:0] mem0_class_o;
    wire mem0_load_o;
    wire mem0_memory_o;
    wire mem0_late_o;
    wire mem0_branch_ready_o;
    wire [32-1:0] mem0_src1_o;
    wire [32-1:0] mem0_src2_o;
    wire [32-1:0] mem0_branch_target_o;
    wire [2:0] mem0_compare_o;
    wire exmem0_forward_valid_o;
    wire [B-1:0] exmem0_forward_data_o;
    wire memwb0_forward_valid_o;
    wire [T-1:0] memwb0_forward_tag_o;
    wire [B-1:0] memwb0_forward_data_o;
    wire pipeline0_complete_valid_o;
    wire [T-1:0] pipeline0_complete_tag_o;
    wire [B-1:0] pipeline0_complete_data_o;
    wire pipeline0_complete_exception_o;
    wire [4-1:0] pipeline0_complete_cause_o;
    wire [32-1:0] pipeline0_complete_tval_o;
    logic execute1_valid_i;
    logic [T-1:0] execute1_tag_i;
    logic [32-1:0] id1_pc_i;
    logic id1_valid_i;
    wire [31:0] ex1_pc_o;
    logic [32-1:0] execute1_instr_i;
    logic [3-1:0] execute1_class_i;
    logic [32-1:0] execute1_imm_i;
    logic execute1_late_i;
    logic execute1_load_i;
    logic execute1_store_i;
    logic execute1_early_i;
    logic execute1_exception_i;
    logic [4-1:0] execute1_cause_i;
    logic [32-1:0] execute1_tval_i;
    logic [B-1:0] id1_source1_data_i;
    logic [T-1:0] execute1_source1_tag_i;
    logic [6-1:0] execute1_source1_select_i;
    logic [5-1:0] execute1_source1_mem_select_i;
    logic [B-1:0] id1_source2_data_i;
    logic [T-1:0] execute1_source2_tag_i;
    logic [6-1:0] execute1_source2_select_i;
    logic [5-1:0] execute1_source2_mem_select_i;
    wire ex1_fire_o;
    wire [B-1:0] ex1_src1_o;
    wire [B-1:0] ex1_src2_o;
    wire [32-1:0] ex1_addr_o;
    wire [2:0] ex1_compare_o;
    wire mem1_valid_o;
    wire [T-1:0] mem1_tag_o;
    wire [3-1:0] mem1_class_o;
    wire mem1_load_o;
    wire mem1_memory_o;
    wire mem1_late_o;
    wire mem1_branch_ready_o;
    wire [32-1:0] mem1_src1_o;
    wire [32-1:0] mem1_src2_o;
    wire [32-1:0] mem1_branch_target_o;
    wire [2:0] mem1_compare_o;
    wire exmem1_forward_valid_o;
    wire [B-1:0] exmem1_forward_data_o;
    wire memwb1_forward_valid_o;
    wire [T-1:0] memwb1_forward_tag_o;
    wire [B-1:0] memwb1_forward_data_o;
    wire pipeline1_complete_valid_o;
    wire [T-1:0] pipeline1_complete_tag_o;
    wire [B-1:0] pipeline1_complete_data_o;
    wire pipeline1_complete_exception_o;
    wire [4-1:0] pipeline1_complete_cause_o;
    wire [32-1:0] pipeline1_complete_tval_o;
    logic [B-1:0] id0_source3_data_i;
    logic [T-1:0] execute0_source3_tag_i;
    logic [6-1:0] execute0_source3_select_i;
    wire [B-1:0] ex0_src3_o;
    logic [B-1:0] id0_source1_head1_data=0;
    logic [B-1:0] id0_source2_head1_data=0;
    logic [B-1:0] id1_source1_head1_data=0;
    logic [B-1:0] id1_source2_head1_data=0;
    logic id0_slot_i=0;
    logic id1_slot_i=0;
    initial clk_i=0;
    always #5 clk_i <= ~clk_i;
    edrv32_cpu2_alu #(.ISSUE_WIDTH(ISSUE_WIDTH), .FPU_FORMAT(FPU_FORMAT)) dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .age_head_i(age_head_i),
        .cancel_valid_i(cancel_valid_i),
        .cancel_tag_i(cancel_tag_i),
        .pipeline_stall_o(pipeline_stall_o),
        .div_req_ready_i(div_req_ready_i),
        .early_resp_valid_i(early_resp_valid_i),
        .early_resp_hit_i(early_resp_hit_i),
        .early_resp_data_i(early_resp_data_i),
        .mul_forward_valid_i(mul_forward_valid_i),
        .mul_forward_data_i(mul_forward_data_i),
        .async_forward_valid_i(async_forward_valid_i),
        .async_forward_tag_i(async_forward_tag_i),
        .async_forward_data_i(async_forward_data_i),
        .ex_branch_target_i(ex_branch_target_i),
        .ex_branch_link_i(ex_branch_link_i),
        .ex_branch_exception_i(ex_branch_exception_i),
        .mem_branch_exception_i(mem_branch_exception_i),
        .lsu_mem_context_i(2'b10),
        .memory_match_i({1'b0, lsu_mem_valid_i}),
        .lsu_mem_load0_i(lsu_mem_data_i), .lsu_mem_load1_i(lsu_mem_data_i),
        .lsu_mem_store_data_i(lsu_mem_data_i), .lsu_mem_store_i(1'b0),
        .lsu_mem_load_i(1'b1), .lsu_mem_select_i(2'b00),
        .lsu_mem_exception_i(lsu_mem_exception_i),
        .lsu_mem_cause_i(lsu_mem_cause_i),
        .lsu_mem_tval_i(lsu_mem_tval_i),
        .csr_complete_valid_i(csr_complete_valid_i),
        .csr_complete_data_i(csr_complete_data_i),
        .csr_complete_exception_i(csr_complete_exception_i),
        .csr_complete_cause_i(csr_complete_cause_i),
        .csr_complete_tval_i(csr_complete_tval_i),
        .execute0_valid_i(execute0_valid_i),
        .execute0_tag_i(execute0_tag_i),
        .id0_pc_i(id0_pc_i),
        .id0_valid_i(id0_valid_i),
        .id0_slot_i(id0_slot_i),
        .ex0_pc_o(ex0_pc_o),
        .execute0_control_i(alu_control({execute0_instr_i[31:25],execute0_instr_i[14:12],execute0_instr_i[6:0]})),
        .execute0_class_i(execute0_class_i),
        .execute0_imm_i(execute0_imm_i),
        .execute0_late_i(execute0_late_i),
        .execute0_load_i(execute0_load_i),
        .execute0_store_i(execute0_store_i),
        .execute0_early_i(execute0_early_i),
        .execute0_exception_i(execute0_exception_i),
        .execute0_cause_i(execute0_cause_i),
        .execute0_tval_i(execute0_tval_i),
        .id0_source1_data_i({id0_source1_head1_data,id0_source1_data_i}),
        .execute0_source1_tag_i(execute0_source1_tag_i),
        .execute0_source1_select_i(execute0_source1_select_i),
        .execute0_source1_mem_select_i(execute0_source1_mem_select_i),
        .id0_source2_data_i({id0_source2_head1_data,id0_source2_data_i}),
        .execute0_source2_tag_i(execute0_source2_tag_i),
        .execute0_source2_select_i(execute0_source2_select_i),
        .execute0_source2_mem_select_i(execute0_source2_mem_select_i),
        .ex0_fire_o(ex0_fire_o),
        .ex0_src1_o(ex0_src1_o),
        .ex0_src2_o(ex0_src2_o),
        .ex0_addr_o(ex0_addr_o),
        .ex0_compare_o(ex0_compare_o),
        .mem0_valid_o(mem0_valid_o),
        .mem0_tag_o(mem0_tag_o),
        .mem0_class_o(mem0_class_o),
        .mem0_load_o(mem0_load_o),
        .mem0_memory_o(mem0_memory_o),
        .mem0_late_o(mem0_late_o),
        .mem0_branch_ready_o(mem0_branch_ready_o),
        .mem0_src1_o(mem0_src1_o),
        .mem0_src2_o(mem0_src2_o),
        .mem0_branch_target_o(mem0_branch_target_o),
        .mem0_compare_o(mem0_compare_o),
        .exmem0_forward_valid_o(exmem0_forward_valid_o),
        .exmem0_forward_data_o(exmem0_forward_data_o),
        .memwb0_forward_valid_o(memwb0_forward_valid_o),
        .memwb0_forward_tag_o(memwb0_forward_tag_o),
        .memwb0_forward_data_o(memwb0_forward_data_o),
        .pipeline0_complete_valid_o(pipeline0_complete_valid_o), .pipeline0_complete_context_o(),
        .pipeline0_complete_tag_o(pipeline0_complete_tag_o),
        .pipeline0_complete_data_o(pipeline0_complete_data_o),
        .pipeline0_complete_exception_o(pipeline0_complete_exception_o),
        .pipeline0_complete_cause_o(pipeline0_complete_cause_o),
        .pipeline0_complete_tval_o(pipeline0_complete_tval_o),
        .execute1_valid_i(execute1_valid_i),
        .execute1_tag_i(execute1_tag_i),
        .id1_pc_i(id1_pc_i),
        .id1_valid_i(id1_valid_i),
        .id1_slot_i(id1_slot_i),
        .ex1_pc_o(ex1_pc_o),
        .execute1_control_i(alu_control({execute1_instr_i[31:25],execute1_instr_i[14:12],execute1_instr_i[6:0]})),
        .execute1_class_i(execute1_class_i),
        .execute1_imm_i(execute1_imm_i),
        .execute1_late_i(execute1_late_i),
        .execute1_exception_i(execute1_exception_i),
        .execute1_cause_i(execute1_cause_i),
        .execute1_tval_i(execute1_tval_i),
        .id1_source1_data_i({id1_source1_head1_data,id1_source1_data_i}),
        .execute1_source1_tag_i(execute1_source1_tag_i),
        .execute1_source1_select_i(execute1_source1_select_i),
        .execute1_source1_mem_select_i(execute1_source1_mem_select_i),
        .id1_source2_data_i({id1_source2_head1_data,id1_source2_data_i}),
        .execute1_source2_tag_i(execute1_source2_tag_i),
        .execute1_source2_select_i(execute1_source2_select_i),
        .execute1_source2_mem_select_i(execute1_source2_mem_select_i),
        .ex1_fire_o(ex1_fire_o),
        .ex1_src1_o(ex1_src1_o),
        .ex1_src2_o(ex1_src2_o),
        .ex1_addr_o(ex1_addr_o),
        .ex1_compare_o(ex1_compare_o),
        .mem1_valid_o(mem1_valid_o),
        .mem1_tag_o(mem1_tag_o),
        .mem1_class_o(mem1_class_o),
        .mem1_load_o(mem1_load_o),
        .mem1_memory_o(mem1_memory_o),
        .mem1_late_o(mem1_late_o),
        .mem1_branch_ready_o(mem1_branch_ready_o),
        .mem1_src1_o(mem1_src1_o),
        .mem1_src2_o(mem1_src2_o),
        .mem1_branch_target_o(mem1_branch_target_o),
        .mem1_compare_o(mem1_compare_o),
        .exmem1_forward_valid_o(exmem1_forward_valid_o),
        .exmem1_forward_data_o(exmem1_forward_data_o),
        .memwb1_forward_valid_o(memwb1_forward_valid_o),
        .memwb1_forward_tag_o(memwb1_forward_tag_o),
        .memwb1_forward_data_o(memwb1_forward_data_o),
        .pipeline1_complete_valid_o(pipeline1_complete_valid_o), .pipeline1_complete_context_o(),
        .pipeline1_complete_tag_o(pipeline1_complete_tag_o),
        .pipeline1_complete_data_o(pipeline1_complete_data_o),
        .pipeline1_complete_exception_o(pipeline1_complete_exception_o),
        .pipeline1_complete_cause_o(pipeline1_complete_cause_o),
        .pipeline1_complete_tval_o(pipeline1_complete_tval_o),
        .id0_source3_data_i(id0_source3_data_i),
        .execute0_source3_tag_i(execute0_source3_tag_i),
        .execute0_source3_select_i(execute0_source3_select_i),
        .ex0_src3_o(ex0_src3_o)
    );
    wire unused_outputs = ^{ex1_pc_o, ex0_pc_o, pipeline_stall_o, ex0_fire_o, ex0_src1_o, ex0_src2_o, ex0_addr_o, ex0_compare_o, mem0_valid_o, mem0_tag_o, mem0_class_o, mem0_load_o, mem0_memory_o, mem0_late_o, mem0_branch_ready_o, mem0_src1_o, mem0_src2_o, mem0_branch_target_o, mem0_compare_o, exmem0_forward_valid_o, exmem0_forward_data_o, memwb0_forward_valid_o, memwb0_forward_tag_o, memwb0_forward_data_o, pipeline0_complete_valid_o, pipeline0_complete_tag_o, pipeline0_complete_data_o, pipeline0_complete_exception_o, pipeline0_complete_cause_o, pipeline0_complete_tval_o, ex1_fire_o, ex1_src1_o, ex1_src2_o, ex1_addr_o, ex1_compare_o, mem1_valid_o, mem1_tag_o, mem1_class_o, mem1_load_o, mem1_memory_o, mem1_late_o, mem1_branch_ready_o, mem1_src1_o, mem1_src2_o, mem1_branch_target_o, mem1_compare_o, exmem1_forward_valid_o, exmem1_forward_data_o, memwb1_forward_valid_o, memwb1_forward_tag_o, memwb1_forward_data_o, pipeline1_complete_valid_o, pipeline1_complete_tag_o, pipeline1_complete_data_o, pipeline1_complete_exception_o, pipeline1_complete_cause_o, pipeline1_complete_tval_o, ex0_src3_o};
    task tick;
        @(posedge clk_i); #1;
    endtask
    task idle;
        @(negedge clk_i);
        execute0_valid_i=0; execute1_valid_i=0;
        async_forward_valid_i=0; lsu_mem_valid_i=0;
    endtask
    task arithmetic(input [31:0] instruction, input [31:0] a, input [31:0] b,
        input [31:0] immediate, input [31:0] pc, input [31:0] expected, input late);
        @(negedge clk_i);
        execute0_valid_i=0; id0_valid_i=1; id0_pc_i=pc;
        id0_source1_data_i=B'(a); id0_source2_data_i=B'(b); tick();
        @(negedge clk_i); id0_valid_i=0;
        execute0_valid_i=1; execute0_tag_i=1; execute0_class_i=0;
        execute0_load_i=0; execute0_store_i=0; execute0_early_i=0;
        execute0_late_i=late; execute0_instr_i=instruction;
        execute0_imm_i=immediate; id0_pc_i=pc;
        execute0_source1_select_i=1; execute0_source2_select_i=1;
        execute0_source1_mem_select_i=1; execute0_source2_mem_select_i=1;
        id0_source1_data_i=B'(a); id0_source2_data_i=B'(b);
        tick();
        if (!pipeline0_complete_valid_o || pipeline0_complete_data_o!=B'(expected))
            $fatal(1,"ALU instr=%h a=%h b=%h late=%b expected=%h actual=%h",
                instruction,a,b,late,expected,pipeline0_complete_data_o);
        idle(); tick();
    endtask
    task memory_address(input [31:0] instruction, input [31:0] base,
        input [31:0] offset, input [31:0] expected);
        @(negedge clk_i); execute0_valid_i=0; id0_valid_i=1; id0_slot_i=0;
        id0_source1_data_i=B'(base); id0_source2_data_i=B'(32'hdeadbeef);tick();
        @(negedge clk_i); id0_valid_i=0; execute0_valid_i=1;
        execute0_class_i=3; execute0_instr_i=instruction; execute0_imm_i=offset;
        execute0_load_i=!instruction[5]; execute0_store_i=instruction[5];
        execute0_late_i=0; execute0_early_i=0;
        execute0_source1_select_i=1; execute0_source2_select_i=1;#1;
        if(ex0_addr_o!==expected) $fatal(1,"LSU address expected=%h actual=%h",expected,ex0_addr_o);
        tick();idle();tick();
        @(negedge clk_i); execute0_class_i=0; execute0_load_i=0; execute0_store_i=0;
        execute0_imm_i=0;
    endtask
    initial begin
        rst_n_i='0;
        age_head_i='0;
        cancel_valid_i='0;
        cancel_tag_i='0;
        early_resp_valid_i='0;
        early_resp_hit_i='0;
        early_resp_data_i='0;
        mul_forward_valid_i='0;
        mul_forward_data_i='0;
        async_forward_valid_i='0;
        async_forward_tag_i='0;
        async_forward_data_i='0;
        ex_branch_target_i='0;
        ex_branch_link_i='0;
        ex_branch_exception_i='0;
        mem_branch_exception_i='0;
        lsu_mem_valid_i='0;
        lsu_mem_data_i='0;
        lsu_mem_exception_i='0;
        lsu_mem_cause_i='0;
        lsu_mem_tval_i='0;
        csr_complete_valid_i='0;
        csr_complete_data_i='0;
        csr_complete_exception_i='0;
        csr_complete_cause_i='0;
        csr_complete_tval_i='0;
        execute0_valid_i='0;
        execute0_tag_i='0;
        id0_pc_i='0; id0_valid_i=0;
        execute0_instr_i='0;
        execute0_class_i='0;
        execute0_imm_i='0;
        execute0_late_i='0;
        execute0_load_i='0;
        execute0_store_i='0;
        execute0_early_i='0;
        execute0_exception_i='0;
        execute0_cause_i='0;
        execute0_tval_i='0;
        id0_source1_data_i='0;
        execute0_source1_tag_i='0;
        execute0_source1_select_i='0;
        execute0_source1_mem_select_i='0;
        id0_source2_data_i='0;
        execute0_source2_tag_i='0;
        execute0_source2_select_i='0;
        execute0_source2_mem_select_i='0;
        execute1_valid_i='0;
        execute1_tag_i='0;
        id1_pc_i='0; id1_valid_i=0;
        execute1_instr_i='0;
        execute1_class_i='0;
        execute1_imm_i='0;
        execute1_late_i='0;
        execute1_load_i='0;
        execute1_store_i='0;
        execute1_early_i='0;
        execute1_exception_i='0;
        execute1_cause_i='0;
        execute1_tval_i='0;
        id1_source1_data_i='0;
        execute1_source1_tag_i='0;
        execute1_source1_select_i='0;
        execute1_source1_mem_select_i='0;
        id1_source2_data_i='0;
        execute1_source2_tag_i='0;
        execute1_source2_select_i='0;
        execute1_source2_mem_select_i='0;
        id0_source3_data_i='0;
        execute0_source3_tag_i='0;
        execute0_source3_select_i='0;
        execute0_source1_select_i=1; execute0_source2_select_i=1;
        execute1_source1_select_i=1; execute1_source2_select_i=1;
        execute0_source3_select_i=1;
        execute0_source1_mem_select_i=1; execute0_source2_mem_select_i=1;
        execute1_source1_mem_select_i=1; execute1_source2_mem_select_i=1;
        repeat (2) tick();
        @(negedge clk_i); rst_n_i=1;
        memory_address(32'h00002003,32'h10000020,32'hfffffff0,32'h10000010);
        memory_address(32'h00002023,32'h10000000,32'd20,32'h10000014);
        memory_address(32'h00004003,32'hfffffff0,32'd32,32'h00000010);
        // Distinct head values check the slot mux at the existing operand register.
        for (int lane=0;lane<ISSUE_WIDTH;lane++) begin
            for (int location=0;location<ISSUE_WIDTH;location++) begin
                @(negedge clk_i);
                execute0_valid_i=0; execute1_valid_i=0;
                execute0_instr_i=32'h002081b3; execute1_instr_i=32'h002081b3;
                id0_valid_i=lane==0; id1_valid_i=lane==1;
                id0_source1_data_i=11; id0_source2_data_i=21;
                id1_source1_data_i=11; id1_source2_data_i=21;
                id0_source1_head1_data=12; id0_source2_head1_data=22;
                id1_source1_head1_data=12; id1_source2_head1_data=22;
                id0_slot_i=1'(location); id1_slot_i=1'(location);
                tick(); @(negedge clk_i);
                id0_valid_i=0; id1_valid_i=0;
                execute0_valid_i=lane==0; execute1_valid_i=lane==1;
                #1;
                if ((lane==0?ex0_src1_o:ex1_src1_o)!=B'(32'(11+location)) ||
                    (lane==0?ex0_src2_o:ex1_src2_o)!=B'(32'(21+location)))
                    $fatal(1,"ID head value lane=%0d location=%0d",lane,location);
                tick(); idle(); repeat(2) tick();
            end
        end
        @(negedge clk_i); rst_n_i=0; id0_slot_i=0; id1_slot_i=0;
        repeat(2) tick(); @(negedge clk_i); rst_n_i=1;
        // ID captures into the same register later used for EX load waits.
        id0_valid_i=1; id0_source1_data_i=7; id0_source2_data_i=11; tick();
        @(negedge clk_i); id0_valid_i=0;
        // Early ADD with no pending source.
        execute0_valid_i=1; execute0_tag_i=1; execute0_instr_i=32'h002081b3;
        id0_valid_i=1; id0_source2_data_i=5;
        tick();
        if (!pipeline0_complete_valid_o || pipeline0_complete_data_o!=18)
            $fatal(1,"early ADD result %h",pipeline0_complete_data_o);
        // Next instruction selects the registered EX/MEM source.
        @(negedge clk_i); id0_valid_i=0; execute0_tag_i=2;
        execute0_source1_select_i=2; execute0_source1_tag_i=1;
        id0_source2_data_i=5;
        tick();
        if (!pipeline0_complete_valid_o || pipeline0_complete_data_o!=23)
            $fatal(1,"EX/MEM forwarding result %h",pipeline0_complete_data_o);
        idle(); tick(); tick();
        if (memwb0_forward_valid_o)
            $fatal(1,"MEM/WB valid must be a pulse");
        id0_valid_i=1; id0_source1_data_i=256; id0_source2_data_i=9; tick();
        @(negedge clk_i); id0_valid_i=0;
        // Qualified short load misses: its consumer waits in EX.
        @(negedge clk_i); execute0_valid_i=1; execute0_tag_i=3;
        execute0_class_i=5; execute0_load_i=1; execute0_early_i=1;
        execute0_instr_i=32'h00002183;
        execute0_source1_select_i=1; id0_source1_data_i=256;
        tick();
        @(negedge clk_i); execute0_tag_i=4; execute0_class_i=0;
        execute0_load_i=0; execute0_early_i=0; execute0_instr_i=32'h002081b3;
        execute0_source1_select_i=2; execute0_source1_tag_i=3;
        id0_source2_data_i=9;
        #1; if (!pipeline_stall_o || ex0_fire_o) $fatal(1,"missing EX wait");
        tick();
        @(negedge clk_i); id0_source2_data_i=99;
        async_forward_valid_i=1; async_forward_tag_i=3; async_forward_data_i=31;
        #1; if (!pipeline_stall_o) $fatal(1,"capture bypassed wait register");
        tick();
        if (pipeline_stall_o || !ex0_fire_o || ex0_src2_o!=9)
            $fatal(1,"EX capture or operand hold failed");
        @(negedge clk_i); async_forward_valid_i=0;
        tick();
        if (!pipeline0_complete_valid_o || pipeline0_complete_data_o!=40)
            $fatal(1,"EX resumed result %h",pipeline0_complete_data_o);
        idle(); tick();
        id0_valid_i=1; id0_source1_data_i=256; id0_source2_data_i=2; tick();
        @(negedge clk_i); id0_valid_i=0;
        // Early-query failure then normal MEM hit arrives via MEM/WB0.
        @(negedge clk_i); execute0_valid_i=1; execute0_tag_i=5;
        execute0_class_i=5; execute0_load_i=1; execute0_early_i=1;
        execute0_instr_i=32'h00002183; execute0_source1_select_i=1;
        tick();
        @(negedge clk_i); execute0_tag_i=6; execute0_class_i=0;
        execute0_load_i=0; execute0_early_i=0; execute0_instr_i=32'h002081b3;
        execute0_source1_select_i=2; execute0_source1_tag_i=5;
        id0_source2_data_i=2; lsu_mem_valid_i=1; lsu_mem_data_i=53;
        tick();
        @(negedge clk_i); lsu_mem_valid_i=0;
        tick();
        if (pipeline_stall_o) $fatal(1,"normal hit not captured");
        tick();
        if (!pipeline0_complete_valid_o || pipeline0_complete_data_o!=55)
            $fatal(1,"normal hit resumed result %h",pipeline0_complete_data_o);
        idle(); tick();
        if (ISSUE_WIDTH==2) begin
            id0_valid_i=1; id1_valid_i=1;
            id0_source1_data_i=256; id0_source2_data_i=0;
            id1_source1_data_i=0; id1_source2_data_i=4; tick();
            @(negedge clk_i); id0_valid_i=0; id1_valid_i=0;
            // A same-group ordinary load feeds a late ALU in MEM.
            @(negedge clk_i); execute0_valid_i=1; execute0_tag_i=1;
            execute0_class_i=5; execute0_load_i=1; execute0_instr_i=32'h00002183;
            execute0_source1_select_i=1;
            execute1_valid_i=1; execute1_tag_i=2; execute1_late_i=1;
            execute1_instr_i=32'h002081b3;
            execute1_source1_tag_i=1; execute1_source1_mem_select_i=8;
            id1_source2_data_i=4;
            // The next group is already in ID when the late item enters MEM.
            id0_valid_i=1; id0_source1_data_i=7; id0_source2_data_i=11;
            tick();
            idle(); id0_valid_i=0;
            execute0_valid_i=1; execute0_tag_i=3; execute0_class_i=0;
            execute0_load_i=0; execute0_early_i=0; execute0_late_i=0;
            execute0_instr_i=32'h002081b3;
            #1;
            if (!pipeline_stall_o || !ex0_fire_o)
                $fatal(1,"independent EX0 did not advance during MEM1 wait");
            tick();
            if (!pipeline0_complete_valid_o || pipeline0_complete_data_o!=18)
                $fatal(1,"independent MEM0 expected 18, actual=%h",pipeline0_complete_data_o);
            idle();
            if (!pipeline_stall_o || pipeline1_complete_valid_o)
                $fatal(1,"missing late MEM wait");
            @(negedge clk_i); async_forward_valid_i=1;
            async_forward_tag_i=1; async_forward_data_i=67;
            #1; if (!pipeline_stall_o) $fatal(1,"late capture bypass");
            tick();
            if (pipeline_stall_o || !pipeline1_complete_valid_o ||
                pipeline1_complete_data_o!=71)
                $fatal(1,"late resumed result %h",pipeline1_complete_data_o);
            idle(); tick();
        end
        arithmetic(32'h402081b3,3,5,0,0,32'hfffffffe,0);
        arithmetic(32'h002091b3,32'h80000001,1,0,0,2,0);
        arithmetic(32'h0020d1b3,32'h80000001,1,0,0,32'h40000000,0);
        arithmetic(32'h4020d1b3,32'h80000001,1,0,0,32'hc0000000,0);
        arithmetic(32'h0020a1b3,32'h80000000,1,0,0,1,0);
        arithmetic(32'h0020a1b3,32'h7fffffff,32'hffffffff,0,0,0,0);
        arithmetic(32'h0020b1b3,32'hffffffff,1,0,0,0,0);
        arithmetic(32'h0020b1b3,0,32'hffffffff,0,0,1,0);
        arithmetic(32'h0020c1b3,32'hf0f00ff0,32'h00ff0f0f,0,0,32'hf00f00ff,0);
        arithmetic(32'h0020e1b3,32'hf0f00ff0,32'h00ff0f0f,0,0,32'hf0ff0fff,0);
        arithmetic(32'h0020f1b3,32'hf0f00ff0,32'h00ff0f0f,0,0,32'h00f00f00,0);
        arithmetic(32'h2020a1b3,3,5,0,0,11,0);
        arithmetic(32'h2020c1b3,3,5,0,0,17,0);
        arithmetic(32'h2020e1b3,3,5,0,0,29,0);
        arithmetic(32'h0000b197,3,5,32'hb000,32'h1000,32'hc000,0);
        arithmetic(32'h000031b7,3,5,32'h3000,32'h1000,32'h3000,0);
        arithmetic(32'h0000d1b7,3,5,32'hd000,32'h1000,32'hd000,0);
        if (ISSUE_WIDTH==2) begin
            arithmetic(32'h402081b3,3,5,0,0,32'hfffffffe,1);
            arithmetic(32'h0020a1b3,32'h80000000,1,0,0,1,1);
            arithmetic(32'h0020b1b3,0,32'hffffffff,0,0,1,1);
            arithmetic(32'h2020e1b3,3,5,0,0,29,1);
            arithmetic(32'h0020c1b3,32'hf0f00ff0,32'h00ff0f0f,0,0,32'hf00f00ff,1);
            arithmetic(32'hfff08193,3,5,32'hffffffff,0,2,1);
        end
        // A projected special DIV can wait in the existing EX when an older
        // asynchronous result still occupies the kernel completion register.
        @(negedge clk_i); id0_valid_i=1; id0_source1_data_i=89; id0_source2_data_i=0;
        execute0_valid_i=0; execute0_source1_select_i=1; execute0_source2_select_i=1;
        tick(); @(negedge clk_i); id0_valid_i=0; execute0_valid_i=1;
        execute0_class_i=5; execute0_late_i=0; div_req_ready_i=0;
        #1; if (!pipeline_stall_o || ex0_fire_o) $fatal(1,"DIV entry wait missing");
        tick(); @(negedge clk_i); div_req_ready_i=1;
        #1; if (pipeline_stall_o || !ex0_fire_o || ex0_src1_o!=89)
            $fatal(1,"DIV entry wait lost operands");
        tick(); @(negedge clk_i); execute0_valid_i=0; tick();
        // Cancellation releases a blocked consumer without completing it.
        @(negedge clk_i); execute0_valid_i=1; execute0_tag_i=3;
        execute0_class_i=0; execute0_load_i=0;
        execute0_source1_select_i=ISSUE_WIDTH==2 ? 6'd2 : 6'd32;
        tick();
        @(negedge clk_i); cancel_valid_i=1; cancel_tag_i=3;
        #1; if (ex0_fire_o) $fatal(1,"canceled EX executed");
        tick(); execute0_valid_i=0; #1;
        if (pipeline_stall_o) $fatal(1,"canceled ID/EX did not release after its edge");
        if (pipeline0_complete_valid_o) $fatal(1,"canceled completion");
        $display("PASS CPU2 ALU width=%0d format=%h",ISSUE_WIDTH,FPU_FORMAT);
        $finish;
    end
endmodule
