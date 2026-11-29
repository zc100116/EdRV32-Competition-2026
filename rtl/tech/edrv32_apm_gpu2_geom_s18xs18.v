// File: edrv32_apm_gpu2_geom_s18xs18.v
// Spec: gpu-v2-spec v0.28 2.1/2.5; fpga/ip/apm_gpu2_geom_s18xs18.md.
// Description: Exact signed18 product, one native APM, two enabled edges.
// Clock domain: clk_gpu. Input and multiplier registers only, no data reset.
`include "edrv32_build_mode.vh"
module edrv32_apm_gpu2_geom_s18xs18 (
    input wire clk_i,
    input wire enable_i,
    input wire signed [17:0] a_i,
    input wire signed [17:0] b_i,
    output wire signed [35:0] product_o
);
`ifdef EDRV32_FPGA_MEMORY_MODE
    wire [47:0] product_w;
    GTP_APM_E2 #(
        .GRS_EN("FALSE"),
        .USE_POSTADD(1'b0),
        .USE_PREADD(1'b0),
        .X_REG(1),
        .Y_REG(1),
        .MULT_REG(1),
        .P_REG(0),
        .CPO_REG(0),
        .USE_SIMD(0),
        .ASYNC_RST(0)
    ) u_apm (
        .P(product_w),
        .CPO(),
        .COUT(),
        .CXO(),
        .CXBO(),
        .X({5'b0, {7{a_i[17]}}, a_i}),
        .CXI(30'b0),
        .CXBI(25'b0),
        .XB(25'b0),
        .Y(b_i),
        .Z(48'b0),
        .CPI(48'b0),
        .CIN(1'b0),
        .MODEY(3'b001),
        .MODEZ(4'd0),
        .MODEIN(5'b00010),
        .CLK(clk_i),
        .CEX1(enable_i),
        .CEX2(enable_i),
        .CEX3(enable_i),
        .CEXB(enable_i),
        .CEY1(enable_i),
        .CEY2(enable_i),
        .CEZ(enable_i),
        .CEPRE(enable_i),
        .CEM(enable_i),
        .CEP(enable_i),
        .CEMODEY(enable_i),
        .CEMODEZ(enable_i),
        .CEMODEIN(enable_i),
        .RSTX(1'b0),
        .RSTXB(1'b0),
        .RSTY(1'b0),
        .RSTZ(1'b0),
        .RSTPRE(1'b0),
        .RSTM(1'b0),
        .RSTP(1'b0),
        .RSTMODEY(1'b0),
        .RSTMODEZ(1'b0),
        .RSTMODEIN(1'b0)
    );
    assign product_o = product_w[35:0];
`else
    reg signed [17:0] a_r;
    reg signed [17:0] b_r;
    reg signed [35:0] product_r;
    always @(posedge clk_i) begin
        if (enable_i) begin
            a_r <= a_i;
            b_r <= b_i;
            product_r <= a_r * b_r;
        end
    end
    assign product_o = product_r;
`endif
endmodule
