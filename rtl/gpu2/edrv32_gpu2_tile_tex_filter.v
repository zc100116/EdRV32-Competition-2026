// File: edrv32_gpu2_tile_tex_filter.v
// Spec: gpu-v2-spec 2.8 (bilinear R(sum c*w/65536), trilinear R((a(256-f)+bf)/256)).
// Description: Free-running texture filter. Bilinear uses the exact lerp form
//              r = 256*t0 + fx*(t1-t0) per row, S = 256*r0 + fy*(r1-r0), (S+32768)>>16,
//              which equals the weighted sum bit for bit. Nearest passes use zero fractions.
//              The mip mix 256*a + f*(b-a) + 128 >> 8 follows; held results pair trilinear
//              levels and split rectangle lanes. 16 APMs (x 8, y 4, mix 4).
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_tex_filter (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    // Stop: drop all work in flight (unit interfaces 4.4).
    input wire flush_i,

    // Decoded taps (RGBA8, R in [7:0]) and pass fields from the data stage.
    input wire taps_valid_i,
    input wire [127:0] taps_i,
    input wire [7:0] fx_i,
    input wire [7:0] fy_i,
    // {lane_role[1:0], mix_fraction[7:0], mix_role[1:0], unit}.
    input wire [12:0] info_i,

    // Results: lane mask, unit and colors (lane 0 in [31:0]).
    output wire result_valid_o,
    output wire [1:0] result_lanes_o,
    output wire result_unit_o,
    output wire [63:0] result_color_o,

    // Work held in this stage (stop drain).
    output wire busy_o
);
    // ------------------------------------------------------------------
    // X lerps: two rows x four channels.
    // ------------------------------------------------------------------
    wire [8*36-1:0] x_product_w;
    genvar g;
    generate
        for (g = 0; g < 8; g = g + 1) begin : g_x
            // g[2] = row, g[1:0] = channel.
            wire [7:0] a_w;
            wire [7:0] b_w;
            wire [8:0] diff_w;
            assign a_w = taps_i[(g/4)*64 + (g%4)*8 +: 8];
            assign b_w = taps_i[(g/4)*64 + 32 + (g%4)*8 +: 8];
            assign diff_w = {1'b0, b_w} - {1'b0, a_w};
            edrv32_apm_gpu2_geom_s18xs18 u_x (
                .clk_i(clk_i),
                .enable_i(1'b1),
                .a_i({{9{diff_w[8]}}, diff_w}),
                .b_i({10'b0, fx_i}),
                .product_o(x_product_w[g*36 +: 36])
            );
        end
    endgenerate

    // Two-edge delay of the row bases and side fields beside the APMs.
    reg [1:0] f_valid_r;
    reg [63:0] f1_base_r;
    reg [63:0] f2_base_r;
    reg [31:0] f1_lane1_r;
    reg [31:0] f2_lane1_r;
    reg [7:0] f1_fy_r;
    reg [7:0] f2_fy_r;
    reg [12:0] f1_info_r;
    reg [12:0] f2_info_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            f_valid_r <= 2'b0;
        end else begin
            f_valid_r <= flush_i ? 2'b0 : {f_valid_r[0], taps_valid_i};
        end
    end
    always @(posedge clk_i) begin
        f1_base_r <= {taps_i[95:64], taps_i[31:0]};
        f2_base_r <= f1_base_r;
        f1_lane1_r <= taps_i[63:32];
        f2_lane1_r <= f1_lane1_r;
        f1_fy_r <= fy_i;
        f2_fy_r <= f1_fy_r;
        f1_info_r <= info_i;
        f2_info_r <= f1_info_r;
    end

    // F3: rows r = 256*a + product (0..65280).
    reg f3_valid_r;
    reg [8*17-1:0] f3_row_r;
    reg [31:0] f3_lane1_r;
    reg [7:0] f3_fy_r;
    reg [12:0] f3_info_r;
    integer r;
    reg [8*17-1:0] row_w;
    always @(*) begin
        for (r = 0; r < 8; r = r + 1) begin
            row_w[r*17 +: 17] = {1'b0, f2_base_r[r*8 +: 8], 8'b0} + x_product_w[r*36 +: 17];
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            f3_valid_r <= 1'b0;
        end else begin
            f3_valid_r <= f_valid_r[1] && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        f3_row_r <= row_w;
        f3_lane1_r <= f2_lane1_r;
        f3_fy_r <= f2_fy_r;
        f3_info_r <= f2_info_r;
    end

    // ------------------------------------------------------------------
    // Y lerps.
    // ------------------------------------------------------------------
    wire [4*36-1:0] y_product_w;
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_y
            wire [17:0] diff_w;
            assign diff_w = {1'b0, f3_row_r[(4+g)*17 +: 17]} - {1'b0, f3_row_r[g*17 +: 17]};
            edrv32_apm_gpu2_geom_s18xs18 u_y (
                .clk_i(clk_i),
                .enable_i(1'b1),
                .a_i(diff_w),
                .b_i({10'b0, f3_fy_r}),
                .product_o(y_product_w[g*36 +: 36])
            );
        end
    endgenerate

    reg [1:0] g_valid_r;
    reg [67:0] g1_row_r;
    reg [67:0] g2_row_r;
    reg [31:0] g1_lane1_r;
    reg [31:0] g2_lane1_r;
    reg [12:0] g1_info_r;
    reg [12:0] g2_info_r;
    integer c;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            g_valid_r <= 2'b0;
        end else begin
            g_valid_r <= flush_i ? 2'b0 : {g_valid_r[0], f3_valid_r};
        end
    end
    always @(posedge clk_i) begin
        for (c = 0; c < 4; c = c + 1) begin
            g1_row_r[c*17 +: 17] <= f3_row_r[c*17 +: 17];
        end
        g2_row_r <= g1_row_r;
        g1_lane1_r <= f3_lane1_r;
        g2_lane1_r <= g1_lane1_r;
        g1_info_r <= f3_info_r;
        g2_info_r <= g1_info_r;
    end

    // F6: bilinear result (256*r0 + product + 32768) >> 16.
    reg h_valid_r;
    reg [31:0] h_color_r;
    reg [31:0] h_lane1_r;
    reg [12:0] h_info_r;
    reg [31:0] bilinear_w;
    reg [95:0] sum_w;
    integer cb;
    always @(*) begin
        bilinear_w = 32'd0;
        for (cb = 0; cb < 4; cb = cb + 1) begin
            sum_w[cb*24 +: 24] = {g2_row_r[cb*17 +: 16], 8'b0} + y_product_w[cb*36 +: 24] +
                24'd32768;
            bilinear_w[cb*8 +: 8] = sum_w[cb*24 + 16 +: 8];
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            h_valid_r <= 1'b0;
        end else begin
            h_valid_r <= g_valid_r[1] && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        h_color_r <= bilinear_w;
        h_lane1_r <= g2_lane1_r;
        h_info_r <= g2_info_r;
    end

    // ------------------------------------------------------------------
    // Mip mix: a = held first level (mix role 2) or the result itself.
    // ------------------------------------------------------------------
    reg [31:0] held_mix_r;
    wire h_mix_first_w;
    wire h_mix_second_w;
    assign h_mix_first_w = h_info_r[2:1] == 2'd1;
    assign h_mix_second_w = h_info_r[2:1] == 2'd2;
    always @(posedge clk_i) begin
        if (h_valid_r && h_mix_first_w) begin
            held_mix_r <= h_color_r;
        end
    end
    wire [31:0] mix_a_w;
    assign mix_a_w = h_mix_second_w ? held_mix_r : h_color_r;

    wire [4*36-1:0] m_product_w;
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_m
            wire [8:0] diff_w;
            assign diff_w = {1'b0, h_color_r[g*8 +: 8]} - {1'b0, mix_a_w[g*8 +: 8]};
            edrv32_apm_gpu2_geom_s18xs18 u_m (
                .clk_i(clk_i),
                .enable_i(1'b1),
                .a_i({{9{diff_w[8]}}, diff_w}),
                .b_i({10'b0, h_mix_second_w ? h_info_r[10:3] : 8'd0}),
                .product_o(m_product_w[g*36 +: 36])
            );
        end
    endgenerate

    reg [1:0] m_valid_r;
    reg [31:0] m1_base_r;
    reg [31:0] m2_base_r;
    reg [31:0] m1_lane1_r;
    reg [31:0] m2_lane1_r;
    reg [12:0] m1_info_r;
    reg [12:0] m2_info_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            m_valid_r <= 2'b0;
        end else begin
            m_valid_r <= flush_i ? 2'b0 : {m_valid_r[0], h_valid_r};
        end
    end
    always @(posedge clk_i) begin
        m1_base_r <= mix_a_w;
        m2_base_r <= m1_base_r;
        m1_lane1_r <= h_lane1_r;
        m2_lane1_r <= m1_lane1_r;
        m1_info_r <= {h_info_r[12:11], 8'd0, h_info_r[2:0]};
        m2_info_r <= m1_info_r;
    end

    // F9: mixed color, then lane assembly.
    reg [31:0] mixed_w;
    reg [63:0] mix_sum_w;
    integer cm;
    always @(*) begin
        mixed_w = 32'd0;
        for (cm = 0; cm < 4; cm = cm + 1) begin
            mix_sum_w[cm*16 +: 16] = {m2_base_r[cm*8 +: 8], 8'b0} + m_product_w[cm*36 +: 16] +
                16'd128;
            mixed_w[cm*8 +: 8] = mix_sum_w[cm*16 + 8 +: 8];
        end
    end

    // Low sum bits are discarded by the >>16 and >>8 roundings.
    wire [95:0] unused_sum_w;
    assign unused_sum_w = {sum_w[87:72], sum_w[63:48], sum_w[39:24], sum_w[15:0],
        mix_sum_w[55:48], mix_sum_w[39:32], mix_sum_w[23:16],
            mix_sum_w[7:0]};
    wire [7:0] unused_info_w;
    assign unused_info_w = m2_info_r[10:3];

    // Lane roles: 0 lane 0 only, 1 hold lane 0, 2 merge with held lane 0, 3 nearest pair.
    wire [1:0] m2_lane_role_w;
    assign m2_lane_role_w = m2_info_r[12:11];
    wire m2_output_w;
    assign busy_o = |f_valid_r || f3_valid_r || |g_valid_r || h_valid_r || |m_valid_r ||
        out_valid_r;
    assign m2_output_w = m_valid_r[1] && m2_info_r[2:1] != 2'd1 && m2_lane_role_w != 2'd1;
    reg [31:0] held_lane0_r;
    always @(posedge clk_i) begin
        if (m_valid_r[1] && m2_info_r[2:1] != 2'd1 && m2_lane_role_w == 2'd1) begin
            held_lane0_r <= mixed_w;
        end
    end

    reg out_valid_r;
    reg [1:0] out_lanes_r;
    reg out_unit_r;
    reg [63:0] out_color_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            out_valid_r <= 1'b0;
        end else begin
            out_valid_r <= m2_output_w && !flush_i;
        end
    end
    always @(posedge clk_i) begin
        out_unit_r <= m2_info_r[0];
        case (m2_lane_role_w)
            2'd2: begin
                out_lanes_r <= 2'b11;
                out_color_r <= {mixed_w, held_lane0_r};
            end
            2'd3: begin
                out_lanes_r <= 2'b11;
                out_color_r <= {m2_lane1_r, mixed_w};
            end
            default: begin
                out_lanes_r <= 2'b01;
                out_color_r <= {32'd0, mixed_w};
            end
        endcase
    end

    assign result_valid_o = out_valid_r;
    assign result_lanes_o = out_lanes_r;
    assign result_unit_o = out_unit_r;
    assign result_color_o = out_color_r;
endmodule
