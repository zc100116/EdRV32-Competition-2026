// File: edrv32_cpu2_shift.v
// Spec: cpu-v2-spec 5.2; design 2026-11-30-cpu2-rewrite-microarch (Zbb).
// Description: Combinational E-stage shifts, rotates and sign/zero extensions: one
// rotate right, then a mask that replaces the bits shifted or extended in. The result
// is zero unless en_i is set, so it joins the other results with an OR.
// Clock domain: none (combinational).
module edrv32_cpu2_shift (
    // Operand; amt_i must be zero for an extension.
    input wire [31:0] a_i,
    input wire [4:0] amt_i,

    // Operation: funct3[2] clear is left; SEXT.B/SEXT.H/ZEXT.H set ext_i.
    input wire en_i,
    input wire ext_i,
    /* verilator lint_off UNUSEDSIGNAL */
    input wire [31:0] instr_i,
    /* verilator lint_on UNUSEDSIGNAL */

    // Result.
    output wire [31:0] result_o
);
    wire left_w;
    wire half_w;
    wire fill_w;
    wire [4:0] rot_w;
    wire [4:0] mask_w;
    wire [31:0] s1_w;
    wire [31:0] s2_w;
    wire [31:0] s3_w;
    reg [31:0] kill_w;
    integer k;
    // SEXT.B is the only byte extension; ZEXT.H is an OP word, SEXT is OP-IMM.
    assign half_w = instr_i[5] || instr_i[20];
    assign left_w = !instr_i[14] && !ext_i;
    // Rotates (funct7 0x30) replace no bits, so the arithmetic fill does not matter.
    assign mask_w = ext_i ? {1'b1, !half_w, 3'b000} : amt_i & {5{!instr_i[29]}};
    assign fill_w = ext_i ? !instr_i[5] && (half_w ? a_i[15] : a_i[7]) :
        instr_i[30] && a_i[31];
    // Left is a right rotate by the negated amount: each bit flips when a lower one is
    // set. Written without an adder to keep the carry chain off the amount path.
    assign rot_w = amt_i ^ ({5{!instr_i[14]}} & {|amt_i[3:0], |amt_i[2:0], |amt_i[1:0],
        amt_i[0], 1'b0});
    assign s1_w = rot_w[1] ? (rot_w[0] ? {a_i[2:0], a_i[31:3]} : {a_i[1:0], a_i[31:2]}) :
        (rot_w[0] ? {a_i[0], a_i[31:1]} : a_i);
    assign s2_w = rot_w[3] ? (rot_w[2] ? {s1_w[11:0], s1_w[31:12]} : {s1_w[7:0], s1_w[31:8]}) :
        (rot_w[2] ? {s1_w[3:0], s1_w[31:4]} : s1_w);
    assign s3_w = rot_w[4] ? {s2_w[15:0], s2_w[31:16]} : s2_w;
    always @(*) begin
        for (k = 0; k < 32; k = k + 1)
            kill_w[k] = left_w ? mask_w > k[4:0] : mask_w > ~k[4:0];
    end
    assign result_o = {32{en_i}} & ((s3_w & ~kill_w) | ({32{fill_w}} & kill_w));
endmodule
