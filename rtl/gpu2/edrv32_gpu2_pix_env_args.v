// File: edrv32_gpu2_pix_env_args.v
// Spec: gpu-v2-spec 2.9; immutable environment state.
// Description: Normalize legacy modes and COMBINE to three byte arguments per channel.
//              Eight masked sources form a two-LUT data path before the capture boundary.
// Clock domain: combinational.
module edrv32_gpu2_pix_env_args (
    input wire [31:0] previous_i,
    input wire [31:0] texture_i,
    input wire [31:0] primary_i,
    input wire [31:0] constant_i,
    input wire enable_i,
    input wire [2:0] base_format_i,
    input wire [2:0] mode_i,
    input wire [30:0] combine_i,
    output wire [95:0] arguments_o,
    output wire [31:0] functions_o,
    output wire dot_o,
    output wire [3:0] scale_o
);
    genvar c;
    assign dot_o = enable_i && mode_i == 3'd5 && combine_i[2:1] == 2'b11;
    assign scale_o = enable_i && mode_i == 3'd5 ?
        {combine_i[30:29], combine_i[28:27]} : 4'b0;
    generate
        for (c = 0; c < 4; c = c + 1) begin : g_channel
            reg [2:0] function_w;
            reg [17:0] selectors_w;
            wire participates_w;
            wire [17:0] combine_selectors_w;
            genvar a;
            if (c == 3) begin : g_alpha
                assign participates_w = base_format_i == 3'd0 ||
                    base_format_i == 3'd2 || base_format_i == 3'd4;
                for (a = 0; a < 3; a = a + 1) begin : g_combine
                    assign combine_selectors_w[a*6 +: 6] =
                        {combine_i[24+a], 1'b0, 1'b0, 1'b0, combine_i[12+a*2 +: 2]};
                end
            end else begin : g_rgb
                assign participates_w = base_format_i != 3'd0;
                for (a = 0; a < 3; a = a + 1) begin : g_combine
                    assign combine_selectors_w[a*6 +: 6] =
                        {combine_i[18+a*2], combine_i[19+a*2],
                        2'b0, combine_i[6+a*2 +: 2]};
                end
            end
            // Descriptor: invert, alpha, reserved, zero, two-bit source.
            always @(*) begin
                function_w = 3'd0;
                selectors_w = {6'b000100, 6'b000000, 6'b000011};
                if (enable_i && mode_i == 3'd5) begin
                    function_w = c == 3 ? combine_i[5:3] : combine_i[2:0];
                    selectors_w = combine_selectors_w;
                end else if (enable_i && participates_w) begin
                    case (mode_i)
                        3'd0: function_w = 3'd1;
                        3'd1: if (c != 3) begin
                            selectors_w[5:0] = 6'b000000;
                            if (base_format_i == 3'd4) begin
                                function_w = 3'd4;
                                selectors_w[11:6] = 6'b000011;
                                selectors_w[17:12] = 6'b010000;
                            end
                        end
                        3'd2: begin
                            if (c == 3) function_w = 3'd1;
                            else begin
                                function_w = 3'd4;
                                selectors_w = {6'b000000, 6'b000011, 6'b000001};
                            end
                        end
                        3'd3: selectors_w[5:0] = 6'b000000;
                        3'd4: function_w = c == 3 ? 3'd1 : 3'd2;
                        default: begin end
                    endcase
                end
            end
            assign functions_o[c*8] = function_w == 3'd0;
            assign functions_o[c*8+1] = function_w == 3'd1;
            assign functions_o[c*8+2] = function_w == 3'd2;
            assign functions_o[c*8+3] = function_w == 3'd3;
            assign functions_o[c*8+4] = function_w == 3'd4;
            assign functions_o[c*8+5] = function_w == 3'd5;
            assign functions_o[c*8+6] = function_w[2:1] == 2'b11;
            assign functions_o[c*8+7] = function_w == 3'd7;
            for (a = 0; a < 3; a = a + 1) begin : g_argument
                wire [5:0] selector_w;
                wire unused_reserved_w;
                wire [7:0] sources_w;
                wire [7:0] value_w;
                (* keep = "true" *) wire [7:0] group0_w;
                (* keep = "true" *) wire [7:0] group1_w;
                (* keep = "true" *) wire [7:0] group2_w;
                assign selector_w = selectors_w[a*6 +: 6];
                assign unused_reserved_w = selector_w[3];
                assign sources_w[0] = !selector_w[2] && !selector_w[4] &&
                    selector_w[1:0] == 2'd0;
                assign sources_w[1] = !selector_w[2] && !selector_w[4] &&
                    selector_w[1:0] == 2'd1;
                assign sources_w[2] = !selector_w[2] && !selector_w[4] &&
                    selector_w[1:0] == 2'd2;
                assign sources_w[3] = !selector_w[2] && !selector_w[4] &&
                    selector_w[1:0] == 2'd3;
                assign sources_w[4] = !selector_w[2] && selector_w[4] &&
                    selector_w[1:0] == 2'd0;
                assign sources_w[5] = !selector_w[2] && selector_w[4] &&
                    selector_w[1:0] == 2'd1;
                assign sources_w[6] = !selector_w[2] && selector_w[4] &&
                    selector_w[1:0] == 2'd2;
                assign sources_w[7] = !selector_w[2] && selector_w[4] &&
                    selector_w[1:0] == 2'd3;
                assign group0_w = ({8{sources_w[0]}} & texture_i[c*8 +: 8]) |
                    ({8{sources_w[1]}} & constant_i[c*8 +: 8]) |
                    ({8{sources_w[2]}} & primary_i[c*8 +: 8]);
                assign group1_w =
                    ({8{sources_w[3]}} & previous_i[c*8 +: 8]) |
                    ({8{sources_w[4]}} & texture_i[31:24]) |
                    ({8{sources_w[5]}} & constant_i[31:24]);
                assign group2_w =
                    ({8{sources_w[6]}} & primary_i[31:24]) |
                    ({8{sources_w[7]}} & previous_i[31:24]);
                assign value_w = group0_w | group1_w | group2_w;
                assign arguments_o[c*24+a*8 +: 8] = value_w ^ {8{selector_w[5]}};
            end
        end
    endgenerate
endmodule
