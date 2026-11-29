// File: edrv32_gpu2_geom_project.v
// Spec: gpu-v2-spec 2.3/2.5, folded FMA projection and FP32 record layout.
// Description: RCP(W), one position MUL, folded screen/depth FMA, texture MULs, Q4 RNE.
// Clock domain: clk_gpu. Caller holds request fields until the last result beat is accepted.
module edrv32_gpu2_geom_project (
    input wire clk_i,
    input wire rst_n_i,

    input wire req_valid_i,
    output wire req_ready_o,
    input wire [127:0] req_position_i,
    input wire [127:0] req_color_i,
    input wire [127:0] req_back_color_i,
    input wire [127:0] req_tex0_i,
    input wire [127:0] req_tex1_i,
    input wire [31:0] req_fog_i,
    input wire req_extended_i,
    input wire [1:0] req_tex_enable_i,
    input wire [95:0] req_scale_i,
    input wire [95:0] req_offset_i,
    output wire resp_valid_o,
    input wire resp_ready_i,
    output wire [255:0] resp_data_o,
    output wire resp_last_o,
    output wire signed [31:0] resp_x_o,
    output wire signed [31:0] resp_y_o,

    output wire math_valid_o,
    input wire math_ready_i,
    output wire [4:0] math_op_o,
    output wire [127:0] math_a_o,
    output wire [127:0] math_b_o,
    output wire [127:0] math_c_o,
    input wire math_valid_i,
    input wire [127:0] math_data_i
);
    localparam S_IDLE = 4'd0;
    localparam S_RCP = 4'd1;
    localparam S_RCP_WAIT = 4'd2;
    localparam S_POSITION = 4'd3;
    localparam S_POSITION_WAIT = 4'd4;
    localparam S_FMA = 4'd5;
    localparam S_FMA_WAIT = 4'd6;
    localparam S_TEX0 = 4'd7;
    localparam S_TEX0_WAIT = 4'd8;
    localparam S_TEX1 = 4'd9;
    localparam S_TEX1_WAIT = 4'd10;
    localparam S_BEAT0 = 4'd11;
    localparam S_BEAT1 = 4'd12;
    localparam S_BEAT2 = 4'd13;
    reg [3:0] state_r;
    reg extended_r;
    reg [1:0] tex_enable_r;
    reg [31:0] reciprocal_r;
    reg [95:0] divided_r;
    reg [31:0] depth_r;
    reg [95:0] projected_tex0_r;
    reg [95:0] projected_tex1_r;
    wire signed [31:0] screen_x_w;
    wire signed [31:0] screen_y_w;
    reg signed [31:0] screen_x_r;
    reg signed [31:0] screen_y_r;
    wire q4_valid_w;
    wire unused_q4_y_valid_w;
    wire issue_w;
    assign req_ready_o = state_r == S_IDLE;
    assign resp_valid_o = state_r == S_BEAT0 || state_r == S_BEAT1 || state_r == S_BEAT2;
    assign resp_last_o = state_r == S_BEAT2 || (state_r == S_BEAT1 && !extended_r);
    assign resp_x_o = screen_x_r;
    assign resp_y_o = screen_y_r;
    assign math_valid_o = state_r == S_RCP || state_r == S_POSITION || state_r == S_FMA
        || state_r == S_TEX0 || state_r == S_TEX1;
    assign issue_w = math_valid_o && math_ready_i;
    assign math_op_o = state_r == S_RCP ? 5'd10 : state_r == S_FMA ? 5'd4 : 5'd3;
    assign math_a_o = state_r == S_FMA ? {32'b0, divided_r}
        : state_r == S_TEX0 ? req_tex0_i : state_r == S_TEX1 ? req_tex1_i : req_position_i;
    assign math_b_o = state_r == S_RCP ? {4{req_position_i[127:96]}}
        : state_r == S_FMA ? {32'b0, req_scale_i} : {4{reciprocal_r}};
    assign math_c_o = {32'b0, req_offset_i};
    edrv32_gpu2_geom_q4 u_screen_x (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .req_valid_i(state_r == S_FMA_WAIT && math_valid_i),
        .req_data_i(math_data_i[31:0]),
        .resp_valid_o(q4_valid_w),
        .resp_data_o(screen_x_w)
    );
    edrv32_gpu2_geom_q4 u_screen_y (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .req_valid_i(state_r == S_FMA_WAIT && math_valid_i),
        .req_data_i(math_data_i[63:32]),
        .resp_valid_o(unused_q4_y_valid_w),
        .resp_data_o(screen_y_w)
    );
    // Main record words 0..7 then 8..15; optional extension is exactly 32 bytes.
    assign resp_data_o = state_r == S_BEAT0
        ? {projected_tex1_r[31:0], projected_tex0_r, reciprocal_r, depth_r,
            screen_y_r, screen_x_r}
        : state_r == S_BEAT1 ? {32'b0, req_fog_i, req_color_i, projected_tex1_r[95:32]}
        : {128'b0, req_back_color_i};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) state_r <= S_IDLE;
        else begin
            case (state_r)
                S_IDLE: if (req_valid_i) state_r <= S_RCP;
                S_RCP: if (issue_w) state_r <= S_RCP_WAIT;
                S_RCP_WAIT: if (math_valid_i) state_r <= S_POSITION;
                S_POSITION: if (issue_w) state_r <= S_POSITION_WAIT;
                S_POSITION_WAIT: if (math_valid_i) state_r <= S_FMA;
                S_FMA: if (issue_w) state_r <= S_FMA_WAIT;
                S_FMA_WAIT: if (math_valid_i) state_r <= S_TEX0;
                S_TEX0: if (issue_w) state_r <= S_TEX0_WAIT;
                S_TEX0_WAIT: if (math_valid_i) state_r <= S_TEX1;
                S_TEX1: if (issue_w) state_r <= S_TEX1_WAIT;
                S_TEX1_WAIT: if (math_valid_i) state_r <= S_BEAT0;
                S_BEAT0: if (resp_ready_i) state_r <= S_BEAT1;
                S_BEAT1: if (resp_ready_i) state_r <= extended_r ? S_BEAT2 : S_IDLE;
                S_BEAT2: if (resp_ready_i) state_r <= S_IDLE;
                default: begin
                    state_r <= S_IDLE;
                end
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (q4_valid_w) begin
            screen_x_r <= screen_x_w;
            screen_y_r <= screen_y_w;
        end
        if (req_valid_i && req_ready_o) begin
            extended_r <= req_extended_i;
            tex_enable_r <= req_tex_enable_i;
        end
        if (math_valid_i) begin
            case (state_r)
                S_RCP_WAIT: reciprocal_r <= math_data_i[31:0];
                S_POSITION_WAIT: divided_r <= math_data_i[95:0];
                S_FMA_WAIT: depth_r <= math_data_i[95:64];
                S_TEX0_WAIT: projected_tex0_r <= tex_enable_r[0]
                    ? {math_data_i[127:96], math_data_i[63:0]} : 96'b0;
                S_TEX1_WAIT: projected_tex1_r <= tex_enable_r[1]
                    ? {math_data_i[127:96], math_data_i[63:0]} : 96'b0;
                default: begin
                    depth_r <= depth_r;
                end
            endcase
        end
    end
endmodule
