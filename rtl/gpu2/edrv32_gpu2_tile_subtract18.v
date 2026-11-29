// File: edrv32_gpu2_tile_subtract18.v
// Spec: gpu-v2-spec 2.6.9, P18 differences with three alignment guard bits.
// Description: Two parallel half-away aligners, signed sum, absolute value and N18.
//              Zero operands select the other exponent; no bypass data storage, eight edges.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_subtract18 (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Canonical P18 operands; result is a minus b.
    input wire valid_i,
    input wire [28:0] a_i,
    input wire [28:0] b_i,

    // Canonical normalized difference.
    output wire valid_o,
    output wire [28:0] difference_o
);
    wire [9:0] maximum_w;
    assign maximum_w = a_i[17:0] == 18'b0 ? b_i[28:19] :
        b_i[17:0] == 18'b0 ? a_i[28:19] :
        $signed(a_i[28:19]) > $signed(b_i[28:19]) ? a_i[28:19] : b_i[28:19];
    reg [9:0] exponent_r [0:4];
    integer stage;
    always @(posedge clk_i) begin
        exponent_r[0] <= maximum_w - 10'd3;
        for (stage = 1; stage < 5; stage = stage+1)
            exponent_r[stage] <= exponent_r[stage-1];
    end
    wire [57:0] operand_w;
    wire [43:0] signed_w;
    assign operand_w = {b_i, a_i};
    genvar operand;
    generate
        for (operand = 0; operand < 2; operand = operand+1) begin : g_operand
            wire [28:0] value_w;
            reg [21:0] s1_guard_r;
            reg [9:0] s1_amount_r;
            reg s1_negative_r;
            reg s2_negative_r;
            wire [21:0] shift1_w;
            wire [21:0] shift4_w;
            wire [21:0] shifted_w;
            reg [21:0] s2_aligned_r;
            reg [21:0] s3_signed_r;
            assign value_w = operand_w[operand*29 +: 29];
            always @(posedge clk_i) begin
                s1_guard_r <= {value_w[17:0], 4'b0};
                s1_amount_r <= maximum_w - value_w[28:19];
                s1_negative_r <= value_w[18] ^ (operand == 1);
                s2_negative_r <= s1_negative_r;
                s2_aligned_r <= shifted_w;
                // One carry chain combines magnitude rounding and optional negate.
                s3_signed_r <= ({1'b0, s2_aligned_r[21:1]} ^ {22{s2_negative_r}})
                    + {21'b0, s2_aligned_r[0] ^ s2_negative_r};
            end
            assign shift1_w = s1_amount_r[1] ?
                (s1_amount_r[0] ? {3'b0, s1_guard_r[21:3]} : {2'b0, s1_guard_r[21:2]}) :
                (s1_amount_r[0] ? {1'b0, s1_guard_r[21:1]} : s1_guard_r);
            assign shift4_w = s1_amount_r[3] ?
                (s1_amount_r[2] ? {12'b0, shift1_w[21:12]} : {8'b0, shift1_w[21:8]}) :
                (s1_amount_r[2] ? {4'b0, shift1_w[21:4]} : shift1_w);
            assign shifted_w = |s1_amount_r[9:5] ? 22'b0 :
                s1_amount_r[4] ? {16'b0, shift4_w[21:16]} : shift4_w;
            assign signed_w[operand*22 +: 22] = s3_signed_r;
        end
    endgenerate
    reg [22:0] s4_difference_r;
    reg [22:0] s5_magnitude_r;
    reg s5_sign_r;
    always @(posedge clk_i) begin
        s4_difference_r <= {signed_w[21], signed_w[21:0]} +
            {signed_w[43], signed_w[43:22]};
        s5_magnitude_r <= s4_difference_r[22] ? -s4_difference_r : s4_difference_r;
        s5_sign_r <= s4_difference_r[22];
    end
    edrv32_gpu_perspective_normal #(
        .WIDTH(23)
    ) u_normal (
        .clk_i(clk_i),
        .en_i(1'b1),
        .magnitude_i(s5_magnitude_r),
        .sign_i(s5_sign_r),
        .exponent_i(exponent_r[4]),
        .normal_o(difference_o)
    );
    reg [7:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 8'b0;
        else valid_r <= {valid_r[6:0], valid_i};
    end
    assign valid_o = valid_r[7];
endmodule
