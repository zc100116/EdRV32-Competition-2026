// File: edrv32_gpu2_tile_output.v
// Spec: unit interfaces 4.3 (fragment stream: two slots of one 2x1 pair, order), 4.6 (port
//       names), 4.4 (stop).
// Description: Payload FIFO (32 entries x 352 bits, LUTRAM) from the shade stage and the
//              fragment port; the coverage column carries 8 bits per pixel. A quad entry
//              takes one texture result per enabled unit and covered pixel (unit 0's
//              pixels, then unit 1's, in pixel order) and leaves as up to
//              two fragment items, row 0 first. A rectangle pair entry takes one 2-lane
//              result per enabled unit and leaves as one item. State, clear and tile-end
//              entries leave as one item with the record address in slot 0's PRIMARY field.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_output (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,
    input wire flush_i,

    // Payload entries (see shade) and credit return.
    input wire pay_we_i,
    input wire [351:0] pay_data_i,
    output wire pay_pop_o,

    // Texture results in request order (lane 0 in [31:0]; lane 1 of pair requests).
    input wire res_valid_i,
    output wire res_ready_o,
    input wire [63:0] res_color_i,

    // Fragment port (unit interfaces 4.3).
    output wire frag_valid_o,
    input wire frag_ready_i,
    output wire [2:0] frag_kind_o,
    output wire [1:0] frag_lane_valid_o,
    output wire [11:0] frag_x_o,
    output wire [11:0] frag_y_o,
    output wire [47:0] frag_depth_o,
    output wire [63:0] frag_primary_o,
    output wire [63:0] frag_tex0_o,
    output wire [63:0] frag_tex1_o,
    output wire [25:0] frag_fog_o,
    output wire [15:0] frag_coverage_o
);
    // ---------------------------------------------------------------- payload FIFO
    reg [5:0] wp_r;
    reg [5:0] wp_vis_r;
    reg [5:0] rp_r;
    wire pop_w;
    wire [5:0] rp_next_w;
    assign rp_next_w = rp_r + {5'b0, pop_w};
    wire [351:0] entry_w;
    // Two copies of each payload RAM: copy A reads rp, copy B rp+1, both from registered
    // address copies (one per group of three RAMs); the registered pop picks B after a pop
    // (same entry as reading rp+1 when popping). The pop drives no RAM address pin.
    (* keep = "true", syn_preserve = 1 *) reg [19:0] rp_copy_r;
    (* keep = "true", syn_preserve = 1 *) reg [19:0] rp_inc_copy_r;
    (* keep = "true", syn_preserve = 1 *) reg [10:0] popped_copy_r;
    genvar j;
    generate
        for (j = 0; j < 11; j = j + 1) begin : g_pay
            wire [31:0] cur_w;
            wire [31:0] next_w;
            edrv32_ram_gpu2_tile_32x32 u_pay (
                .clk_i(clk_i),
                .wr_en_i(pay_we_i),
                .wr_addr_i(wp_r[4:0]),
                .wr_data_i(pay_data_i[j*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i(rp_copy_r[(j/3)*5 +: 5]),
                .rd_data_o(cur_w)
            );
            edrv32_ram_gpu2_tile_32x32 u_pay_next (
                .clk_i(clk_i),
                .wr_en_i(pay_we_i),
                .wr_addr_i(wp_r[4:0]),
                .wr_data_i(pay_data_i[j*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i(rp_inc_copy_r[(j/3)*5 +: 5]),
                .rd_data_o(next_w)
            );
            assign entry_w[j*32 +: 32] = popped_copy_r[j] ? next_w : cur_w;
        end
    endgenerate
    // A write at edge t is read back from edge t+1 on, hence the one-clock visible pointer.
    wire valid_w;
    assign valid_w = rp_r != wp_vis_r;
    wire [1:0] type_w;
    assign type_w = entry_w[1:0];
    wire quad_w;
    assign quad_w = type_w == 2'd0;
    wire [3:0] mask_w;
    assign mask_w = entry_w[15:12];
    wire [1:0] units_w;
    assign units_w = entry_w[17:16];
    // Rectangle pair entry: mask[1:0] are the lanes, [295] the row's y[0].
    wire pair_w;
    assign pair_w = entry_w[294];

    // ---------------------------------------------------------------- texture results
    // Position u*4+p: unit u, pixel p (0 p00, 1 p10, 2 p01, 3 p11). A pair result fills
    // positions u*4 and u*4+1 and counts at u*4.
    reg [7:0] popped_r;
    reg [1:0] emitted_r;
    reg [31:0] hold_r [0:7];
    wire [3:0] unit_need_w;
    assign unit_need_w = pair_w ? 4'b0001 : mask_w;
    wire [7:0] needed_w;
    assign needed_w = {units_w[1] ? unit_need_w : 4'd0, units_w[0] ? unit_need_w : 4'd0};
    wire [7:0] rem_w;
    assign rem_w = needed_w & ~popped_r;
    reg [2:0] pos_w;
    integer k;
    always @(*) begin
        pos_w = 3'd0;
        for (k = 7; k >= 0; k = k - 1) begin
            if (rem_w[k]) pos_w = k[2:0];
        end
    end
    wire take_w;
    assign take_w = valid_w && quad_w && rem_w != 8'd0 && res_valid_i && !flush_i;
    assign res_ready_o = valid_w && quad_w && rem_w != 8'd0 && !flush_i;
    wire [2:0] pos1_w;
    assign pos1_w = pos_w | 3'd1;
    always @(posedge clk_i) begin
        if (take_w) hold_r[pos_w] <= res_color_i[31:0];
        if (take_w && pair_w) hold_r[pos1_w] <= res_color_i[63:32];
    end

    // ---------------------------------------------------------------- emission
    reg out_valid_r;
    wire out_free_w;
    assign out_free_w = !out_valid_r || frag_ready_i;
    wire [1:0] row_need_w;
    assign row_need_w = {mask_w[3] | mask_w[2], mask_w[1] | mask_w[0]};
    // A row may leave on the clock its last result arrives (that result bypasses hold).
    wire [7:0] rem_after_w;
    assign rem_after_w = rem_w & ~(take_w ? (8'd1 << pos_w) : 8'd0);
    wire [1:0] row_ready_w;
    assign row_ready_w = {(rem_after_w & 8'b1100_1100) == 8'd0,
        (rem_after_w & 8'b0011_0011) == 8'd0};
    reg [31:0] color_w [0:7];
    integer b;
    always @(*) begin
        for (b = 0; b < 8; b = b + 1) begin
            color_w[b] = (take_w && pos_w == b[2:0]) ? res_color_i[31:0] :
                (take_w && pair_w && pos1_w == b[2:0]) ? res_color_i[63:32] : hold_r[b];
        end
    end
    // Row 0 goes first; a row leaves once all of its results are held.
    wire emit0_w;
    assign emit0_w = valid_w && quad_w && row_need_w[0] && !emitted_r[0] && row_ready_w[0];
    wire emit1_w;
    assign emit1_w = valid_w && quad_w && row_need_w[1] && !emitted_r[1] && row_ready_w[1] &&
        (!row_need_w[0] || emitted_r[0]);
    wire row_w;
    assign row_w = !emit0_w;
    wire emit_w;
    assign emit_w = (emit0_w || emit1_w || (valid_w && !quad_w)) && out_free_w && !flush_i;
    // The entry leaves with its last item.
    assign pop_w = emit_w && (!quad_w || row_w || !row_need_w[1]);
    assign pay_pop_o = pop_w;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            wp_r <= 6'd0;
            wp_vis_r <= 6'd0;
            rp_r <= 6'd0;
            rp_copy_r <= 20'd0;
            rp_inc_copy_r <= {4{5'd1}};
            popped_copy_r <= 11'd0;
            popped_r <= 8'd0;
            emitted_r <= 2'b0;
            out_valid_r <= 1'b0;
        end else if (flush_i) begin
            wp_r <= 6'd0;
            wp_vis_r <= 6'd0;
            rp_r <= 6'd0;
            rp_copy_r <= 20'd0;
            rp_inc_copy_r <= {4{5'd1}};
            popped_copy_r <= 11'd0;
            popped_r <= 8'd0;
            emitted_r <= 2'b0;
            out_valid_r <= 1'b0;
        end else begin
            wp_r <= wp_r + {5'b0, pay_we_i};
            wp_vis_r <= wp_r;
            rp_r <= rp_next_w;
            rp_copy_r <= {4{rp_next_w[4:0]}};
            rp_inc_copy_r <= {4{rp_next_w[4:0] + 5'd1}};
            popped_copy_r <= {11{pop_w}};
            if (pop_w) begin
                popped_r <= 8'd0;
                emitted_r <= 2'b0;
            end else begin
                if (take_w) popped_r <= popped_r | (8'd1 << pos_w);
                if (emit_w) emitted_r[row_w] <= 1'b1;
            end
            if (out_free_w) out_valid_r <= emit_w;
        end
    end

    // Output register.
    reg [2:0] kind_r;
    reg [1:0] lanes_r;
    reg [11:0] x_r;
    reg [11:0] y_r;
    reg [47:0] depth_r;
    reg [63:0] primary_r;
    reg [63:0] tex0_r;
    reg [63:0] tex1_r;
    reg [25:0] fog_r;
    reg [15:0] coverage_r;
    // Pixels of the emitted row: {fog13, primary32, depth24} at [18+69p].
    wire [68:0] pa_w;
    wire [68:0] pb_w;
    assign pa_w = row_w ? entry_w[156 +: 69] : entry_w[18 +: 69];
    assign pb_w = row_w ? entry_w[225 +: 69] : entry_w[87 +: 69];
    wire [4:0] qx_w;
    wire [4:0] qy_w;
    assign qx_w = entry_w[6:2];
    assign qy_w = entry_w[11:7];
    wire y0_w;
    assign y0_w = pair_w ? entry_w[295] : row_w;
    always @(posedge clk_i) begin
        if (emit_w && out_free_w) begin
            if (quad_w) begin
                kind_r <= 3'd0;
                lanes_r <= row_w ? mask_w[3:2] : mask_w[1:0];
                x_r <= {qx_w, 1'b1, qx_w, 1'b0};
                y_r <= {qy_w, y0_w, qy_w, y0_w};
                depth_r <= {pb_w[23:0], pa_w[23:0]};
                primary_r <= {pb_w[55:24], pa_w[55:24]};
                tex0_r <= units_w[0] ?
                    {color_w[{1'b0, row_w, 1'b1}], color_w[{1'b0, row_w, 1'b0}]} : 64'd0;
                tex1_r <= units_w[1] ?
                    {color_w[{1'b1, row_w, 1'b1}], color_w[{1'b1, row_w, 1'b0}]} : 64'd0;
                fog_r <= {pb_w[68:56], pa_w[68:56]};
                coverage_r <= row_w ? entry_w[351:336] : entry_w[335:320];
            end else begin
                kind_r <= {1'b0, type_w};
                lanes_r <= 2'b01;
                x_r <= 12'd0;
                y_r <= 12'd0;
                depth_r <= 48'd0;
                primary_r <= {32'd0, entry_w[33:2]};
                tex0_r <= 64'd0;
                tex1_r <= 64'd0;
                fog_r <= 26'd0;
                coverage_r <= 16'd0;
            end
        end
    end
    assign frag_valid_o = out_valid_r;
    assign frag_kind_o = kind_r;
    assign frag_lane_valid_o = lanes_r;
    assign frag_x_o = x_r;
    assign frag_y_o = y_r;
    assign frag_depth_o = depth_r;
    assign frag_primary_o = primary_r;
    assign frag_tex0_o = tex0_r;
    assign frag_tex1_o = tex1_r;
    assign frag_fog_o = fog_r;
    assign frag_coverage_o = coverage_r;
    wire [23:0] unused_w;
    assign unused_w = entry_w[319:296];
endmodule
