// File: edrv32_gpu2_pix_env_math.v
// Spec: gpu-v2-spec 2.9; approved 32-APM P microstructure.
// Description: Four APMs, ten sampling edges, II1 normalized environment arithmetic.
//              INTERPOLATE uses a difference product; scale precedes the sole rounding.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_env_math (
    input wire clk_i,
    input wire rst_n_i,
    input wire flush_i,
    input wire valid_i,
    output wire valid_o,
    input wire [95:0] arguments_i,
    input wire [11:0] functions_i,
    input wire dot_i,
    input wire [3:0] scale_i,
    output wire [31:0] color_o
);
    reg [9:0] valid_r;
    reg [11:0] dot_r;
    reg dot_alpha_r;
    reg [27:0] scale_r;
    wire [3:0] scale_w;
    wire dot_w;
    wire [19:0] value_w [0:3];
    wire [7:0] result_w [0:3];
    genvar c;
    assign dot_w = dot_i;
    assign scale_w = scale_i;
    assign valid_o = valid_r[9];
    assign color_o = {result_w[3], result_w[2], result_w[1], result_w[0]};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) valid_r <= 10'b0;
        else if (flush_i) valid_r <= 10'b0;
        else valid_r <= {valid_r[8:0], valid_i};
    end
    always @(posedge clk_i) begin
        // Fixed packed shifts have one writer and one whole-vector write point.
        dot_r <= {dot_r[9:0], dot_w && functions_i[0], dot_w};
        dot_alpha_r <= dot_r[11];
        scale_r <= {scale_r[23:0], scale_w};
    end
    generate
        // Four native APMs; traditional modes normalize into the same expression engine.
        for (c = 0; c < 4; c = c + 1) begin : g_channel
            wire [7:0] a0_w;
            wire [7:0] a1_w;
            wire [7:0] a2_w;
            wire [2:0] function_w;
            reg signed [8:0] x_w;
            reg signed [8:0] y_w;
            reg signed [9:0] base_w;
            reg signed [9:0] base0_r;
            reg signed [9:0] base1_r;
            reg signed [9:0] base2_r;
            reg signed [18:0] base_product_r;
            reg signed [17:0] product_r;
            reg signed [19:0] value_r;
            reg [5:0] half_r;
            reg signed [8:0] x_input_r;
            reg signed [8:0] y_input_r;
            reg signed [9:0] base_input_r;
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

            assign a0_w = arguments_i[c*24 +: 8];
            assign a1_w = arguments_i[c*24+8 +: 8];
            assign a2_w = arguments_i[c*24+16 +: 8];
            assign function_w = functions_i[c*3 +: 3];
            if (c == 3) begin : g_alpha
                assign selected_w = dot_r[11] ?
                    ($signed({{3{value_w[0][19]}}, value_w[0]}) +
                        $signed({{3{value_w[1][19]}}, value_w[1]}) +
                        $signed({{3{value_w[2][19]}}, value_w[2]})) : value_extended_w;
            end else begin : g_rgb
                assign selected_w = dot_r[10] ?
                    ($signed({{3{value_w[0][19]}}, value_w[0]}) +
                        $signed({{3{value_w[1][19]}}, value_w[1]}) +
                        $signed({{3{value_w[2][19]}}, value_w[2]})) : value_extended_w;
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
                    3'd3: base_w = $signed({2'b0, a0_w}) + $signed({2'b0, a1_w});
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
                .x_i({{16{x_input_r[8]}}, x_input_r}),
                .y_i({{9{y_input_r[8]}}, y_input_r}),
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
                x_input_r <= x_w;
                y_input_r <= y_w;
                base_input_r <= base_w;
                // Retiming the ADD_SIGNED bias into this existing alignment FF
                // removes a second subtract from pick->base_input_r. half_r[0]
                // identifies exactly the sample held in base_input_r; no extra edge.
                base0_r <= base_input_r - (half_r[0] ? 10'sd128 : 10'sd0);
                base1_r <= base0_r;
                base2_r <= base1_r;
                half_r <= {half_r[4:0], function_w == 3'd3};
                base_product_r <= ($signed({{9{base2_r[9]}}, base2_r}) <<< 8) -
                    $signed({{9{base2_r[9]}}, base2_r});
                product_r <= unused_product_w[17:0];
                value_r <= $signed({base_product_r[18], base_product_r}) +
                    $signed({{2{product_r[17]}}, product_r});
                numerator_r <= (selected_w <<< 1) + (half_r[5] && !(c == 3 && dot_r[11]) ?
                    23'sd255 : 23'sd0);
                scaled_r <= numerator_r <<<
                    (c == 3 && !dot_alpha_r ? scale_r[27:26] : scale_r[25:24]);
                rounded_r <= (unused_clipped_w[16:0] + 17'd255) >> 1;
                result_r <= unused_quotient_w[15:8];
            end
        end
    endgenerate
endmodule
