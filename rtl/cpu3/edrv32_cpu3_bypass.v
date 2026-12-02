// File: edrv32_cpu3_bypass.v
// Spec: cpu-v3-spec 5.4.5; design 2026-12-01-cpu3-microarch section 3 and
// 2026-12-02-cpu3-3wide section 6.
// Description: Operand of one RR source. The group in the register number tells which
// EX (or M2) and WB result can hold it; otherwise the register file has it. A source
// that is not used reads zero. Clock domain: none (combinational).
module edrv32_cpu3_bypass (
    // Source register and its valid bit, and the register file value.
    input wire [7:0] ps_i,
    input wire v_i,
    input wire [31:0] rf_i,

    // Destinations {ALU2, ALU1, ALU0} in EX and WB, and the loads in M2 and WB.
    input wire [2:0] ex_valid_i,
    input wire [14:0] ex_pd_i,
    input wire [2:0] wb_valid_i,
    input wire [14:0] wb_pd_i,
    input wire lm2_valid_i,
    input wire [5:0] lm2_tag_i,
    input wire lwb_valid_i,
    input wire [5:0] lwb_tag_i,

    // Their values: {ALU2, ALU1, ALU0}.
    input wire [95:0] ex_i,
    input wire [31:0] m2_i,
    input wire [95:0] wb_i,
    input wire [31:0] lwb_i,

    output wire [31:0] data_o
);
    wire load_w;
    wire [1:0] g_w;
    wire ex_hit_w;
    wire wb_hit_w;
    wire [31:0] ex_w;
    wire [31:0] wb_w;
    assign load_w = ps_i[7:6] == 2'd3;
    assign g_w = ps_i[7:6];
    assign ex_hit_w = load_w ? lm2_valid_i && lm2_tag_i == ps_i[5:0] :
        ex_valid_i[g_w] && ex_pd_i[g_w*5 +: 5] == ps_i[4:0];
    assign wb_hit_w = load_w ? lwb_valid_i && lwb_tag_i == ps_i[5:0] :
        wb_valid_i[g_w] && wb_pd_i[g_w*5 +: 5] == ps_i[4:0];
    assign ex_w = load_w ? m2_i : ex_i[g_w*32 +: 32];
    assign wb_w = load_w ? lwb_i : wb_i[g_w*32 +: 32];
    assign data_o = {32{v_i}} & (ex_hit_w ? ex_w : wb_hit_w ? wb_w : rf_i);
endmodule
