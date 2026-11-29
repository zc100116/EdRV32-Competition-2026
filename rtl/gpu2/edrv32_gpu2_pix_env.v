// File: edrv32_gpu2_pix_env.v
// Spec: gpu-v2-spec 2.9; approved 32-APM P microstructure.
// Description: Four APMs, nine sampling edges, II1 texture environment lane.
//              INTERPOLATE uses a difference product; scale precedes the sole rounding.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_env (
    // Clock and control validity; payload registers are not reset.
    input wire clk_i,
    input wire rst_n_i,
    input wire valid_i,
    output wire valid_o,

    // Format-expanded colors and immutable texture environment state.
    input wire [31:0] previous_i,
    input wire [31:0] texture_i,
    input wire [31:0] primary_i,
    input wire [31:0] constant_i,
    input wire enable_i,
    input wire [2:0] base_format_i,
    input wire [2:0] mode_i,
    input wire [30:0] combine_i,
    output wire [31:0] color_o
);
    reg [8:0] valid_r;
    reg [1:0] dot_r [0:5];
    reg [3:0] scale_r [0:5];
    wire [3:0] scale_w;
    wire dot_w;
    wire [19:0] value_w [0:3];
    wire [7:0] result_w [0:3];
    genvar c;
    genvar d;
    function [7:0] source;
        input [1:0] selector_i;
        input [7:0] tex_i;
        input [7:0] constant_color_i;
        input [7:0] primary_byte_i;
        input [7:0] previous_byte_i;
        begin
            source = tex_i;
            case (selector_i)
                2'd0: source = tex_i;
                2'd1: source = constant_color_i;
                2'd2: source = primary_byte_i;
                2'd3: source = previous_byte_i;
                default: source = tex_i;
            endcase
        end
    endfunction
    assign dot_w = enable_i && mode_i == 3'd5 && combine_i[2:1] == 2'b11;
    assign scale_w = enable_i && mode_i == 3'd5 ?
        {combine_i[30:29], combine_i[28:27]} : 4'b0;
    assign valid_o = valid_r[8];
    assign color_o = {result_w[3], result_w[2], result_w[1], result_w[0]};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 9'b0;
        else valid_r <= {valid_r[7:0], valid_i};
    end
    always @(posedge clk_i) begin
        dot_r[0] <= {dot_w && combine_i[0], dot_w};
        scale_r[0] <= scale_w;
    end
    generate
        for (d = 1; d < 6; d = d + 1) begin : g_control
            always @(posedge clk_i) scale_r[d] <= scale_r[d-1];
            always @(posedge clk_i) dot_r[d] <= dot_r[d-1];
        end
        // Four native APMs; traditional modes normalize into the same expression engine.
        for (c = 0; c < 4; c = c + 1) begin : g_channel
            wire [7:0] combine_arg_w [0:2];
            wire [2:0] combine_function_w;
            wire participates_w;
            reg [7:0] a0_w;
            reg [7:0] a1_w;
            reg [7:0] a2_w;
            reg [2:0] function_w;
            reg signed [8:0] x_w;
            reg signed [8:0] y_w;
            reg signed [9:0] base_w;
            reg signed [9:0] base0_r;
            reg signed [9:0] base1_r;
            reg signed [9:0] base2_r;
            reg signed [18:0] base_product_r;
            reg signed [17:0] product_r;
            reg signed [19:0] value_r;
            reg [4:0] half_r;
            wire [47:0] unused_product_w;
            wire [47:0] unused_cascade_w;
            wire signed [22:0] value_extended_w;
            wire signed [22:0] selected_w;
            reg signed [22:0] numerator_r;
            reg signed [22:0] scaled_r;
            wire [22:0] unused_clipped_w;
            reg [16:0] rounded_r;
            wire [17:0] unused_quotient_w;
            reg [7:0] result_r;
            genvar a;

            if (c == 3) begin : g_alpha
                assign combine_function_w = combine_i[5:3];
                assign participates_w = base_format_i == 3'd0 ||
                    base_format_i == 3'd2 || base_format_i == 3'd4;
                for (a = 0; a < 3; a = a + 1) begin : g_argument
                    wire [7:0] source_w;
                    assign source_w = source(combine_i[12+a*2 +: 2], texture_i[31:24],
                        constant_i[31:24], primary_i[31:24], previous_i[31:24]);
                    assign combine_arg_w[a] = combine_i[24+a] ? ~source_w : source_w;
                end
                assign selected_w = dot_r[4][1] ?
                    ($signed({{3{value_w[0][19]}}, value_w[0]}) +
                        $signed({{3{value_w[1][19]}}, value_w[1]}) +
                        $signed({{3{value_w[2][19]}}, value_w[2]})) : value_extended_w;
            end else begin : g_rgb
                assign combine_function_w = combine_i[2:0];
                assign participates_w = base_format_i != 3'd0;
                for (a = 0; a < 3; a = a + 1) begin : g_argument
                    wire [7:0] source_w;
                    wire [7:0] alpha_w;
                    wire [7:0] operand_w;
                    assign source_w = source(combine_i[6+a*2 +: 2],
                        texture_i[c*8 +: 8], constant_i[c*8 +: 8],
                        primary_i[c*8 +: 8], previous_i[c*8 +: 8]);
                    assign alpha_w = source(combine_i[6+a*2 +: 2], texture_i[31:24],
                        constant_i[31:24], primary_i[31:24], previous_i[31:24]);
                    assign operand_w = combine_i[19+a*2] ? alpha_w : source_w;
                    assign combine_arg_w[a] = combine_i[18+a*2] ? ~operand_w : operand_w;
                end
                assign selected_w = dot_r[4][0] ?
                    ($signed({{3{value_w[0][19]}}, value_w[0]}) +
                        $signed({{3{value_w[1][19]}}, value_w[1]}) +
                        $signed({{3{value_w[2][19]}}, value_w[2]})) : value_extended_w;
            end
            always @(*) begin
                a0_w = previous_i[c*8 +: 8];
                a1_w = texture_i[c*8 +: 8];
                a2_w = 8'b0;
                function_w = 3'd0;
                if (enable_i && mode_i == 3'd5) begin
                    a0_w = combine_arg_w[0];
                    a1_w = combine_arg_w[1];
                    a2_w = combine_arg_w[2];
                    function_w = combine_function_w;
                end else if (enable_i && participates_w) begin
                    case (mode_i)
                        3'd0: function_w = 3'd1;
                        3'd1: begin
                            if (c != 3) begin
                                a0_w = texture_i[c*8 +: 8];
                                if (base_format_i == 3'd4) begin
                                    function_w = 3'd4;
                                    a1_w = previous_i[c*8 +: 8];
                                    a2_w = texture_i[31:24];
                                end
                            end
                        end
                        3'd2: begin
                            if (c == 3) function_w = 3'd1;
                            else begin
                                function_w = 3'd4;
                                a0_w = constant_i[c*8 +: 8];
                                a1_w = previous_i[c*8 +: 8];
                                a2_w = texture_i[c*8 +: 8];
                            end
                        end
                        3'd3: a0_w = texture_i[c*8 +: 8];
                        3'd4: function_w = c == 3 ? 3'd1 : 3'd2;
                        default: function_w = 3'd0;
                    endcase
                end
            end
            // One signed ten-bit base adder, followed by one shared constant-255 path.
            always @(*) begin
                x_w = 9'sd0;
                y_w = 9'sd0;
                base_w = 10'sd0;
                case (function_w)
                    3'd0: base_w = $signed({2'b0, a0_w});
                    3'd1: begin
                        x_w = $signed({1'b0, a0_w});
                        y_w = $signed({1'b0, a1_w});
                    end
                    3'd2: base_w = $signed({2'b0, a0_w}) + $signed({2'b0, a1_w});
                    3'd3: base_w = $signed({2'b0, a0_w}) +
                        $signed({2'b0, a1_w}) - 10'sd128;
                    3'd4: begin
                        x_w = $signed({1'b0, a0_w}) - $signed({1'b0, a1_w});
                        y_w = $signed({1'b0, a2_w});
                        base_w = $signed({2'b0, a1_w});
                    end
                    3'd5: base_w = $signed({2'b0, a0_w}) - $signed({2'b0, a1_w});
                    default: begin
                        x_w = ($signed({1'b0, a0_w}) <<< 1) - 9'sd255;
                        y_w = ($signed({1'b0, a1_w}) <<< 1) - 9'sd255;
                    end
                endcase
            end
            edrv32_apm_gpu2_setup_head u_product (
                .clk_i(clk_i),
                .enable_i(1'b1),
                .x_i({{16{x_w[8]}}, x_w}),
                .y_i({{9{y_w[8]}}, y_w}),
                .unused_cpi_i(48'b0),
                .cpo_o(unused_cascade_w),
                .p_o(unused_product_w)
            );
            assign value_w[c] = value_r;
            assign value_extended_w = {{3{value_r[19]}}, value_r};
            assign unused_clipped_w = scaled_r[22] ? 23'b0 :
                scaled_r >= 23'sd130050 ? 23'd130050 : scaled_r;
            assign unused_quotient_w = {1'b0, rounded_r} + 18'd1 +
                {9'b0, rounded_r[16:8]};
            assign result_w[c] = result_r;
            always @(posedge clk_i) begin
                base0_r <= base_w;
                base1_r <= base0_r;
                base2_r <= base1_r;
                half_r <= {half_r[3:0], function_w == 3'd3};
                base_product_r <= ($signed({{9{base2_r[9]}}, base2_r}) <<< 8) -
                    $signed({{9{base2_r[9]}}, base2_r});
                product_r <= unused_product_w[17:0];
                value_r <= $signed({base_product_r[18], base_product_r}) +
                    $signed({{2{product_r[17]}}, product_r});
                numerator_r <= (selected_w <<< 1) + (half_r[4] && !(c == 3 && dot_r[4][1]) ?
                    23'sd255 : 23'sd0);
                scaled_r <= numerator_r <<<
                    (c == 3 && !dot_r[5][1] ? scale_r[5][3:2] : scale_r[5][1:0]);
                rounded_r <= (unused_clipped_w[16:0] + 17'd255) >> 1;
                result_r <= unused_quotient_w[15:8];
            end
        end
    endgenerate
endmodule
