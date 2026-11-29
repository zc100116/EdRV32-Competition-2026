// File: early_miss_tb.sv
// Spec: cpu-v2-testplan CV15; TC1 registered early-miss retry decision.
// Description: Count affected early misses in the existing performance ROI.
// Clock: clk_sys.
/* verilator lint_off BLKSEQ */
module early_miss_tb;
    parameter ISSUE_WIDTH = 2;
    tb #(.ISSUE_WIDTH(ISSUE_WIDTH)) harness();
    bit active_r;
    longint unsigned start_cycle_r;
    longint unsigned roi_cycles_r;
    longint unsigned misses_r;
    // Observe stable handshakes before their accepting edge and harness finish.
    always @(negedge harness.clk) begin
        if (harness.perf_begin_event_w) begin
            active_r = 1'b1;
            start_cycle_r = harness.cycles;
            misses_r = 0;
        end
        if (active_r && !harness.perf_end_event_w &&
            harness.dut.u_dcache.promote_w && !(|harness.dut.u_dcache.dc_early_hit_o))
            misses_r++;
        if (active_r && harness.perf_end_event_w) begin
            roi_cycles_r = harness.cycles-start_cycle_r;
            active_r = 1'b0;
        end
    end
    final begin
        if (harness.perf_enabled) begin
            $display("TC1_EARLY_MISS width=%0d count=%0d cycles=%0d percent=%.6f",
                ISSUE_WIDTH, misses_r, roi_cycles_r, 100.0*real'(misses_r)/real'(roi_cycles_r));
        end
    end
endmodule
/* verilator lint_on BLKSEQ */
