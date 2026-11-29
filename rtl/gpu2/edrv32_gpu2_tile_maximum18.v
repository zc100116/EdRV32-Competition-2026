// File: edrv32_gpu2_tile_maximum18.v
// Spec: gpu-v2-spec 2.6.9, maximum absolute normalized derivative.
// Description: Compare canonical P18 magnitudes by exponent then significand.
//              Zero has magnitude zero independently of the encoded exponent.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_maximum18 (
    // Clock; data advances every edge.
    input wire clk_i,

    // Normalized derivatives; their signs do not participate.
    input wire [28:0] a_i,
    input wire [28:0] b_i,

    // Positive P18 maximum, one edge.
    output wire [28:0] maximum_o
);
    wire choose_a_w;
    assign choose_a_w = b_i[17:0] == 18'b0 || (a_i[17:0] != 18'b0 &&
        ($signed(a_i[28:19]) > $signed(b_i[28:19]) ||
        (a_i[28:19] == b_i[28:19] && a_i[17:0] >= b_i[17:0])));
    reg [28:0] maximum_r;
    always @(posedge clk_i) begin
        maximum_r <= choose_a_w ? {a_i[28:19], 1'b0, a_i[17:0]} :
            {b_i[28:19], 1'b0, b_i[17:0]};
    end
    assign maximum_o = maximum_r;
    wire unused_w;
    assign unused_w = ^{a_i[18], b_i[18]};
endmodule
