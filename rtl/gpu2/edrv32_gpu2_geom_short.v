// File: edrv32_gpu2_geom_short.v
// Spec: gpu-v2-spec 2.4 (MOV/SELECT copy source bits, MIN/MAX total order, NaN result
//       0x7FC00000); design 2026-12-08-gpu2-geom-rewrite section 2.
// Description: One lane of the vertex engine's short operations. Same fixed latency as the
//              FMA lane (nine clocks from the operands to res_o), so both share one
//              write-back stage: operand registers, total-order compare, select, then a
//              six-stage delay line.
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_short (
    // Clock.
    input wire clk_i,

    // Operation and operands after swizzle and source modifiers.
    input wire [2:0] op_i,
    input wire [31:0] a_i,
    input wire [31:0] b_i,
    input wire [31:0] c_i,
    input wire [31:0] attr_i,
    input wire [31:0] sfu_i,

    // Result, nine clocks after the operands.
    output wire [31:0] res_o
);
    localparam [2:0] OP_MOV = 3'd0;
    localparam [2:0] OP_SELECT = 3'd1;
    localparam [2:0] OP_MIN = 3'd2;
    localparam [2:0] OP_MAX = 3'd3;
    localparam [2:0] OP_ATTR = 3'd4;
    localparam [2:0] OP_SFU = 3'd5;
    localparam DELAY = 6;

    // S1: operands.
    reg [2:0] s1_op_r;
    reg [31:0] s1_a_r;
    reg [31:0] s1_b_r;
    reg [31:0] s1_other_r;
    always @(posedge clk_i) begin
        s1_op_r <= op_i;
        s1_a_r <= a_i;
        s1_b_r <= b_i;
        // SELECT's second source, the attribute or the SFU result share one register.
        case (op_i)
            OP_ATTR: s1_other_r <= attr_i;
            OP_SFU: s1_other_r <= sfu_i;
            default: s1_other_r <= c_i;
        endcase
    end

    // S2: total-order keys (negative: inverted bits; non-negative: sign set), one compare.
    wire [31:0] key_a_w = s1_a_r[31] ? ~s1_a_r : {1'b1, s1_a_r[30:0]};
    wire [31:0] key_b_w = s1_b_r[31] ? ~s1_b_r : {1'b1, s1_b_r[30:0]};
    reg [2:0] s2_op_r;
    reg [31:0] s2_a_r;
    reg [31:0] s2_b_r;
    reg [31:0] s2_other_r;
    reg s2_less_r;
    reg s2_equal_r;
    always @(posedge clk_i) begin
        s2_op_r <= s1_op_r;
        s2_a_r <= s1_a_r;
        s2_b_r <= s1_b_r;
        s2_other_r <= s1_other_r;
        s2_less_r <= key_a_w < key_b_w;
        s2_equal_r <= s1_a_r == s1_b_r;
    end

    // S3: selection; a selected NaN of MIN/MAX becomes the NaN result.
    wire pick_a_w = (s2_op_r == OP_MIN) ? s2_less_r : !s2_less_r && !s2_equal_r;
    wire [31:0] pick_w = pick_a_w ? s2_a_r : s2_b_r;
    wire pick_nan_w = (pick_w[30:23] == 8'hff) && (pick_w[22:0] != 23'd0);
    reg [31:0] s3_res_r;
    always @(posedge clk_i) begin
        case (s2_op_r)
            OP_SELECT: s3_res_r <= s2_a_r[31] ? s2_other_r : s2_b_r;
            OP_MIN, OP_MAX: s3_res_r <= pick_nan_w ? 32'h7fc00000 : pick_w;
            OP_ATTR, OP_SFU: s3_res_r <= s2_other_r;
            OP_MOV: s3_res_r <= s2_b_r;
            default: s3_res_r <= s2_b_r;
        endcase
    end

    // Delay line to the FMA write-back clock (shift register, no reset).
    reg [32*DELAY-1:0] delay_r;
    always @(posedge clk_i) begin
        delay_r <= {delay_r[32*(DELAY-1)-1:0], s3_res_r};
    end
    assign res_o = delay_r[32*DELAY-1 -: 32];
endmodule
