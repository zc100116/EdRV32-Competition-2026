// File: tb.sv; Spec: cpu-v2-testplan CV09/CV10 and R1 result-port collisions.
// Independent checks of allocation, all-write acceptance, exceptions and device data readiness.
module check_completion #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (output reg finished);
    localparam T = ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3;
    localparam N = 1 << T;
    localparam B = FPU_FORMAT == "FD" ? 64 : 32;
    localparam SID = 6;
    logic clk_i;
    logic rst_n_i;
    logic lsu_async_complete_valid_i;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] lsu_async_complete_tag_i;
    logic [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] lsu_async_complete_data_i;
    wire unused_lsu_async_complete_ready_o;
    logic div_complete_valid_i;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] div_complete_tag_i;
    logic [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] div_complete_data_i;
    wire unused_div_complete_ready_o;
    logic fp_resp_valid_i;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] fp_resp_tag_i;
    logic [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] fp_resp_data_i;
    wire unused_fp_resp_ready_o;
    logic lsu_async_complete_exception_i;
    logic [4-1:0] lsu_async_complete_cause_i;
    logic [32-1:0] lsu_async_complete_tval_i;
    logic lsu_async_complete_device_i;
    logic [4:0] fp_resp_flags_i;
    wire unused_async_forward_valid_o;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] unused_async_forward_tag_o;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] unused_async_forward_data_o;
    logic allocate_valid_i;
    logic [2-1:0] allocate_count_i;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)+1-1:0] unused_allocate_credit_o;
    logic [2-1:0] retire_count_i;
    logic commit_cancel_valid_i;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] commit_cancel_tag_i;
    logic branch_redirect_valid_i;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] branch_redirect_tag_i;
    logic [6-1:0] branch_redirect_sid_i;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] unused_age_head_o;
    wire unused_cancel_valid_o;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] unused_cancel_tag_o;
    wire [2-1:0] unused_snapshot_retire_group_count_o;
    wire unused_snapshot_cancel_valid_o;
    wire unused_snapshot_cancel_all_o;
    wire [6-1-1:0] unused_snapshot_cancel_gid_o;
    wire unused_snapshot_cancel_keep_group_o;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] allocate0_tag_i;
    logic [32-1:0] allocate0_pc_i;
    logic [32-1:0] allocate0_instr_i;
    logic [5-1:0] allocate0_rd_i;
    wire [T:0] cancel_stale_count_o;
    logic [2-1:0] allocate0_dest_i;
    logic allocate0_store_i;
    logic allocate0_divide_i;
    logic allocate0_double_beat_i;
    logic [6-1:0] allocate0_sid_i;
    logic allocate0_group_last_i;
    wire unused_head0_valid_o;
    wire unused_head0_done_o;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] unused_head0_tag_o;
    wire [32-1:0] unused_head0_pc_o;
    wire [32-1:0] unused_head0_trace_instr_o;
    wire [4-1:0] unused_head0_kind_o;
    wire [5-1:0] unused_head0_rd_o;
    wire [2-1:0] unused_head0_dest_o;
    wire unused_head0_store_o;
    wire unused_head0_divide_o;
    wire unused_head0_double_beat_o;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] unused_head0_data_o;
    wire [5-1:0] unused_head0_flags_o;
    wire unused_head0_exception_o;
    wire [4-1:0] unused_head0_cause_o;
    wire [32-1:0] unused_head0_tval_o;
    wire unused_head0_device_o;
    wire [32-1:0] unused_head0_mem_addr_o;
    wire [64-1:0] unused_head0_mem_data_o;
    wire [8-1:0] unused_head0_mem_mask_o;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] allocate1_tag_i;
    logic [32-1:0] allocate1_pc_i;
    logic [32-1:0] allocate1_instr_i;
    logic [5-1:0] allocate1_rd_i;
    logic [2-1:0] allocate1_dest_i;
    logic allocate1_store_i;
    logic allocate1_divide_i;
    logic allocate1_double_beat_i;
    logic [6-1:0] allocate1_sid_i;
    logic allocate1_group_last_i;
    wire unused_head1_valid_o;
    wire unused_head1_done_o;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] unused_head1_tag_o;
    wire [32-1:0] unused_head1_pc_o;
    wire [32-1:0] unused_head1_trace_instr_o;
    wire [4-1:0] unused_head1_kind_o;
    wire [5-1:0] unused_head1_rd_o;
    wire [2-1:0] unused_head1_dest_o;
    wire unused_head1_store_o;
    wire unused_head1_divide_o;
    wire unused_head1_double_beat_o;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] unused_head1_data_o;
    wire [5-1:0] unused_head1_flags_o;
    wire unused_head1_exception_o;
    wire [4-1:0] unused_head1_cause_o;
    wire [32-1:0] unused_head1_tval_o;
    wire unused_head1_device_o;
    wire [32-1:0] unused_head1_mem_addr_o;
    wire [64-1:0] unused_head1_mem_data_o;
    wire [8-1:0] unused_head1_mem_mask_o;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source0_tag_i;
    logic source0_valid_i;
    wire unused_source0_ready_o;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] unused_source0_data_o;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source1_tag_i;
    logic source1_valid_i;
    wire unused_source1_ready_o;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] unused_source1_data_o;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source2_tag_i;
    logic source2_valid_i;
    wire unused_source2_ready_o;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] unused_source2_data_o;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source3_tag_i;
    logic source3_valid_i;
    wire unused_source3_ready_o;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] unused_source3_data_o;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] source4_tag_i;
    logic source4_valid_i;
    wire unused_source4_ready_o;
    wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] unused_source4_data_o;
    logic pipeline0_complete_valid_i;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] pipeline0_complete_tag_i;
    logic [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] pipeline0_complete_data_i;
    logic pipeline0_complete_exception_i;
    logic [4-1:0] pipeline0_complete_cause_i;
    logic [32-1:0] pipeline0_complete_tval_i;
    logic pipeline1_complete_valid_i;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] pipeline1_complete_tag_i;
    logic [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] pipeline1_complete_data_i;
    logic pipeline1_complete_exception_i;
    logic [4-1:0] pipeline1_complete_cause_i;
    logic [32-1:0] pipeline1_complete_tval_i;
    logic mul_complete_valid_i;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] mul_complete_tag_i;
    logic [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] mul_complete_data_i;
    logic lsu_trace_valid_i;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)-1:0] lsu_trace_tag_i;
    logic [32-1:0] lsu_trace_addr_i;
    initial clk_i = 0;
    always #5 clk_i <= ~clk_i;
    edrv32_cpu2_completion #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) dut (
        .memory_match_i({1'b0,
            (pipeline0_complete_valid_i && !pipeline0_complete_exception_i) ||
            (pipeline1_complete_valid_i && !pipeline1_complete_exception_i)}),
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .lsu_async_complete_valid_i(lsu_async_complete_valid_i),
        .lsu_async_complete_tag_i(lsu_async_complete_tag_i),
        .lsu_async_complete_data_i(lsu_async_complete_data_i),
        .lsu_async_complete_ready_o(unused_lsu_async_complete_ready_o),
        .div_complete_valid_i(div_complete_valid_i),
        .div_complete_tag_i(div_complete_tag_i),
        .div_complete_data_i(div_complete_data_i),
        .div_complete_ready_o(unused_div_complete_ready_o),
        .fp_resp_valid_i(fp_resp_valid_i),
        .fp_resp_tag_i(fp_resp_tag_i),
        .fp_resp_data_i(fp_resp_data_i),
        .fp_resp_ready_o(unused_fp_resp_ready_o),
        .lsu_async_complete_exception_i(lsu_async_complete_exception_i),
        .lsu_async_complete_cause_i(lsu_async_complete_cause_i),
        .lsu_async_complete_tval_i(lsu_async_complete_tval_i),
        .lsu_async_complete_device_i(lsu_async_complete_device_i),
        .fp_resp_flags_i(fp_resp_flags_i),
        .async_forward_valid_o(unused_async_forward_valid_o),
        .async_forward_tag_o(unused_async_forward_tag_o),
        .async_forward_data_o(unused_async_forward_data_o),
        .allocate_valid_i(allocate_valid_i),
        .allocate_count_i(allocate_count_i),
        .allocate_credit_o(unused_allocate_credit_o),
        .retire_count_i(retire_count_i),
        .commit_cancel_valid_i(commit_cancel_valid_i),
        .commit_cancel_tag_i(commit_cancel_tag_i),
        .branch_redirect_valid_i(branch_redirect_valid_i),
        .branch_redirect_tag_i(branch_redirect_tag_i),
        .branch_redirect_sid_i(branch_redirect_sid_i),
        .age_head_o(unused_age_head_o),
        .cancel_valid_o(unused_cancel_valid_o),
        .cancel_tag_o(unused_cancel_tag_o),
        .cancel_stale_count_o(cancel_stale_count_o),
        .snapshot_retire_group_count_o(unused_snapshot_retire_group_count_o),
        .snapshot_cancel_valid_o(unused_snapshot_cancel_valid_o),
        .snapshot_cancel_all_o(unused_snapshot_cancel_all_o),
        .snapshot_cancel_gid_o(unused_snapshot_cancel_gid_o),
        .snapshot_cancel_keep_group_o(unused_snapshot_cancel_keep_group_o),
        .allocate0_tag_i(allocate0_tag_i),
        .allocate0_pc_i(allocate0_pc_i),
        .allocate0_instr_i(allocate0_instr_i),
        .allocate0_rd_i(allocate0_rd_i),
        .allocate0_dest_i(allocate0_dest_i),
        .allocate0_store_i(allocate0_store_i),
        .allocate0_divide_i(allocate0_divide_i),
        .allocate0_double_beat_i(allocate0_double_beat_i),
        .allocate0_sid_i(allocate0_sid_i),
        .allocate0_group_last_i(allocate0_group_last_i),
        .head0_valid_o(unused_head0_valid_o),
        .head0_done_o(unused_head0_done_o),
        .head0_tag_o(unused_head0_tag_o),
        .head0_pc_o(unused_head0_pc_o),
        .head0_trace_instr_o(unused_head0_trace_instr_o),
        .head0_kind_o(unused_head0_kind_o),
        .head0_rd_o(unused_head0_rd_o),
        .head0_dest_o(unused_head0_dest_o),
        .head0_store_o(unused_head0_store_o),
        .head0_divide_o(unused_head0_divide_o),
        .head0_double_beat_o(unused_head0_double_beat_o),
        .head0_data_o(unused_head0_data_o),
        .head0_flags_o(unused_head0_flags_o),
        .head0_exception_o(unused_head0_exception_o),
        .head0_cause_o(unused_head0_cause_o),
        .head0_tval_o(unused_head0_tval_o),
        .head0_device_o(unused_head0_device_o),
        .head0_mem_addr_o(unused_head0_mem_addr_o),
        .head0_mem_data_o(unused_head0_mem_data_o),
        .head0_mem_mask_o(unused_head0_mem_mask_o),
        .allocate1_tag_i(allocate1_tag_i),
        .allocate1_pc_i(allocate1_pc_i),
        .allocate1_instr_i(allocate1_instr_i),
        .allocate1_rd_i(allocate1_rd_i),
        .allocate1_dest_i(allocate1_dest_i),
        .allocate1_store_i(allocate1_store_i),
        .allocate1_divide_i(allocate1_divide_i),
        .allocate1_double_beat_i(allocate1_double_beat_i),
        .allocate1_sid_i(allocate1_sid_i),
        .allocate1_group_last_i(allocate1_group_last_i),
        .head1_valid_o(unused_head1_valid_o),
        .head1_done_o(unused_head1_done_o),
        .head1_tag_o(unused_head1_tag_o),
        .head1_pc_o(unused_head1_pc_o),
        .head1_trace_instr_o(unused_head1_trace_instr_o),
        .head1_kind_o(unused_head1_kind_o),
        .head1_rd_o(unused_head1_rd_o),
        .head1_dest_o(unused_head1_dest_o),
        .head1_store_o(unused_head1_store_o),
        .head1_divide_o(unused_head1_divide_o),
        .head1_double_beat_o(unused_head1_double_beat_o),
        .head1_data_o(unused_head1_data_o),
        .head1_flags_o(unused_head1_flags_o),
        .head1_exception_o(unused_head1_exception_o),
        .head1_cause_o(unused_head1_cause_o),
        .head1_tval_o(unused_head1_tval_o),
        .head1_device_o(unused_head1_device_o),
        .head1_mem_addr_o(unused_head1_mem_addr_o),
        .head1_mem_data_o(unused_head1_mem_data_o),
        .head1_mem_mask_o(unused_head1_mem_mask_o),
        .source0_tag_i(source0_tag_i),
        .source0_valid_i(source0_valid_i),
        .source0_ready_o(unused_source0_ready_o),
        .source0_data_o(unused_source0_data_o),
        .source1_tag_i(source1_tag_i),
        .source1_valid_i(source1_valid_i),
        .source1_ready_o(unused_source1_ready_o),
        .source1_data_o(unused_source1_data_o),
        .source2_tag_i(source2_tag_i),
        .source2_valid_i(source2_valid_i),
        .source2_ready_o(unused_source2_ready_o),
        .source2_data_o(unused_source2_data_o),
        .source3_tag_i(source3_tag_i),
        .source3_valid_i(source3_valid_i),
        .source3_ready_o(unused_source3_ready_o),
        .source3_data_o(unused_source3_data_o),
        .source4_tag_i(source4_tag_i),
        .source4_valid_i(source4_valid_i),
        .source4_ready_o(unused_source4_ready_o),
        .source4_data_o(unused_source4_data_o),
        .pipeline0_complete_context_i({
            pipeline0_complete_valid_i && !pipeline0_complete_exception_i,
            pipeline0_complete_valid_i && pipeline0_complete_exception_i}),
        .pipeline0_complete_tag_i(pipeline0_complete_tag_i),
        .pipeline0_complete_data_i(pipeline0_complete_data_i),
        .pipeline0_complete_exception_i(pipeline0_complete_exception_i),
        .pipeline0_complete_cause_i(pipeline0_complete_cause_i),
        .pipeline0_complete_tval_i(pipeline0_complete_tval_i),
        .pipeline1_complete_context_i({
            pipeline1_complete_valid_i && !pipeline1_complete_exception_i,
            pipeline1_complete_valid_i && pipeline1_complete_exception_i}),
        .pipeline1_complete_tag_i(pipeline1_complete_tag_i),
        .pipeline1_complete_data_i(pipeline1_complete_data_i),
        .pipeline1_complete_exception_i(pipeline1_complete_exception_i),
        .pipeline1_complete_cause_i(pipeline1_complete_cause_i),
        .pipeline1_complete_tval_i(pipeline1_complete_tval_i),
        .mul_complete_valid_i(mul_complete_valid_i),
        .mul_complete_tag_i(mul_complete_tag_i),
        .mul_complete_data_i(mul_complete_data_i),
        .lsu_trace_valid_i(lsu_trace_valid_i),
        .lsu_trace_tag_i(lsu_trace_tag_i),
        .lsu_trace_addr_i(lsu_trace_addr_i)
    );
    task tick;
        @(posedge clk_i);
        #1;
    endtask
    task check(input bit condition, input string message);
        if (!condition)
            $fatal(1, "width=%0d format=%s: %s at %0t", ISSUE_WIDTH, FPU_FORMAT,
                message, $time);
    endtask
    task allocate_one(input integer tag_value, input integer sid_value,
        input bit last_word, input bit device_load, input bit writes_rf = 1);
        @(negedge clk_i);
        allocate_valid_i = 1;
        allocate_count_i = 1;
        allocate0_tag_i = T'(tag_value);
        allocate1_tag_i = T'(tag_value+1);
        allocate0_pc_i = 32'h80000000+32'(tag_value*4);
        allocate0_instr_i = device_load ? 32'h00000083 : 32'h00100093;
        allocate0_rd_i = 5'(tag_value+1);
        allocate0_dest_i = writes_rf ? 1 : 0;
        allocate0_sid_i = SID'(sid_value);
        allocate0_group_last_i = last_word;
        #1;
        tick();
        allocate_valid_i = 0;
        allocate0_tag_i = T'(tag_value+1);
        allocate1_tag_i = T'(tag_value+2);
    endtask
    task clear_results;
        pipeline0_complete_valid_i = 0;
        pipeline1_complete_valid_i = 0;
        mul_complete_valid_i = 0;
        lsu_async_complete_valid_i = 0;
        div_complete_valid_i = 0;
        fp_resp_valid_i = 0;
        pipeline0_complete_exception_i = 0;
        pipeline1_complete_exception_i = 0;
        lsu_async_complete_exception_i = 0;
        lsu_async_complete_device_i = 0;
        lsu_trace_valid_i = 0;
    endtask
    task reset_exception_case(input integer head_value);
        @(negedge clk_i);
        clear_results();
        retire_count_i = 0;
        allocate_valid_i = 0;
        commit_cancel_valid_i = 0;
        branch_redirect_valid_i = 0;
        rst_n_i = 0;
        tick();
        @(negedge clk_i); rst_n_i = 1;
        for (int tag_value = 0; tag_value < head_value; tag_value++) begin
            allocate_one(tag_value, 2*tag_value, 1, 0);
            @(negedge clk_i);
            pipeline0_complete_valid_i = 1;
            pipeline0_complete_tag_i = T'(tag_value);
            tick();
            clear_results();
            @(negedge clk_i); retire_count_i = 1;
            tick();
            retire_count_i = 0;
        end
        for (int offset = 0; offset < 3; offset++)
            allocate_one((head_value+offset)%N, 2*offset, 1, 0);
    endtask
    task exception_result(input integer port_value, input integer tag_value);
        case (port_value)
            0: begin
                pipeline0_complete_valid_i = 1;
                pipeline0_complete_tag_i = T'(tag_value);
                pipeline0_complete_exception_i = 1;
                pipeline0_complete_cause_i = 2;
                pipeline0_complete_tval_i = 32'h110;
            end
            1: begin
                pipeline1_complete_valid_i = 1;
                pipeline1_complete_tag_i = T'(tag_value);
                pipeline1_complete_exception_i = 1;
                pipeline1_complete_cause_i = 0;
                pipeline1_complete_tval_i = 32'h220;
            end
            default: begin
                lsu_async_complete_valid_i = 1;
                lsu_async_complete_tag_i = T'(tag_value);
                lsu_async_complete_exception_i = 1;
                lsu_async_complete_cause_i = 5;
                lsu_async_complete_tval_i = 32'h330;
            end
        endcase
    endtask
    task query(input integer tag_value, input logic [B-1:0] expected);
        source0_valid_i = 1;
        source0_tag_i = T'(tag_value);
        #1;
        check(unused_source0_ready_o && unused_source0_data_o === expected,
            "completed tag source read");
    endtask
    integer n;
    integer expected_async;
    initial begin
        finished = 0;
        rst_n_i = '0;
        lsu_async_complete_valid_i = '0;
        lsu_async_complete_tag_i = '0;
        lsu_async_complete_data_i = '0;
        div_complete_valid_i = '0;
        div_complete_tag_i = '0;
        div_complete_data_i = '0;
        fp_resp_valid_i = '0;
        fp_resp_tag_i = '0;
        fp_resp_data_i = '0;
        lsu_async_complete_exception_i = '0;
        lsu_async_complete_cause_i = '0;
        lsu_async_complete_tval_i = '0;
        lsu_async_complete_device_i = '0;
        fp_resp_flags_i = '0;
        allocate_valid_i = '0;
        allocate_count_i = '0;
        retire_count_i = '0;
        commit_cancel_valid_i = '0;
        commit_cancel_tag_i = '0;
        branch_redirect_valid_i = '0;
        branch_redirect_tag_i = '0;
        branch_redirect_sid_i = '0;
        allocate0_tag_i = '0;
        allocate0_pc_i = '0;
        allocate0_instr_i = '0;
        allocate0_rd_i = '0;
        allocate0_dest_i = '0;
        allocate0_store_i = '0;
        allocate0_divide_i = '0;
        allocate0_double_beat_i = '0;
        allocate0_sid_i = '0;
        allocate0_group_last_i = '0;
        allocate1_tag_i = '0;
        allocate1_pc_i = '0;
        allocate1_instr_i = '0;
        allocate1_rd_i = '0;
        allocate1_dest_i = '0;
        allocate1_store_i = '0;
        allocate1_divide_i = '0;
        allocate1_double_beat_i = '0;
        allocate1_sid_i = '0;
        allocate1_group_last_i = '0;
        source0_tag_i = '0;
        source0_valid_i = '0;
        source1_tag_i = '0;
        source1_valid_i = '0;
        source2_tag_i = '0;
        source2_valid_i = '0;
        source3_tag_i = '0;
        source3_valid_i = '0;
        source4_tag_i = '0;
        source4_valid_i = '0;
        pipeline0_complete_valid_i = '0;
        pipeline0_complete_tag_i = '0;
        pipeline0_complete_data_i = '0;
        pipeline0_complete_exception_i = '0;
        pipeline0_complete_cause_i = '0;
        pipeline0_complete_tval_i = '0;
        pipeline1_complete_valid_i = '0;
        pipeline1_complete_tag_i = '0;
        pipeline1_complete_data_i = '0;
        pipeline1_complete_exception_i = '0;
        pipeline1_complete_cause_i = '0;
        pipeline1_complete_tval_i = '0;
        mul_complete_valid_i = '0;
        mul_complete_tag_i = '0;
        mul_complete_data_i = '0;
        lsu_trace_valid_i = '0;
        lsu_trace_tag_i = '0;
        lsu_trace_addr_i = '0;
        tick();
        @(negedge clk_i);
        rst_n_i = 1;
        check(unused_allocate_credit_o == N, "reset credit");
        for (n = 0; n < 7; n = n+1)
            allocate_one(n, 2*n, 1, 0);
        @(negedge clk_i);
        pipeline0_complete_valid_i = 1;
        pipeline0_complete_tag_i = 0;
        pipeline0_complete_data_i = B'(32'h1111);
        pipeline1_complete_valid_i = ISSUE_WIDTH == 2;
        pipeline1_complete_tag_i = 2;
        pipeline1_complete_data_i = B'(32'h2222);
        mul_complete_valid_i = 1;
        mul_complete_tag_i = 4;
        mul_complete_data_i = B'(32'h4444);
        lsu_async_complete_valid_i = 1;
        lsu_async_complete_tag_i = 6;
        lsu_async_complete_data_i = B'(32'h6666);
        #1;
        check(unused_lsu_async_complete_ready_o, "asynchronous write accepted");
        tick();
        clear_results();
        if (ISSUE_WIDTH == 1) begin
            @(negedge clk_i);
            pipeline0_complete_valid_i = 1;
            pipeline0_complete_tag_i = 2;
            pipeline0_complete_data_i = B'(32'h2222);
            tick();
            clear_results();
        end
        query(0, B'(32'h1111));
        query(2, B'(32'h2222));
        query(4, B'(32'h4444));
        query(6, B'(32'h6666));
        check(unused_head0_done_o && unused_head0_data_o == B'(32'h1111),
            "head reads writer zero");
        @(negedge clk_i);
        retire_count_i = 1;
        tick();
        retire_count_i = 0;
        check(unused_head0_tag_o == 1 && unused_head0_pc_o == 32'h80000004,
            "PC bank read after retirement");
        @(negedge clk_i);
        pipeline0_complete_valid_i = 1;
        pipeline0_complete_tag_i = 5;
        pipeline0_complete_exception_i = 1;
        pipeline0_complete_cause_i = 5;
        pipeline0_complete_tval_i = 32'h555;
        lsu_async_complete_valid_i = 1;
        lsu_async_complete_tag_i = 1;
        lsu_async_complete_exception_i = 1;
        lsu_async_complete_cause_i = 2;
        lsu_async_complete_tval_i = 32'h111;
        tick();
        clear_results();
        check(unused_head0_exception_o && unused_head0_cause_o == 2 &&
            unused_head0_tval_o == 32'h111, "oldest exception wins across writers");
        @(negedge clk_i);
        commit_cancel_valid_i = 1;
        commit_cancel_tag_i = 1;
        tick();
        commit_cancel_valid_i = 0;
        check(!unused_head0_valid_o && unused_allocate_credit_o == N, "inclusive cancel");
        allocate_one(1, 2, 1, 1);
        @(negedge clk_i);
        lsu_async_complete_valid_i = 1;
        lsu_async_complete_tag_i = 1;
        lsu_async_complete_device_i = 1;
        lsu_trace_valid_i = 1;
        lsu_trace_tag_i = 1;
        lsu_trace_addr_i = 32'h80002001;
        tick();
        clear_results();
        source0_tag_i = 1;
        #1;
        check(unused_head0_device_o && !unused_head0_done_o && !unused_source0_ready_o &&
            !unused_async_forward_valid_o, "device preparation is not source data");
        @(negedge clk_i);
        lsu_async_complete_valid_i = 1;
        lsu_async_complete_tag_i = 1;
        lsu_async_complete_data_i = B'(32'hffffff81);
        tick();
        clear_results();
        query(1, B'(32'hffffff81));
        check(unused_head0_device_o && unused_head0_done_o &&
            unused_head0_mem_data_o == 64'h81 && unused_head0_mem_mask_o == 1 &&
            unused_head0_mem_addr_o == 32'h80002001 && unused_async_forward_valid_o &&
            unused_async_forward_tag_o == 1, "device final data and byte trace");
        @(negedge clk_i);
        retire_count_i = 1;
        tick();
        retire_count_i = 0;
        allocate_one(2, 4, 0, 0);
        allocate_one(3, 5, 1, 0);
        @(negedge clk_i);
        pipeline0_complete_valid_i = 1;
        pipeline0_complete_tag_i = 2;
        tick();
        clear_results();
        @(negedge clk_i);
        branch_redirect_valid_i = 1;
        branch_redirect_tag_i = 2;
        branch_redirect_sid_i = 4;
        retire_count_i = 1;
        #1;
        check(unused_snapshot_retire_group_count_o == 1 && unused_cancel_valid_o &&
            unused_cancel_tag_o == 3 && unused_snapshot_cancel_gid_o == 2 &&
            unused_snapshot_cancel_keep_group_o, "slot1 cancel closes retiring slot0 group");
        tick();
        retire_count_i = 0;
        branch_redirect_valid_i = 0;
        check(unused_allocate_credit_o == N && unused_age_head_o == 3,
            "branch cancellation and same-edge retirement credit");
        allocate_one(3, 6, 1, 0);
        allocate_one(4, 8, 1, 0);
        allocate_one(5, 10, 1, 0);
        @(negedge clk_i);
        lsu_async_complete_valid_i = 1;
        lsu_async_complete_tag_i = 5;
        lsu_async_complete_data_i = B'(32'h5555);
        div_complete_valid_i = 1;
        div_complete_tag_i = 4;
        div_complete_data_i = B'(32'h4444);
        fp_resp_valid_i = FPU_FORMAT != "NONE";
        fp_resp_tag_i = 3;
        fp_resp_data_i = B'(32'h3333);
        fp_resp_flags_i = 5'h1a;
        for (n = 0; n < (FPU_FORMAT == "NONE" ? 2 : 3); n = n+1) begin
            expected_async = FPU_FORMAT == "NONE" ? 4+n : 3+n;
            #1;
            check(unused_fp_resp_ready_o == (expected_async == 3) &&
                unused_div_complete_ready_o == (expected_async == 4) &&
                unused_lsu_async_complete_ready_o == (expected_async == 5),
                "three-source asynchronous age arbitration");
            tick();
            check(unused_async_forward_valid_o &&
                unused_async_forward_tag_o == T'(expected_async),
                "accepted asynchronous write is registered exactly once");
            if (expected_async == 3) fp_resp_valid_i = 0;
            if (expected_async == 4) div_complete_valid_i = 0;
            if (expected_async == 5) lsu_async_complete_valid_i = 0;
            query(expected_async, B'(32'(expected_async*32'h1111)));
            @(negedge clk_i);
        end
        if (FPU_FORMAT != "NONE")
            check(unused_head0_flags_o == 5'h1a, "FP result flags preserved");
        @(negedge clk_i); clear_results(); rst_n_i=0; tick();
        @(negedge clk_i); rst_n_i=1;
        for (n=0;n<N;n=n+1) allocate_one(n,n*2,1,0);
        check(unused_allocate_credit_o==0,"full ring before last branch redirect");
        @(negedge clk_i); branch_redirect_valid_i=1;
        branch_redirect_tag_i=T'(N-1); branch_redirect_sid_i=SID'((N-1)*2);
        #1; check(!unused_cancel_valid_o && unused_snapshot_cancel_valid_o,
            "full-ring last branch cancels no completion entries");
        tick(); branch_redirect_valid_i=0;
        check(unused_allocate_credit_o==0 && unused_head0_valid_o && unused_age_head_o==0,
            "full-ring empty cancellation preserved all older entries");
        // A conditional redirect does not hold stale behind its own retirement.
        for (int writer=0;writer<2;writer++) begin
            @(negedge clk_i); rst_n_i=0; tick();
            @(negedge clk_i); rst_n_i=1;
            allocate_one(0,0,1,0,writer!=0);
            allocate_one(1,2,1,0);
            @(negedge clk_i); branch_redirect_valid_i=1; branch_redirect_tag_i=0;
            #1; check(unused_cancel_valid_o && cancel_stale_count_o == (T+1)'(writer),
                "cancel stale count excludes only non-writing redirect itself");
            tick(); branch_redirect_valid_i=0;
        end
        // Every exception source wins once, including ages across the tag wrap.
        for (int wrap = 0; wrap < 2; wrap++) begin
            for (int oldest = 0; oldest < (ISSUE_WIDTH == 2 ? 3 : 2); oldest++) begin
                int head_value;
                int oldest_port;
                head_value = wrap != 0 ? N-2 : 0;
                oldest_port = ISSUE_WIDTH == 1 && oldest == 1 ? 2 : oldest;
                reset_exception_case(head_value);
                @(negedge clk_i);
                if (ISSUE_WIDTH == 2) begin
                    for (int source = 0; source < 3; source++)
                        exception_result(source, (head_value+(source-oldest+3)%3)%N);
                end else begin
                    exception_result(0, (head_value+oldest)%N);
                    exception_result(2, (head_value+1-oldest)%N);
                end
                tick();
                clear_results();
                check(unused_head0_exception_o && unused_head0_tag_o == T'(head_value) &&
                    unused_head0_cause_o == (oldest_port == 0 ? 2 : oldest_port == 1 ? 0 : 5) &&
                    unused_head0_tval_o == (oldest_port == 0 ? 32'h110 :
                    oldest_port == 1 ? 32'h220 : 32'h330), "oldest exception source and wrap");
            end
        end
        // A younger new exception cannot replace the existing oldest record.
        reset_exception_case(0);
        @(negedge clk_i); exception_result(0, 0);
        tick(); clear_results();
        @(negedge clk_i); exception_result(2, 2);
        tick(); clear_results();
        check(unused_head0_cause_o == 2 && unused_head0_tval_o == 32'h110,
            "younger exception preserves existing oldest");
        // An older new exception wins with or without canceling the old record.
        for (int canceled = 0; canceled < 2; canceled++) begin
            reset_exception_case(N-2);
            @(negedge clk_i); exception_result(2, 0);
            tick(); clear_results();
            @(negedge clk_i);
            commit_cancel_valid_i = 1'(canceled);
            commit_cancel_tag_i = 0;
            exception_result(0, N-2);
            tick(); clear_results(); commit_cancel_valid_i = 0;
            check(unused_head0_exception_o && unused_head0_cause_o == 2 &&
                unused_head0_tval_o == 32'h110, "older exception replaces existing record");
        end
        finished = 1;
    end
endmodule
module tb;
    wire [5:0] finished;
    check_completion #(.ISSUE_WIDTH(1), .FPU_FORMAT("NONE"))
        u_0 (.finished(finished[0]));
    check_completion #(.ISSUE_WIDTH(1), .FPU_FORMAT("F"))
        u_1 (.finished(finished[1]));
    check_completion #(.ISSUE_WIDTH(1), .FPU_FORMAT("FD"))
        u_2 (.finished(finished[2]));
    check_completion #(.ISSUE_WIDTH(2), .FPU_FORMAT("NONE"))
        u_3 (.finished(finished[3]));
    check_completion #(.ISSUE_WIDTH(2), .FPU_FORMAT("F"))
        u_4 (.finished(finished[4]));
    check_completion #(.ISSUE_WIDTH(2), .FPU_FORMAT("FD"))
        u_5 (.finished(finished[5]));
    initial begin
        wait (&finished);
        $display("PASS completion six configurations: four writers, oldest exception,",
            " device readiness, gid rollback, asynchronous three-source arbitration");
        $finish;
    end
endmodule
