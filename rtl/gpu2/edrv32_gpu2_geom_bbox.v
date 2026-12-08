// File: edrv32_gpu2_geom_bbox.v
// Spec: gpu-v2-spec 2.5, pixel-centre bbox and target/scissor intersection.
// Description: Five registered stages. Clipped coordinates lie inside a viewport with a
//              signed16 origin and size <= 4096 (spec 2.1 G2-02), so |Q4| < 2^20 and the
//              datapath keeps signed22 coordinates and signed18 pixel indices.
// Clock domain: clk_gpu. One transaction at a time; result held under backpressure.
module edrv32_gpu2_geom_bbox (
    input wire clk_i,
    input wire rst_n_i,

    input wire req_valid_i,
    output wire req_ready_o,
    input wire [1:0] req_size_i,
    input wire req_point_smooth_i,
    input wire signed [31:0] req_x0_i,
    input wire signed [31:0] req_y0_i,
    input wire signed [31:0] req_x1_i,
    input wire signed [31:0] req_y1_i,
    input wire signed [31:0] req_x2_i,
    input wire signed [31:0] req_y2_i,
    input wire [11:0] target_width_i,
    input wire [11:0] target_height_i,
    input wire scissor_enable_i,
    input wire [11:0] scissor_x_i,
    input wire [11:0] scissor_y_i,
    input wire [11:0] scissor_width_i,
    input wire [11:0] scissor_height_i,

    output reg resp_valid_o,
    input wire resp_ready_i,
    output reg resp_empty_o,
    output reg [4:0] resp_x0_o,
    output reg [4:0] resp_y0_o,
    output reg [4:0] resp_x1_o,
    output reg [4:0] resp_y1_o
);
    reg [3:0] valid_r;
    reg busy_r;
    wire accept_w;
    assign req_ready_o = !busy_r;
    assign accept_w = req_valid_i && req_ready_o;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            busy_r <= 1'b0;
            valid_r <= 4'b0;
            resp_valid_o <= 1'b0;
        end else begin
            valid_r <= {valid_r[2:0], accept_w};
            if (accept_w) busy_r <= 1'b1;
            if (valid_r[3]) resp_valid_o <= 1'b1;
            if (resp_valid_o && resp_ready_i) begin
                resp_valid_o <= 1'b0;
                busy_r <= 1'b0;
            end
        end
    end
    // Low 22 bits of the signed32 containers; the clipped range fits (see header).
    wire signed [21:0] x0_w;
    wire signed [21:0] y0_w;
    wire signed [21:0] x1_w;
    wire signed [21:0] y1_w;
    wire x01_lt_w;
    wire y01_lt_w;
    assign x0_w = req_x0_i[21:0];
    assign y0_w = req_y0_i[21:0];
    assign x1_w = req_x1_i[21:0];
    assign y1_w = req_y1_i[21:0];
    assign x01_lt_w = x0_w < x1_w;
    assign y01_lt_w = y0_w < y1_w;
    reg signed [21:0] s1_min_x_r;
    reg signed [21:0] s1_max_x_r;
    reg signed [21:0] s1_min_y_r;
    reg signed [21:0] s1_max_y_r;
    reg signed [21:0] s1_x2_r;
    reg signed [21:0] s1_y2_r;
    reg [1:0] s1_size_r;
    reg s1_smooth_point_r;
    reg signed [21:0] s2_min_x_r;
    reg signed [21:0] s2_max_x_r;
    reg signed [21:0] s2_min_y_r;
    reg signed [21:0] s2_max_y_r;
    reg s2_point_r;
    reg s2_expand_r;
    reg signed [17:0] s3_min_x_r;
    reg signed [17:0] s3_max_x_r;
    reg signed [17:0] s3_min_y_r;
    reg signed [17:0] s3_max_y_r;
    reg signed [17:0] s4_min_x_r;
    reg signed [17:0] s4_max_x_r;
    reg signed [17:0] s4_min_y_r;
    reg signed [17:0] s4_max_y_r;
    reg signed [17:0] limit_min_x_r;
    reg signed [17:0] limit_min_y_r;
    reg signed [17:0] limit_max_x_r;
    reg signed [17:0] limit_max_y_r;
    wire [12:0] scissor_end_x_w;
    wire [12:0] scissor_end_y_w;
    wire signed [17:0] target_max_x_w;
    wire signed [17:0] target_max_y_w;
    wire signed [17:0] scissor_max_x_w;
    wire signed [17:0] scissor_max_y_w;
    wire signed [21:0] min_offset_w;
    wire signed [21:0] max_offset_w;
    wire signed [21:0] s3_min_x_w;
    wire signed [21:0] s3_max_x_w;
    wire signed [21:0] s3_min_y_w;
    wire signed [21:0] s3_max_y_w;
    assign scissor_end_x_w = {1'b0, scissor_x_i} + {1'b0, scissor_width_i};
    assign scissor_end_y_w = {1'b0, scissor_y_i} + {1'b0, scissor_height_i};
    assign target_max_x_w = $signed({6'b0, target_width_i}) - 18'sd1;
    assign target_max_y_w = $signed({6'b0, target_height_i}) - 18'sd1;
    assign scissor_max_x_w = $signed({5'b0, scissor_end_x_w}) - 18'sd1;
    assign scissor_max_y_w = $signed({5'b0, scissor_end_y_w}) - 18'sd1;
    // ceil((min-8)/16) == floor((min+7)/16), including negative input.
    assign min_offset_w = s2_point_r ? 22'sd0 : s2_expand_r ? -22'sd9 : 22'sd7;
    assign max_offset_w = s2_point_r ? 22'sd0 : s2_expand_r ? 22'sd8 : -22'sd8;
    assign s3_min_x_w = s2_min_x_r + min_offset_w;
    assign s3_max_x_w = s2_max_x_r + max_offset_w;
    assign s3_min_y_w = s2_min_y_r + min_offset_w;
    assign s3_max_y_w = s2_max_y_r + max_offset_w;
    always @(posedge clk_i) begin
        if (accept_w) begin
            s1_min_x_r <= req_size_i == 2'd1 || x01_lt_w ? x0_w : x1_w;
            s1_max_x_r <= req_size_i == 2'd1 || !x01_lt_w ? x0_w : x1_w;
            s1_min_y_r <= req_size_i == 2'd1 || y01_lt_w ? y0_w : y1_w;
            s1_max_y_r <= req_size_i == 2'd1 || !y01_lt_w ? y0_w : y1_w;
            s1_x2_r <= req_x2_i[21:0];
            s1_y2_r <= req_y2_i[21:0];
            s1_size_r <= req_size_i;
            s1_smooth_point_r <= req_point_smooth_i;
            limit_min_x_r <= scissor_enable_i ? $signed({6'b0, scissor_x_i}) : 18'sd0;
            limit_min_y_r <= scissor_enable_i ? $signed({6'b0, scissor_y_i}) : 18'sd0;
            limit_max_x_r <= scissor_enable_i && scissor_max_x_w < target_max_x_w
                ? scissor_max_x_w : target_max_x_w;
            limit_max_y_r <= scissor_enable_i && scissor_max_y_w < target_max_y_w
                ? scissor_max_y_w : target_max_y_w;
        end
        if (valid_r[0]) begin
            s2_min_x_r <= s1_size_r == 2'd3 && s1_x2_r < s1_min_x_r ? s1_x2_r : s1_min_x_r;
            s2_max_x_r <= s1_size_r == 2'd3 && s1_x2_r > s1_max_x_r ? s1_x2_r : s1_max_x_r;
            s2_min_y_r <= s1_size_r == 2'd3 && s1_y2_r < s1_min_y_r ? s1_y2_r : s1_min_y_r;
            s2_max_y_r <= s1_size_r == 2'd3 && s1_y2_r > s1_max_y_r ? s1_y2_r : s1_max_y_r;
            s2_point_r <= s1_size_r == 2'd1 && !s1_smooth_point_r;
            s2_expand_r <= s1_size_r == 2'd2
                || (s1_size_r == 2'd1 && s1_smooth_point_r);
        end
        if (valid_r[1]) begin
            s3_min_x_r <= s3_min_x_w[21:4];
            s3_max_x_r <= s3_max_x_w[21:4];
            s3_min_y_r <= s3_min_y_w[21:4];
            s3_max_y_r <= s3_max_y_w[21:4];
        end
        if (valid_r[2]) begin
            s4_min_x_r <= s3_min_x_r > limit_min_x_r ? s3_min_x_r : limit_min_x_r;
            s4_min_y_r <= s3_min_y_r > limit_min_y_r ? s3_min_y_r : limit_min_y_r;
            s4_max_x_r <= s3_max_x_r < limit_max_x_r ? s3_max_x_r : limit_max_x_r;
            s4_max_y_r <= s3_max_y_r < limit_max_y_r ? s3_max_y_r : limit_max_y_r;
        end
        if (valid_r[3]) begin
            resp_empty_o <= s4_min_x_r > s4_max_x_r || s4_min_y_r > s4_max_y_r;
            resp_x0_o <= s4_min_x_r[10:6];
            resp_y0_o <= s4_min_y_r[10:6];
            resp_x1_o <= s4_max_x_r[10:6];
            resp_y1_o <= s4_max_y_r[10:6];
        end
    end
    wire unused_high_w;
    assign unused_high_w = ^{req_x0_i[31:22], req_y0_i[31:22], req_x1_i[31:22],
        req_y1_i[31:22], req_x2_i[31:22], req_y2_i[31:22], s3_min_x_w[3:0], s3_max_x_w[3:0],
        s3_min_y_w[3:0], s3_max_y_w[3:0]};
endmodule
