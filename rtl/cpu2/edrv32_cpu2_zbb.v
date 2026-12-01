// File: edrv32_cpu2_zbb.v
// Spec: cpu-v2-spec 5.2; design 2026-11-30-cpu2-rewrite-microarch (Zbb).
// Description: Combinational M-stage result select. E decodes the Zbb operations that
// do not finish there into sel_i; every other instruction passes a_i unchanged.
// Clock domain: none (combinational).
module edrv32_cpu2_zbb (
    // Operands registered at the end of E.
    input wire [31:0] a_i,
    input wire [31:0] b_i,

    // 0 a_i (also MIN/MAX picking rs1), 1 b_i (MIN/MAX picking rs2), 2 REV8,
    // 3 ORC.B, or with count_i CLZ/CTZ/CPOP from instruction bits 20 and 21.
    input wire [1:0] sel_i,
    input wire count_i,
    input wire ctz_i,
    input wire cpop_i,

    // Result.
    output wire [31:0] result_o
);
    reg [7:0] nz_w;
    // Two bits per nibble; a flat vector, because PDS maps an array read with a variable
    // index to RAM (card 120).
    reg [15:0] pos_w;
    reg [2:0] idx_w;
    reg [5:0] pop_w;
    wire [5:0] zeros_w;
    wire [5:0] count_w;
    wire [3:0] orc_w;
    wire [31:0] rev_w;
    wire [31:0] low_w;
    integer k;
    // CLZ and CTZ share one encoder: the first nonzero nibble from the end being counted,
    // and the number of zeros before its first one.
    always @(*) begin
        idx_w = 3'd0;
        pop_w = 6'd0;
        for (k = 0; k < 8; k = k + 1) begin
            nz_w[k] = |a_i[k*4 +: 4];
            if (ctz_i)
                pos_w[k*2 +: 2] = a_i[k*4] ? 2'd0 : a_i[k*4+1] ? 2'd1 : a_i[k*4+2] ? 2'd2 : 2'd3;
            else
                pos_w[k*2 +: 2] = a_i[k*4+3] ? 2'd0 : a_i[k*4+2] ? 2'd1 : a_i[k*4+1] ? 2'd2 : 2'd3;
            pop_w = pop_w + {3'b0, {2'b0, a_i[k*4]} + {2'b0, a_i[k*4+1]} +
                {2'b0, a_i[k*4+2]} + {2'b0, a_i[k*4+3]}};
        end
        if (ctz_i) begin
            for (k = 7; k >= 0; k = k - 1)
                if (nz_w[k])
                    idx_w = k[2:0];
        end else begin
            for (k = 0; k < 8; k = k + 1)
                if (nz_w[k])
                    idx_w = k[2:0];
        end
    end
    assign zeros_w = nz_w == 8'd0 ? 6'd32 : {1'b0, idx_w ^ {3{!ctz_i}}, pos_w[{idx_w, 1'b0} +: 2]};
    assign count_w = cpop_i ? pop_w : zeros_w;
    assign orc_w = {|a_i[31:24], |a_i[23:16], |a_i[15:8], |a_i[7:0]} & {4{!count_i}};
    assign rev_w = {a_i[7:0], a_i[15:8], a_i[23:16], a_i[31:24]};
    assign low_w = {{8{orc_w[3]}}, {8{orc_w[2]}}, {8{orc_w[1]}}, {8{orc_w[0]}}} |
        {26'b0, count_w & {6{count_i}}};
    assign result_o = sel_i[1] ? (sel_i[0] ? low_w : rev_w) : (sel_i[0] ? b_i : a_i);
endmodule
