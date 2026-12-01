// File: edrv32_cpu2_fpu_predecode.v
// Spec: fpu-spec 2.1, 6.2; cpu-v2-spec 2.3, 5.6.
// Description: Legality of single-precision encodings, and which of their register fields
// do not name an integer register. Rounding modes and FS are checked in E.
// Clock domain: none (combinational).
module edrv32_cpu2_fpu_predecode (
    input wire [31:0] instr_i,
    output wire legal_o,

    // No integer source in rs1; no integer destination in rd.
    output wire no_rs1_o,
    output wire no_rd_o
);
    wire mem_w;
    wire fma_w;
    wire op_w;
    wire [2:0] f3_w;
    reg op_legal_w;
    assign f3_w = instr_i[14:12];
    assign mem_w = {instr_i[6], instr_i[4:0]} == 6'b000111 && f3_w == 3'd2;
    assign fma_w = instr_i[6:4] == 3'b100 && instr_i[1:0] == 2'b11 &&
        instr_i[26:25] == 2'b00;
    assign op_w = instr_i[6:0] == 7'b1010011 && instr_i[26:25] == 2'b00;
    always @(*) begin
        case (instr_i[31:27])
            // FADD, FSUB, FMUL, FDIV.
            5'b00000, 5'b00001, 5'b00010, 5'b00011: op_legal_w = 1'b1;
            // FSQRT.
            5'b01011: op_legal_w = instr_i[24:20] == 5'd0;
            // FSGNJ*; compares.
            5'b00100, 5'b10100: op_legal_w = f3_w <= 3'd2;
            // FMIN, FMAX.
            5'b00101: op_legal_w = f3_w <= 3'd1;
            // FCVT.W[U].S, FCVT.S.W[U].
            5'b11000, 5'b11010: op_legal_w = instr_i[24:21] == 4'd0;
            // FMV.X.W, FCLASS.
            5'b11100: op_legal_w = instr_i[24:20] == 5'd0 && f3_w <= 3'd1;
            // FMV.W.X.
            5'b11110: op_legal_w = instr_i[24:20] == 5'd0 && f3_w == 3'd0;
            default: op_legal_w = 1'b0;
        endcase
    end
    assign legal_o = mem_w || fma_w || (op_w && op_legal_w);
    assign no_rs1_o = fma_w || (op_w && !(&instr_i[31:30] && instr_i[28]));
    assign no_rd_o = mem_w || fma_w || (op_w && !(instr_i[31] && !instr_i[28]));

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{instr_i[19:15], instr_i[11:7]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
