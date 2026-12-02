// File: edrv32_cpu2_ib2.v
// Spec: cpu-v2-spec 2.3, 5.5; design 2026-11-30-cpu2-rewrite-microarch (W2).
// Description: Dual-issue instruction buffer: an 8-group FIFO in front of two head
// registers and one pending word. F2 groups are predecoded on entry; the heads are
// steered to the two pipes and checked for static pairing here. Group fields shared by
// both words live in two ping-pong registers because at most two groups are in the heads.
// Clock domain: clk_sys.
module edrv32_cpu2_ib2 #(
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Group from F2; flush with the backend redirect.
    input wire flush_i,
    input wire grp_valid_i,
    input wire [216:0] grp_i,
    output wire [3:0] cnt_o,
    output wire [4:0] level_o,

    // Heads by age; pop_i[1] implies pop_i[0].
    output wire [1:0] valid_o,
    output wire pair_o,
    input wire [1:0] pop_i,

    // Heads by age and by pipe: swap_o means the older head uses pipe 1.
    output wire swap_o,
    output wire [31:0] old_instr_o,
    output wire [31:0] young_instr_o,
    output wire [31:0] p0_instr_o,
    output wire [31:0] p1_instr_o,
    output wire [31:0] p0_pc_o,
    output wire [31:0] p1_pc_o,
    output wire p0_known_o,
    output wire err_o,

    // Next cycle's pipe-0 word for the early-load base (spec 5.2): rs1 of words a and b,
    // and where it comes from (0 h0, 1 h1, 2 word a, 3 word b).
    output wire [4:0] nx_a_rs1_o,
    output wire [4:0] nx_b_rs1_o,
    output wire [1:0] nx_p0_o,

    // FP words by age: {no integer destination, no integer rs1}; zero for other words.
    output wire [1:0] old_fp_o,
    output wire [1:0] young_fp_o,

    // The one control transfer (or predicted-taken word) a group may hold.
    output wire [1:0] bx_o,
    output wire [31:0] bx_instr_o,
    output wire [31:0] bx_pc_o,
    output wire [113:0] bx_bp_o
);
    // Group format: see edrv32_cpu2_frontend grp_o. FIFO entries add {pd1, pd0} on top,
    // pd = {cf, p1ok, p0only}: control transfer, pipe 1 capable, or pairs only from
    // pipe 0 (LOAD/STORE/DIV/JALR and the Zbb words that finish in M). Every pd bit is
    // set only for legal words; no bit means class S, an illegal word or a fetch error.
    // A B/JAL with a misaligned target (spec 2.3) never pairs: only cf is set. With an
    // FPU, legal FP words are p0only and pd has the two FP bits of old_fp_o on top.
    localparam PD = FPU_FORMAT == "NONE" ? 3 : 5;
    localparam GW = 217 + 2 * PD;
    localparam WW = 32 + PD;
    // Shared fields kept per group: pc, err, taken and below.
    localparam MW = 151;
    reg [GW-1:0] fifo_r [0:7];
    reg [2:0] fifo_rd_r;
    reg [2:0] fifo_wr_r;
    reg [3:0] fifo_cnt_r;
    reg h0_valid_r;
    reg h1_valid_r;
    reg pend_valid_r;
    // Word registers: {pd, instr[31:0]}.
    reg [WW-1:0] h0_r;
    reg [WW-1:0] h1_r;
    reg [WW-1:0] pend_r;
    // Group register and word number of each head; last_r holds the newest group.
    reg h0_m_r;
    reg h0_w_r;
    reg h1_m_r;
    reg h1_w_r;
    reg last_r;
    reg [MW-1:0] meta0_r;
    reg [MW-1:0] meta1_r;

    // ------------------------------------------------------------------
    // Predecode on entry.
    // ------------------------------------------------------------------
    /* verilator lint_off UNUSEDSIGNAL */
    function [2:0] predecode;
        input [31:0] instr_i;
        input err_i;
        reg [6:0] op;
        reg [2:0] f3;
        reg [6:0] f7;
        reg [4:0] rs2;
        reg cf;
        reg aligned;
        reg jalr;
        reg slow;
        reg alu;
        reg mul;
        reg div;
        reg mem;
        begin
            op = instr_i[6:0];
            f3 = instr_i[14:12];
            f7 = instr_i[31:25];
            rs2 = instr_i[24:20];
            jalr = op == 7'b1100111 && f3 == 3'd0;
            cf = op == 7'b1101111 || (op == 7'b1100011 && f3[2:1] != 2'b01);
            aligned = instr_i[3] ? !instr_i[21] : !instr_i[8];
            alu = op == 7'b0110111 || op == 7'b0010111 ||
                (op == 7'b0010011 &&
                (f3 == 3'd1 ? (f7 == 7'd0 || (f7 == 7'h30 && rs2[4:1] == 4'b0010)) :
                f3 == 3'd5 ? (f7 == 7'd0 || f7 == 7'h20 || f7 == 7'h30) : 1'b1)) ||
                (op == 7'b0110011 && (f7 == 7'd0 ||
                (f7 == 7'h20 && (f3 == 3'd0 || f3[2])) ||
                (f7 == 7'h30 && f3[1:0] == 2'd1) ||
                (f7 == 7'h04 && f3 == 3'd4 && rs2 == 5'd0) ||
                (f7 == 7'h10 && (f3 == 3'd2 || f3 == 3'd4 || f3 == 3'd6))));
            // MIN/MAX, CLZ/CTZ/CPOP, REV8 and ORC.B.
            slow = (op == 7'b0110011 && f7 == 7'h05 && f3[2]) ||
                (op == 7'b0010011 && ((f3 == 3'd1 && f7 == 7'h30 && rs2 < 5'd3) ||
                (f3 == 3'd5 && ((f7 == 7'h34 && rs2 == 5'd24) ||
                (f7 == 7'h14 && rs2 == 5'd7)))));
            mul = op == 7'b0110011 && f7 == 7'd1 && !f3[2];
            div = op == 7'b0110011 && f7 == 7'd1 && f3[2];
            mem = (op == 7'b0000011 && f3 != 3'd3 && f3[2:1] != 2'b11) ||
                (op == 7'b0100011 && !f3[2] && f3 != 3'd3);
            predecode = err_i ? 3'b000 : {cf || jalr, (cf && aligned) || alu || mul,
                mem || div || jalr || slow};
        end
    endfunction

    // Register fields used by the static pairing rules (both words are p1ok or p0only).
    // fp_i holds the FP bits of the word.
    function writes_rd;
        input [31:0] instr_i;
        input [1:0] fp_i;
        writes_rd = instr_i[11:7] != 5'd0 && instr_i[5:2] != 4'b1000 && !fp_i[1];
    endfunction
    function reads_reg;
        input [31:0] instr_i;
        input [1:0] fp_i;
        input [4:0] reg_i;
        reg use1;
        reg use2;
        begin
            // rs1: all but LUI/AUIPC/JAL; rs2: branch, store and register-register.
            use1 = instr_i[4:2] != 3'b101 && instr_i[6:2] != 5'b11011 && !fp_i[0];
            use2 = instr_i[5:2] == 4'b1000 || instr_i[6:2] == 5'b01100;
            reads_reg = (use1 && instr_i[19:15] == reg_i) ||
                (use2 && instr_i[24:20] == reg_i);
        end
    endfunction
    function is_mul;
        input [31:0] instr_i;
        is_mul = instr_i[6:2] == 5'b01100 && instr_i[25] && !instr_i[14];
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */

    // ------------------------------------------------------------------
    // Refill.
    // ------------------------------------------------------------------
    wire [2:0] pd0_w;
    wire [2:0] pd1_w;
    wire [GW-1:0] in_w;
    wire [GW-1:0] fifo_out_w;
    wire [GW-1:0] g_w;
    wire g_valid_w;
    wire g_w0_w;
    wire g_two_w;
    wire [WW-1:0] g_word0_w;
    wire [WW-1:0] g_word1_w;
    wire [WW-1:0] g_first_w;
    wire [MW-1:0] g_meta_w;
    wire a_valid_w;
    wire [WW-1:0] a_w;
    wire a_m_w;
    wire a_word_w;
    wire b_valid_w;
    wire [WW-1:0] b_w;
    wire b_word_w;
    wire keep2_w;
    wire keep1_w;
    wire take_w;
    wire fifo_wr_w;
    wire fifo_rd_w;
    assign pd0_w = predecode(grp_i[153:122], grp_i[121]);
    assign pd1_w = predecode(grp_i[185:154], grp_i[121]);
    generate
        if (FPU_FORMAT == "NONE") begin : g_int
            assign in_w = {pd1_w, pd0_w, grp_i};
            assign old_fp_o = 2'b00;
            assign young_fp_o = 2'b00;
        end else begin : g_fp
            wire fp0_w;
            wire fp1_w;
            wire fp0_no_rs1_w;
            wire fp1_no_rs1_w;
            wire fp0_no_rd_w;
            wire fp1_no_rd_w;
            edrv32_cpu2_fpu_predecode #(
                .FPU_FORMAT(FPU_FORMAT)
            ) u_word0 (
                .instr_i(grp_i[153:122]),
                .legal_o(fp0_w),
                .no_rs1_o(fp0_no_rs1_w),
                .no_rd_o(fp0_no_rd_w)
            );
            edrv32_cpu2_fpu_predecode #(
                .FPU_FORMAT(FPU_FORMAT)
            ) u_word1 (
                .instr_i(grp_i[185:154]),
                .legal_o(fp1_w),
                .no_rs1_o(fp1_no_rs1_w),
                .no_rd_o(fp1_no_rd_w)
            );
            assign in_w = {fp1_no_rd_w, fp1_no_rs1_w, pd1_w[2:1],
                pd1_w[0] || (fp1_w && !grp_i[121]),
                fp0_no_rd_w, fp0_no_rs1_w, pd0_w[2:1],
                pd0_w[0] || (fp0_w && !grp_i[121]), grp_i};
            assign old_fp_o = h0_r[36:35];
            assign young_fp_o = h1_r[36:35];
        end
    endgenerate
    assign fifo_out_w = fifo_r[fifo_rd_r];
    assign g_w = fifo_cnt_r != 4'd0 ? fifo_out_w : in_w;
    assign g_valid_w = fifo_cnt_r != 4'd0 || grp_valid_i;
    assign g_w0_w = g_w[186];
    assign g_two_w = g_w[187:186] == 2'b11;
    assign g_word0_w = {g_w[217 +: PD], g_w[153:122]};
    assign g_word1_w = {g_w[217+PD +: PD], g_w[185:154]};
    assign g_first_w = g_w0_w ? g_word0_w : g_word1_w;
    assign g_meta_w = {g_w[216:188], g_w[121:0]};

    // Word a is the oldest word behind the heads, word b the next one.
    assign a_valid_w = pend_valid_r || g_valid_w;
    assign a_w = pend_valid_r ? pend_r : g_first_w;
    assign a_m_w = pend_valid_r ? last_r : !last_r;
    assign a_word_w = pend_valid_r || !g_w0_w;
    assign b_valid_w = g_valid_w && (pend_valid_r || g_two_w);
    assign b_w = pend_valid_r ? g_first_w : g_word1_w;
    assign b_word_w = !pend_valid_r || !g_w0_w;

    // Heads that stay after this cycle's pops: two, exactly one, or none.
    assign keep2_w = h1_valid_r && !pop_i[0];
    assign keep1_w = h1_valid_r ? pop_i[0] && !pop_i[1] : h0_valid_r && !pop_i[0];
    // A group is taken only when its first word enters a head.
    assign take_w = g_valid_w && !keep2_w && !(keep1_w && pend_valid_r);
    assign fifo_rd_w = take_w && fifo_cnt_r != 4'd0;
    assign fifo_wr_w = grp_valid_i && !(take_w && fifo_cnt_r == 4'd0);

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            fifo_rd_r <= 3'd0;
            fifo_wr_r <= 3'd0;
            fifo_cnt_r <= 4'd0;
            h0_valid_r <= 1'b0;
            h1_valid_r <= 1'b0;
            pend_valid_r <= 1'b0;
            last_r <= 1'b0;
        end else if (flush_i) begin
            fifo_rd_r <= 3'd0;
            fifo_wr_r <= 3'd0;
            fifo_cnt_r <= 4'd0;
            h0_valid_r <= 1'b0;
            h1_valid_r <= 1'b0;
            pend_valid_r <= 1'b0;
        end else begin
            if (fifo_wr_w)
                fifo_wr_r <= fifo_wr_r + 3'd1;
            if (fifo_rd_w)
                fifo_rd_r <= fifo_rd_r + 3'd1;
            fifo_cnt_r <= fifo_cnt_r + {3'b0, fifo_wr_w} - {3'b0, fifo_rd_w};
            h0_valid_r <= keep2_w || keep1_w || a_valid_w;
            h1_valid_r <= keep2_w || (keep1_w ? a_valid_w : b_valid_w);
            if (!keep2_w)
                pend_valid_r <= take_w && g_two_w && (keep1_w || pend_valid_r);
            if (take_w)
                last_r <= !last_r;
        end
    end
    always @(posedge clk_i) begin
        // The slot is free by credit; only the pointer depends on issue (PDS card 130).
        if (grp_valid_i)
            fifo_r[fifo_wr_r] <= in_w;
        if (!keep1_w && !keep2_w) begin
            h0_r <= a_w;
            h0_m_r <= a_m_w;
            h0_w_r <= a_word_w;
        end else if (pop_i[0]) begin
            h0_r <= h1_r;
            h0_m_r <= h1_m_r;
            h0_w_r <= h1_w_r;
        end
        if (!keep2_w) begin
            h1_r <= keep1_w ? a_w : b_w;
            h1_m_r <= keep1_w ? a_m_w : !last_r;
            h1_w_r <= keep1_w ? a_word_w : b_word_w;
        end
        if (take_w)
            pend_r <= g_word1_w;
        if (take_w && last_r)
            meta0_r <= g_meta_w;
        if (take_w && !last_r)
            meta1_r <= g_meta_w;
    end
    assign cnt_o = fifo_cnt_r;
    assign level_o = {fifo_cnt_r, 1'b0} + {4'b0, h0_valid_r} + {4'b0, h1_valid_r} +
        {4'b0, pend_valid_r};

    // ------------------------------------------------------------------
    // Pipe steering (spec 2.3 rule 1): swap only when the younger head needs pipe 0.
    // ------------------------------------------------------------------
    wire [31:0] i0_w;
    wire [31:0] i1_w;
    wire p0_m_w;
    wire p1_m_w;
    assign i0_w = h0_r[31:0];
    assign i1_w = h1_r[31:0];
    assign swap_o = h1_valid_r && h0_r[33] && h1_r[32];
    assign old_instr_o = i0_w;
    assign young_instr_o = i1_w;
    assign p0_instr_o = swap_o ? i1_w : i0_w;
    assign p1_instr_o = swap_o ? i0_w : i1_w;
    assign p0_m_w = swap_o ? h1_m_r : h0_m_r;
    assign p1_m_w = swap_o ? h0_m_r : h1_m_r;
    assign p0_pc_o = {p0_m_w ? meta1_r[150:122] : meta0_r[150:122],
        swap_o ? h1_w_r : h0_w_r, 2'b00};
    assign p1_pc_o = {p1_m_w ? meta1_r[150:122] : meta0_r[150:122],
        swap_o ? h0_w_r : h1_w_r, 2'b00};
    assign p0_known_o = swap_o || |h0_r[34:32];

    // Next cycle's pipe 0, by the same selects as the head registers above.
    wire [1:0] h0_src_w;
    wire [1:0] h1_src_w;
    wire h0_p1ok_nx_w;
    wire h1_p0only_nx_w;
    wire swap_nx_w;
    assign h0_src_w = !keep1_w && !keep2_w ? 2'd2 : pop_i[0] ? 2'd1 : 2'd0;
    assign h1_src_w = keep2_w ? 2'd1 : keep1_w ? 2'd2 : 2'd3;
    assign h0_p1ok_nx_w = h0_src_w == 2'd2 ? a_w[33] : h0_src_w == 2'd1 ? h1_r[33] : h0_r[33];
    assign h1_p0only_nx_w = h1_src_w == 2'd2 ? a_w[32] : h1_src_w == 2'd3 ? b_w[32] : h1_r[32];
    assign swap_nx_w = !flush_i && (keep2_w || (keep1_w ? a_valid_w : b_valid_w)) &&
        h0_p1ok_nx_w && h1_p0only_nx_w;
    assign nx_p0_o = swap_nx_w ? h1_src_w : h0_src_w;
    assign nx_a_rs1_o = a_w[19:15];
    assign nx_b_rs1_o = b_w[19:15];
    assign err_o = h0_m_r ? meta1_r[121] : meta0_r[121];
    assign valid_o = {h1_valid_r, h0_valid_r};

    // ------------------------------------------------------------------
    // Branch information, and static pairing (spec 2.3 rules 2-4). Heads that write the
    // same register do not pair, so one stage never holds two writers of a register. FLD
    // and FSD pair only as the older word.
    // ------------------------------------------------------------------
    wire [1:0] h0_taken_w;
    wire [1:0] h1_taken_w;
    wire bx_m_w;
    wire bx_w_w;
    wire [MW-1:0] bx_meta_w;
    assign h0_taken_w = h0_m_r ? meta1_r[120:119] : meta0_r[120:119];
    assign h1_taken_w = h1_m_r ? meta1_r[120:119] : meta0_r[120:119];
    assign bx_o[0] = h0_r[34] || h0_taken_w[h0_w_r];
    assign bx_o[1] = h1_r[34] || h1_taken_w[h1_w_r];
    assign bx_m_w = bx_o[0] ? h0_m_r : h1_m_r;
    assign bx_w_w = bx_o[0] ? h0_w_r : h1_w_r;
    assign bx_meta_w = bx_m_w ? meta1_r : meta0_r;
    assign bx_instr_o = bx_o[0] ? i0_w : i1_w;
    assign bx_pc_o = {bx_meta_w[150:122], bx_w_w, 2'b00};
    // {tok, prov, pred, alt, info, ras, btb, taken, target}.
    assign bx_bp_o = {
        bx_w_w ? bx_meta_w[9] : bx_meta_w[8],
        bx_w_w ? bx_meta_w[7:6] : bx_meta_w[5:4],
        bx_w_w ? bx_meta_w[3] : bx_meta_w[2],
        bx_w_w ? bx_meta_w[1] : bx_meta_w[0],
        bx_meta_w[47:10],
        bx_meta_w[86:48],
        bx_w_w ? bx_meta_w[88] : bx_meta_w[87],
        bx_w_w ? bx_meta_w[120] : bx_meta_w[119],
        bx_meta_w[118:89]
    };

    assign pair_o = h1_valid_r && (h0_r[33] || h0_r[32]) && (h1_r[33] || h1_r[32]) &&
        (h0_r[33] || h1_r[33]) &&
        !(FPU_FORMAT == "FD" && !i1_w[6] && i1_w[4:2] == 3'b001 && i1_w[12]) &&
        !(bx_o[0] && bx_o[1]) && !(is_mul(i0_w) && is_mul(i1_w)) &&
        !(writes_rd(i0_w, old_fp_o) && (reads_reg(i1_w, young_fp_o, i0_w[11:7]) ||
        (writes_rd(i1_w, young_fp_o) && i1_w[11:7] == i0_w[11:7])));

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{bx_meta_w[121]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
