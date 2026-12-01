// File: edrv32_cpu2_fpu_short32.v
// Spec: fpu-spec 2.1, 2.2, 5.3; design 2026-12-01-cpu2-fpu-integration.
// Description: Single-precision operations that complete in M: sign injection, min/max,
// compare, class and raw moves.
// Clock domain: clk_sys (combinational).
module edrv32_cpu2_fpu_short32 (
    input wire [31:0] instr_i,
    input wire [31:0] a_i,
    input wire [31:0] b_i,

    // Operand classes {snan, nan, inf, zero} and |b| > |a|.
    input wire [3:0] ca_i,
    input wire [3:0] cb_i,
    input wire greater_i,
    output reg [31:0] data_o,
    output wire nv_o
);
    wire equal_w;
    wire less_w;
    wire any_nan_w;
    wire pick_a_w;
    wire compare_w;
    wire class_w;
    wire [9:0] mask_w;
    assign any_nan_w = ca_i[2] || cb_i[2];
    assign equal_w = a_i == b_i || (ca_i[0] && cb_i[0]);
    // Ordering with -0 below +0 for min/max; compares test equality first.
    assign less_w = a_i[31] != b_i[31] ? a_i[31] :
        a_i[31] ? !greater_i && a_i != b_i : greater_i;
    assign pick_a_w = cb_i[2] || (!ca_i[2] && less_w != instr_i[12]);
    assign compare_w = !any_nan_w && (instr_i[13] ? equal_w :
        instr_i[12] ? less_w && !equal_w : less_w || equal_w);
    assign class_w = instr_i[12];
    assign mask_w = {ca_i[2] && !ca_i[3], ca_i[3],
        {2{!a_i[31] && !ca_i[2]}} & {ca_i[1], !ca_i[1] && |a_i[30:23]},
        {2{!a_i[31]}} & {|a_i[22:0] && ~|a_i[30:23], ca_i[0]},
        {2{a_i[31]}} & {ca_i[0], |a_i[22:0] && ~|a_i[30:23]},
        {2{a_i[31] && !ca_i[2]}} & {!ca_i[1] && |a_i[30:23], ca_i[1]}};
    // instr[31:27]: 00100 FSGNJ, 00101 FMIN/FMAX, 10100 compare, 11100 FMV.X.W/FCLASS,
    // 11110 FMV.W.X.
    always @(*) begin
        case ({instr_i[31:30], instr_i[27]})
            3'b000: data_o = {instr_i[13] ? a_i[31] ^ b_i[31] : b_i[31] ^ instr_i[12],
                a_i[30:0]};
            3'b001: data_o = ca_i[2] && cb_i[2] ? 32'h7fc00000 : pick_a_w ? a_i : b_i;
            3'b100: data_o = {31'b0, compare_w};
            default: data_o = class_w && !instr_i[28] ? {22'b0, mask_w} : a_i;
        endcase
    end
    // FEQ, FMIN and FMAX signal only on signaling NaNs, FLT and FLE on any NaN.
    assign nv_o = instr_i[31:27] == 5'b00101 || (instr_i[31:27] == 5'b10100 && instr_i[13]) ?
        ca_i[3] || cb_i[3] : instr_i[31:27] == 5'b10100 && any_nan_w;

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{instr_i[26:14], instr_i[11:0], cb_i[1]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
