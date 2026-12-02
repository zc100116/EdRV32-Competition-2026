// File: edrv32_cpu3_alu_dec.v
// Spec: cpu-v3-spec 2.1, 5.4.4; design 2026-12-01-cpu3-microarch section 4.
// Description: RR decode of an expanded integer instruction for edrv32_cpu2_alu: select,
// extension, immediate, and the slow Zbb select. Only legal instructions matter; an
// illegal one gets some ALU result. Clock domain: none (combinational).
module edrv32_cpu3_alu_dec (
    input wire [31:0] instr_i,

    // edrv32_cpu2_alu select and extension; use_imm_o: b is the immediate.
    output reg [10:0] sel_o,
    output wire ext_o,
    output wire use_imm_o,
    output wire [31:0] imm_o,

    // Slow Zbb: the operation is in the M stage of edrv32_cpu2_zbb. MIN/MAX pick b when
    // the ALU says so; the others are REV8 (2), or ORC.B and the counts (3).
    output wire zbb_o,
    output wire [1:0] zbb_sel_o
);
    wire [6:0] op_w;
    wire [2:0] f3_w;
    wire lui_w;
    wire auipc_w;
    wire jump_w;
    wire opimm_w;
    wire opreg_w;
    wire zba_w;
    wire sub_w;
    wire arith_w;
    wire xor_w;
    wire or_w;
    wire and_w;
    assign op_w = instr_i[6:0];
    assign f3_w = instr_i[14:12];
    assign lui_w = op_w == 7'b0110111;
    assign auipc_w = op_w == 7'b0010111;
    assign jump_w = op_w == 7'b1101111 || op_w == 7'b1100111;
    // MIN/MAX; CLZ/CTZ/CPOP (SEXT has bit 22 set); REV8 and ORC.B (RORI has bit 27 clear).
    assign zbb_o = (op_w == 7'b0110011 && instr_i[25] && instr_i[27]) ||
        (op_w == 7'b0010011 && instr_i[29] && f3_w[1:0] == 2'd1 &&
        (f3_w[2] ? instr_i[27] : !instr_i[22]));
    assign opimm_w = op_w == 7'b0010011 && !zbb_o;
    assign zba_w = op_w == 7'b0110011 && !instr_i[25] && instr_i[30:29] == 2'b01;
    assign opreg_w = op_w == 7'b0110011 && !instr_i[25] && !zba_w;
    // ZEXT.H, or SEXT.B/SEXT.H.
    assign ext_o = (opreg_w && instr_i[27]) || (opimm_w && f3_w == 3'd1 && instr_i[29]);
    assign sub_w = opreg_w && instr_i[30];
    assign arith_w = (opimm_w || opreg_w) && !ext_o;
    assign xor_w = arith_w && f3_w == 3'd4;
    assign or_w = arith_w && f3_w == 3'd6;
    assign and_w = arith_w && f3_w == 3'd7;
    // Add, sub, shift, slt, sltu, four logic truth table bits for {op1, b}, zba, link.
    // sub also inverts b in the logic operations; slow Zbb passes op1.
    always @(*) begin
        sel_o[0] = lui_w || auipc_w || (arith_w && f3_w == 3'd0 && !sub_w);
        sel_o[1] = arith_w && f3_w == 3'd0 && sub_w;
        sel_o[2] = (arith_w && f3_w[1:0] == 2'd1) || ext_o;
        sel_o[3] = arith_w && f3_w == 3'd2;
        sel_o[4] = arith_w && f3_w == 3'd3;
        sel_o[5] = sub_w && (xor_w || or_w);
        sel_o[6] = !sub_w && (xor_w || or_w);
        sel_o[7] = zbb_o || or_w || (sub_w ? and_w : xor_w);
        sel_o[8] = zbb_o || or_w || (sub_w ? xor_w : and_w);
        sel_o[9] = zba_w;
        sel_o[10] = jump_w;
    end
    // Every OP-format instruction (base, Zba, MIN/MAX) and branches use rs2.
    assign use_imm_o = op_w != 7'b0110011 && op_w != 7'b1100011;
    // An extension shifts by zero (edrv32_cpu2_shift).
    assign imm_o = lui_w || auipc_w ? {instr_i[31:12], 12'b0} :
        {{20{instr_i[31]}}, instr_i[31:23], instr_i[22:20] & ~{3{ext_o}}};
    assign zbb_sel_o = {!instr_i[5], !(instr_i[14] && instr_i[30])};

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{instr_i[28], instr_i[26], instr_i[24:23], instr_i[11:7]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
