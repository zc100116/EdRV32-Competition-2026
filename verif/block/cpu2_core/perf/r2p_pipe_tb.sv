/* verilator lint_off BLKSEQ */
/* verilator lint_off SYNCASYNCNET */
module r2p_pipe_tb;
    tb #(.ISSUE_WIDTH(2)) h();
    bit enabled;
    bit [31:0] old_pc [0:3];
    bit [31:0] young_pc [0:3];
    bit [3:0] old_tag [0:3];
    bit [3:0] young_tag [0:3];
    bit [3:0] advanced, completed, old_retired, young_retired;
    bit redirect_while_wait, snapshot_cancel_while_wait, exception_while_wait, store_committed;
    bit [31:0] pc_by_tag [0:15];
    initial begin
        enabled = $test$plusargs("R2P_DIRECTED");
        if (enabled) begin
            for (int c=0; c<4; c++) begin
                if (!$value$plusargs($sformatf("OLD%0d=%%h",c), old_pc[c]) ||
                    !$value$plusargs($sformatf("YOUNG%0d=%%h",c), young_pc[c]))
                    $fatal(1,"missing directed PC %0d",c);
            end
        end
    end
    always @(posedge h.clk) begin
        if (enabled && h.rst_n) begin
            if (h.dut.allocate_valid_w) begin
                pc_by_tag[h.dut.allocate0_tag_w] = h.dut.allocate0_pc_w;
                if (h.dut.allocate_count_w==2)
                    pc_by_tag[h.dut.allocate1_tag_w] = h.dut.allocate1_pc_w;
                for (int c=0; c<4; c++) begin
                    if (h.dut.allocate0_pc_w==old_pc[c]) old_tag[c]=h.dut.allocate0_tag_w;
                    if (h.dut.allocate0_pc_w==young_pc[c]) young_tag[c]=h.dut.allocate0_tag_w;
                    if (h.dut.allocate_count_w==2) begin
                        if (h.dut.allocate1_pc_w==old_pc[c]) old_tag[c]=h.dut.allocate1_tag_w;
                        if (h.dut.allocate1_pc_w==young_pc[c]) young_tag[c]=h.dut.allocate1_tag_w;
                    end
                end
            end
            for (int c=0; c<4; c++) begin
                if (h.dut.pipeline_stall_w &&
                    ((h.dut.ex0_fire_w && h.dut.execute0_pc_w==young_pc[c] &&
                      h.dut.execute1_valid_w && h.dut.execute1_pc_w==old_pc[c] &&
                      !h.dut.ex1_fire_w) ||
                     (h.dut.ex1_fire_w && h.dut.execute1_pc_w==young_pc[c] &&
                      h.dut.execute0_valid_w && h.dut.execute0_pc_w==old_pc[c] &&
                      !h.dut.ex0_fire_w))) begin
                    advanced[c]=1;
                    $display("R2P advance case=%0d cycle=%0d",c,h.cycles);
                end
                if (advanced[c] && !completed[c] && c!=3 &&
                    ((h.dut.pipeline0_complete_valid_w &&
                      h.dut.pipeline0_complete_tag_w==young_tag[c]) ||
                     (h.dut.pipeline1_complete_valid_w &&
                      h.dut.pipeline1_complete_tag_w==young_tag[c]))) begin
                    if (old_retired[c]) $fatal(1,"young completed after old case=%0d",c);
                    completed[c]=1;
                    if (c==2 && h.dut.pipeline1_complete_exception_w)
                        exception_while_wait=1;
                end
                // cpu-v2-spec 3.9/5.1: age protects the older stalled item.
                if (advanced[c] && !old_retired[c] && h.dut.cancel_valid_w) begin
                    if ((old_tag[c]-h.dut.age_head_w) >=
                        (h.dut.cancel_tag_w-h.dut.age_head_w))
                        $fatal(1,"cancellation covered older wait case=%0d",c);
                end
            end
            if (advanced[1] && !old_retired[1] && h.dut.branch_redirect_valid_w) begin
                redirect_while_wait=1;
                snapshot_cancel_while_wait=h.dut.snapshot_cancel_valid_w;
            end
            if (advanced[2] && !old_retired[2] && h.dut.trap_valid_w &&
                !(h.dut.trace_valid_w[0] && h.dut.trace_pc_w[31:0]==old_pc[2]) &&
                !(h.dut.trace_valid_w[1] && h.dut.trace_pc_w[63:32]==old_pc[2]))
                $fatal(1,"younger exception trapped before older retirement");
            // cpu-v2-spec 3.5/5.1: preparation cannot make a store visible.
            if (advanced[3] && h.dut.dc_commit_valid_w &&
                h.dut.dc_commit_tag_w==young_tag[3]) begin
                if (!old_retired[3]) $fatal(1,"store committed ahead of older wait");
                store_committed=1;
            end
            for (int lane=0; lane<2; lane++) begin
                if (h.dut.trace_valid_w[lane]) begin
                    for (int c=0; c<4; c++) begin
                        if (h.dut.trace_pc_w[lane*32 +: 32]==old_pc[c]) begin
                            if (h.dut.trace_rd_data_w[lane*64 +: 32]!=6)
                                $fatal(1,"older load consumer expected 6, actual=%h case=%0d",
                                    h.dut.trace_rd_data_w[lane*64 +: 32],c);
                            old_retired[c]=1;
                        end
                        if (h.dut.trace_pc_w[lane*32 +: 32]==young_pc[c]) begin
                            if (!old_retired[c]) $fatal(1,"out of order retirement case=%0d",c);
                            young_retired[c]=1;
                        end
                    end
                end
            end
        end
    end
    final begin
        if (enabled) begin
            if (advanced!=4'b1111 || (completed & 4'b0111)!=4'b0111 || old_retired!=4'b1111 ||
                (young_retired & 4'b1011)!=4'b1011 || !redirect_while_wait ||
                !snapshot_cancel_while_wait || !exception_while_wait || !store_committed)
                $fatal(1,"coverage adv=%b complete=%b old=%b young=%b redirect/cancel/ex/store=%b%b%b%b",
                    advanced,completed,old_retired,young_retired,redirect_while_wait,
                    snapshot_cancel_while_wait,exception_while_wait,store_committed);
            $display("PASS R2P directed advance/order/WAW/redirect/exception/store/cancel");
        end
    end
    wire unused_pc = ^{pc_by_tag[0],h.debug};
endmodule
