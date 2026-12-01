// File: edrv32_cpu2_alu.v
// Spec: cpu-v2-spec 5.2; design 2026-11-30-cpu2-rewrite-microarch (W2).
// Description: Combinational E-stage integer ALU (with Zba and single-cycle Zbb) and branch
// compare of one dual-issue pipe. sum_o also serves as the memory or JALR address.
// Clock domain: none (combinational).
module edrv32_cpu2_alu (
    // Operands: b_i is op2_i or the immediate.
    input wire [31:0] op1_i,
    input wire [31:0] op2_i,
    input wire [31:0] b_i,
    input wire [31:0] link_i,

    // Select: add, sub, shift, slt, sltu, logic truth table indexed by {op1, b} (four
    // bits), zba, link. ext_i turns a shift into a sign or zero extension.
    input wire [10:0] sel_i,
    input wire ext_i,
    /* verilator lint_off UNUSEDSIGNAL */
    input wire [31:0] instr_i,
    /* verilator lint_on UNUSEDSIGNAL */

    // Results; pick_b_o is set when MIN/MAX (funct3 4 to 7) returns b_i.
    output wire [31:0] sum_o,
    output wire [31:0] result_o,
    output wire pick_b_o,
    output reg cond_o
);
    wire [32:0] diff_w;
    wire ltu_w;
    wire sflip_w;
    wire lt_w;
    wire eq_w;
    wire [2:0] funct3_w;
    wire [31:0] shift_w;
    wire [31:0] logic_w;
    wire [31:0] zba_w;
    assign funct3_w = instr_i[14:12];
    assign sum_o = op1_i + b_i;
    assign diff_w = {1'b0, op1_i} - {1'b0, b_i};
    assign ltu_w = diff_w[32];
    // Signed order is the unsigned order, reversed when the signs differ.
    assign sflip_w = op1_i[31] != b_i[31];
    assign lt_w = ltu_w ^ sflip_w;
    // Only branches use equality, and their second operand is never the immediate.
    assign eq_w = op1_i == op2_i;
    // MIN/MAX compare by subtraction like SLT: funct3 bit 0 is unsigned, bit 1 is MAX.
    assign pick_b_o = (ltu_w ^ (sflip_w && !funct3_w[0])) == funct3_w[1];
    edrv32_cpu2_shift u_shift (
        .a_i(op1_i),
        .amt_i(b_i[4:0]),
        .en_i(sel_i[2]),
        .ext_i(ext_i),
        .instr_i(instr_i),
        .result_o(shift_w)
    );
    assign logic_w = ({32{sel_i[5]}} & ~op1_i & ~b_i) | ({32{sel_i[6]}} & ~op1_i & b_i) |
        ({32{sel_i[7]}} & op1_i & ~b_i) | ({32{sel_i[8]}} & op1_i & b_i);
    // Zba: funct3 2/4/6 shift by 1/2/3.
    assign zba_w = (op1_i << funct3_w[2:1]) + op2_i;
    assign result_o = shift_w | (({32{sel_i[0]}} & sum_o) |
        ({32{sel_i[1]}} & diff_w[31:0]) |
        {31'b0, (sel_i[3] && lt_w) || (sel_i[4] && ltu_w)} |
        logic_w |
        ({32{sel_i[9]}} & zba_w) |
        ({32{sel_i[10]}} & link_i));
    always @(*) begin
        case (funct3_w)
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
