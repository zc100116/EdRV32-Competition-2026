// File: edrv32_apm_cpu2_u24xu24.v
// Spec: fpu-spec 5.2.
// Description: Full unsigned 24x24 product from two cascaded APMs. load_i captures the
// operands; the product appears three clocks after the capture stage and never stalls.
// Clock domain: clk_sys.
module edrv32_apm_cpu2_u24xu24 (
    // Clock and operand load.
    input wire clk_i,
    input wire load_i,

    // Significands and the full product.
    input wire [23:0] a_i,
    input wire [23:0] b_i,
    output wire [47:0] product_o
);
    wire [47:0] head_cpo_w;
    wire [47:0] head_p_w;
    wire [47:0] tail_p_w;
    reg [23:0] tail_a_r;
    reg [7:0] tail_b_r;
    reg [15:0] residue_r;

    edrv32_apm_cpu2_head u_head (
        .clk_i(clk_i),
        .load_x_i(load_i),
        .load_y_i(load_i),
        .enable_i(1'b1),
        .x_i({1'b0, a_i}),
        .y_i({2'b0, b_i[15:0]}),
        .unused_cpi_i(48'b0),
        .cpo_o(head_cpo_w),
        .p_o(head_p_w)
    );
    /* verilator lint_off PINCONNECTEMPTY */
    edrv32_apm_cpu2_shift16 u_tail (
        .clk_i(clk_i),
        .enable_i(1'b1),
        .x_i({1'b0, tail_a_r}),
        .y_i({10'b0, tail_b_r}),
        .cpi_i(head_cpo_w),
        .cpo_o(),
        .p_o(tail_p_w)
    );
    /* verilator lint_on PINCONNECTEMPTY */
    always @(posedge clk_i) begin
        if (load_i) begin
            tail_a_r <= a_i;
            tail_b_r <= b_i[23:16];
        end
        residue_r <= head_p_w[15:0];
    end
    assign product_o = {tail_p_w[31:0], residue_r};

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{head_p_w[47:16], tail_p_w[47:32]};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
