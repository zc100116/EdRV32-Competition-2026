// File: edrv32_cpu2_mul.v
// Spec: cpu-v2-spec 2.3, 3.5, 5.2; interface freeze C05/C07 and A00 D05.
// Description: Fixed-latency II=1 multiplier, independent completion and registered forwarding.
// Clock domain: clk_sys.
module edrv32_cpu2_mul #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Age-selected issue request.
    input wire mul_req_valid_i,
    output wire mul_req_ready_o,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] mul_req_tag_i,
    input wire [31:0] mul_req_instr_i,
    input wire [31:0] mul_req_src1_i,
    input wire [31:0] mul_req_src2_i,

    // Independent fixed completion port; integer results are zero extended in FD.
    output wire mul_complete_valid_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] mul_complete_tag_o,
    output wire [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] mul_complete_data_o,
    output wire mul_due_valid_o,
    output wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] mul_due_tag_o,
    output reg mul_forward_valid_o,
    output reg [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] mul_forward_tag_o,
    output reg [(FPU_FORMAT == "FD" ? 64 : 32)-1:0] mul_forward_data_o,

    // C05: compare distances from the current head, including the cancel boundary.
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] age_head_i,
    input wire cancel_valid_i,
    input wire [(ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3)-1:0] cancel_tag_i
);
    localparam TAG_WIDTH = ISSUE_WIDTH==2||FPU_FORMAT=="FD"?4:3;
    localparam DATA_WIDTH = FPU_FORMAT == "FD" ? 64 : 32;
    wire [TAG_WIDTH-1:0] cancel_distance_w;
    wire [TAG_WIDTH-1:0] request_distance_w;
    wire request_cancel_w;
    assign cancel_distance_w = cancel_tag_i - age_head_i;
    assign request_distance_w = mul_req_tag_i - age_head_i;
    assign request_cancel_w = cancel_valid_i && request_distance_w >= cancel_distance_w;
    // E0 captures 33-bit signed operands; E1 uses four standard 16/17-bit products.
    // E2 registers cross terms; the E3 final merge writes completion and the forwarding register together.
    reg [2:0] valid_r;
    wire [TAG_WIDTH-1:0] tag_w [0:2];
    wire [2:0] high_w;
    wire signed [32:0] operand_a_w;
    wire signed [32:0] operand_b_w;
    wire [31:0] low_product_w;
    wire signed [32:0] cross_a_w;
    wire signed [32:0] cross_b_w;
    wire signed [33:0] high_product_w;
    wire [31:0] captured_low_product_w;
    wire signed [32:0] captured_cross_a_w;
    wire signed [32:0] captured_cross_b_w;
    wire [31:0] captured_high_product_w;
    wire [63:0] base_w;
    wire signed [33:0] cross_w;
    wire [63:0] product_w;
    wire [2:0] kill_w;
    wire [TAG_WIDTH-1:0] distance_w [0:2];
    genvar stage;
    generate
        for (stage = 0; stage < 3; stage = stage + 1) begin : g_cancel
            assign distance_w[stage] = tag_w[stage] - age_head_i;
            assign kill_w[stage] = cancel_valid_i &&
                distance_w[stage] >= cancel_distance_w;
        end
    endgenerate
    assign mul_req_ready_o = 1'b1;
    assign mul_due_valid_o = valid_r[2];
    assign mul_due_tag_o = tag_w[2];
    assign mul_complete_valid_o = valid_r[2] && !kill_w[2];
    assign mul_complete_tag_o = tag_w[2];
    assign mul_complete_data_o = {{(DATA_WIDTH-32){1'b0}},
        high_w[2] ? product_w[63:32] : product_w[31:0]};
    integer index;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            valid_r <= 3'd0;
            mul_forward_valid_o <= 1'b0;
        end else begin
            valid_r[0] <= mul_req_valid_i && !request_cancel_w;
            for (index=1; index<3; index=index+1)
                valid_r[index] <= valid_r[index-1] && !kill_w[index-1];
            mul_forward_valid_o <= mul_complete_valid_o;
        end
    end
    always @(posedge clk_i) begin
        mul_forward_tag_o <= mul_complete_tag_o;
        mul_forward_data_o <= mul_complete_data_o;
    end

    // Payload stages advance unconditionally; only validity is canceled.
    localparam PAYLOAD0_WIDTH = 66+TAG_WIDTH+1;
    wire [PAYLOAD0_WIDTH-1:0] payload0_w;
    wire [PAYLOAD0_WIDTH-1:0] next_payload0_w;
    localparam PAYLOAD1_WIDTH = 130+TAG_WIDTH+1;
    wire [PAYLOAD1_WIDTH-1:0] payload1_w;
    wire [PAYLOAD1_WIDTH-1:0] next_payload1_w;
    localparam PAYLOAD2_WIDTH = 98+TAG_WIDTH+1;
    wire [PAYLOAD2_WIDTH-1:0] payload2_w;
    wire [PAYLOAD2_WIDTH-1:0] next_payload2_w;
    assign next_payload0_w = {mul_req_tag_i, (|mul_req_instr_i[13:12]),
        (mul_req_src1_i[31] && mul_req_instr_i[13:12] != 2'b11), mul_req_src1_i,
        (mul_req_src2_i[31] && mul_req_instr_i[13:12] == 2'b01), mul_req_src2_i};
    assign {tag_w[0], high_w[0], operand_a_w, operand_b_w} = payload0_w;
    assign low_product_w = operand_a_w[15:0] * operand_b_w[15:0];
    assign cross_a_w = $signed({1'b0, operand_a_w[15:0]}) * $signed(operand_b_w[32:16]);
    assign cross_b_w = $signed(operand_a_w[32:16]) * $signed({1'b0, operand_b_w[15:0]});
    assign high_product_w = $signed(operand_a_w[32:16]) * $signed(operand_b_w[32:16]);
    assign next_payload1_w = {tag_w[0], high_w[0], low_product_w,
        cross_a_w, cross_b_w, high_product_w[31:0]};
    assign {tag_w[1], high_w[1], captured_low_product_w, captured_cross_a_w,
        captured_cross_b_w, captured_high_product_w} = payload1_w;
    assign next_payload2_w = {tag_w[1], high_w[1], captured_high_product_w,
        captured_low_product_w, ({captured_cross_a_w[32], captured_cross_a_w} +
        {captured_cross_b_w[32], captured_cross_b_w})};
    assign {tag_w[2], high_w[2], base_w, cross_w} = payload2_w;
    assign product_w = base_w + {{14{cross_w[33]}}, cross_w, 16'b0};
    reg [PAYLOAD0_WIDTH-1:0] payload0_r;
    reg [PAYLOAD1_WIDTH-1:0] payload1_r;
    reg [PAYLOAD2_WIDTH-1:0] payload2_r;
    always @(posedge clk_i) begin
        payload0_r <= next_payload0_w;
        payload1_r <= next_payload1_w;
        payload2_r <= next_payload2_w;
    end
    assign payload0_w = payload0_r;
    assign payload1_w = payload1_r;
    assign payload2_w = payload2_r;
    wire unused_w = ^{(ISSUE_WIDTH == 1), mul_req_instr_i[31:14], mul_req_instr_i[11:0],
        high_product_w[33:32]};
endmodule
