// File: edrv32_gpu2_tile_lod.v
// Spec: gpu-v2-spec 2.6.10 (LOD per even-aligned 2x2 group, four neighbour pairs, Q8 log2),
//       model tools/gpu/model/v2/persp.py lod().
// Description: Takes the four pixels of a quad in row order (one unit, one per clock or with
//              gaps) and returns the signed Q8 lambda, saturated to 13 bits. Horizontal pairs
//              (0,1),(2,3) and vertical pairs (0,2),(1,3) use two subtractors each for U,V.
//              Free-running; one result per quad, in quad order.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_lod (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Pixel index in the quad (0..3, row order) and normalized U,V (persp outputs);
    // log2 of the level-0 width and height scale the exponents.
    input wire valid_i,
    input wire [1:0] index_i,
    input wire u_sign_i,
    input wire [17:0] u_mag_i,
    input wire [11:0] u_exp_i,
    input wire v_sign_i,
    input wire [17:0] v_mag_i,
    input wire [11:0] v_exp_i,
    input wire [3:0] width_log2_i,
    input wire [3:0] height_log2_i,

    // Lambda of the quad.
    output wire lod_valid_o,
    output wire [12:0] lod_o
);
    // Edge 1: scaled coordinates (exponent + log2 size).
    reg s1_valid_r;
    reg [1:0] s1_index_r;
    reg [31:0] s1_cur_r [0:1];
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            s1_valid_r <= 1'b0;
        end else begin
            s1_valid_r <= valid_i;
        end
    end
    always @(posedge clk_i) begin
        s1_index_r <= index_i;
        // {sign, magnitude, exponent13}.
        s1_cur_r[0] <= {u_sign_i, u_mag_i, {u_exp_i[11], u_exp_i} + {9'b0, width_log2_i}};
        s1_cur_r[1] <= {v_sign_i, v_mag_i, {v_exp_i[11], v_exp_i} + {9'b0, height_log2_i}};
    end

    // Previous one and two pixels of the quad.
    reg [31:0] prev1_r [0:1];
    reg [31:0] prev2_r [0:1];
    always @(posedge clk_i) begin
        if (s1_valid_r) begin
            prev1_r[0] <= s1_cur_r[0];
            prev1_r[1] <= s1_cur_r[1];
            prev2_r[0] <= prev1_r[0];
            prev2_r[1] <= prev1_r[1];
        end
    end

    // Horizontal deltas at pixels 1 and 3, vertical at pixels 2 and 3; three edges each.
    wire [17:0] delta_mag_w [0:3];
    wire [12:0] delta_exp_w [0:3];
    genvar g;
    generate
        for (g = 0; g < 4; g = g + 1) begin : g_delta
            // g[0] selects U/V, g[1] horizontal/vertical.
            wire [31:0] cur_w;
            wire [31:0] prev_w;
            assign cur_w = s1_cur_r[g % 2];
            assign prev_w = (g >= 2) ? prev2_r[g % 2] : prev1_r[g % 2];
            edrv32_gpu2_tile_lod_delta u_delta (
                .clk_i(clk_i),
                .a_sign_i(cur_w[31]),
                .a_mag_i(cur_w[30:13]),
                .a_exp_i(cur_w[12:0]),
                .b_sign_i(prev_w[31]),
                .b_mag_i(prev_w[30:13]),
                .b_exp_i(prev_w[12:0]),
                .mag_o(delta_mag_w[g]),
                .exp_o(delta_exp_w[g])
            );
        end
    endgenerate
    reg [3:0] horizontal_r;
    reg [3:0] vertical_r;
    reg [3:0] last_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            horizontal_r <= 4'b0;
            vertical_r <= 4'b0;
            last_r <= 4'b0;
        end else begin
            horizontal_r <= {horizontal_r[2:0], s1_valid_r && s1_index_r[0]};
            vertical_r <= {vertical_r[2:0], s1_valid_r && s1_index_r[1]};
            last_r <= {last_r[2:0], s1_valid_r && s1_index_r == 2'd3};
        end
    end

    // Edge 5: maximum of this clock's |delta| keys {nonzero, biased exponent, magnitude};
    // edge 6: running maximum over the quad.
    function [31:0] key;
        input [17:0] mag_i;
        input [12:0] exp_i;
        begin
            key = (mag_i == 18'd0) ? 32'd0 : {1'b1, !exp_i[12], exp_i[11:0], mag_i};
        end
    endfunction
    wire [31:0] key_w [0:3];
    assign key_w[0] = horizontal_r[2] ? key(delta_mag_w[0], delta_exp_w[0]) : 32'd0;
    assign key_w[1] = horizontal_r[2] ? key(delta_mag_w[1], delta_exp_w[1]) : 32'd0;
    assign key_w[2] = vertical_r[2] ? key(delta_mag_w[2], delta_exp_w[2]) : 32'd0;
    assign key_w[3] = vertical_r[2] ? key(delta_mag_w[3], delta_exp_w[3]) : 32'd0;
    wire [31:0] max01_w;
    wire [31:0] max23_w;
    assign max01_w = (key_w[0] > key_w[1]) ? key_w[0] : key_w[1];
    assign max23_w = (key_w[2] > key_w[3]) ? key_w[2] : key_w[3];
    reg [31:0] max_r;
    always @(posedge clk_i) begin
        max_r <= (max01_w > max23_w) ? max01_w : max23_w;
    end
    reg [31:0] running_r;
    reg [31:0] final_r;
    reg final_valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            final_valid_r <= 1'b0;
        end else begin
            final_valid_r <= last_r[3];
        end
    end
    wire [31:0] merged_w;
    assign merged_w = (running_r > max_r) ? running_r : max_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            running_r <= 32'd0;
        end else if (last_r[3]) begin
            running_r <= 32'd0;
        end else if (horizontal_r[3] || vertical_r[3]) begin
            running_r <= merged_w;
        end
    end
    always @(posedge clk_i) begin
        final_r <= merged_w;
    end

    // Edge 6: span = R(m*2^k), k = e+16; exponent = 17+k+carry, index = top 8 fraction bits.
    wire final_zero_w;
    assign final_zero_w = !final_r[31];
    wire [12:0] final_exp_w;
    assign final_exp_w = {!final_r[30], final_r[29:18]};
    wire [17:0] final_mag_w;
    assign final_mag_w = final_r[17:0];
    wire [13:0] k_w;
    assign k_w = {final_exp_w[12], final_exp_w} + 14'd16;
    wire [13:0] j_w;
    assign j_w = 14'd0 - k_w;
    // Rounded at bit j (1..18), low j bits cleared; bit 18 is the carry.
    wire [18:0] rounded_w;
    assign rounded_w = (({1'b0, final_mag_w} + (19'd1 << (j_w[4:0] - 5'd1))) >> j_w[4:0])
        << j_w[4:0];
    reg span_zero_w;
    reg carry_w;
    reg [7:0] index_w;
    always @(*) begin
        span_zero_w = final_zero_w;
        carry_w = 1'b0;
        index_w = final_mag_w[16:9];
        if (k_w[13]) begin
            if (j_w > 14'd18) begin
                span_zero_w = 1'b1;
            end
            carry_w = rounded_w[18];
            index_w = rounded_w[18] ? 8'd0 : rounded_w[16:9];
        end
    end
    wire [7:0] fraction_w;
    edrv32_gpu2_tile_log8 u_log (
        .index_i(index_w),
        .fraction_o(fraction_w)
    );
    // lambda = (exponent-16)*256 + fraction = (k+1+carry)*256 + fraction, saturated.
    wire [13:0] whole_w;
    assign whole_w = k_w + 14'd1 + {13'b0, carry_w};
    reg [12:0] lod_r;
    reg lod_valid_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            lod_valid_r <= 1'b0;
        end else begin
            lod_valid_r <= final_valid_r;
        end
    end
    always @(posedge clk_i) begin
        if (span_zero_w) begin
            lod_r <= 13'd0;
        end else if (!whole_w[13] && whole_w >= 14'd16) begin
            lod_r <= 13'h0fff;
        end else begin
            lod_r <= {whole_w[4:0], fraction_w};
        end
    end
    // Bit 17 of a nonzero magnitude is one; bits below the index only round.
    wire [28:0] unused_final_w;
    assign unused_final_w = {final_mag_w[17], final_mag_w[8:0], j_w[13:5], rounded_w[17],
        rounded_w[8:0]};
    assign lod_valid_o = lod_valid_r;
    assign lod_o = lod_r;
endmodule
