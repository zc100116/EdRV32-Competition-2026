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
    output wire [4:0] math_op_o,
    output wire [127:0] math_a_o,
    output wire [127:0] math_b_o,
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
    (* keep = "true", syn_preserve = 1, syn_srlstyle = "registers" *) reg [3:0] state_r;
    reg [3:0] state_next_w;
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
    // The original state edge also captures operation and regional data
    // selectors. Four regions control one FP32 lane each; no state FF drives the
    // 256-bit operand mux. Prevent ADS from extracting this state chain as SRL.
    (* keep = "true", syn_keep = 1 *) wire [4:0] a_next_w;
    (* keep = "true", syn_keep = 1 *) wire [5:0] b_not_next_w;
    // R3 preserved all five opcode FF, including three constant bits.
    // Retain only the dynamic MUL bit0 and reciprocal bit3 at the same edge.
    (* keep = "true", syn_preserve = 1, syn_srlstyle = "registers" *) reg [1:0] operation_r;
    assign a_next_w = {state_next_w == S_SCALE, state_next_w == S_SUB,
        state_next_w == S_MULB, state_next_w == S_MULA, state_next_w == S_DIFF};
    assign b_not_next_w = ~{state_next_w == S_SCALE, state_next_w == S_SUB,
        state_next_w == S_MULB, state_next_w == S_MULA, state_next_w == S_RCP,
        state_next_w == S_DIFF};
    always @(*) begin
        state_next_w = state_r;
        case (state_r)
            S_IDLE: if (edge_valid_i) state_next_w = S_DIFF;
            S_DIFF: if (issue_w) state_next_w = S_DIFF_WAIT;
            S_DIFF_WAIT: if (math_valid_i) state_next_w = S_RCP;
            S_RCP: if (issue_w) state_next_w = S_RCP_WAIT;
            S_RCP_WAIT: if (math_valid_i) state_next_w = S_FIELD;
            S_FIELD: if (field_valid_i) state_next_w = S_MULA;
            S_MULA: if (issue_w) state_next_w = S_MULA_WAIT;
            S_MULA_WAIT: if (math_valid_i) state_next_w = S_MULB;
            S_MULB: if (issue_w) state_next_w = S_MULB_WAIT;
            S_MULB_WAIT: if (math_valid_i) state_next_w = S_SUB;
            S_SUB: if (issue_w) state_next_w = S_SUB_WAIT;
            S_SUB_WAIT: if (math_valid_i) state_next_w = S_SCALE;
            S_SCALE: if (issue_w) state_next_w = S_SCALE_WAIT;
            S_SCALE_WAIT: if (math_valid_i) state_next_w = S_RESULT;
            S_RESULT: if (result_ready_i) state_next_w = last_r ? S_IDLE : S_FIELD;
            default: begin
                state_next_w = S_IDLE;
            end
        endcase
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) state_r <= S_IDLE;
        else state_r <= state_next_w;
    end
    always @(posedge clk_i) begin
        operation_r <= {state_next_w == S_RCP,
            !(state_next_w == S_DIFF || state_next_w == S_SUB || state_next_w == S_RCP)};
    end
    assign math_op_o = {1'b0, operation_r[1], 1'b0, 1'b1, operation_r[0]};
    genvar region;
    generate
        for (region = 0; region < 4; region = region + 1) begin : g_operands
            (* keep = "true", syn_preserve = 1, syn_srlstyle = "registers" *)
                reg [4:0] a_select_r;
            (* keep = "true", syn_preserve = 1, syn_srlstyle = "registers" *)
                reg [5:0] b_not_select_r;
            localparam [31:0] SIGN = 32'h80000000;
            always @(posedge clk_i) begin
                a_select_r <= a_next_w;
                b_not_select_r <= b_not_next_w;
            end
            assign math_a_o[region*32 +: 32] =
                ({32{a_select_r[0]}} & edge_db_i)
                | ({32{a_select_r[1]}} & field_a_i[region*32 +: 32])
                | ({32{a_select_r[2]}} & field_b_i[region*32 +: 32])
                | ({32{a_select_r[3]}} & product_r[region*32 +: 32])
                | ({32{a_select_r[4]}} & temporary_r[region*32 +: 32]);
            assign math_b_o[region*32 +: 32] =
                ({32{!b_not_select_r[0]}} & (edge_da_i ^ SIGN))
                | ({32{!b_not_select_r[1]}} & temporary_r[region*32 +: 32])
                | ({32{!b_not_select_r[2]}} & edge_db_i)
                | ({32{!b_not_select_r[3]}} & edge_da_i)
                | ({32{!b_not_select_r[4]}} & (temporary_r[region*32 +: 32] ^ SIGN))
                | ({32{!b_not_select_r[5]}} & reciprocal_r);
        end
    endgenerate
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
