// File: edrv32_gpu2_tile_pack48.v
// Spec: gpu-v2-spec 2.6.3 and 2.6.5, common-exponent nearest-away quantization.
// Description: One signed48 BF coefficient to the controller's chosen common exponent.
//              Three boundaries then scratch writes edge four; left shifts remain exact.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_pack48 (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // The common exponent comes from the three nonzero source keys, or ingress values.
    input wire valid_i,
    input wire [47:0] mantissa_i,
    input wire [9:0] exponent_i,
    input wire [9:0] common_exponent_i,

    // Half-away signed48 coefficient and the supplied common exponent.
    output wire write_valid_o,
    output wire [47:0] write_mantissa_o,
    output wire [9:0] write_exponent_o
);
    wire [10:0] difference_w;
    assign difference_w = {common_exponent_i[9], common_exponent_i} -
        {exponent_i[9], exponent_i};
    reg [47:0] s1_magnitude_r;
    reg [10:0] s1_amount_r;
    reg s1_left_r;
    reg s1_sign_r;
    reg [9:0] s1_exponent_r;
    always @(posedge clk_i) begin
        s1_magnitude_r <= mantissa_i[47] ? -mantissa_i : mantissa_i;
        s1_amount_r <= difference_w[10] ? -difference_w : difference_w;
        s1_left_r <= difference_w[10];
        s1_sign_r <= mantissa_i[47];
        s1_exponent_r <= common_exponent_i;
    end
    wire [48:0] guard_w;
    wire [48:0] reversed_w;
    wire [48:0] shift_input_w;
    assign guard_w = {s1_magnitude_r, 1'b0};
    genvar bit_index;
    generate
        for (bit_index = 0; bit_index < 49; bit_index = bit_index+1) begin : g_reverse
            assign reversed_w[bit_index] = guard_w[48-bit_index];
        end
    endgenerate
    assign shift_input_w = s1_left_r ? reversed_w : guard_w;
    reg [48:0] s2_shifted_r;
    reg [8:0] s2_amount_r;
    reg s2_left_r;
    reg s2_sign_r;
    reg [9:0] s2_exponent_r;
    always @(posedge clk_i) begin
        s2_shifted_r <= shift_input_w >> s1_amount_r[1:0];
        s2_amount_r <= s1_amount_r[10:2];
        s2_left_r <= s1_left_r;
        s2_sign_r <= s1_sign_r;
        s2_exponent_r <= s1_exponent_r;
    end
    wire [48:0] shifted_w;
    wire [48:0] reverse_result_w;
    assign shifted_w = s2_shifted_r >> {s2_amount_r, 2'b0};
    generate
        for (bit_index = 0; bit_index < 49; bit_index = bit_index+1) begin : g_result
            assign reverse_result_w[bit_index] = shifted_w[48-bit_index];
        end
    endgenerate
    reg [48:0] s3_aligned_r;
    reg s3_sign_r;
    reg [9:0] s3_exponent_r;
    always @(posedge clk_i) begin
        s3_aligned_r <= s2_left_r ? reverse_result_w : shifted_w;
        s3_sign_r <= s2_sign_r;
        s3_exponent_r <= s2_exponent_r;
    end
    // Common-exponent selection bounds every field to 47 magnitude bits.
    // Magnitude rounding and optional two's-complement conversion share one carry chain.
    assign write_mantissa_o = (s3_aligned_r[48:1] ^ {48{s3_sign_r}}) +
        {47'b0, s3_aligned_r[0] ^ s3_sign_r};
    assign write_exponent_o = s3_exponent_r;
    reg [2:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 3'b0;
        else valid_r <= {valid_r[1:0], valid_i};
    end
    assign write_valid_o = valid_r[2];
endmodule
