// File: tb.sv; Spec: cpu-v2-testplan CV02, R1 group-snapshot cancellation.
module tb #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
);
    localparam GID = ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 5 : 4;
    localparam DEPTH = 1 << GID;
    logic clk;
    initial clk = 0;
    always #5 clk <= ~clk;
    logic rst_n;
    logic write_valid;
    logic [2-1:0] retire_group_count;
    logic cancel_valid;
    logic cancel_all;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 5 : 4)-1:0] cancel_gid;
    logic cancel_keep_group;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] unused_write0_sid;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] unused_write1_sid;
    wire [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 5 : 4)+1-1:0] unused_credit;
    logic write0_token;
    logic [3-1:0] write0_provider;
    logic write0_alternate;
    logic [9-1:0] write0_index0;
    logic [9-1:0] write0_index1;
    logic [9-1:0] write0_index2;
    logic [9-1:0] write0_index3;
    logic [10-1:0] write0_tag0;
    logic [10-1:0] write0_tag1;
    logic [10-1:0] write0_tag2;
    logic [10-1:0] write0_tag3;
    logic [12-1:0] write0_base_index;
    logic [12-1:0] write0_fast_index;
    logic write1_token;
    logic [3-1:0] write1_provider;
    logic write1_alternate;
    logic [9-1:0] write1_index0;
    logic [9-1:0] write1_index1;
    logic [9-1:0] write1_index2;
    logic [9-1:0] write1_index3;
    logic [10-1:0] write1_tag0;
    logic [10-1:0] write1_tag1;
    logic [10-1:0] write1_tag2;
    logic [10-1:0] write1_tag3;
    logic [12-1:0] write1_base_index;
    logic [12-1:0] write1_fast_index;
    logic [31:0] write_ras_top;
    wire [31:0] unused_restore_ras_top;
    logic [ISSUE_WIDTH+1-1:0] write_ras_ptr;
    wire [ISSUE_WIDTH+1-1:0] unused_restore_ras_ptr;
    logic [ISSUE_WIDTH+2-1:0] write_ras_count;
    wire [ISSUE_WIDTH+2-1:0] unused_restore_ras_count;
    logic [GID-1:0] expected_head_gid;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] ex_sid;
    wire unused_ex_token;
    wire [3-1:0] unused_ex_provider;
    wire unused_ex_alternate;
    wire [9-1:0] unused_ex_index0;
    wire [9-1:0] unused_ex_index1;
    wire [9-1:0] unused_ex_index2;
    wire [9-1:0] unused_ex_index3;
    wire [10-1:0] unused_ex_tag0;
    wire [10-1:0] unused_ex_tag1;
    wire [10-1:0] unused_ex_tag2;
    wire [10-1:0] unused_ex_tag3;
    wire [12-1:0] unused_ex_base_index;
    wire [12-1:0] unused_ex_fast_index;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] mem_sid;
    wire unused_mem_token;
    wire [3-1:0] unused_mem_provider;
    wire unused_mem_alternate;
    wire [9-1:0] unused_mem_index0;
    wire [9-1:0] unused_mem_index1;
    wire [9-1:0] unused_mem_index2;
    wire [9-1:0] unused_mem_index3;
    wire [10-1:0] unused_mem_tag0;
    wire [10-1:0] unused_mem_tag1;
    wire [10-1:0] unused_mem_tag2;
    wire [10-1:0] unused_mem_tag3;
    wire [12-1:0] unused_mem_base_index;
    wire [12-1:0] unused_mem_fast_index;
    logic [(ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 6 : 5)-1:0] restore_sid;
    edrv32_cpu2_snapshot #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .write_valid_i(write_valid),
        .retire_group_count_i(retire_group_count),
        .cancel_valid_i(cancel_valid),
        .cancel_all_i(cancel_all),
        .cancel_gid_i(cancel_gid),
        .cancel_keep_group_i(cancel_keep_group),
        .write0_sid_o(unused_write0_sid),
        .write1_sid_o(unused_write1_sid),
        .credit_o(unused_credit),
        .write0_token_i(write0_token),
        .write0_provider_i(write0_provider),
        .write0_alternate_i(write0_alternate),
        .write0_index0_i(write0_index0),
        .write0_index1_i(write0_index1),
        .write0_index2_i(write0_index2),
        .write0_index3_i(write0_index3),
        .write0_tag0_i(write0_tag0),
        .write0_tag1_i(write0_tag1),
        .write0_tag2_i(write0_tag2),
        .write0_tag3_i(write0_tag3),
        .write0_base_index_i(write0_base_index),
        .write0_fast_index_i(write0_fast_index),
        .write1_token_i(write1_token),
        .write1_provider_i(write1_provider),
        .write1_alternate_i(write1_alternate),
        .write1_index0_i(write1_index0),
        .write1_index1_i(write1_index1),
        .write1_index2_i(write1_index2),
        .write1_index3_i(write1_index3),
        .write1_tag0_i(write1_tag0),
        .write1_tag1_i(write1_tag1),
        .write1_tag2_i(write1_tag2),
        .write1_tag3_i(write1_tag3),
        .write1_base_index_i(write1_base_index),
        .write1_fast_index_i(write1_fast_index),
        .write_ras_top_i(write_ras_top),
        .restore_ras_top_o(unused_restore_ras_top),
        .write_ras_ptr_i(write_ras_ptr),
        .restore_ras_ptr_o(unused_restore_ras_ptr),
        .write_ras_count_i(write_ras_count),
        .restore_ras_count_o(unused_restore_ras_count),
        .ex_sid_i(ex_sid),
        .ex_token_o(unused_ex_token),
        .ex_provider_o(unused_ex_provider),
        .ex_alternate_o(unused_ex_alternate),
        .ex_index0_o(unused_ex_index0),
        .ex_index1_o(unused_ex_index1),
        .ex_index2_o(unused_ex_index2),
        .ex_index3_o(unused_ex_index3),
        .ex_tag0_o(unused_ex_tag0),
        .ex_tag1_o(unused_ex_tag1),
        .ex_tag2_o(unused_ex_tag2),
        .ex_tag3_o(unused_ex_tag3),
        .ex_base_index_o(unused_ex_base_index),
        .ex_fast_index_o(unused_ex_fast_index),
        .mem_sid_i(mem_sid),
        .mem_token_o(unused_mem_token),
        .mem_provider_o(unused_mem_provider),
        .mem_alternate_o(unused_mem_alternate),
        .mem_index0_o(unused_mem_index0),
        .mem_index1_o(unused_mem_index1),
        .mem_index2_o(unused_mem_index2),
        .mem_index3_o(unused_mem_index3),
        .mem_tag0_o(unused_mem_tag0),
        .mem_tag1_o(unused_mem_tag1),
        .mem_tag2_o(unused_mem_tag2),
        .mem_tag3_o(unused_mem_tag3),
        .mem_base_index_o(unused_mem_base_index),
        .mem_fast_index_o(unused_mem_fast_index),
        .restore_sid_i(restore_sid)
    );
    task tick;
        @(posedge clk);
        #1;
    endtask
    initial begin
        rst_n = '0;
        write_valid = '0;
        retire_group_count = '0;
        cancel_all = 0;
        cancel_valid = '0;
        cancel_gid = '0;
        cancel_keep_group = '0;
        write0_token = '0;
        write0_provider = '0;
        write0_alternate = '0;
        write0_index0 = '0;
        write0_index1 = '0;
        write0_index2 = '0;
        write0_index3 = '0;
        write0_tag0 = '0;
        write0_tag1 = '0;
        write0_tag2 = '0;
        write0_tag3 = '0;
        write0_base_index = '0;
        write0_fast_index = '0;
        write1_token = '0;
        write1_provider = '0;
        write1_alternate = '0;
        write1_index0 = '0;
        write1_index1 = '0;
        write1_index2 = '0;
        write1_index3 = '0;
        write1_tag0 = '0;
        write1_tag1 = '0;
        write1_tag2 = '0;
        write1_tag3 = '0;
        write1_base_index = '0;
        write1_fast_index = '0;
        write_ras_top = '0;
        write_ras_ptr = '0;
        write_ras_count = '0;
        ex_sid = '0;
        mem_sid = '0;
        restore_sid = '0;
        tick();
        @(negedge clk);
        rst_n = 1;
        if (unused_credit != DEPTH || unused_write0_sid != 0 ||
            unused_write1_sid != 1)
            $fatal(1, "reset allocation/credit mismatch");
        write_valid = 1;
        mem_sid = 1;
        restore_sid = 1;
        write0_fast_index = 12'h123;
        write1_fast_index = 12'h456;
        write0_token = 1;
        write1_provider = 3'd4;
        write0_index2 = 9'h15a;
        write1_tag3 = 10'h2ac;
        write_ras_top = 32'h44556677;
        write_ras_ptr = 2;
        write_ras_count = 3;
        tick();
        if (unused_credit != DEPTH-1 || unused_write0_sid != 2)
            $fatal(1, "fetch-group allocation mismatch");
        if (unused_ex_fast_index != 12'h123 ||
            unused_restore_ras_top != write_ras_top || unused_restore_ras_ptr != 2 ||
            unused_restore_ras_count != 3)
            $fatal(1, "group-entry RAS/word0 read mismatch");
        if (ISSUE_WIDTH == 2 && (unused_mem_fast_index != 12'h456 ||
            !unused_ex_token || unused_mem_provider != 4 ||
            unused_ex_index2 != 9'h15a || unused_mem_tag3 != 10'h2ac))
            $fatal(1, "independent EX/MEM word selection mismatch");
        @(negedge clk);
        write_valid = 0;
        cancel_valid = 1;
        cancel_keep_group = 1;
        tick();
        if (unused_credit != DEPTH-1 || unused_write0_sid != 2)
            $fatal(1, "slot1 cancellation must preserve live slot0 group");
        @(negedge clk);
        cancel_keep_group = 0;
        tick();
        if (unused_credit != DEPTH || unused_write0_sid != 0)
            $fatal(1, "whole-group cancellation must roll back gid");
        @(negedge clk);
        cancel_valid = 0;
        write_valid = 1;
        write0_fast_index = 12'h789;
        write1_fast_index = 12'habc;
        tick();
        if (unused_ex_fast_index != 12'h789 ||
            (ISSUE_WIDTH == 2 && unused_mem_fast_index != 12'habc))
            $fatal(1, "cancelled gid reuse mismatch");
        tick();
        @(negedge clk);
        write_valid = 0;
        retire_group_count = 1;
        cancel_valid = 1;
        cancel_gid = 1;
        tick();
        if (unused_credit != DEPTH || unused_write0_sid != 2)
            $fatal(1, "same-edge retirement/cancel rollback mismatch");
        @(negedge clk);
        cancel_valid = 0;
        retire_group_count = 0;
        write_valid = 1;
        tick();
        for (integer n = 0; n < DEPTH; n = n+1) begin
            @(negedge clk);
            retire_group_count = 1;
            write0_fast_index = 12'(n);
            ex_sid = unused_write0_sid;
            restore_sid = unused_write1_sid;
            write_ras_top = 32'h80001000 + 32'(n*4);
            write_ras_ptr = (ISSUE_WIDTH+1)'(n);
            write_ras_count = (ISSUE_WIDTH+2)'(n%(4*ISSUE_WIDTH+1));
            tick();
            if (unused_restore_ras_top !== write_ras_top ||
                unused_restore_ras_ptr !== write_ras_ptr ||
                unused_restore_ras_count !== write_ras_count)
                $fatal(1,"wrapped RAS group mismatch n=%0d",n);
            if (unused_credit != DEPTH-1 || unused_ex_fast_index != 12'(n))
                $fatal(1, "wrapped group retirement/allocation mismatch n=%0d", n);
        end
        @(negedge clk);
        expected_head_gid = unused_write0_sid[GID:1] - 1'b1;
        write_valid = 0;
        retire_group_count = 0;
        cancel_valid = 1;
        cancel_all = 1;
        tick();
        if (unused_credit != DEPTH || unused_write0_sid != {expected_head_gid, 1'b0})
            $fatal(1, "empty-backend cancellation must release all frontend groups");
        $display("PASS snapshot width=%0d format=%s", ISSUE_WIDTH, FPU_FORMAT);
        $finish;
    end
endmodule
