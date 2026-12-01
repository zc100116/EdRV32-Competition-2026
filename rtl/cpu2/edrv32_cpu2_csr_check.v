// File: edrv32_cpu2_csr_check.v
// Spec: cpu-v2-spec 4.1, 4.2.
// Description: Combinational legality of a CSR instruction: the address exists and a
// write does not target a read-only CSR (misa ignores writes). FP CSRs also need FS on.
// The pipeline checks this before the commit stage.
// Clock domain: none (combinational).
module edrv32_cpu2_csr_check #(
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    input wire [31:0] instr_i,
    input wire fs_off_i,
    output wire illegal_o
);
    wire [11:0] addr_w;
    wire write_intent_w;
    wire hpm_addr_w;
    reg exists_w;
    assign addr_w = instr_i[31:20];
    // CSRRW/CSRRWI always write; set/clear write only with a nonzero rs1/uimm field.
    assign write_intent_w = instr_i[13:12] == 2'b01 || instr_i[19:15] != 5'b0;
    assign hpm_addr_w = addr_w[4:0] >= 5'd3 && addr_w[4:0] <= 5'd6;
    always @(*) begin
        case (addr_w)
            12'h300, 12'h301, 12'h304, 12'h305, 12'h320, 12'h340, 12'h341, 12'h342, 12'h343,
            12'h344, 12'hb00, 12'hc00, 12'hb80, 12'hc80, 12'hb02, 12'hc02, 12'hb82, 12'hc82,
            12'hc01, 12'hc81, 12'hf11, 12'hf12, 12'hf13, 12'hf14: exists_w = 1'b1;
            12'h001, 12'h002, 12'h003: exists_w = FPU_FORMAT != "NONE" && !fs_off_i;
            default: exists_w = hpm_addr_w && (addr_w[11:5] == 7'b0011001 ||
                addr_w[11:5] == 7'b1011000 || addr_w[11:5] == 7'b1100000 ||
                addr_w[11:5] == 7'b1011100 || addr_w[11:5] == 7'b1100100);
        endcase
    end
    assign illegal_o = !exists_w ||
        (write_intent_w && (addr_w[11:10] == 2'b11 || addr_w == 12'h344));

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{instr_i[14], instr_i[11:0]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
