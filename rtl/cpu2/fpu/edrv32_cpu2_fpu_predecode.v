// File: edrv32_cpu2_fpu_predecode.v
// Spec: fpu-spec 2.1, 6.2; cpu-v2-spec 2.3, 5.6.
// Description: Legality of the S encodings, and of the D encodings in FD, and which of
// their register fields do not name an integer register. Rounding modes and FS are checked in E.
// Clock domain: none (combinational).
module edrv32_cpu2_fpu_predecode #(
    parameter [31:0] FPU_FORMAT = "F"
) (
    input wire [31:0] instr_i,
    output wire legal_o,

    // No integer source in rs1; no integer destination in rd.
    output wire no_rs1_o,
    output wire no_rd_o
);
    localparam HAS_D = FPU_FORMAT == "FD";
    wire mem_w;
    wire fma_w;
    wire op_w;
    wire [2:0] f3_w;
    wire double_w;
    wire fmt_w;
    reg op_legal_w;
    assign f3_w = instr_i[14:12];
    // fmt: 00 is S, 01 is D.
    assign double_w = HAS_D && instr_i[25];
    assign fmt_w = !instr_i[26] && (HAS_D || !instr_i[25]);
    assign mem_w = {instr_i[6], instr_i[4:0]} == 6'b000111 &&
        (f3_w == 3'd2 || (HAS_D && f3_w == 3'd3));
    assign fma_w = instr_i[6:4] == 3'b100 && instr_i[1:0] == 2'b11 &&
        fmt_w;
    assign op_w = instr_i[6:0] == 7'b1010011 && fmt_w;
    always @(*) begin
        case (instr_i[31:27])
            // FADD, FSUB, FMUL, FDIV.
            5'b00000, 5'b00001, 5'b00010, 5'b00011: op_legal_w = 1'b1;
            // FCVT.S.D, FCVT.D.S.
            5'b01000: op_legal_w = HAS_D && instr_i[24:20] == {4'b0, !double_w};
            // FSQRT.
            5'b01011: op_legal_w = instr_i[24:20] == 5'd0;
            // FSGNJ*; compares.
            5'b00100, 5'b10100: op_legal_w = f3_w <= 3'd2;
            // FMIN, FMAX.
            5'b00101: op_legal_w = f3_w <= 3'd1;
            // FCVT.W[U].fmt, FCVT.fmt.W[U].
            5'b11000, 5'b11010: op_legal_w = instr_i[24:21] == 4'd0;
            // FMV.X.W (S only), FCLASS.
            5'b11100: op_legal_w = instr_i[24:20] == 5'd0 &&
                (f3_w == 3'd1 || (f3_w == 3'd0 && !double_w));
            // FMV.W.X (S only).
            5'b11110: op_legal_w = instr_i[24:20] == 5'd0 && f3_w == 3'd0 && !double_w;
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
