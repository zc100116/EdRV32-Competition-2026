// File: edrv32_cpu2_ib.v
// Spec: cpu-v2-spec 5.5; design 2026-11-30-cpu2-rewrite-microarch.
// Description: Single-issue instruction buffer: an 8-group FIFO in front of a
// one-instruction head register read by D, with a pending second word.
// Clock domain: clk_sys.
module edrv32_cpu2_ib (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Group from F2; flush with the backend redirect.
    input wire flush_i,
    input wire grp_valid_i,
    input wire [216:0] grp_i,
    output wire [3:0] cnt_o,
    output wire [4:0] level_o,

    // Head register.
    output wire ib_valid_o,
    output wire [31:0] ib_instr_o,
    output wire [31:0] ib_pc_o,
    output wire ib_err_o,
    output wire [113:0] ib_bp_o,
    input wire ib_pop_i
);
    // Group format: see edrv32_cpu2_frontend grp_o.
    localparam GW = 217;
    reg [GW-1:0] fifo_r [0:7];
    reg [2:0] fifo_rd_r;
    reg [2:0] fifo_wr_r;
    reg [3:0] fifo_cnt_r;
    reg head_valid_r;
    reg [31:0] head_instr_r;
    reg [31:0] head_pc_r;
    reg head_err_r;
    reg [113:0] head_bp_r;
    reg next_valid_r;
    reg [GW-1:0] next_grp_r;
    wire [GW-1:0] fifo_out_w;
    wire [178:0] head_next_w;
    wire head_free_w;
    wire load_next_w;
    wire load_fifo_w;
    wire load_f2_w;
    wire fifo_wr_w;
    wire fifo_rd_w;

    /* verilator lint_off UNUSEDSIGNAL */
    function [178:0] word_of;
        // Returns {instr, pc, err, bp} of word w_i in group g.
        input [GW-1:0] word_grp_i;
        input w_i;
        reg [28:0] g_pc;
        reg [31:0] instr;
        reg [1:0] taken;
        reg [29:0] target;
        reg [1:0] btb;
        reg [38:0] ras;
        reg [37:0] tinfo;
        reg [1:0] tok;
        reg [3:0] tprov;
        reg [1:0] tdir;
        reg [1:0] talt;
        begin
            g_pc = word_grp_i[216:188];
            instr = w_i ? word_grp_i[185:154] : word_grp_i[153:122];
            taken = word_grp_i[120:119];
            target = word_grp_i[118:89];
            btb = word_grp_i[88:87];
            ras = word_grp_i[86:48];
            tinfo = word_grp_i[47:10];
            tok = word_grp_i[9:8];
            tprov = word_grp_i[7:4];
            tdir = word_grp_i[3:2];
            talt = word_grp_i[1:0];
            word_of = {instr, g_pc, w_i, 2'b00, word_grp_i[121], tok[w_i],
                (w_i ? tprov[3:2] : tprov[1:0]), tdir[w_i], talt[w_i], tinfo, ras,
                btb[w_i], taken[w_i], target};
        end
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */

    assign fifo_out_w = fifo_r[fifo_rd_r];
    assign head_next_w = load_next_w ? word_of(next_grp_r, 1'b1) :
        load_fifo_w ? word_of(fifo_out_w, !fifo_out_w[186]) : word_of(grp_i, !grp_i[186]);
    // Head refills from the pending second word, else the FIFO, else F2 directly.
    assign head_free_w = !head_valid_r || ib_pop_i;
    assign load_next_w = head_free_w && next_valid_r;
    assign load_fifo_w = head_free_w && !next_valid_r && fifo_cnt_r != 4'd0;
    assign load_f2_w = head_free_w && !next_valid_r && fifo_cnt_r == 4'd0 && grp_valid_i;
    assign fifo_wr_w = grp_valid_i && !load_f2_w;
    assign fifo_rd_w = load_fifo_w;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            fifo_rd_r <= 3'd0;
            fifo_wr_r <= 3'd0;
            fifo_cnt_r <= 4'd0;
            head_valid_r <= 1'b0;
            next_valid_r <= 1'b0;
        end else if (flush_i) begin
            fifo_rd_r <= 3'd0;
            fifo_wr_r <= 3'd0;
            fifo_cnt_r <= 4'd0;
            head_valid_r <= 1'b0;
            next_valid_r <= 1'b0;
        end else begin
            if (fifo_wr_w)
                fifo_wr_r <= fifo_wr_r + 3'd1;
            if (fifo_rd_w)
                fifo_rd_r <= fifo_rd_r + 3'd1;
            fifo_cnt_r <= fifo_cnt_r + {3'b0, fifo_wr_w} - {3'b0, fifo_rd_w};
            if (load_next_w) begin
                head_valid_r <= 1'b1;
                next_valid_r <= 1'b0;
            end else if (load_fifo_w) begin
                head_valid_r <= 1'b1;
                next_valid_r <= fifo_out_w[187:186] == 2'b11;
            end else if (load_f2_w) begin
                head_valid_r <= 1'b1;
                next_valid_r <= grp_i[187:186] == 2'b11;
            end else if (ib_pop_i) begin
                head_valid_r <= 1'b0;
            end
        end
    end
    always @(posedge clk_i) begin
        // The slot is free by credit; only the pointer depends on issue (PDS card 130).
        if (grp_valid_i)
            fifo_r[fifo_wr_r] <= grp_i;
        if (load_next_w || load_fifo_w || load_f2_w)
            {head_instr_r, head_pc_r, head_err_r, head_bp_r} <= head_next_w;
        if (load_fifo_w)
            next_grp_r <= fifo_out_w;
        else if (load_f2_w)
            next_grp_r <= grp_i;
    end
    assign ib_valid_o = head_valid_r;
    assign ib_instr_o = head_instr_r;
    assign ib_pc_o = head_pc_r;
    assign ib_err_o = head_err_r;
    assign ib_bp_o = head_bp_r;

    assign cnt_o = fifo_cnt_r;
    assign level_o = {fifo_cnt_r, 1'b0} + {4'b0, head_valid_r} + {4'b0, next_valid_r};
endmodule
