// File: edrv32_gpu2_geom_intersect.v
// Spec: gpu-v2-spec 2.5, symmetric clip intersection and canonical zero.
// Description: One RCP per edge; streamed vec4 fields use MUL,MUL,ADD,MUL, never FMA.
// Clock domain: clk_gpu. Caller holds edge distances/field operands through their result.
module edrv32_gpu2_geom_intersect (
    input wire clk_i,
    input wire rst_n_i,

    input wire edge_valid_i,
    output wire edge_ready_o,
    input wire [31:0] edge_da_i,
    input wire [31:0] edge_db_i,
    input wire field_valid_i,
    output wire field_ready_o,
    input wire [127:0] field_a_i,
    input wire [127:0] field_b_i,
    input wire field_last_i,
    output wire result_valid_o,
    input wire result_ready_i,
    output wire [127:0] result_data_o,

    output wire math_valid_o,
    input wire math_ready_i,
    output reg [4:0] math_op_o,
    output reg [127:0] math_a_o,
    output reg [127:0] math_b_o,
    input wire math_valid_i,
    input wire [127:0] math_data_i
);
    localparam S_IDLE = 4'd0;
    localparam S_DIFF = 4'd1;
    localparam S_DIFF_WAIT = 4'd2;
    localparam S_RCP = 4'd3;
    localparam S_RCP_WAIT = 4'd4;
    localparam S_FIELD = 4'd5;
    localparam S_MULA = 4'd6;
    localparam S_MULA_WAIT = 4'd7;
    localparam S_MULB = 4'd8;
    localparam S_MULB_WAIT = 4'd9;
    localparam S_SUB = 4'd10;
    localparam S_SUB_WAIT = 4'd11;
    localparam S_SCALE = 4'd12;
    localparam S_SCALE_WAIT = 4'd13;
    localparam S_RESULT = 4'd14;
    reg [3:0] state_r;
    reg [31:0] reciprocal_r;
    reg [127:0] product_r;
    reg [127:0] temporary_r;
    reg [127:0] result_r;
    reg last_r;
    wire issue_w;
    assign edge_ready_o = state_r == S_IDLE;
    assign field_ready_o = state_r == S_FIELD;
    assign result_valid_o = state_r == S_RESULT;
    assign result_data_o = result_r;
    assign math_valid_o = state_r == S_DIFF || state_r == S_RCP || state_r == S_MULA
        || state_r == S_MULB || state_r == S_SUB || state_r == S_SCALE;
    assign issue_w = math_valid_o && math_ready_i;
    always @(*) begin
        math_op_o = 5'd3;
        math_a_o = 128'b0;
        math_b_o = 128'b0;
        case (state_r)
            S_DIFF: begin
                math_op_o = 5'd2;
                math_a_o = {4{edge_db_i}};
                math_b_o = {4{edge_da_i ^ 32'h80000000}};
            end
            S_RCP: begin
                math_op_o = 5'd10;
                math_b_o = temporary_r;
            end
            S_MULA: begin
                math_a_o = field_a_i;
                math_b_o = {4{edge_db_i}};
            end
            S_MULB: begin
                math_a_o = field_b_i;
                math_b_o = {4{edge_da_i}};
            end
            S_SUB: begin
                math_op_o = 5'd2;
                math_a_o = product_r;
                math_b_o = temporary_r ^ {4{32'h80000000}};
            end
            S_SCALE: begin
                math_a_o = temporary_r;
                math_b_o = {4{reciprocal_r}};
            end
            default: begin
                math_op_o = 5'd3;
            end
        endcase
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) state_r <= S_IDLE;
        else begin
            case (state_r)
                S_IDLE: if (edge_valid_i) state_r <= S_DIFF;
                S_DIFF: if (issue_w) state_r <= S_DIFF_WAIT;
                S_DIFF_WAIT: if (math_valid_i) state_r <= S_RCP;
                S_RCP: if (issue_w) state_r <= S_RCP_WAIT;
                S_RCP_WAIT: if (math_valid_i) state_r <= S_FIELD;
                S_FIELD: if (field_valid_i) state_r <= S_MULA;
                S_MULA: if (issue_w) state_r <= S_MULA_WAIT;
                S_MULA_WAIT: if (math_valid_i) state_r <= S_MULB;
                S_MULB: if (issue_w) state_r <= S_MULB_WAIT;
                S_MULB_WAIT: if (math_valid_i) state_r <= S_SUB;
                S_SUB: if (issue_w) state_r <= S_SUB_WAIT;
                S_SUB_WAIT: if (math_valid_i) state_r <= S_SCALE;
                S_SCALE: if (issue_w) state_r <= S_SCALE_WAIT;
                S_SCALE_WAIT: if (math_valid_i) state_r <= S_RESULT;
                S_RESULT: if (result_ready_i) state_r <= last_r ? S_IDLE : S_FIELD;
                default: begin
                    state_r <= S_IDLE;
                end
            endcase
        end
    end
    wire [127:0] canonical_w;
    genvar lane;
    generate
        for (lane = 0; lane < 4; lane = lane + 1) begin : g_zero
            wire [31:0] value_w;
            assign value_w = math_data_i[lane*32 +: 32];
            assign canonical_w[lane*32 +: 32] = value_w[30:0] == 0 ? 32'b0 : value_w;
        end
    endgenerate
    always @(posedge clk_i) begin
        if (field_valid_i && field_ready_o) begin
            last_r <= field_last_i;
        end
        if (math_valid_i) begin
            if (state_r == S_RCP_WAIT) reciprocal_r <= math_data_i[31:0];
            else if (state_r == S_MULA_WAIT) product_r <= math_data_i;
            else if (state_r == S_SCALE_WAIT) result_r <= canonical_w;
            else temporary_r <= math_data_i;
        end
    end
endmodule
