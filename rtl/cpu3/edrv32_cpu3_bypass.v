// File: edrv32_cpu3_bypass.v
// Spec: cpu-v3-spec 5.4.5; design 2026-12-01-cpu3-microarch section 3.
// Description: Operand of one RR source. The group in the register number tells which
// EX (or M2) and WB result can hold it; otherwise the register file has it. A source
// that is not used reads zero. Clock domain: none (combinational).
module edrv32_cpu3_bypass (
    // Source register and its valid bit, and the register file value.
    input wire [6:0] ps_i,
    input wire v_i,
    input wire [31:0] rf_i,

    // Destinations {ALU1, ALU0} in EX and WB, and the loads in M2 and WB.
    input wire [1:0] ex_valid_i,
    input wire [9:0] ex_pd_i,
    input wire [1:0] wb_valid_i,
    input wire [9:0] wb_pd_i,
    input wire lm2_valid_i,
    input wire [5:0] lm2_tag_i,
    input wire lwb_valid_i,
    input wire [5:0] lwb_tag_i,

    // Their values.
    input wire [31:0] ex0_i,
    input wire [31:0] ex1_i,
    input wire [31:0] m2_i,
    input wire [31:0] wb0_i,
    input wire [31:0] wb1_i,
    input wire [31:0] lwb_i,

    output wire [31:0] data_o
);
    wire ex_hit_w;
    wire wb_hit_w;
    wire [31:0] ex_w;
    wire [31:0] wb_w;
    assign ex_hit_w = ps_i[6] ? lm2_valid_i && lm2_tag_i == ps_i[5:0] :
        ps_i[5] ? ex_valid_i[1] && ex_pd_i[9:5] == ps_i[4:0] :
        ex_valid_i[0] && ex_pd_i[4:0] == ps_i[4:0];
    assign wb_hit_w = ps_i[6] ? lwb_valid_i && lwb_tag_i == ps_i[5:0] :
        ps_i[5] ? wb_valid_i[1] && wb_pd_i[9:5] == ps_i[4:0] :
        wb_valid_i[0] && wb_pd_i[4:0] == ps_i[4:0];
    assign ex_w = ps_i[6] ? m2_i : ps_i[5] ? ex1_i : ex0_i;
    assign wb_w = ps_i[6] ? lwb_i : ps_i[5] ? wb1_i : wb0_i;
    assign data_o = {32{v_i}} & (ex_hit_w ? ex_w : wb_hit_w ? wb_w : rf_i);
endmodule
