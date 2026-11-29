// File: edrv32_gpu2_pix_env_pick.v
// Spec: gpu-v2-spec 2.9.
// Description: Three byte arguments selected only by predecoded state masks.
// Clock domain: combinational.
module edrv32_gpu2_pix_env_pick (
    input wire [15:0] previous_i,
    input wire [15:0] texture_i,
    input wire [15:0] primary_i,
    input wire [15:0] constant_i,
    input wire [11:0] selectors_i,
    input wire [2:0] invert_i,
    output wire [23:0] arguments_o
);
    genvar a;
    generate
        for (a = 0; a < 3; a = a + 1) begin : g_argument
            wire [3:0] selector_w;
            reg [7:0] value_w;
            assign selector_w = selectors_i[a*4 +: 4];
            // Two 4:1 source groups and a final 2:1/invert/zero choice fit two LUT6 levels.
            always @(*) begin
                value_w = 8'b0;
                case (selector_w[2:0])
                    3'd0: value_w = texture_i[7:0];
                    3'd1: value_w = constant_i[7:0];
                    3'd2: value_w = primary_i[7:0];
                    3'd3: value_w = previous_i[7:0];
                    3'd4: value_w = texture_i[15:8];
                    3'd5: value_w = constant_i[15:8];
                    3'd6: value_w = primary_i[15:8];
                    3'd7: value_w = previous_i[15:8];
                    default: value_w = 8'b0;
                endcase
            end
            assign arguments_o[a*8 +: 8] =
                (value_w & {8{!selector_w[3]}}) ^ {8{invert_i[a]}};
        end
    endgenerate
endmodule
