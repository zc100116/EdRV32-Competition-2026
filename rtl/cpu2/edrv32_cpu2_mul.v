// File: edrv32_cpu2_mul.v
// Spec: cpu-v2-spec 5.4; design 2026-11-30-cpu2-rewrite-microarch.
// Description: 33x33 signed multiplier that advances in lockstep with the E/M/W pipeline
// registers: operands at E->M, 17x17 products at M->W, cross sum at W->WB, final add in WB.
// The low word needs only a 16-bit sum of the products, so it is ready in W.
// Clock domain: clk_sys.
module edrv32_cpu2_mul (
    // Clock.
    input wire clk_i,

    // Operand capture on the E->M edge of a multiply.
    input wire e_en_i,
    input wire [1:0] funct3_i,
    input wire [31:0] src1_i,
    input wire [31:0] src2_i,

    // Stage advance of the multiply on the M->W and W->WB edges.
    input wire m_en_i,
    input wire w_en_i,

    // W-stage low word, valid while a multiply occupies W.
    output wire [31:0] low_o,

    // WB-stage result, valid while the multiply occupies WB.
    output wire [31:0] result_o
);
    reg high_r;
    reg signed [32:0] operand_a_r;
    reg signed [32:0] operand_b_r;
    reg high_m_r;
    reg [31:0] low_product_r;
    reg signed [32:0] cross_a_r;
    reg signed [32:0] cross_b_r;
    reg [31:0] high_product_r;
    reg high_w_r;
    reg [63:0] base_r;
    reg signed [33:0] cross_r;
    wire signed [33:0] high_product_w;
    wire [63:0] product_w;

    // funct3: 0 MUL, 1 MULH, 2 MULHSU, 3 MULHU.
    always @(posedge clk_i) begin
        if (e_en_i) begin
            high_r <= |funct3_i;
            operand_a_r <= {src1_i[31] && funct3_i != 2'b11, src1_i};
            operand_b_r <= {src2_i[31] && funct3_i == 2'b01, src2_i};
        end
    end

    // Four products map to APM primitives; their outputs are registered directly.
    assign high_product_w = $signed(operand_a_r[32:16]) * $signed(operand_b_r[32:16]);
    always @(posedge clk_i) begin
        if (m_en_i) begin
            high_m_r <= high_r;
            low_product_r <= operand_a_r[15:0] * operand_b_r[15:0];
            cross_a_r <= $signed({1'b0, operand_a_r[15:0]}) * $signed(operand_b_r[32:16]);
            cross_b_r <= $signed(operand_a_r[32:16]) * $signed({1'b0, operand_b_r[15:0]});
            high_product_r <= high_product_w[31:0];
        end
    end

    always @(posedge clk_i) begin
        if (w_en_i) begin
            high_w_r <= high_m_r;
            base_r <= {high_product_r, low_product_r};
            cross_r <= {cross_a_r[32], cross_a_r} + {cross_b_r[32], cross_b_r};
        end
    end

    assign low_o = {low_product_r[31:16] + cross_a_r[15:0] + cross_b_r[15:0],
        low_product_r[15:0]};
    assign product_w = base_r + {{14{cross_r[33]}}, cross_r, 16'b0};
    assign result_o = high_w_r ? product_w[63:32] : product_w[31:0];

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^high_product_w[33:32];
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
