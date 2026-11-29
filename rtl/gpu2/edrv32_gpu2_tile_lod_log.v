// File: edrv32_gpu2_tile_lod_log.v
// Spec: gpu-v2-spec 2.6.9, Q16 span and Q8 logarithm.
// Description: Maximum normalized absolute derivative to exact model Q8 lambda.
//              Round to Q16 before logarithm; zero span gives lambda zero, five edges.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_lod_log (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // P18 magnitude and exponent of the largest derivative in base texel units.
    input wire valid_i,
    input wire [17:0] mantissa_i,
    input wire [9:0] exponent_i,

    // Unclamped signed Q8 LOD.
    output wire valid_o,
    output wire [19:0] lambda_o
);
    wire [10:0] span_exponent_w;
    wire [10:0] amount_w;
    wire [18:0] guard_w;
    wire [18:0] shift1_w;
    wire [18:0] shift4_w;
    wire [18:0] shifted_w;
    wire [18:0] rounded_w;
    assign span_exponent_w = {exponent_i[9], exponent_i} + 11'd16;
    assign amount_w = -span_exponent_w;
    assign guard_w = {mantissa_i, 1'b0};
    assign shift1_w = amount_w[1] ?
        (amount_w[0] ? {3'b0, guard_w[18:3]} : {2'b0, guard_w[18:2]}) :
        (amount_w[0] ? {1'b0, guard_w[18:1]} : guard_w);
    assign shift4_w = amount_w[3] ?
        (amount_w[2] ? {12'b0, shift1_w[18:12]} : {8'b0, shift1_w[18:8]}) :
        (amount_w[2] ? {4'b0, shift1_w[18:4]} : shift1_w);
    assign shifted_w = amount_w > 11'd18 ? 19'b0 :
        amount_w[4] ? {16'b0, shift4_w[18:16]} : shift4_w;
    assign rounded_w = {1'b0, shifted_w[18:1]} + {18'b0, shifted_w[0]};
    reg [17:0] s1_span_r;
    reg [11:0] base_r [0:3];
    integer stage;
    always @(posedge clk_i) begin
        s1_span_r <= span_exponent_w[10] ? rounded_w[17:0] : mantissa_i;
        base_r[0] <= span_exponent_w[10] ? 12'b0 :
            {span_exponent_w[10], span_exponent_w};
        for (stage = 1; stage < 4; stage = stage+1) base_r[stage] <= base_r[stage-1];
    end
    wire [28:0] span_normal_w;
    edrv32_gpu_perspective_normal #(
        .WIDTH(18)
    ) u_normal (
        .clk_i(clk_i),
        .en_i(1'b1),
        .magnitude_i(s1_span_r),
        .sign_i(1'b0),
        .exponent_i(10'b0),
        .normal_o(span_normal_w)
    );
    wire [7:0] fraction_w;
    edrv32_gpu2_tile_log8 u_log (
        .index_i(span_normal_w[16:9]),
        .fraction_o(fraction_w)
    );
    wire [11:0] integer_w;
    assign integer_w = base_r[3] + {{2{span_normal_w[28]}}, span_normal_w[28:19]}
        + 12'd1;
    reg [19:0] lambda_r;
    always @(posedge clk_i) begin
        lambda_r <= span_normal_w[17:0] == 18'b0 ? 20'b0 : {integer_w, fraction_w};
    end
    reg [4:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 5'b0;
        else valid_r <= {valid_r[3:0], valid_i};
    end
    assign valid_o = valid_r[4];
    assign lambda_o = lambda_r;
    wire unused_w;
    assign unused_w = ^{rounded_w[18], span_normal_w[18], span_normal_w[8:0]};
endmodule
