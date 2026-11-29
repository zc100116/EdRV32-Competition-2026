// File: edrv32_gpu2_geom_q4.v
// Spec: gpu-v2-spec 2.5, final projection RNE to signed integer Q4 container.
// Description: Three-edge finite FP32 to integer conversion with guard/sticky rounding.
// Clock domain: clk_gpu. Clipped viewport coordinates fit signed32 by the input contract.
module edrv32_gpu2_geom_q4 (
    input wire clk_i,
    input wire rst_n_i,
    input wire req_valid_i,
    input wire [31:0] req_data_i,
    output reg resp_valid_o,
    output reg signed [31:0] resp_data_o
);
    reg s1_sign_r;
    reg [7:0] s1_exp_r;
    reg [23:0] s1_mantissa_r;
    reg s1_valid_r;
    reg s2_valid_r;
    reg s2_sign_r;
    reg [31:0] s2_integer_r;
    reg s2_increment_r;
    wire [55:0] shifted_w;
    wire [7:0] shift_w;
    wire [31:0] rounded_w;
    assign shift_w = 8'd150 - s1_exp_r;
    assign shifted_w = {s1_mantissa_r, 32'b0} >> shift_w;
    assign rounded_w = s2_integer_r + {31'b0, s2_increment_r};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            s1_valid_r <= 1'b0;
            s2_valid_r <= 1'b0;
            resp_valid_o <= 1'b0;
        end else begin
            s1_valid_r <= req_valid_i;
            s2_valid_r <= s1_valid_r;
            resp_valid_o <= s2_valid_r;
        end
    end
    always @(posedge clk_i) begin
        s1_sign_r <= req_data_i[31];
        s1_exp_r <= req_data_i[30:23];
        s1_mantissa_r <= {|req_data_i[30:23], req_data_i[22:0]};
        s2_sign_r <= s1_sign_r;
        s2_integer_r <= s1_exp_r >= 8'd150
            ? {8'b0, s1_mantissa_r} << (s1_exp_r - 8'd150)
            : {8'b0, shifted_w[55:32]};
        s2_increment_r <= s1_exp_r < 8'd150 && shifted_w[31]
            && (shifted_w[32] || (|shifted_w[30:0]));
        resp_data_o <= s2_sign_r ? -$signed(rounded_w) : $signed(rounded_w);
    end
endmodule
