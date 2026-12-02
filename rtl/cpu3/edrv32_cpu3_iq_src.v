// File: edrv32_cpu3_iq_src.v
// Spec: cpu-v3-spec 5.1.2, 5.4.3; design 2026-12-01-cpu3-microarch section 2 and
// 2026-12-02-cpu3-3wide section 6.
// Description: Wakeup state of one source of an issue queue entry. Its register group
// decides which of the four broadcasts can wake it. The marks show that the value comes
// from a load that is now in M1 (bit 0), M2 (bit 1) or confirm (bit 2); a failed confirm
// makes the source wait again. A source woken by an ALU takes the marks of that
// broadcast one cycle later from the registered copy, which keeps the marks off the
// select loop. Clock domain: clk_sys.
module edrv32_cpu3_iq_src (
    // Clock.
    input wire clk_i,

    // Dispatch into an empty entry, with the wakeups of this cycle included (new_woke_i:
    // woken by an ALU broadcast of this cycle).
    input wire wr_i,
    input wire [7:0] new_ps_i,
    input wire new_wait_i,
    input wire new_woke_i,
    input wire [2:0] new_mark_i,

    // Broadcasts: ALU k with bc_pd_i[k*5 +: 5]; the marks it passed on (M1, M2), one
    // cycle later, in s1_mark_i[k*2 +: 2]; the load in AG; a failed load confirm.
    input wire [2:0] bc_valid_i,
    input wire [14:0] bc_pd_i,
    input wire [5:0] s1_mark_i,
    input wire ag_valid_i,
    input wire [5:0] ag_tag_i,
    input wire fail_i,

    // Next state and current marks. They mean nothing while the entry is empty.
    output wire wait_next_o,
    output wire [2:0] mark_o
);
    reg [7:0] ps_r;
    reg wait_r;
    reg woke_r;
    reg [2:0] mark_r;
    wire [2:0] hit_w;
    wire hita_w;
    wire redo_w;
    wire [1:0] pass_w;
    wire [2:0] mark_w;
    genvar k;
    generate
        for (k = 0; k < 3; k = k + 1) begin : g_hit
            assign hit_w[k] = bc_valid_i[k] && ps_r == {k[1:0], 1'b0, bc_pd_i[k*5 +: 5]};
        end
    endgenerate
    assign hita_w = ag_valid_i && ps_r == {2'b11, ag_tag_i};
    assign redo_w = fail_i && mark_o[2];
    assign wait_next_o = wr_i ? new_wait_i : redo_w || (wait_r && !(|hit_w || hita_w));

    // The register group of the source is the ALU that wakes it.
    assign pass_w = ps_r[7:6] == 2'd0 ? s1_mark_i[1:0] :
        ps_r[7:6] == 2'd1 ? s1_mark_i[3:2] : s1_mark_i[5:4];
    assign mark_o = {mark_r[2] || (woke_r && pass_w[1]), mark_r[1] || (woke_r && pass_w[0]),
        mark_r[0]};
    assign mark_w[0] = wr_i ? new_mark_i[0] : wait_r && hita_w;
    assign mark_w[1] = wr_i ? new_mark_i[1] : !wait_r && mark_o[0] && !redo_w;
    assign mark_w[2] = wr_i ? new_mark_i[2] : !wait_r && mark_o[1] && !redo_w;
    always @(posedge clk_i) begin
        if (wr_i)
            ps_r <= new_ps_i;
        wait_r <= wait_next_o;
        woke_r <= wr_i ? new_woke_i : wait_r && |hit_w;
        mark_r <= mark_w;
    end
endmodule
