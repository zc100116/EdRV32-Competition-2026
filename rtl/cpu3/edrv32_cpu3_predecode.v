// File: edrv32_cpu3_predecode.v
// Spec: cpu-v3-spec 5.2.5, 5.3.1; design 2026-12-01-cpu3-microarch section 6.
// Description: Combinational classes of one halfword, as if an instruction started there.
// They need only the low halfword, so align and rename get them without a decode.
// Clock domain: none (combinational).
module edrv32_cpu3_predecode (
    input wire [15:0] half_i,

    // {serial, jalr_rd, jalr, jal, branch, 32-bit}; jalr_rd is a JALR that writes a
    // register. Serial covers every SYSTEM and MISC-MEM word and C.EBREAK.
    output wire [5:0] class_o
);
    wire [6:0] op_w;
    wire [4:0] cq_w;
    wire c_jump_w;
    wire jalr_w;
    wire long_w;
    assign op_w = half_i[6:0];
    assign cq_w = {half_i[1:0], half_i[15:13]};
    // C.JR, C.JALR and C.EBREAK (rs1 = 0).
    assign c_jump_w = cq_w == 5'b10100 && half_i[6:2] == 5'd0;
    assign jalr_w = (op_w == 7'b1100111 && half_i[14:12] == 3'd0) ||
        (c_jump_w && half_i[11:7] != 5'd0);
    assign long_w = half_i[1:0] == 2'b11;
    assign class_o[0] = long_w;
    assign class_o[1] = (op_w == 7'b1100011 && half_i[14:13] != 2'b01) ||
        cq_w == 5'b01110 || cq_w == 5'b01111;
    assign class_o[2] = op_w == 7'b1101111 || cq_w == 5'b01001 || cq_w == 5'b01101;
    assign class_o[3] = jalr_w;
    assign class_o[4] = jalr_w && (long_w ? half_i[11:7] != 5'd0 : half_i[12]);
    assign class_o[5] = op_w == 7'b1110011 || op_w == 7'b0001111 ||
        (c_jump_w && half_i[12:7] == 6'b100000);
endmodule
