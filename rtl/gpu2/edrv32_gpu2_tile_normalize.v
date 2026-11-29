// File: edrv32_gpu2_tile_normalize.v
// Spec: gpu-v2-spec 2.6.9, N18 applied directly to signed60 T/e.
// Description: Absolute-value boundary followed by the existing exact P18 normalizer.
//              Four clocks, II1; zero is canonical and halfway rounds away from zero.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_normalize (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Plane evaluation T/e, without an intervening FP32 conversion.
    input wire valid_i,
    input wire [59:0] mantissa_i,
    input wire [9:0] exponent_i,

    // e[28:19], sign[18], magnitude[17:0]; zero is 29'b0.
    output wire valid_o,
    output wire [28:0] normal_o
);
    reg [3:0] valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 4'b0;
        else valid_r <= {valid_r[2:0], valid_i};
    end
    reg [59:0] magnitude_r;
    reg sign_r;
    reg [9:0] exponent_r;
    always @(posedge clk_i) begin
        magnitude_r <= mantissa_i[59] ? -mantissa_i : mantissa_i;
        sign_r <= mantissa_i[59];
        exponent_r <= exponent_i;
    end
    edrv32_gpu_perspective_normal #(
        .WIDTH(60)
    ) u_normal (
        .clk_i(clk_i),
        .en_i(1'b1),
        .magnitude_i(magnitude_r),
        .sign_i(sign_r),
        .exponent_i(exponent_r),
        .normal_o(normal_o)
    );
    assign valid_o = valid_r[3];
endmodule
