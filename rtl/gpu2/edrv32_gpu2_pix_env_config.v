// File: edrv32_gpu2_pix_env_config.v
// Spec: gpu-v2-spec 2.9.
// Description: Immutable pixel-state decode, separated from fragment operand selection.
// Clock domain: combinational; the paired path registers one copy per lane/channel.
module edrv32_gpu2_pix_env_config #(
    parameter CHANNEL = 0
) (
    input wire enable_i,
    input wire [2:0] base_format_i,
    input wire [2:0] mode_i,
    input wire [30:0] combine_i,
    output wire [11:0] selectors_o,
    output wire [2:0] invert_o,
    output wire [2:0] functions_o
);
    wire [30:0] unused_combine_w;
    assign unused_combine_w = combine_i;
    generate
        reg [2:0] function_w;
        reg [17:0] selectors_w;
        wire participates_w;
        wire [17:0] combine_selectors_w;
        genvar a;
        if (CHANNEL == 3) begin : g_alpha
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
                function_w = CHANNEL == 3 ? combine_i[5:3] : combine_i[2:0];
                selectors_w = combine_selectors_w;
            end else if (enable_i && participates_w) begin
                case (mode_i)
                    3'd0: function_w = 3'd1;
                    3'd1: if (CHANNEL != 3) begin
                        selectors_w[5:0] = 6'b000000;
                        if (base_format_i == 3'd4) begin
                            function_w = 3'd4;
                            selectors_w[11:6] = 6'b000011;
                            selectors_w[17:12] = 6'b010000;
                        end
                    end
                    3'd2: begin
                        if (CHANNEL == 3) function_w = 3'd1;
                        else begin
                            function_w = 3'd4;
                            selectors_w = {6'b000000, 6'b000011, 6'b000001};
                        end
                    end
                    3'd3: selectors_w[5:0] = 6'b000000;
                    3'd4: function_w = CHANNEL == 3 ? 3'd1 : 3'd2;
                    default: begin end
                endcase
            end
        end
        assign functions_o = function_w;
        for (a = 0; a < 3; a = a + 1) begin : g_masks
            wire [5:0] selector_w;
            assign selector_w = selectors_w[a*6 +: 6];
            assign invert_o[a] = selector_w[5];
            assign selectors_o[a*4 +: 4] =
                {selector_w[2], selector_w[4], selector_w[1:0]};
            wire unused_reserved_w;
            assign unused_reserved_w = selector_w[3];
        end
    endgenerate
endmodule
