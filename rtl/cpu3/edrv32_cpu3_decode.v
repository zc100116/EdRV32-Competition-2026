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
    wire [4:0] rs2_w;
    wire rvc_illegal_w;
    wire lui_w;
    wire auipc_w;
    wire opimm_w;
    wire opreg_w;
    wire alu_w;
    wire slow_w;
    wire muldiv_w;
    wire fence_w;
    wire system_w;
    wire known_w;
    edrv32_cpu3_rvc u_rvc (
        .instr_i(instr_i),
        .instr_o(instr_o),
        .illegal_o(rvc_illegal_w)
    );
    assign op_w = instr_o[6:0];
    assign f3_w = instr_o[14:12];
    assign f7_w = instr_o[31:25];
    assign rs2_w = instr_o[24:20];

    assign lui_w = op_w == 7'b0110111;
    assign auipc_w = op_w == 7'b0010111;
    assign opimm_w = op_w == 7'b0010011;
    assign opreg_w = op_w == 7'b0110011;
    assign jal_o = op_w == 7'b1101111;
    assign jalr_o = op_w == 7'b1100111 && f3_w == 3'd0;
    assign branch_o = op_w == 7'b1100011 && f3_w[2:1] != 2'b01;
    assign load_o = op_w == 7'b0000011 && f3_w != 3'd3 && f3_w[2:1] != 2'b11;
    assign store_o = op_w == 7'b0100011 && !f3_w[2] && f3_w != 3'd3;
    // Single-cycle operations, including Zba and the fast part of Zbb.
    assign alu_w = lui_w || auipc_w ||
        (opimm_w && (f3_w == 3'd1 ? f7_w == 7'h00 || (f7_w == 7'h30 && rs2_w[4:1] == 4'd2) :
        f3_w == 3'd5 ? f7_w == 7'h00 || f7_w == 7'h20 || f7_w == 7'h30 : 1'b1)) ||
        (opreg_w && (f7_w == 7'h00 || (f7_w == 7'h20 && (f3_w == 3'd0 || f3_w[2])) ||
        (f7_w == 7'h30 && f3_w[1:0] == 2'd1) ||
        (f7_w == 7'h04 && f3_w == 3'd4 && rs2_w == 5'd0) ||
        (f7_w == 7'h10 && !f3_w[0] && f3_w != 3'd0)));
    // MIN/MAX, CLZ/CTZ/CPOP, REV8 and ORC.B.
    assign slow_w = (opreg_w && f7_w == 7'h05 && f3_w[2]) ||
        (opimm_w && ((f3_w == 3'd1 && f7_w == 7'h30 && rs2_w < 5'd3) ||
        (f3_w == 3'd5 && ((f7_w == 7'h34 && rs2_w == 5'd24) ||
        (f7_w == 7'h14 && rs2_w == 5'd7)))));
    assign muldiv_w = opreg_w && f7_w == 7'h01;
    assign fence_w = op_w == 7'b0001111 && f3_w[2:1] == 2'd0;
    assign csr_o = op_w == 7'b1110011 && f3_w[1:0] != 2'd0;
    // ECALL, EBREAK, MRET and WFI.
    assign system_w = instr_o == 32'h00000073 || instr_o == 32'h00100073 ||
        instr_o == 32'h30200073 || instr_o == 32'h10500073;

    assign alu0_o = branch_o || jal_o || jalr_o || auipc_w;
    assign alu1_o = slow_w || muldiv_w || csr_o;
    assign three_o = slow_w || (muldiv_w && f3_w == 3'd0);
    assign long_o = (muldiv_w && f3_w != 3'd0) || csr_o;
    assign known_w = alu_w || slow_w || muldiv_w || load_o || store_o || branch_o || jal_o ||
        jalr_o || fence_w || csr_o || system_w;
    assign illegal_o = !known_w || rvc_illegal_w;
    assign serial_o = illegal_o || fence_w || csr_o || system_w;

    // Used only for a legal instruction, so the fields need only the opcode.
    assign rd_o = instr_o[11:7] & {5{op_w[5:2] != 4'b1000}};
    assign rs1_o = instr_o[19:15] & {5{!(lui_w || auipc_w || jal_o || (csr_o && f3_w[2]))}};
    assign rs2_o = instr_o[24:20] & {5{opreg_w || op_w[5:2] == 4'b1000}};
endmodule
