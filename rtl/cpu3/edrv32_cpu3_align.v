// File: edrv32_cpu3_align.v
// Spec: cpu-v3-spec 5.2.5, 5.2.8, 5.3.1; design 2026-12-01-cpu3-microarch section 6.
// Description: Fetch buffer and AL stage. Groups wait in an 8-entry FIFO; H0 and H1 hold
// the next two with their first valid halfword in lane 0. AL takes up to two
// instructions from the next four halfwords and registers them for rename.
// An instruction that is serial, writes a register from JALR, or contradicts its
// prediction only goes to slot A, so rename needs only the PC of slot A.
// Clock domain: clk_sys.
module edrv32_cpu3_align (
    // Clock and reset; a redirect empties everything.
    input wire clk_i,
    input wire rst_n_i,
    input wire flush_i,

    // Fetched group; grp_last_i is the predicted taken position when grp_taken_i is set.
    input wire grp_valid_i,
    input wire [31:3] grp_pc_i,
    input wire [63:0] grp_data_i,
    input wire [1:0] grp_first_i,
    input wire [1:0] grp_last_i,
    input wire grp_taken_i,
    input wire grp_err_i,
    input wire [4:0] grp_ftq_i,
    output wire [3:0] fb_cnt_o,

    // Rename slot A (older). FTQ entry and position belong to the last halfword; class
    // is that of edrv32_cpu3_predecode. taken_o: predicted taken here. bad_o: the
    // prediction ends inside this 32-bit instruction. err_o: fetch error, in the second
    // half when err_hi_o is set.
    output reg a_valid_o,
    output reg [31:0] a_instr_o,
    output reg [31:1] a_pc_o,
    output reg [4:0] a_ftq_o,
    output reg [1:0] a_pos_o,
    output reg [4:0] a_class_o,
    output reg a_taken_o,
    output reg a_bad_o,
    output reg a_err_o,
    output reg a_err_hi_o,

    // Rename slot B. It can be valid alone after rename takes only slot A.
    output reg b_valid_o,
    output reg [31:0] b_instr_o,
    output reg [4:0] b_ftq_o,
    output reg [1:0] b_pos_o,
    output reg [3:0] b_class_o,

    // Slots rename accepts in this cycle.
    input wire a_take_i,
    input wire b_take_i
);
    // Lane: {class[5:0], half[15:0]}. Group: {pc[28:0], ftq[4:0], err, taken, last[1:0],
    // first[1:0], 4 lanes}.
    localparam LW = 22;
    localparam GW = 128;

    // ------------------------------------------------------------------
    // Fetch buffer FIFO. The oldest group comes from it, or straight from fetch.
    // ------------------------------------------------------------------
    wire [23:0] class_w;
    wire [GW-1:0] grp_w;
    wire [GW-1:0] fifo_w;
    wire [GW-1:0] in_w;
    wire in_valid_w;
    wire in_take_w;
    wire fifo_empty_w;
    reg [2:0] wr_r;
    reg [2:0] rd_r;
    reg [3:0] cnt_r;
    wire push_w;
    wire pop_w;
    genvar g;
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_lane
            edrv32_cpu3_predecode u_predecode (
                .half_i(grp_data_i[g*16 +: 16]),
                .class_o(class_w[g*6 +: 6])
            );
            edrv32_ram_cpu2_rf u_fifo (
                .clk_i(clk_i),
                .wr_en_i(push_w),
                .wr_addr_i({2'b00, wr_r}),
                .wr_data_i(grp_w[g*32 +: 32]),
                .rd_addr_i({2'b00, rd_r}),
                .rd_data_o(fifo_w[g*32 +: 32])
            );
            assign grp_w[g*LW +: LW] = {class_w[g*6 +: 6], grp_data_i[g*16 +: 16]};
        end
    endgenerate
    assign grp_w[GW-1:4*LW] = {grp_pc_i, grp_ftq_i, grp_err_i, grp_taken_i, grp_last_i,
        grp_first_i};
    assign fb_cnt_o = cnt_r;
    assign fifo_empty_w = cnt_r == 4'd0;
    assign in_valid_w = grp_valid_i || !fifo_empty_w;
    assign in_w = fifo_empty_w ? grp_w : fifo_w;
    assign pop_w = in_take_w && !fifo_empty_w;
    assign push_w = grp_valid_i && !(in_take_w && fifo_empty_w);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            wr_r <= 3'd0;
            rd_r <= 3'd0;
            cnt_r <= 4'd0;
        end else if (flush_i) begin
            wr_r <= 3'd0;
            rd_r <= 3'd0;
            cnt_r <= 4'd0;
        end else begin
            wr_r <= wr_r + {2'b0, push_w};
            rd_r <= rd_r + {2'b0, pop_w};
            cnt_r <= cnt_r + {3'b0, push_w} - {3'b0, pop_w};
        end
    end

    // Move the first valid halfword of the incoming group to lane 0.
    wire [1:0] in_first_w;
    wire [1:0] in_span_w;
    reg [4*LW-1:0] in_lanes_w;
    assign in_first_w = in_w[4*LW +: 2];
    // Number of valid halfwords minus one.
    assign in_span_w = in_w[4*LW+2 +: 2] - in_first_w;
    always @(*) begin
        case (in_first_w)
            2'd0: in_lanes_w = in_w[4*LW-1:0];
            2'd1: in_lanes_w = {in_w[3*LW +: LW], in_w[LW +: 3*LW]};
            2'd2: in_lanes_w = {in_w[2*LW +: 2*LW], in_w[2*LW +: 2*LW]};
            default: in_lanes_w = {4{in_w[3*LW +: LW]}};
        endcase
    end

    // ------------------------------------------------------------------
    // H0 and H1. off_r is the lane of the next halfword in H0, and left_r is the number
    // of halfwords of H0 after it.
    // ------------------------------------------------------------------
    reg h0_valid_r;
    reg h1_valid_r;
    reg [4*LW-1:0] h0_lanes_r;
    reg [4*LW-1:0] h1_lanes_r;
    reg [31:3] h0_pc_r;
    reg [31:3] h1_pc_r;
    reg [4:0] h0_ftq_r;
    reg [4:0] h1_ftq_r;
    reg [1:0] h0_first_r;
    reg [1:0] h1_first_r;
    reg [1:0] h1_span_r;
    reg h0_taken_r;
    reg h1_taken_r;
    reg h0_err_r;
    reg h1_err_r;
    reg [1:0] off_r;
    reg [1:0] left_r;
    wire fire_w;

    // The next four halfwords. Window entry k is in H1 when k > left_r; k starts at 0.
    // Entry 4 only tells whether a halfword is left after using four.
    wire [4*LW-1:0] win_w;
    wire [3:1] in_h1_w;
    wire [4:1] valid_w;
    wire [3:0] end_w;
    function [LW-1:0] pick;
        input [1:0] sel_i;
        input [LW-1:0] d0_i;
        input [LW-1:0] d1_i;
        input [LW-1:0] d2_i;
        input [LW-1:0] d3_i;
        case (sel_i)
            2'd0: pick = d0_i;
            2'd1: pick = d1_i;
            2'd2: pick = d2_i;
            default: pick = d3_i;
        endcase
    endfunction
    assign in_h1_w = {left_r != 2'd3, !left_r[1], left_r == 2'd0};
    assign win_w[0 +: LW] = pick(off_r, h0_lanes_r[0 +: LW], h0_lanes_r[LW +: LW],
        h0_lanes_r[2*LW +: LW], h0_lanes_r[3*LW +: LW]);
    assign win_w[LW +: LW] = pick(in_h1_w[1] ? 2'd3 : off_r, h0_lanes_r[LW +: LW],
        h0_lanes_r[2*LW +: LW], h0_lanes_r[3*LW +: LW], h1_lanes_r[0 +: LW]);
    assign win_w[2*LW +: LW] = pick({in_h1_w[2], in_h1_w[2] ? left_r[0] : off_r[0]},
        h0_lanes_r[2*LW +: LW], h0_lanes_r[3*LW +: LW], h1_lanes_r[LW +: LW],
        h1_lanes_r[0 +: LW]);
    assign win_w[3*LW +: LW] = pick(left_r, h1_lanes_r[2*LW +: LW], h1_lanes_r[LW +: LW],
        h1_lanes_r[0 +: LW], h0_lanes_r[3*LW +: LW]);
    // Entry k of H1 has lane k - left_r - 1.
    assign valid_w = {h1_valid_r && 2'd3 - left_r <= h1_span_r,
        !in_h1_w[3] || (h1_valid_r && 2'd2 - left_r <= h1_span_r),
        !in_h1_w[2] || (h1_valid_r && 2'd1 - left_r <= h1_span_r),
        !in_h1_w[1] || h1_valid_r};
    // The last halfword of a group that ends with a predicted taken branch.
    assign end_w = {in_h1_w[3] ? h1_taken_r && 2'd2 - left_r == h1_span_r : h0_taken_r,
        in_h1_w[2] ? h1_taken_r && 2'd1 - left_r == h1_span_r :
        h0_taken_r && left_r == 2'd2,
        in_h1_w[1] ? h1_taken_r && h1_span_r == 2'd0 : h0_taken_r && left_r == 2'd1,
        h0_taken_r && left_r == 2'd0};

    // Position in the group of window entry k.
    wire [1:0] pos0_w;
    wire [1:0] pos1_w;
    wire [1:0] pos2_w;
    wire [1:0] pos3_w;
    assign pos0_w = h0_first_r + off_r;
    assign pos1_w = in_h1_w[1] ? h1_first_r : pos0_w + 2'd1;
    assign pos2_w = in_h1_w[2] ? h1_first_r + 2'd1 - left_r : pos0_w + 2'd2;
    assign pos3_w = in_h1_w[3] ? h1_first_r + 2'd2 - left_r : pos0_w + 2'd3;

    // ------------------------------------------------------------------
    // Slot A: the instruction at entry 0.
    // ------------------------------------------------------------------
    wire [5:0] a_class_w;
    wire a_long_w;
    wire a_bad_w;
    wire a_two_w;
    wire a_err_hi_w;
    wire a_valid_w;
    assign a_class_w = win_w[16 +: 6];
    assign a_long_w = a_class_w[0];
    // spec 5.2.5: the predicted branch cannot end at the first half of this instruction.
    assign a_bad_w = a_long_w && end_w[0] && !h0_err_r;
    // A uses a second halfword; the data of a fetch error has no meaning.
    assign a_two_w = a_long_w && !end_w[0] && !h0_err_r;
    assign a_err_hi_w = a_two_w && in_h1_w[1] && h1_err_r;
    assign a_valid_w = h0_valid_r && (h0_err_r || !a_long_w || end_w[0] || valid_w[1]);

    // ------------------------------------------------------------------
    // Slot B: the instruction after A.
    // ------------------------------------------------------------------
    // Slot B may start at entry 1 or 2. Both cases are checked at once, and the length of
    // A picks one.
    wire [LW-1:0] b_low_w;
    wire [15:0] b_high_w;
    wire [5:0] b_class_w;
    wire b_long_w;
    wire [2:1] b_ok_w;
    wire b_valid_w;
    generate
        for (g = 1; g < 3; g = g + 1) begin : g_b
            wire [5:0] kind_w;
            wire last_w;
            wire fix_w;
            assign kind_w = win_w[g*LW+16 +: 6];
            // A JAL without a taken prediction, or a taken prediction on another
            // instruction, must be in slot A.
            assign last_w = kind_w[0] ? end_w[g+1] : end_w[g];
            assign fix_w = last_w ? kind_w[3:1] == 3'd0 : kind_w[2];
            assign b_ok_w[g] = valid_w[g] && !kind_w[5] && !kind_w[4] && !fix_w &&
                (!kind_w[0] || (valid_w[g+1] && !end_w[g]));
        end
    endgenerate
    assign b_low_w = a_long_w ? win_w[2*LW +: LW] : win_w[LW +: LW];
    assign b_high_w = a_long_w ? win_w[3*LW +: 16] : win_w[2*LW +: 16];
    assign b_class_w = b_low_w[16 +: 6];
    assign b_long_w = b_class_w[0];
    assign b_valid_w = a_valid_w && !h0_err_r && !(h1_valid_r && h1_err_r) && !a_bad_w &&
        (a_long_w ? b_ok_w[2] : b_ok_w[1]);

    // ------------------------------------------------------------------
    // Use up the halfwords and refill H0 and H1. The state after using one to four
    // halfwords is ready before used_w, which selects it.
    // ------------------------------------------------------------------
    // Number of halfwords used, minus one.
    wire [1:0] used_w;
    wire [7:0] next_off_w;
    wire [7:0] next_left_w;
    wire [3:0] in_next_w;
    wire moved_w;
    wire rest_w;
    assign fire_w = a_valid_w && (!a_valid_o || a_take_i) && (!b_valid_o || b_take_i);
    assign used_w = {1'b0, a_long_w} + {1'b0, b_valid_w} + {1'b0, b_valid_w && b_long_w};
    assign in_next_w = {1'b1, in_h1_w};
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_next
            localparam [1:0] USED = g;
            wire [1:0] lane_w;
            // Entry USED + 1 is the next one; lane_w is its lane when it is in H1.
            assign lane_w = USED - left_r;
            assign next_off_w[g*2 +: 2] = in_next_w[g] ? lane_w : off_r + USED + 2'd1;
            assign next_left_w[g*2 +: 2] = in_next_w[g] ? h1_span_r - lane_w :
                left_r - USED - 2'd1;
        end
    endgenerate
    function [1:0] pick2;
        input [1:0] sel_i;
        input [7:0] data_i;
        case (sel_i)
            2'd0: pick2 = data_i[1:0];
            2'd1: pick2 = data_i[3:2];
            2'd2: pick2 = data_i[5:4];
            default: pick2 = data_i[7:6];
        endcase
    endfunction
    // H0 is used up, and whether any halfword is left in H0 and H1.
    assign moved_w = fire_w && left_r <= used_w;
    assign rest_w = used_w[1] ? (used_w[0] ? valid_w[4] : valid_w[3]) :
        (used_w[0] ? valid_w[2] : valid_w[1]);
    assign in_take_w = in_valid_w && (!h0_valid_r || !h1_valid_r || moved_w);
    wire h0_load_w;
    wire h0_from_h1_w;
    assign h0_load_w = !h0_valid_r || moved_w;
    assign h0_from_h1_w = h0_valid_r && rest_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            h0_valid_r <= 1'b0;
            h1_valid_r <= 1'b0;
        end else if (flush_i) begin
            h0_valid_r <= 1'b0;
            h1_valid_r <= 1'b0;
        end else if (!h0_load_w) begin
            h1_valid_r <= h1_valid_r || in_valid_w;
        end else begin
            h0_valid_r <= h0_from_h1_w || in_valid_w;
            h1_valid_r <= h0_from_h1_w && in_valid_w;
        end
    end
    always @(posedge clk_i) begin
        if (h0_load_w && !h0_from_h1_w) begin
            off_r <= 2'd0;
            left_r <= in_span_w;
        end else if (fire_w) begin
            off_r <= pick2(used_w, next_off_w);
            left_r <= pick2(used_w, next_left_w);
        end
    end
    always @(posedge clk_i) begin
        if (h0_load_w) begin
            h0_lanes_r <= h0_from_h1_w ? h1_lanes_r : in_lanes_w;
            h0_pc_r <= h0_from_h1_w ? h1_pc_r : in_w[GW-1 -: 29];
            h0_ftq_r <= h0_from_h1_w ? h1_ftq_r : in_w[GW-30 -: 5];
            h0_err_r <= h0_from_h1_w ? h1_err_r : in_w[4*LW+5];
            h0_taken_r <= h0_from_h1_w ? h1_taken_r : in_w[4*LW+4];
            h0_first_r <= h0_from_h1_w ? h1_first_r : in_first_w;
        end
        if (!h1_valid_r || moved_w) begin
            h1_lanes_r <= in_lanes_w;
            h1_pc_r <= in_w[GW-1 -: 29];
            h1_ftq_r <= in_w[GW-30 -: 5];
            h1_err_r <= in_w[4*LW+5];
            h1_taken_r <= in_w[4*LW+4];
            h1_first_r <= in_first_w;
            h1_span_r <= in_span_w;
        end
    end

    // ------------------------------------------------------------------
    // AL to RN registers.
    // ------------------------------------------------------------------
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            a_valid_o <= 1'b0;
            b_valid_o <= 1'b0;
        end else if (flush_i) begin
            a_valid_o <= 1'b0;
            b_valid_o <= 1'b0;
        end else if ((!a_valid_o || a_take_i) && (!b_valid_o || b_take_i)) begin
            a_valid_o <= a_valid_w;
            b_valid_o <= b_valid_w;
        end else begin
            a_valid_o <= a_valid_o && !a_take_i;
            b_valid_o <= b_valid_o && !b_take_i;
        end
    end
    always @(posedge clk_i) begin
        if (fire_w) begin
            a_instr_o <= {win_w[LW +: 16], win_w[0 +: 16]};
            a_pc_o <= {h0_pc_r, pos0_w};
            a_ftq_o <= a_two_w && in_h1_w[1] ? h1_ftq_r : h0_ftq_r;
            a_pos_o <= a_two_w ? pos1_w : pos0_w;
            a_class_o <= {a_class_w[5], a_class_w[3:0]};
            a_taken_o <= a_long_w ? end_w[1] : end_w[0];
            a_bad_o <= a_bad_w;
            a_err_o <= h0_err_r || a_err_hi_w;
            a_err_hi_o <= a_err_hi_w;
            b_instr_o <= {b_high_w, b_low_w[15:0]};
            b_ftq_o <= (a_long_w && b_long_w ? in_h1_w[3] : a_long_w || b_long_w ?
                in_h1_w[2] : in_h1_w[1]) ? h1_ftq_r : h0_ftq_r;
            b_pos_o <= a_long_w && b_long_w ? pos3_w : a_long_w || b_long_w ? pos2_w :
                pos1_w;
            b_class_o <= b_class_w[3:0];
        end
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{win_w[3*LW+16 +: 6], a_class_w[4], b_class_w[5:4]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
