// File: edrv32_cpu3_decode.v
// Spec: cpu-v3-spec 2.1, 5.3.2, 5.3.4, 5.4.6; design 2026-12-01-cpu3-microarch.
// Description: Combinational RN-stage decode of one instruction: C expansion, register
// numbers and the classes that rename, dispatch and the queues need. The ALU controls
// are decoded later from the expanded word. Clock domain: none (combinational).
module edrv32_cpu3_decode (
    // Aligned instruction; a 16-bit one is in the low half.
    input wire [31:0] instr_i,

    // Expanded instruction and register numbers; zero means no register.
    output wire [31:0] instr_o,
    output wire [4:0] rd_o,
    output wire [4:0] rs1_o,
    output wire [4:0] rs2_o,

    // Unit: memory pipeline, or an ALU when the instruction needs a specific one.
    output wire load_o,
    output wire store_o,
    output wire alu0_o,
    output wire alu1_o,

    // Control transfer: conditional branch, JAL and JALR.
    output wire branch_o,
    output wire jal_o,
    output wire jalr_o,

    // Result timing: three cycles (MUL low word, slow Zbb), or the long-latency path.
    output wire three_o,
    output wire long_o,

    // Serial instructions wait for an empty ROB; csr_o and illegal_o are subsets.
    output wire serial_o,
    output wire csr_o,
    output wire illegal_o
);
    wire [6:0] op_w;
    wire [2:0] f3_w;
    wire [6:0] f7_w;
    wire [4:0] f2_w;
    wire lui_w;
    wire auipc_w;
    wire opimm_w;
    wire opreg_w;
    wire jal_w;
    wire jalr_w;
    wire branch_w;
    wire load_w;
    wire store_w;
    wire csr_w;
    wire alu_w;
    wire slow_w;
    wire muldiv_w;
    wire fence_w;
    wire system_w;
    wire rvc_illegal_w;
    edrv32_cpu3_rvc u_rvc (
        .instr_i(instr_i),
        .instr_o(instr_o),
        .illegal_o(rvc_illegal_w)
    );

    // 32-bit instruction classes, from the raw word. The C classes below come straight
    // from the 16-bit encoding, so the expansion is not in series with the decode.
    assign op_w = instr_i[6:0];
    assign f3_w = instr_i[14:12];
    assign f7_w = instr_i[31:25];
    assign f2_w = instr_i[24:20];
    assign lui_w = op_w == 7'b0110111;
    assign auipc_w = op_w == 7'b0010111;
    assign opimm_w = op_w == 7'b0010011;
    assign opreg_w = op_w == 7'b0110011;
    assign jal_w = op_w == 7'b1101111;
    assign jalr_w = op_w == 7'b1100111 && f3_w == 3'd0;
    assign branch_w = op_w == 7'b1100011 && f3_w[2:1] != 2'b01;
    assign load_w = op_w == 7'b0000011 && f3_w != 3'd3 && f3_w[2:1] != 2'b11;
    assign store_w = op_w == 7'b0100011 && !f3_w[2] && f3_w != 3'd3;
    // Single-cycle operations, including Zba and the fast part of Zbb.
    assign alu_w = lui_w || auipc_w ||
        (opimm_w && (f3_w == 3'd1 ? f7_w == 7'h00 || (f7_w == 7'h30 && f2_w[4:1] == 4'd2) :
        f3_w == 3'd5 ? f7_w == 7'h00 || f7_w == 7'h20 || f7_w == 7'h30 : 1'b1)) ||
        (opreg_w && (f7_w == 7'h00 || (f7_w == 7'h20 && (f3_w == 3'd0 || f3_w[2])) ||
        (f7_w == 7'h30 && f3_w[1:0] == 2'd1) ||
        (f7_w == 7'h04 && f3_w == 3'd4 && f2_w == 5'd0) ||
        (f7_w == 7'h10 && !f3_w[0] && f3_w != 3'd0)));
    // MIN/MAX, CLZ/CTZ/CPOP, REV8 and ORC.B.
    assign slow_w = (opreg_w && f7_w == 7'h05 && f3_w[2]) ||
        (opimm_w && ((f3_w == 3'd1 && f7_w == 7'h30 && f2_w < 5'd3) ||
        (f3_w == 3'd5 && ((f7_w == 7'h34 && f2_w == 5'd24) ||
        (f7_w == 7'h14 && f2_w == 5'd7)))));
    assign muldiv_w = opreg_w && f7_w == 7'h01;
    assign fence_w = op_w == 7'b0001111 && f3_w[2:1] == 2'd0;
    assign csr_w = op_w == 7'b1110011 && f3_w[1:0] != 2'd0;
    // ECALL, EBREAK, MRET and WFI.
    assign system_w = instr_i == 32'h00000073 || instr_i == 32'h00100073 ||
        instr_i == 32'h30200073 || instr_i == 32'h10500073;

    // 16-bit instruction classes: {quadrant, funct3} and the CR forms. None needs ALU1.
    wire c_w;
    wire [4:0] cq_w;
    wire c_cr_w;
    wire c_norm_w;
    wire c_jalr_w;
    wire c_ebreak_w;
    assign c_w = instr_i[1:0] != 2'b11;
    assign cq_w = {instr_i[1:0], instr_i[15:13]};
    // C.JR, C.JALR, C.MV, C.ADD and C.EBREAK; without rs2 the first two or the last.
    assign c_cr_w = cq_w == 5'b10100;
    assign c_norm_w = c_cr_w && instr_i[6:2] == 5'd0;
    assign c_jalr_w = c_norm_w && instr_i[11:7] != 5'd0;
    assign c_ebreak_w = c_norm_w && instr_i[12:7] == 6'b100000;

    assign jal_o = jal_w || cq_w == 5'b01001 || cq_w == 5'b01101;
    assign jalr_o = jalr_w || c_jalr_w;
    assign branch_o = branch_w || cq_w == 5'b01110 || cq_w == 5'b01111;
    assign load_o = load_w || cq_w == 5'b00010 || cq_w == 5'b10010;
    assign store_o = store_w || cq_w == 5'b00110 || cq_w == 5'b10110;
    assign alu0_o = branch_o || jal_o || jalr_o || auipc_w;
    assign alu1_o = slow_w || muldiv_w || csr_w;
    assign three_o = slow_w || (muldiv_w && f3_w == 3'd0);
    assign long_o = (muldiv_w && f3_w != 3'd0) || csr_w;
    assign csr_o = csr_w;
    assign illegal_o = c_w ? rvc_illegal_w :
        !(alu_w || slow_w || muldiv_w || load_w || store_w || branch_w || jal_w ||
        jalr_w || fence_w || csr_w || system_w);
    assign serial_o = illegal_o || fence_w || csr_w || system_w || c_ebreak_w;

    // Register fields, used only for a legal instruction that is not serial, or for a
    // CSR instruction. Opcode bits 5:2 are 1000 only
    // for a branch or store, and an expanded C instruction uses the same formats.
    wire no_rd_w;
    wire no_rs1_w;
    wire has_rs2_w;
    assign no_rd_w = c_w ? branch_o || store_o : op_w[5:2] == 4'b1000;
    assign no_rs1_w = lui_w || auipc_w || jal_o || (csr_w && f3_w[2]) ||
        (cq_w == 5'b01011 && instr_i[11:7] != 5'd2);
    assign has_rs2_w = c_w ? branch_o || store_o || c_cr_w ||
        (cq_w == 5'b01100 && instr_i[11:10] == 2'd3) : opreg_w || op_w[5:2] == 4'b1000;
    assign rd_o = instr_o[11:7] & {5{!no_rd_w}};
    assign rs1_o = instr_o[19:15] & {5{!no_rs1_w}};
    assign rs2_o = instr_o[24:20] & {5{has_rs2_w}};
endmodule
