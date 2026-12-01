// File: edrv32_apm_cpu2_u53xu14.v
// Spec: fpu-spec 5.2.
// Description: Three APMs multiply a held 53-bit operand by one 14-bit slice per clock.
// Each partial product appears three clocks after its slice is captured.
// Clock domain: clk_sys.
module edrv32_apm_cpu2_u53xu14 (
    // Clock; load_a_i captures the multiplicand and load_b_i one multiplier slice.
    input wire clk_i,
    input wire load_a_i,
    input wire load_b_i,

    // Operands and the partial products of a[23:0], a[47:24] and a[52:48].
    input wire [52:0] a_i,
    input wire [13:0] b_i,
    output wire [37:0] p0_o,
    output wire [37:0] p1_o,
    output wire [18:0] p2_o
);
    wire [47:0] p0_w;
    wire [47:0] p1_w;
    wire [47:0] p2_w;

    /* verilator lint_off PINCONNECTEMPTY */
    edrv32_apm_cpu2_head u_low (
        .clk_i(clk_i),
        .load_x_i(load_a_i),
        .load_y_i(load_b_i),
        .enable_i(1'b1),
        .x_i({1'b0, a_i[23:0]}),
        .y_i({4'b0, b_i}),
        .unused_cpi_i(48'b0),
        .cpo_o(),
        .p_o(p0_w)
    );
    edrv32_apm_cpu2_head u_middle (
        .clk_i(clk_i),
        .load_x_i(load_a_i),
        .load_y_i(load_b_i),
        .enable_i(1'b1),
        .x_i({1'b0, a_i[47:24]}),
        .y_i({4'b0, b_i}),
        .unused_cpi_i(48'b0),
        .cpo_o(),
        .p_o(p1_w)
    );
    edrv32_apm_cpu2_head u_high (
        .clk_i(clk_i),
        .load_x_i(load_a_i),
        .load_y_i(load_b_i),
        .enable_i(1'b1),
        .x_i({20'b0, a_i[52:48]}),
        .y_i({4'b0, b_i}),
        .unused_cpi_i(48'b0),
        .cpo_o(),
        .p_o(p2_w)
    );
    /* verilator lint_on PINCONNECTEMPTY */
    assign p0_o = p0_w[37:0];
    assign p1_o = p1_w[37:0];
    assign p2_o = p2_w[18:0];

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{p0_w[47:38], p1_w[47:38], p2_w[47:19]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
