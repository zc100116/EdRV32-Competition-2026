// File: edrv32_cpu2_alu.v
// Spec: cpu-v2-spec 5.2; design 2026-11-30-cpu2-rewrite-microarch (W2).
// Description: Combinational E-stage integer ALU (with shifts and Zba) and branch
// compare of one dual-issue pipe. sum_o also serves as the memory or JALR address.
// Clock domain: none (combinational).
module edrv32_cpu2_alu (
    // Operands: b_i is op2_i or the immediate.
    input wire [31:0] op1_i,
    input wire [31:0] op2_i,
    input wire [31:0] b_i,
    input wire [31:0] link_i,

    // One-hot select: add, sub, shift, slt, sltu, xor, or, and, zba, link.
    input wire [10:0] sel_i,
    input wire [31:0] instr_i,
    input wire [2:0] funct3_i,
    input wire arith_i,

    // Results.
    output wire [31:0] sum_o,
    output wire [31:0] result_o,
    output reg cond_o
);
    wire [32:0] diff_w;
    wire ltu_w;
    wire sflip_w;
    wire lt_w;
    wire eq_w;
    reg [31:0] shift_w;
    wire [31:0] zba_w;
    wire [31:0] ext_w;
    wire [31:0] lb_w;
    assign sum_o = op1_i + b_i;
    assign diff_w = {1'b0, op1_i} - {1'b0, b_i};
    assign ltu_w = diff_w[32];
    // Signed order is the unsigned order, reversed when the signs differ.
    assign sflip_w = op1_i[31] != b_i[31];
    assign lt_w = ltu_w ^ sflip_w;
    // Only branches use equality, and their second operand is never the immediate.
    assign eq_w = op1_i == op2_i;
    always @(*) begin
        if (funct3_i == 3'd1)
            shift_w = op1_i << b_i[4:0];
        else if (arith_i)
            shift_w = $signed(op1_i) >>> b_i[4:0];
        else
            shift_w = op1_i >> b_i[4:0];
    end
    // Zba: funct3 2/4/6 shift by 1/2/3.
    assign zba_w = (op1_i << funct3_i[2:1]) + op2_i;
    assign lb_w = b_i ^ {32{instr_i[5] && instr_i[30]}};
    assign ext_w = {instr_i[5] ? 16'b0 : {16{instr_i[20] ? op1_i[15] : op1_i[7]}},
        !instr_i[5] && !instr_i[20] ? {8{op1_i[7]}} : op1_i[15:8], op1_i[7:0]};
    assign result_o = ({32{sel_i[10]}} & ext_w) |
        ({32{sel_i[0]}} & sum_o) |
        ({32{sel_i[1]}} & diff_w[31:0]) |
        ({32{sel_i[2]}} & shift_w) |
        ({32{sel_i[3]}} & {31'b0, lt_w}) |
        ({32{sel_i[4]}} & {31'b0, ltu_w}) |
        ({32{sel_i[5]}} & (op1_i ^ lb_w)) |
        ({32{sel_i[6]}} & (op1_i | lb_w)) |
        ({32{sel_i[7]}} & (op1_i & lb_w)) |
        ({32{sel_i[8]}} & zba_w) |
        ({32{sel_i[9]}} & link_i);
    always @(*) begin
        case (funct3_i)
            3'd0: cond_o = eq_w;
            3'd1: cond_o = !eq_w;
            3'd4: cond_o = ltu_w ^ sflip_w;
            3'd5: cond_o = !(ltu_w ^ sflip_w);
            3'd6: cond_o = ltu_w;
            3'd7: cond_o = !ltu_w;
            default: cond_o = 1'b0;
        endcase
    end
endmodule

// Experiment: Zbb results computed in M (min/max, rotates, rev8, orc.b, counts).
module edrv32_cpu2_zbb (
    input wire [31:0] instr_i,
    input wire [31:0] a_i,
    input wire [31:0] b_i,
    output reg [31:0] res_o
);
    wire lt_w;
    wire [4:0] n_w;
    wire [4:0] sh_w;
    wire [63:0] rot_w;
    reg [31:0] c_w;
    reg [5:0] cnt_w;
    integer k;
    assign lt_w = (a_i < b_i) ^ (!instr_i[12] && a_i[31] != b_i[31]);
    assign n_w = instr_i[5] ? b_i[4:0] : instr_i[24:20];
    assign sh_w = instr_i[14] ? n_w : 5'd0 - n_w;
    assign rot_w = {a_i, a_i} >> sh_w;
    // clz and ctz count the ones of a mask: ctz ~a & (a-1); clz uses the reversed word.
    always @(*) begin
        for (k = 0; k < 32; k = k + 1)
            c_w[k] = instr_i[20] ? a_i[k] : a_i[31 - k];
        c_w = instr_i[21] ? a_i : ~c_w & (c_w - 32'd1);
        cnt_w = 6'd0;
        for (k = 0; k < 32; k = k + 1)
            cnt_w = cnt_w + {5'b0, c_w[k]};
    end
    always @(*) begin
        if (instr_i[5] && instr_i[25])
            res_o = (lt_w != instr_i[13]) ? a_i : b_i;
        else if (!instr_i[5] && instr_i[14] && !instr_i[30])
            res_o = {{8{|a_i[31:24]}}, {8{|a_i[23:16]}}, {8{|a_i[15:8]}}, {8{|a_i[7:0]}}};
        else if (!instr_i[5] && instr_i[14] && instr_i[27])
            res_o = {a_i[7:0], a_i[15:8], a_i[23:16], a_i[31:24]};
        else if (!instr_i[5] && !instr_i[14])
            res_o = {26'b0, cnt_w};
        else
            res_o = rot_w[31:0];
    end
endmodule
