// File: edrv32_gpu2_tile_depth.v
// Spec: gpu-v2-spec 2.6.10 and 2.9 PolygonOffset, exact depth-code rounding.
// Description: The primitive's exact biased-offset packet precedes one signed floor/clamp.
//              Six-edge II1 pipeline; split 113-bit addition keeps carry paths bounded.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_depth (
    input wire clk_i,
    input wire rst_n_i,
    input wire valid_i,
    input wire [61:0] mantissa_i,
    input wire [9:0] exponent_i,
    input wire depth24_i,
    // Packet/e/depth format stay fixed until this primitive's fragments have drained.
    input wire [2:0] packet_mode_i,
    input wire [111:0] packet_a_i,
    input wire [23:0] packet_b_i,
    output wire valid_o,
    output wire [23:0] code_o,
    input wire gpu_stop_i
);
    wire [85:0] scaled_w;
    wire [85:0] product_w;
    wire [23:0] maximum_w;
    assign scaled_w = depth24_i ? {mantissa_i,24'b0} :
        {{8{mantissa_i[61]}},mantissa_i,16'b0};
    assign product_w = scaled_w - {{24{mantissa_i[61]}},mantissa_i};
    assign maximum_w = depth24_i ? 24'hffffff : 24'h00ffff;
    reg [5:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 6'b0;
        else if (gpu_stop_i) valid_r <= 6'b0;
        else valid_r <= {valid_r[4:0],valid_i};
    end
    reg [85:0] s1_product_r;
    reg [111:0] s2_scaled_r;
    wire [111:0] sign_extended_w;
    assign sign_extended_w = {{26{s1_product_r[85]}},s1_product_r};
    always @(posedge clk_i) begin
        s1_product_r <= product_w;
        s2_scaled_r <= packet_mode_i == 3'd1 ?
            sign_extended_w << exponent_i[4:0] : sign_extended_w;
    end
    wire [64:0] low_sum_w;
    assign low_sum_w = {1'b0,s2_scaled_r[63:0]} + {1'b0,packet_a_i[63:0]};
    reg [63:0] s3_low_r;
    reg s3_carry_r;
    reg [47:0] s3_high_r;
    always @(posedge clk_i) begin
        s3_low_r <= low_sum_w[63:0];
        s3_carry_r <= low_sum_w[64];
        s3_high_r <= s2_scaled_r[111:64];
    end
    wire [48:0] high_sum_w;
    assign high_sum_w = {s3_high_r[47],s3_high_r} +
        {packet_a_i[111],packet_a_i[111:64]} + {48'b0,s3_carry_r};
    reg [112:0] s4_sum_r;
    reg [112:0] s5_shifted_r;
    wire [9:0] right_amount_w;
    wire signed [112:0] signed_sum_w;
    wire signed [112:0] shifted_w;
    assign right_amount_w = -exponent_i;
    assign signed_sum_w = s4_sum_r;
    assign shifted_w = signed_sum_w >>> right_amount_w[6:0];
    always @(posedge clk_i) begin
        s4_sum_r <= {high_sum_w,s3_low_r};
        s5_shifted_r <= packet_mode_i == 3'd0 ?
            shifted_w : s4_sum_r;
    end
    reg [23:0] code_r;
    always @(posedge clk_i) begin
        case (packet_mode_i)
            3'd0,3'd1: begin
                if (s5_shifted_r[112]) code_r <= 24'b0;
                else if (s5_shifted_r > {89'b0,maximum_w}) code_r <= maximum_w;
                else code_r <= s5_shifted_r[23:0];
            end
            3'd2: begin
                if (s5_shifted_r[112]) code_r <= 24'b0;
                else if (s5_shifted_r == 113'b0) code_r <= packet_b_i;
                else code_r <= maximum_w;
            end
            3'd3: code_r <= packet_b_i + {23'b0,!s5_shifted_r[112]};
            3'd4: code_r <= packet_b_i;
            default: code_r <= 24'b0;
        endcase
    end
    assign valid_o = valid_r[5];
    assign code_o = code_r;
    wire unused_w;
    assign unused_w = ^right_amount_w[9:7];
endmodule
