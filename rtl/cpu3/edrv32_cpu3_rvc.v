// File: edrv32_cpu3_rvc.v
// Spec: cpu-v3-spec 2.1, 5.3.2; design 2026-12-01-cpu3-microarch.
// Description: Combinational expansion of a 16-bit RV32C integer instruction into the
// equivalent 32-bit instruction. 32-bit instructions pass unchanged. Floating-point and
// reserved encodings set illegal_o, and then the expanded word does not matter.
// Clock domain: none (combinational).
module edrv32_cpu3_rvc (
    // The instruction; bits 31:16 do not matter for a 16-bit one.
    input wire [31:0] instr_i,

    // Equivalent 32-bit instruction.
    output reg [31:0] instr_o,
    output reg illegal_o
);
    localparam OP_LOAD = 7'b0000011;
    localparam OP_IMM = 7'b0010011;
    localparam OP_STORE = 7'b0100011;
    localparam OP_REG = 7'b0110011;
    localparam OP_LUI = 7'b0110111;
    localparam OP_BRANCH = 7'b1100011;
    localparam OP_JALR = 7'b1100111;
    localparam OP_JAL = 7'b1101111;
    wire [15:0] c_w;
    wire [4:0] rd_w;
    wire [4:0] rs2_w;
    wire [4:0] rdp_w;
    wire [4:0] rs1p_w;
    wire [11:0] imm6_w;
    wire [11:0] lw_imm_w;
    wire [11:0] lwsp_imm_w;
    wire [11:0] swsp_imm_w;
    wire [9:0] sp4_imm_w;
    wire [11:0] sp16_imm_w;
    wire [19:0] j_imm_w;
    wire [12:1] b_imm_w;
    wire no_imm_w;
    reg [2:0] alu_f3_w;
    assign c_w = instr_i[15:0];
    // Full and compact (x8 to x15) register fields.
    assign rd_w = c_w[11:7];
    assign rs2_w = c_w[6:2];
    assign rdp_w = {2'b01, c_w[4:2]};
    assign rs1p_w = {2'b01, c_w[9:7]};
    assign imm6_w = {{7{c_w[12]}}, c_w[6:2]};
    assign lw_imm_w = {5'b0, c_w[5], c_w[12:10], c_w[6], 2'b00};
    assign lwsp_imm_w = {4'b0, c_w[3:2], c_w[12], c_w[6:4], 2'b00};
    assign swsp_imm_w = {4'b0, c_w[8:7], c_w[12:9], 2'b00};
    assign sp4_imm_w = {c_w[10:7], c_w[12:11], c_w[5], c_w[6], 2'b00};
    assign sp16_imm_w = {{3{c_w[12]}}, c_w[4:3], c_w[5], c_w[2], c_w[6], 4'b0};
    // JAL immediate in instruction order: {20, 10:1, 11, 19:12}.
    assign j_imm_w = {c_w[12], c_w[8], c_w[10:9], c_w[6], c_w[7], c_w[2], c_w[11],
        c_w[5:3], {9{c_w[12]}}};
    assign b_imm_w = {{5{c_w[12]}}, c_w[6:5], c_w[2], c_w[11:10], c_w[4:3]};
    assign no_imm_w = {c_w[12], c_w[6:2]} == 6'd0;

    // C.SUB, C.XOR, C.OR and C.AND by bits 6:5.
    always @(*) begin
        case (c_w[6:5])
            2'd0: alu_f3_w = 3'd0;
            2'd1: alu_f3_w = 3'd4;
            2'd2: alu_f3_w = 3'd6;
            default: alu_f3_w = 3'd7;
        endcase
    end

    always @(*) begin
        instr_o = instr_i;
        illegal_o = 1'b0;
        case ({c_w[1:0], c_w[15:13]})
            // C.ADDI4SPN, C.LW, C.SW.
            5'b00000: begin
                instr_o = {2'b0, sp4_imm_w, 5'd2, 3'd0, rdp_w, OP_IMM};
                illegal_o = c_w[12:5] == 8'd0;
            end
            5'b00010: instr_o = {lw_imm_w, rs1p_w, 3'd2, rdp_w, OP_LOAD};
            5'b00110: instr_o = {lw_imm_w[11:5], rdp_w, rs1p_w, 3'd2, lw_imm_w[4:0], OP_STORE};
            // C.ADDI, C.JAL, C.LI, C.ADDI16SP and C.LUI.
            5'b01000: instr_o = {imm6_w, rd_w, 3'd0, rd_w, OP_IMM};
            5'b01001: instr_o = {j_imm_w, 5'd1, OP_JAL};
            5'b01010: instr_o = {imm6_w, 5'd0, 3'd0, rd_w, OP_IMM};
            5'b01011: begin
                instr_o = rd_w == 5'd2 ? {sp16_imm_w, 5'd2, 3'd0, 5'd2, OP_IMM} :
                    {{15{c_w[12]}}, c_w[6:2], rd_w, OP_LUI};
                illegal_o = no_imm_w;
            end
            // C.SRLI, C.SRAI, C.ANDI and the register operations.
            5'b01100: begin
                case (c_w[11:10])
                    2'd0: instr_o = {7'h00, rs2_w, rs1p_w, 3'd5, rs1p_w, OP_IMM};
                    2'd1: instr_o = {7'h20, rs2_w, rs1p_w, 3'd5, rs1p_w, OP_IMM};
                    2'd2: instr_o = {imm6_w, rs1p_w, 3'd7, rs1p_w, OP_IMM};
                    default: instr_o = {1'b0, c_w[6:5] == 2'd0, 5'b0, rdp_w, rs1p_w,
                        alu_f3_w, rs1p_w, OP_REG};
                endcase
                illegal_o = c_w[12] && c_w[11:10] != 2'd2;
            end
            // C.J, C.BEQZ and C.BNEZ.
            5'b01101: instr_o = {j_imm_w, 5'd0, OP_JAL};
            5'b01110, 5'b01111: instr_o = {b_imm_w[12], b_imm_w[10:5], 5'd0, rs1p_w, 2'b00,
                c_w[13], b_imm_w[4:1], b_imm_w[11], OP_BRANCH};
            // C.SLLI, C.LWSP, C.JR/MV/EBREAK/JALR/ADD and C.SWSP.
            5'b10000: begin
                instr_o = {7'h00, rs2_w, rd_w, 3'd1, rd_w, OP_IMM};
                illegal_o = c_w[12];
            end
            5'b10010: begin
                instr_o = {lwsp_imm_w, 5'd2, 3'd2, rd_w, OP_LOAD};
                illegal_o = rd_w == 5'd0;
            end
            5'b10100: begin
                if (rs2_w != 5'd0)
                    instr_o = {7'h00, rs2_w, c_w[12] ? rd_w : 5'd0, 3'd0, rd_w, OP_REG};
                else if (c_w[12] && rd_w == 5'd0)
                    instr_o = 32'h00100073;
                else
                    instr_o = {12'b0, rd_w, 3'd0, 4'b0, c_w[12], OP_JALR};
                illegal_o = rs2_w == 5'd0 && !c_w[12] && rd_w == 5'd0;
            end
            5'b10110: instr_o = {swsp_imm_w[11:5], rs2_w, 5'd2, 3'd2, swsp_imm_w[4:0],
                OP_STORE};
            5'b11000, 5'b11001, 5'b11010, 5'b11011,
            5'b11100, 5'b11101, 5'b11110, 5'b11111: illegal_o = 1'b0;
            default: illegal_o = 1'b1;
        endcase
    end
endmodule
