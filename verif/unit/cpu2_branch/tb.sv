// R1 EX/MEM branch oracle: oldest registered redirect, shared compare and RAS action.
module tb #(parameter ISSUE_WIDTH=2, parameter [31:0] FPU_FORMAT="NONE");
    localparam T=ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3;
    localparam SID=ISSUE_WIDTH==2||FPU_FORMAT=="FD"?6:5;
    logic clk_i;
    logic rst_n_i;
    logic [T-1:0] age_head_i;
    logic cancel_valid_i;
    logic [T-1:0] cancel_tag_i;
    wire [32-1:0] ex_branch_target_o;
    wire [32-1:0] ex_branch_link_o;
    wire ex_branch_exception_o;
    wire mem_branch_exception_o;
    logic ex0_fire_i;
    logic [T-1:0] ex0_tag_i;
    logic [32-1:0] ex0_pc_i;
    logic [32-1:0] ex0_instr_i;
    logic [32-1:0] ex0_imm_i;
    logic ex0_late_i;
    logic ex0_exception_i;
    logic [32-1:0] ex0_src1_i;
    logic [3-1:0] ex0_compare_i;
    logic ex0_predict_taken_i;
    logic [32-1:0] id0_predict_target_i;
    logic id0_valid_i;
    logic [SID-1:0] ex0_sid_i;
    logic mem0_valid_i;
    logic [T-1:0] mem0_tag_i;
    logic mem0_branch_ready_i;
    logic [32-1:0] mem0_branch_target_i;
    logic [3-1:0] mem0_compare_i;
    logic ex1_fire_i;
    logic [T-1:0] ex1_tag_i;
    logic [32-1:0] ex1_pc_i;
    logic [32-1:0] ex1_instr_i;
    logic [32-1:0] ex1_imm_i;
    logic ex1_late_i;
    logic ex1_exception_i;
    logic [32-1:0] ex1_src1_i;
    logic [3-1:0] ex1_compare_i;
    logic ex1_predict_taken_i;
    logic [32-1:0] id1_predict_target_i;
    logic id1_valid_i;
    logic [SID-1:0] ex1_sid_i;
    logic mem1_valid_i;
    logic [T-1:0] mem1_tag_i;
    logic mem1_branch_ready_i;
    logic [32-1:0] mem1_branch_target_i;
    logic [3-1:0] mem1_compare_i;
    wire ex_predict_train_valid_o;
    wire [T-1:0] ex_predict_train_tag_o;
    wire [32-1:0] ex_predict_train_pc_o;
    wire ex_predict_train_taken_o;
    wire [32-1:0] ex_predict_train_target_o;
    wire [3-1:0] ex_predict_train_type_o;
    wire ex_predict_train_prediction_o;
    wire [SID-1:0] snapshot_ex_sid_o;
    wire mem_predict_train_valid_o;
    wire [T-1:0] mem_predict_train_tag_o;
    wire [32-1:0] mem_predict_train_pc_o;
    wire mem_predict_train_taken_o;
    wire [32-1:0] mem_predict_train_target_o;
    wire [3-1:0] mem_predict_train_type_o;
    wire mem_predict_train_prediction_o;
    wire [SID-1:0] snapshot_mem_sid_o;
    wire branch_redirect_valid_o;
    wire [T-1:0] branch_redirect_tag_o;
    wire [32-1:0] branch_redirect_pc_o;
    wire [SID-1:0] branch_redirect_sid_o;
    wire branch_redirect_ras_pop_o;
    wire branch_redirect_ras_push_o;
    wire [32-1:0] branch_redirect_link_o;
    wire [32-1:0] trace_branch_pc_o;
    wire [2-1:0] trace_branch_stage_o;
    wire [2-1:0] trace_branch_cause_o;
    wire [2-1:0] debug_mem_valid_o;
    initial clk_i=0;
    always #5 clk_i <= ~clk_i;
    edrv32_cpu2_branch #(.ISSUE_WIDTH(ISSUE_WIDTH), .FPU_FORMAT(FPU_FORMAT)) dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .age_head_i(age_head_i),
        .cancel_valid_i(cancel_valid_i),
        .cancel_tag_i(cancel_tag_i),
        .ex_branch_target_o(ex_branch_target_o),
        .ex_branch_link_o(ex_branch_link_o),
        .ex_branch_exception_o(ex_branch_exception_o),
        .mem_branch_exception_o(mem_branch_exception_o),
        .ex0_fire_i(ex0_fire_i),
        .ex0_valid_i(ex0_fire_i),
        .ex0_tag_i(ex0_tag_i),
        .ex0_pc_i(ex0_pc_i),
        .ex0_instr_i(ex0_instr_i),
        .ex0_imm_i(ex0_imm_i),
        .ex0_late_i(ex0_late_i),
        .ex0_exception_i(ex0_exception_i),
        .ex0_src1_i(ex0_src1_i),
        .ex0_compare_i(ex0_compare_i),
        .ex0_predict_taken_i(ex0_predict_taken_i),
        .id0_predict_target_i(id0_predict_target_i),
        .id0_valid_i(id0_valid_i),
        .ex0_sid_i(ex0_sid_i),
        .mem0_valid_i(mem0_valid_i),
        .mem0_tag_i(mem0_tag_i),
        .mem0_branch_ready_i(mem0_branch_ready_i),
        .mem0_branch_target_i(mem0_branch_target_i),
        .mem0_compare_i(mem0_compare_i),
        .ex1_fire_i(ex1_fire_i),
        .ex1_valid_i(ex1_fire_i),
        .ex1_tag_i(ex1_tag_i),
        .ex1_pc_i(ex1_pc_i),
        .ex1_instr_i(ex1_instr_i),
        .ex1_imm_i(ex1_imm_i),
        .ex1_late_i(ex1_late_i),
        .ex1_exception_i(ex1_exception_i),
        .ex1_src1_i(ex1_src1_i),
        .ex1_compare_i(ex1_compare_i),
        .ex1_predict_taken_i(ex1_predict_taken_i),
        .id1_predict_target_i(id1_predict_target_i),
        .id1_valid_i(id1_valid_i),
        .ex1_sid_i(ex1_sid_i),
        .mem1_valid_i(mem1_valid_i),
        .mem1_tag_i(mem1_tag_i),
        .mem1_branch_ready_i(mem1_branch_ready_i),
        .mem1_branch_target_i(mem1_branch_target_i),
        .mem1_compare_i(mem1_compare_i),
        .ex_predict_train_valid_o(ex_predict_train_valid_o),
        .ex_predict_train_tag_o(ex_predict_train_tag_o),
        .ex_predict_train_pc_o(ex_predict_train_pc_o),
        .ex_predict_train_taken_o(ex_predict_train_taken_o),
        .ex_predict_train_target_o(ex_predict_train_target_o),
        .ex_predict_train_type_o(ex_predict_train_type_o),
        .ex_predict_train_prediction_o(ex_predict_train_prediction_o),
        .snapshot_ex_sid_o(snapshot_ex_sid_o),
        .mem_predict_train_valid_o(mem_predict_train_valid_o),
        .mem_predict_train_tag_o(mem_predict_train_tag_o),
        .mem_predict_train_pc_o(mem_predict_train_pc_o),
        .mem_predict_train_taken_o(mem_predict_train_taken_o),
        .mem_predict_train_target_o(mem_predict_train_target_o),
        .mem_predict_train_type_o(mem_predict_train_type_o),
        .mem_predict_train_prediction_o(mem_predict_train_prediction_o),
        .snapshot_mem_sid_o(snapshot_mem_sid_o),
        .branch_redirect_valid_o(branch_redirect_valid_o),
        .branch_redirect_tag_o(branch_redirect_tag_o),
        .branch_redirect_pc_o(branch_redirect_pc_o),
        .branch_redirect_sid_o(branch_redirect_sid_o),
        .branch_redirect_ras_pop_o(branch_redirect_ras_pop_o),
        .branch_redirect_ras_push_o(branch_redirect_ras_push_o),
        .branch_redirect_link_o(branch_redirect_link_o),
        .trace_branch_pc_o(trace_branch_pc_o),
        .trace_branch_stage_o(trace_branch_stage_o),
        .trace_branch_cause_o(trace_branch_cause_o),
        .debug_mem_valid_o(debug_mem_valid_o)
    );
    wire unused_outputs = ^{ex_branch_target_o, ex_branch_link_o, ex_branch_exception_o, mem_branch_exception_o, ex_predict_train_valid_o, ex_predict_train_tag_o, ex_predict_train_pc_o, ex_predict_train_taken_o, ex_predict_train_target_o, ex_predict_train_type_o, ex_predict_train_prediction_o, snapshot_ex_sid_o, mem_predict_train_valid_o, mem_predict_train_tag_o, mem_predict_train_pc_o, mem_predict_train_taken_o, mem_predict_train_target_o, mem_predict_train_type_o, mem_predict_train_prediction_o, snapshot_mem_sid_o, branch_redirect_valid_o, branch_redirect_tag_o, branch_redirect_pc_o, branch_redirect_sid_o, branch_redirect_ras_pop_o, branch_redirect_ras_push_o, branch_redirect_link_o, trace_branch_pc_o, trace_branch_stage_o, trace_branch_cause_o, debug_mem_valid_o};
    task tick; @(posedge clk_i); #1; endtask
    task reset;
        @(negedge clk_i); rst_n_i=0;
        age_head_i='0;
        cancel_valid_i='0;
        cancel_tag_i='0;
        ex0_fire_i='0;
        ex0_tag_i='0;
        ex0_pc_i='0;
        ex0_instr_i='0;
        ex0_imm_i='0;
        ex0_late_i='0;
        ex0_exception_i='0;
        ex0_src1_i='0;
        ex0_compare_i='0;
        ex0_predict_taken_i='0;
        id0_predict_target_i='0; id0_valid_i=0;
        ex0_sid_i='0;
        mem0_valid_i='0;
        mem0_tag_i='0;
        mem0_branch_ready_i='0;
        mem0_branch_target_i='0;
        mem0_compare_i='0;
        ex1_fire_i='0;
        ex1_tag_i='0;
        ex1_pc_i='0;
        ex1_instr_i='0;
        ex1_imm_i='0;
        ex1_late_i='0;
        ex1_exception_i='0;
        ex1_src1_i='0;
        ex1_compare_i='0;
        ex1_predict_taken_i='0;
        id1_predict_target_i='0; id1_valid_i=0;
        ex1_sid_i='0;
        mem1_valid_i='0;
        mem1_tag_i='0;
        mem1_branch_ready_i='0;
        mem1_branch_target_i='0;
        mem1_compare_i='0;
        repeat (2) tick();
        @(negedge clk_i); rst_n_i=1; id0_valid_i=1; id1_valid_i=1;
        tick(); @(negedge clk_i); id0_valid_i=0; id1_valid_i=0;
    endtask
    initial begin
        rst_n_i=0; reset();
        ex0_fire_i=1; ex0_tag_i=1; ex0_pc_i=32'h1000;
        ex0_instr_i=32'h00208463; ex0_imm_i=8; ex0_compare_i=1; ex0_sid_i=5;
        #1; if (!ex_predict_train_valid_o || !ex_predict_train_taken_o ||
            ex_predict_train_target_o!=32'h1008 || snapshot_ex_sid_o!=5)
            $fatal(1,"EX resolve and snapshot SID");
        if (branch_redirect_valid_o) $fatal(1,"combinational redirect");
        tick();
        if (!branch_redirect_valid_o || branch_redirect_pc_o!=32'h1008 ||
            branch_redirect_sid_o!=5 || trace_branch_stage_o!=2)
            $fatal(1,"registered EX redirect");
        @(negedge clk_i); ex0_fire_i=0; tick();
        if (branch_redirect_valid_o) $fatal(1,"redirect valid must pulse");
        @(negedge clk_i); ex0_fire_i=1; ex0_instr_i=32'h00008067;
        ex0_src1_i=32'h2001; ex0_imm_i=4;
        #1; if (ex_branch_target_o!=32'h2004 || ex_predict_train_type_o!=4)
            $fatal(1,"JALR target or return classification");
        tick();
        if (!branch_redirect_ras_pop_o || branch_redirect_ras_push_o ||
            branch_redirect_link_o!=32'h1004)
            $fatal(1,"return RAS action");
        @(negedge clk_i); ex0_instr_i=32'h000082e7; #1;
        if (ex_predict_train_type_o!=5) $fatal(1,"coroutine classification");
        tick();
        if (!branch_redirect_ras_pop_o || !branch_redirect_ras_push_o)
            $fatal(1,"coroutine RAS action");
        @(negedge clk_i); ex0_instr_i=32'h000080e7; #1;
        if (ex_predict_train_type_o!=3) $fatal(1,"same-link JALR push classification");
        tick();
        if (branch_redirect_ras_pop_o || !branch_redirect_ras_push_o)
            $fatal(1,"same-link JALR must push only");
        reset(); ex0_fire_i=1; ex0_tag_i=1; ex0_pc_i=32'h1000;
        ex0_instr_i=32'h0000006f; ex0_imm_i=2; #1;
        if (!ex_branch_exception_o || ex_predict_train_valid_o)
            $fatal(1,"misaligned taken jump");
        tick();
        if (branch_redirect_valid_o) $fatal(1,"fault must redirect at commit");
        reset(); ex0_fire_i=1; ex0_instr_i=32'h00000013;
        ex0_pc_i=32'h3000; ex0_predict_taken_i=1; tick();
        if (!branch_redirect_valid_o || branch_redirect_pc_o!=32'h3004 ||
            trace_branch_cause_o!=3 || ex_predict_train_valid_o)
            $fatal(1,"non-control predicted-taken recovery");
        reset(); ex0_fire_i=1; ex0_instr_i=32'h0000006f;
        ex0_tag_i=2; cancel_valid_i=1; cancel_tag_i=2; #1;
        if (ex_predict_train_valid_o) $fatal(1,"canceled training");
        tick();
        if (branch_redirect_valid_o) $fatal(1,"canceled redirect");
        if (ISSUE_WIDTH==2) begin
            reset(); ex1_fire_i=1; ex1_tag_i=3; ex1_pc_i=32'h4000;
            ex1_instr_i=32'h00208463; ex1_imm_i=8; ex1_late_i=1; ex1_sid_i=9;
            #1; if (ex_predict_train_valid_o) $fatal(1,"late branch resolved in EX");
            tick();
            @(negedge clk_i); ex1_fire_i=0; mem1_valid_i=1; mem1_tag_i=3;
            mem1_branch_target_i=32'h4008; mem1_compare_i=1;
            #1; if (mem_predict_train_valid_o || debug_mem_valid_o!=2)
                $fatal(1,"late branch must retain metadata during operand wait");
            tick();
            @(negedge clk_i); mem1_branch_ready_i=1;
            ex0_fire_i=1; ex0_tag_i=4; ex0_instr_i=32'h0000006f;
            ex0_pc_i=32'h5000; ex0_imm_i=16; #1;
            if (!mem_predict_train_valid_o || snapshot_mem_sid_o!=9 ||
                ex_predict_train_valid_o) $fatal(1,"old MEM redirect suppresses young training");
            tick();
            if (!branch_redirect_valid_o || branch_redirect_tag_o!=3 ||
                branch_redirect_pc_o!=32'h4008 || trace_branch_stage_o!=3)
                $fatal(1,"MEM redirect must win over younger EX");
        end
        $display("PASS CPU2 branch width=%0d format=%h",ISSUE_WIDTH,FPU_FORMAT);
        $finish;
    end
endmodule
