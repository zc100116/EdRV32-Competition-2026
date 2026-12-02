// File: edrv32_cpu3_align.v
// Spec: cpu-v3-spec 5.2.5, 5.2.8, 5.3.1; design 2026-12-01-cpu3-microarch section 6 and
// 2026-12-02-cpu3-3wide section 3.
// Description: Fetch buffer and AL stage. Groups of eight halfwords wait in an 8-entry
// FIFO; H0 and H1 hold the next two in their fetched lanes. AL takes up to three
// instructions from the next six halfwords and registers them for rename.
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
    input wire [31:4] grp_pc_i,
    input wire [127:0] grp_data_i,
    input wire [2:0] grp_first_i,
    input wire [2:0] grp_last_i,
    input wire grp_taken_i,
    input wire grp_err_i,
    input wire [4:0] grp_ftq_i,
    output wire [3:0] fb_cnt_o,

    // Rename slots; slot k uses bit k and field k. FTQ entry and position belong to the
    // last halfword; class: {jalr, jal, branch, 32-bit} of edrv32_cpu3_predecode. A later
    // slot can be valid without the older ones after rename took those.
    // Slot A only: PC, serial, taken_o (predicted taken here), bad_o (the prediction ends
    // inside this 32-bit instruction), err_o (fetch error, in the second half when
    // err_hi_o is set).
    output reg [2:0] s_valid_o,
    output reg [95:0] s_instr_o,
    output reg [14:0] s_ftq_o,
    output reg [8:0] s_pos_o,
    output reg [11:0] s_class_o,
    output reg [31:1] a_pc_o,
    output reg a_serial_o,
    output reg a_taken_o,
    output reg a_bad_o,
    output reg a_err_o,
    output reg a_err_hi_o,

    // Slots rename accepts in this cycle.
    input wire [2:0] s_take_i
);
    // Lane: {class[5:0], half[15:0]}. Group: {0, pc[27:0], ftq[4:0], err, taken,
    // last[2:0], first[2:0], 8 lanes}.
    localparam LW = 22;
    localparam GW = 224;
    localparam NL = 8;

    // ------------------------------------------------------------------
    // Fetch buffer FIFO. The oldest group comes from it, or straight from fetch.
    // ------------------------------------------------------------------
    wire [47:0] class_w;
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
        for (g = 0; g < NL; g = g + 1) begin : g_lane
            edrv32_cpu3_predecode u_predecode (
                .half_i(grp_data_i[g*16 +: 16]),
                .class_o(class_w[g*6 +: 6])
            );
            assign grp_w[g*LW +: LW] = {class_w[g*6 +: 6], grp_data_i[g*16 +: 16]};
        end
        for (g = 0; g < GW / 32; g = g + 1) begin : g_fifo
            edrv32_ram_cpu2_rf u_fifo (
                .clk_i(clk_i),
                .wr_en_i(push_w),
                .wr_addr_i({2'b00, wr_r}),
                .wr_data_i(grp_w[g*32 +: 32]),
                .rd_addr_i({2'b00, rd_r}),
                .rd_data_o(fifo_w[g*32 +: 32])
            );
        end
    endgenerate
    assign grp_w[GW-1:NL*LW] = {7'b0, grp_pc_i, grp_ftq_i, grp_err_i, grp_taken_i,
        grp_last_i, grp_first_i};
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

    // The lanes stay where fetch put them; the window indexes them from the first valid
    // lane, so no rotation is needed.
    wire [2:0] in_first_w;
    wire [2:0] in_span_w;
    wire [NL*LW-1:0] in_lanes_w;
    assign in_first_w = in_w[NL*LW +: 3];
    // Number of valid halfwords minus one.
    assign in_span_w = in_w[NL*LW+3 +: 3] - in_first_w;
    assign in_lanes_w = in_w[NL*LW-1:0];

    // ------------------------------------------------------------------
    // H0 and H1. off_r is the lane of the next halfword in H0, and left_r is the number
    // of halfwords of H0 after it. H1 starts at lane h1_first_r.
    // ------------------------------------------------------------------
    reg h0_valid_r;
    reg h1_valid_r;
    reg [NL*LW-1:0] h0_lanes_r;
    reg [NL*LW-1:0] h1_lanes_r;
    reg [31:4] h0_pc_r;
    reg [31:4] h1_pc_r;
    reg [4:0] h0_ftq_r;
    reg [4:0] h1_ftq_r;
    reg [2:0] h1_first_r;
    reg [2:0] h1_span_r;
    reg h0_taken_r;
    reg h1_taken_r;
    reg h0_err_r;
    reg h1_err_r;
    reg [2:0] off_r;
    reg [2:0] left_r;
    wire fire_w;

    // Window entry k (from 0) is the k-th next halfword: lane off_r + k of H0 while
    // k <= left_r, else the (k - left_r - 1)-th valid lane of H1. Entries 0-5 carry data;
    // entry 6 only tells whether a halfword is left after using six.
    wire [6*LW-1:0] win_w;
    wire [6:0] in_h1_w;
    wire [6:0] valid_w;
    wire [5:0] end_w;
    wire [17:0] pos_w;
    generate
        for (g = 0; g < 7; g = g + 1) begin : g_win
            // Index among the valid lanes of H1.
            wire [2:0] h1_rel_w;
            if (g == 0) begin : g_first
                assign in_h1_w[g] = 1'b0;
            end else begin : g_later
                assign in_h1_w[g] = g[2:0] > left_r;
            end
            assign h1_rel_w = g[2:0] - left_r - 3'd1;
            assign valid_w[g] = !in_h1_w[g] || (h1_valid_r && h1_rel_w <= h1_span_r);
            if (g < 6) begin : g_data
                wire [2:0] h0_lane_w;
                wire [2:0] h1_lane_w;
                assign h0_lane_w = off_r + g[2:0];
                assign h1_lane_w = h1_first_r + h1_rel_w;
                assign win_w[g*LW +: LW] = in_h1_w[g] ? h1_lanes_r[h1_lane_w*LW +: LW] :
                    h0_lanes_r[h0_lane_w*LW +: LW];
                // The last halfword of a group that ends with a predicted taken branch.
                assign end_w[g] = in_h1_w[g] ? h1_taken_r && h1_rel_w == h1_span_r :
                    h0_taken_r && g[2:0] == left_r;
                // Position in the group is the lane.
                assign pos_w[g*3 +: 3] = in_h1_w[g] ? h1_lane_w : h0_lane_w;
            end
        end
    endgenerate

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
    // Slots B and C. B starts at entry 1 or 2, C at entry 2, 3 or 4; every start is
    // checked at once, and the lengths of the older slots pick one. A JAL without a taken
    // prediction, a taken prediction on another instruction, a serial instruction and a
    // JALR that writes a register must be in slot A.
    // ------------------------------------------------------------------
    wire [4:1] ok_w;
    wire [4:1] long_w;
    generate
        for (g = 1; g < 5; g = g + 1) begin : g_ok
            wire [5:0] kind_w;
            wire last_w;
            wire fix_w;
            assign kind_w = win_w[g*LW+16 +: 6];
            assign long_w[g] = kind_w[0];
            assign last_w = kind_w[0] ? end_w[g+1] : end_w[g];
            assign fix_w = last_w ? kind_w[3:1] == 3'd0 : kind_w[2];
            assign ok_w[g] = valid_w[g] && !kind_w[5] && !kind_w[4] && !fix_w &&
                (!kind_w[0] || (valid_w[g+1] && !end_w[g]));
        end
    endgenerate
    wire [2:0] b_at_w;
    wire [2:0] c_at_w;
    wire b_long_w;
    wire c_long_w;
    wire b_valid_w;
    wire c_valid_w;
    assign b_at_w = a_long_w ? 3'd2 : 3'd1;
    assign b_long_w = long_w[b_at_w];
    assign c_at_w = b_at_w + (b_long_w ? 3'd2 : 3'd1);
    assign c_long_w = long_w[c_at_w];
    assign b_valid_w = a_valid_w && !h0_err_r && !(h1_valid_r && h1_err_r) && !a_bad_w &&
        ok_w[b_at_w];
    assign c_valid_w = b_valid_w && ok_w[c_at_w];

    // ------------------------------------------------------------------
    // Use up the halfwords and refill H0 and H1. The state after using one to six
    // halfwords is ready before used_w, which selects it.
    // ------------------------------------------------------------------
    // Number of halfwords used, minus one.
    wire [2:0] used_w;
    wire [17:0] next_off_w;
    wire [17:0] next_left_w;
    wire moved_w;
    wire rest_w;
    assign fire_w = a_valid_w && &(~s_valid_o | s_take_i);
    assign used_w = {2'b0, a_long_w} + {2'b0, b_valid_w} + {2'b0, b_valid_w && b_long_w} +
        {2'b0, c_valid_w} + {2'b0, c_valid_w && c_long_w};
    generate
        for (g = 0; g < 6; g = g + 1) begin : g_next
            // Entry g + 1 is the next one; rel_w is its index among the valid lanes of H1
            // when it is there.
            wire [2:0] rel_w;
            assign rel_w = g[2:0] - left_r;
            assign next_off_w[g*3 +: 3] = in_h1_w[g+1] ? h1_first_r + rel_w :
                off_r + g[2:0] + 3'd1;
            assign next_left_w[g*3 +: 3] = in_h1_w[g+1] ? h1_span_r - rel_w :
                left_r - g[2:0] - 3'd1;
        end
    endgenerate
    // H0 is used up, and whether any halfword is left in H0 and H1.
    assign moved_w = fire_w && left_r <= used_w;
    assign rest_w = valid_w[used_w + 3'd1];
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
            off_r <= in_first_w;
            left_r <= in_span_w;
        end else if (fire_w) begin
            off_r <= next_off_w[used_w*3 +: 3];
            left_r <= next_left_w[used_w*3 +: 3];
        end
    end
    always @(posedge clk_i) begin
        if (h0_load_w) begin
            h0_lanes_r <= h0_from_h1_w ? h1_lanes_r : in_lanes_w;
            h0_pc_r <= h0_from_h1_w ? h1_pc_r : in_w[NL*LW+13 +: 28];
            h0_ftq_r <= h0_from_h1_w ? h1_ftq_r : in_w[NL*LW+8 +: 5];
            h0_err_r <= h0_from_h1_w ? h1_err_r : in_w[NL*LW+7];
            h0_taken_r <= h0_from_h1_w ? h1_taken_r : in_w[NL*LW+6];
        end
        if (!h1_valid_r || moved_w) begin
            h1_lanes_r <= in_lanes_w;
            h1_pc_r <= in_w[NL*LW+13 +: 28];
            h1_ftq_r <= in_w[NL*LW+8 +: 5];
            h1_err_r <= in_w[NL*LW+7];
            h1_taken_r <= in_w[NL*LW+6];
            h1_first_r <= in_first_w;
            h1_span_r <= in_span_w;
        end
    end

    // ------------------------------------------------------------------
    // AL to RN registers.
    // ------------------------------------------------------------------
    // Instruction starting at an entry, its FTQ entry and position (of its last
    // halfword).
    function [31:0] instr_at;
        input [2:0] at_i;
        input [6*LW-1:0] win_i;
        reg [5*LW-1:0] lo;
        reg [2:0] hi;
        begin
            lo = win_i[0 +: 5*LW];
            hi = at_i + 3'd1;
            instr_at = {win_i[hi*LW +: 16], lo[at_i*LW +: 16]};
        end
    endfunction
    wire [2:0] a_last_w;
    wire [2:0] b_last_w;
    wire [2:0] c_last_w;
    assign a_last_w = a_two_w ? 3'd1 : 3'd0;
    assign b_last_w = b_at_w + {2'b0, b_long_w};
    assign c_last_w = c_at_w + {2'b0, c_long_w};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            s_valid_o <= 3'b000;
        end else if (flush_i) begin
            s_valid_o <= 3'b000;
        end else if (&(~s_valid_o | s_take_i)) begin
            s_valid_o <= {c_valid_w, b_valid_w, a_valid_w};
        end else begin
            s_valid_o <= s_valid_o & ~s_take_i;
        end
    end
    always @(posedge clk_i) begin
        if (fire_w) begin
            s_instr_o <= {instr_at(c_at_w, win_w), instr_at(b_at_w, win_w),
                instr_at(3'd0, win_w)};
            s_ftq_o <= {in_h1_w[c_last_w] ? h1_ftq_r : h0_ftq_r,
                in_h1_w[b_last_w] ? h1_ftq_r : h0_ftq_r,
                in_h1_w[a_last_w] ? h1_ftq_r : h0_ftq_r};
            s_pos_o <= {pos_w[c_last_w*3 +: 3], pos_w[b_last_w*3 +: 3],
                pos_w[a_last_w*3 +: 3]};
            s_class_o <= {win_w[c_at_w*LW+16 +: 4], win_w[b_at_w*LW+16 +: 4],
                a_class_w[3:0]};
            a_pc_o <= {h0_pc_r, pos_w[2:0]};
            a_serial_o <= a_class_w[5];
            a_taken_o <= a_long_w ? end_w[1] : end_w[0];
            a_bad_o <= a_bad_w;
            a_err_o <= h0_err_r || a_err_hi_w;
            a_err_hi_o <= a_err_hi_w;
        end
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = a_class_w[4];
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
