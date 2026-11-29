// File: edrv32_cpu2_signed_fill.v
// Spec: cpu-v2-spec 5.2; TC1 load formatting.
// Description: One regional signed-extension value for a byte or halfword.
// Clock domain: clk_sys (combinational).
(* keep_hierarchy = "yes" *) module edrv32_cpu2_signed_fill (
    input wire clk_i,
    input wire rst_n_i,
    input wire byte_sign_i,
    input wire half_sign_i,
    input wire byte_msb_i,
    input wire half_msb_i,
    output wire fill_o
);
    assign fill_o = (byte_sign_i && byte_msb_i) || (half_sign_i && half_msb_i);
    wire unused_w = ^{clk_i, rst_n_i};
endmodule
