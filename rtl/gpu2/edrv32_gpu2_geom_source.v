// File: edrv32_gpu2_geom_source.v
// Spec: gpu-v2-spec 2.4, source swizzle/absolute/negate.
// Description: Four explicit 4:1 word selectors and sign-bit modifiers.
// Clock domain: clk_gpu (combinational operand stage).
module edrv32_gpu2_geom_source (
    input wire [127:0] data_i,
    input wire [7:0] swizzle_i,
    input wire absolute_i,
    input wire negate_i,
    output wire [127:0] data_o
);
    genvar lane;
    generate
        for (lane = 0; lane < 4; lane = lane + 1) begin : g_lane
            reg [31:0] selected_w;
            always @(*) begin
                selected_w = data_i[31:0];
                case (swizzle_i[lane*2 +: 2])
                    2'd0: selected_w = data_i[31:0];
                    2'd1: selected_w = data_i[63:32];
                    2'd2: selected_w = data_i[95:64];
                    2'd3: selected_w = data_i[127:96];
                    default: selected_w = data_i[31:0];
                endcase
            end
            assign data_o[lane*32 +: 32] = {
                (selected_w[31] && !absolute_i) ^ negate_i, selected_w[30:0]};
        end
    endgenerate
endmodule
