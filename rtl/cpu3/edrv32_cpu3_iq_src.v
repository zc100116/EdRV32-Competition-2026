// File: edrv32_cpu3_iq_src.v
// Spec: cpu-v3-spec 5.1.2, 5.4.3; design 2026-12-01-cpu3-microarch section 2.
// Description: Wakeup state of one source of an issue queue entry. Its register group
// decides which of the three broadcasts can wake it. The marks show that the value comes
// from a load that is now in M1 (bit 0), M2 (bit 1) or confirm (bit 2); a failed confirm
// makes the source wait again. Clock domain: clk_sys.
module edrv32_cpu3_iq_src (
    // Clock.
    input wire clk_i,

    // Dispatch into an empty entry, with the wakeups of this cycle included.
    input wire wr_i,
    input wire [6:0] new_ps_i,
    input wire new_wait_i,
    input wire [2:0] new_mark_i,

    // Broadcasts: ALU0 and ALU1 with the marks they pass on (M1, M2), the load in AG,
    // and a failed load confirm.
    input wire bc0_valid_i,
    input wire [4:0] bc0_pd_i,
    input wire [1:0] bc0_mark_i,
    input wire bc1_valid_i,
    input wire [4:0] bc1_pd_i,
    input wire [1:0] bc1_mark_i,
    input wire ag_valid_i,
    input wire [5:0] ag_tag_i,
    input wire fail_i,

    // Next state and current marks. They mean nothing while the entry is empty.
    output wire wait_next_o,
    output reg [2:0] mark_o
);
    reg [6:0] ps_r;
    reg wait_r;
    wire hit0_w;
    wire hit1_w;
    wire hita_w;
    wire redo_w;
    wire [1:0] pass_w;
    wire [2:0] mark_w;
    assign hit0_w = bc0_valid_i && ps_r == {2'b00, bc0_pd_i};
    assign hit1_w = bc1_valid_i && ps_r == {2'b01, bc1_pd_i};
    assign hita_w = ag_valid_i && ps_r == {1'b1, ag_tag_i};
    assign redo_w = fail_i && mark_o[2];
    assign wait_next_o = wr_i ? new_wait_i :
        redo_w || (wait_r && !(hit0_w || hit1_w || hita_w));

    assign pass_w = ({2{hit0_w}} & bc0_mark_i) | ({2{hit1_w}} & bc1_mark_i);
    assign mark_w[0] = wr_i ? new_mark_i[0] : wait_r && hita_w;
    assign mark_w[1] = wr_i ? new_mark_i[1] :
        wait_r ? pass_w[0] : mark_o[0] && !redo_w;
    assign mark_w[2] = wr_i ? new_mark_i[2] :
        wait_r ? pass_w[1] : mark_o[1] && !redo_w;
    always @(posedge clk_i) begin
        if (wr_i)
            ps_r <= new_ps_i;
        wait_r <= wait_next_o;
        mark_o <= mark_w;
    end
endmodule
