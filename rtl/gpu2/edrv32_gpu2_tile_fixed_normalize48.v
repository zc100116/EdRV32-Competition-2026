// File: edrv32_gpu2_tile_fixed_normalize48.v
// Spec: gpu-v2-spec 2.6; G2-08 B1 fixed setup pipeline.
// Description: Final registered boundary for an exact setup arithmetic core.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fixed_normalize48 (
    input wire clk_i,
    input wire rst_n_i,
    input wire passthrough_i,
    input wire [81:0] mantissa_i,
    input wire [9:0] exponent_i,
    output wire [47:0] mantissa_o,
    output wire [9:0] exponent_o,
    output wire [9:0] key_o
);
    wire [47:0] mantissa_w;
    reg [47:0] mantissa_r;
    wire [9:0] exponent_w;
    reg [9:0] exponent_r;
    wire [9:0] key_w;
    reg [9:0] key_r;
    wire unused_valid_w;
    edrv32_gpu2_tile_normalize48 u_core (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .valid_i(1'b1),
                .passthrough_i(passthrough_i),
                .mantissa_i(mantissa_i),
                .exponent_i(exponent_i),
                .write_mantissa_o(mantissa_w),
                .write_exponent_o(exponent_w),
                .write_key_o(key_w),
                .write_valid_o(unused_valid_w)
    );
    always @(posedge clk_i) begin
        mantissa_r <= mantissa_w;
        exponent_r <= exponent_w;
        key_r <= key_w;
    end
    assign mantissa_o = mantissa_r;
    assign exponent_o = exponent_r;
    assign key_o = key_r;
endmodule
