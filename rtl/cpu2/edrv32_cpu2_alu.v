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
    input wire [9:0] sel_i,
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
    assign result_o = ({32{sel_i[0]}} & sum_o) |
        ({32{sel_i[1]}} & diff_w[31:0]) |
        ({32{sel_i[2]}} & shift_w) |
        ({32{sel_i[3]}} & {31'b0, lt_w}) |
        ({32{sel_i[4]}} & {31'b0, ltu_w}) |
        ({32{sel_i[5]}} & (op1_i ^ b_i)) |
        ({32{sel_i[6]}} & (op1_i | b_i)) |
        ({32{sel_i[7]}} & (op1_i & b_i)) |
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
