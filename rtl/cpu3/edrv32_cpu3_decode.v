// File: edrv32_cpu3_decode.v
// Spec: cpu-v3-spec 2.1, 5.3.2, 5.3.4, 5.4.6; design 2026-12-01-cpu3-microarch.
// Description: Combinational RN-stage decode of one instruction: C expansion, register
// numbers and the classes that rename, dispatch and the queues need. The ALU controls
// are decoded later from the expanded word. Clock domain: none (combinational).
module edrv32_cpu3_decode (
    // Aligned instruction, with a 16-bit one in the low half, and the low
    // four classes from edrv32_cpu3_predecode: {jalr, jal, branch, 32-bit}.
    input wire [31:0] instr_i,
    input wire [3:0] class_i,

    // Expanded instruction, and register numbers with their valid bits. A number means
    // nothing when its bit is clear, which includes x0.
    output wire [31:0] instr_o,
    output wire [4:0] rd_o,
    output wire [4:0] rs1_o,
    output wire [4:0] rs2_o,
    output wire rd_v_o,
    output wire rs1_v_o,
    output wire rs2_v_o,

    // Unit: memory pipeline, or an ALU when the instruction needs a specific one.
    output wire load_o,
    output wire store_o,
    output wire alu0_o,
    output wire alu1_o,

    // Result timing: three cycles (MUL low word, slow Zbb), or the long-latency path.
    output wire three_o,
    output wire long_o,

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
    wire branch_w;
    wire jal_w;
    wire jalr_w;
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
    assign branch_w = class_i[1];
    assign jal_w = class_i[2];
    assign jalr_w = class_i[3];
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
    assign c_w = !class_i[0];
    assign cq_w = {instr_i[1:0], instr_i[15:13]};
    // C.JR, C.JALR, C.MV, C.ADD and C.EBREAK.
    assign c_cr_w = cq_w == 5'b10100;

    // An illegal instruction flows as an ALU operation; C.LWSP to x0 is reserved.
    assign load_o = load_w || cq_w == 5'b00010 ||
        (cq_w == 5'b10010 && instr_i[11:7] != 5'd0);
    assign store_o = store_w || cq_w == 5'b00110 || cq_w == 5'b10110;
    assign alu0_o = branch_w || jal_w || jalr_w || auipc_w;
    // Exact only for legal instructions; an illegal one may use either ALU. Of the legal
    // register forms only M and MIN/MAX have bit 25 set.
    assign alu1_o = (opreg_w && instr_i[25]) || csr_w || (opimm_w &&
        f3_w[1:0] == 2'd1 && (f3_w[2] ? instr_i[27] : instr_i[30] && !instr_i[22]));
    assign three_o = slow_w || (muldiv_w && f3_w == 3'd0);
    assign long_o = (muldiv_w && f3_w != 3'd0) || csr_w;
    assign illegal_o = c_w ? rvc_illegal_w :
        !(alu_w || slow_w || muldiv_w || load_w || store_w || branch_w || jal_w ||
        jalr_w || fence_w || csr_w || system_w);

    // Register fields of a legal instruction that is not serial, or of a CSR
    // instruction. The numbers come from the raw word, so the map lookup does not wait
    // for the C expansion. A C register number is 8 + 3 bits, the full field, sp, or ra
    // for a C jump. Opcode bits 5:2 are 1000 only for a branch or store.
    wire rs1_sp_w;
    wire rs1_short_w;
    wire no_rd_w;
    wire no_rs1_w;
    wire has_rs2_w;
    assign rs1_sp_w = cq_w == 5'b00000 || cq_w == 5'b10010 || cq_w == 5'b10110;
    assign rs1_short_w = cq_w[4:3] == 2'b00 || (cq_w[4:3] == 2'b01 && cq_w[2]);
    assign rs1_o = !c_w ? instr_i[19:15] : rs1_sp_w ? 5'd2 :
        rs1_short_w ? {2'b01, instr_i[9:7]} : instr_i[11:7];
    assign rs2_o = !c_w ? instr_i[24:20] : instr_i[1] ? instr_i[6:2] :
        {2'b01, instr_i[4:2]};
    assign rd_o = !c_w ? instr_i[11:7] : jal_w || jalr_w ? 5'd1 :
        cq_w[4:3] == 2'b00 ? {2'b01, instr_i[4:2]} :
        cq_w == 5'b01100 ? {2'b01, instr_i[9:7]} : instr_i[11:7];

    // C.J and C.JR write no register. C.LI, C.LUI and C.MV read no rs1.
    assign no_rd_w = c_w ? branch_w || store_o || cq_w == 5'b01101 ||
        (jalr_w && !instr_i[12]) : op_w[5:2] == 4'b1000;
    assign no_rs1_w = lui_w || auipc_w || jal_w || (csr_w && f3_w[2]) ||
        cq_w == 5'b01010 || (cq_w == 5'b01011 && instr_i[11:7] != 5'd2) ||
        (c_cr_w && !instr_i[12] && !jalr_w);
    assign has_rs2_w = c_w ? cq_w == 5'b00110 || cq_w == 5'b10110 || c_cr_w ||
        (cq_w == 5'b01100 && instr_i[11:10] == 2'd3) : opreg_w || op_w[5:2] == 4'b1000;
    assign rd_v_o = !no_rd_w && rd_o != 5'd0;
    assign rs1_v_o = !no_rs1_w && rs1_o != 5'd0;
    assign rs2_v_o = has_rs2_w && rs2_o != 5'd0;
endmodule
