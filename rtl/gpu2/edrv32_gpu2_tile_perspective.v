// File: edrv32_gpu2_tile_perspective.v
// Spec: gpu-v2-spec 2.6.9-10 and 7; two lanes and general signed Q.
// Description: N62-to-P18, two Newton/coordinate lanes, and all-helper quad LOD.
//              Thirty-two quad credits cover arithmetic latency and output backpressure.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_perspective (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Pairs in top/bottom quad order; finish both rows of one unit before the next.
    input wire pair_valid_i,
    output wire pair_ready_o,
    input wire pair_row_i,
    input wire pair_unit_i,
    input wire [15:0] pair_tag_i,
    input wire [3:0] log_width_i,
    input wire [3:0] log_height_i,
    input wire [61:0] s0_i,
    input wire [9:0] s0_exponent_i,
    input wire [61:0] t0_i,
    input wire [9:0] t0_exponent_i,
    input wire [61:0] q0_i,
    input wire [9:0] q0_exponent_i,
    input wire [61:0] s1_i,
    input wire [9:0] s1_exponent_i,
    input wire [61:0] t1_i,
    input wire [9:0] t1_exponent_i,
    input wire [61:0] q1_i,
    input wire [9:0] q1_exponent_i,

    // Normalized coordinates and one Q8 lambda shared by both rows of the quad.
    output wire sample_valid_o,
    input wire sample_ready_i,
    output wire sample_row_o,
    output wire sample_unit_o,
    output wire [15:0] sample_tag_o,
    output wire [57:0] sample_u_o,
    output wire [57:0] sample_v_o,
    output wire [19:0] sample_lambda_o,

    // Abort discards accepted arithmetic and queued outputs; RAM contents are undefined.
    input wire gpu_stop_i,
    output wire idle_o
);
    reg input_ready_r;
    reg bottom_r;
    reg [5:0] count_r;
    reg [4:0] tail_r;
    reg [4:0] head_r;
    reg output_row_r;
    reg output_valid_r;
    reg [4:0] lambda_tail_r;
    reg [31:0] complete_r;
    wire accept_w;
    wire output_pop_w;
    wire allocate_w;
    wire release_w;
    wire [5:0] next_count_w;
    wire next_bottom_w;
    wire [4:0] read_head_w;
    wire read_row_w;
    wire [31:0] metadata_w;
    reg [24:0] valid_r;
    reg [16:0] lambda_valid_r;
    reg [4:0] position_r;
    assign pair_ready_o = input_ready_r;
    assign accept_w = pair_valid_i && input_ready_r;
    assign output_pop_w = output_valid_r && sample_ready_i;
    assign allocate_w = accept_w && !pair_row_i;
    assign release_w = output_pop_w && output_row_r;
    assign next_count_w = count_r + {5'b0, allocate_w} - {5'b0, release_w};
    assign next_bottom_w = accept_w ? !pair_row_i : bottom_r;
    assign read_head_w = head_r + {4'b0, release_w};
    assign read_row_w = output_pop_w ? !output_row_r : output_row_r;
    assign sample_valid_o = output_valid_r;
    assign sample_row_o = output_row_r;
    assign idle_o = count_r == 6'b0;

    // Input reservations last until the final output row is accepted. The result-ready
    // bitmap is separate from occupancy, so a half-written quad cannot be prefetched.
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            input_ready_r <= 1'b1;
            bottom_r <= 1'b0;
            count_r <= 6'b0;
            tail_r <= 5'b0;
            head_r <= 5'b0;
            output_row_r <= 1'b0;
            output_valid_r <= 1'b0;
            lambda_tail_r <= 5'b0;
            complete_r <= 32'b0;
            valid_r <= 25'b0;
            lambda_valid_r <= 17'b0;
            position_r <= 5'b0;
        end else if (gpu_stop_i) begin
            input_ready_r <= 1'b0;
            bottom_r <= 1'b0;
            count_r <= 6'b0;
            tail_r <= 5'b0;
            head_r <= 5'b0;
            output_row_r <= 1'b0;
            output_valid_r <= 1'b0;
            lambda_tail_r <= 5'b0;
            complete_r <= 32'b0;
            valid_r <= 25'b0;
            lambda_valid_r <= 17'b0;
            position_r <= 5'b0;
        end else begin
            input_ready_r <= next_count_w < 6'd32 || next_bottom_w;
            bottom_r <= next_bottom_w;
            count_r <= next_count_w;
            if (accept_w && pair_row_i) tail_r <= tail_r + 5'd1;
            if (release_w) head_r <= head_r + 5'd1;
            if (output_pop_w) output_row_r <= !output_row_r;
            if (!output_valid_r || output_pop_w) output_valid_r <= complete_r[read_head_w];
            if (lambda_valid_r[16]) lambda_tail_r <= lambda_tail_r + 5'd1;
            complete_r <= (complete_r | (lambda_valid_r[16] ? 32'b1 << lambda_tail_r : 32'b0))
                & ~(release_w ? 32'b1 << head_r : 32'b0);
            valid_r <= {valid_r[23:0], accept_w};
            lambda_valid_r <= {lambda_valid_r[15:0], valid_r[24] && metadata_w[0]};
            position_r <= position_r + 5'd1;
        end
    end
    wire [28:0] s0_normal_w;
    wire unused_normal_valid0_w;
    edrv32_gpu2_tile_normalize u_normal0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(accept_w),
        .mantissa_i(s0_i),
        .exponent_i(s0_exponent_i),
        .valid_o(unused_normal_valid0_w),
        .normal_o(s0_normal_w)
    );
    wire [28:0] t0_normal_w;
    wire unused_normal_valid1_w;
    edrv32_gpu2_tile_normalize u_normal1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(accept_w),
        .mantissa_i(t0_i),
        .exponent_i(t0_exponent_i),
        .valid_o(unused_normal_valid1_w),
        .normal_o(t0_normal_w)
    );
    wire [28:0] q0_normal_w;
    wire unused_normal_valid2_w;
    edrv32_gpu2_tile_normalize u_normal2 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(accept_w),
        .mantissa_i(q0_i),
        .exponent_i(q0_exponent_i),
        .valid_o(unused_normal_valid2_w),
        .normal_o(q0_normal_w)
    );
    wire [28:0] s1_normal_w;
    wire unused_normal_valid3_w;
    edrv32_gpu2_tile_normalize u_normal3 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(accept_w),
        .mantissa_i(s1_i),
        .exponent_i(s1_exponent_i),
        .valid_o(unused_normal_valid3_w),
        .normal_o(s1_normal_w)
    );
    wire [28:0] t1_normal_w;
    wire unused_normal_valid4_w;
    edrv32_gpu2_tile_normalize u_normal4 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(accept_w),
        .mantissa_i(t1_i),
        .exponent_i(t1_exponent_i),
        .valid_o(unused_normal_valid4_w),
        .normal_o(t1_normal_w)
    );
    wire [28:0] q1_normal_w;
    wire unused_normal_valid5_w;
    edrv32_gpu2_tile_normalize u_normal5 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(accept_w),
        .mantissa_i(q1_i),
        .exponent_i(q1_exponent_i),
        .valid_o(unused_normal_valid5_w),
        .normal_o(q1_normal_w)
    );
    // One dual-read seed DRM sustains both denominators every cycle.
    wire [28:0] inverse0_w;
    wire [28:0] inverse1_w;
    wire unused_inverse_valid_w;
    edrv32_gpu2_tile_inverse18_pair u_inverse (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(1'b1),
        .normal0_i(q0_normal_w),
        .normal1_i(q1_normal_w),
        .valid_o(unused_inverse_valid_w),
        .inverse0_o(inverse0_w),
        .inverse1_o(inverse1_w)
    );
    wire [3:0] delay_read_w;
    assign delay_read_w = position_r[3:0] - 4'd13;
    wire [63:0] delay0_input_w;
    wire [63:0] unused_delay0_w;
    wire [28:0] u0_w;
    wire [28:0] v0_w;
    wire unused_coordinate_valid0_w;
    assign delay0_input_w = {6'b0, t0_normal_w, s0_normal_w};
    edrv32_ram_gpu2_tile_16x32 u_delay0_0 (
        .clk_i(clk_i),
        .wr_en_i(1'b1),
        .wr_addr_i(position_r[3:0]),
        .wr_data_i(delay0_input_w[0 +: 32]),
        .rd_en_i(1'b1),
        .rd_addr_i(delay_read_w),
        .rd_data_o(unused_delay0_w[0 +: 32])
    );
    edrv32_ram_gpu2_tile_16x32 u_delay0_1 (
        .clk_i(clk_i),
        .wr_en_i(1'b1),
        .wr_addr_i(position_r[3:0]),
        .wr_data_i(delay0_input_w[32 +: 32]),
        .rd_en_i(1'b1),
        .rd_addr_i(delay_read_w),
        .rd_data_o(unused_delay0_w[32 +: 32])
    );
    edrv32_gpu2_tile_coordinates18 u_coordinates0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(1'b1),
        .s_i(unused_delay0_w[28:0]),
        .t_i(unused_delay0_w[57:29]),
        .inverse_i(inverse0_w),
        .valid_o(unused_coordinate_valid0_w),
        .u_o(u0_w),
        .v_o(v0_w)
    );
    wire [63:0] delay1_input_w;
    wire [63:0] unused_delay1_w;
    wire [28:0] u1_w;
    wire [28:0] v1_w;
    wire unused_coordinate_valid1_w;
    assign delay1_input_w = {6'b0, t1_normal_w, s1_normal_w};
    edrv32_ram_gpu2_tile_16x32 u_delay1_0 (
        .clk_i(clk_i),
        .wr_en_i(1'b1),
        .wr_addr_i(position_r[3:0]),
        .wr_data_i(delay1_input_w[0 +: 32]),
        .rd_en_i(1'b1),
        .rd_addr_i(delay_read_w),
        .rd_data_o(unused_delay1_w[0 +: 32])
    );
    edrv32_ram_gpu2_tile_16x32 u_delay1_1 (
        .clk_i(clk_i),
        .wr_en_i(1'b1),
        .wr_addr_i(position_r[3:0]),
        .wr_data_i(delay1_input_w[32 +: 32]),
        .rd_en_i(1'b1),
        .rd_addr_i(delay_read_w),
        .rd_data_o(unused_delay1_w[32 +: 32])
    );
    edrv32_gpu2_tile_coordinates18 u_coordinates1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(1'b1),
        .s_i(unused_delay1_w[28:0]),
        .t_i(unused_delay1_w[57:29]),
        .inverse_i(inverse1_w),
        .valid_o(unused_coordinate_valid1_w),
        .u_o(u1_w),
        .v_o(v1_w)
    );
    // Twenty-five clocks align coordinates with the slot, row and texture identity.
    wire [4:0] metadata_read_w;
    assign metadata_read_w = position_r - 5'd24;
    edrv32_ram_gpu2_tile_32x32 u_metadata (
        .clk_i(clk_i),
        .wr_en_i(1'b1),
        .wr_addr_i(position_r),
        .wr_data_i({1'b0, pair_tag_i, pair_unit_i, log_width_i, log_height_i,
            tail_r, pair_row_i}),
        .rd_en_i(1'b1),
        .rd_addr_i(metadata_read_w),
        .rd_data_o(metadata_w)
    );
    wire [19:0] lambda_w;
    wire unused_quad_valid_w;
    edrv32_gpu2_tile_lod u_lod (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .pair_valid_i(valid_r[24]),
        .pair_row_i(metadata_w[0]),
        .pair_u_i({u1_w, u0_w}),
        .pair_v_i({v1_w, v0_w}),
        .log_width_i(metadata_w[13:10]),
        .log_height_i(metadata_w[9:6]),
        .quad_valid_o(unused_quad_valid_w),
        .quad_lambda_o(lambda_w)
    );
    // Output RAM reads always run. During a stall their addresses stay fixed and
    // the reserved head cannot be overwritten; no 32/128-load read enable is needed.
    wire [127:0] coordinates_input_w;
    wire [127:0] unused_coordinates_w;
    assign coordinates_input_w = {12'b0, v1_w, v0_w, u1_w, u0_w};
    genvar word;
    generate
        for (word = 0; word < 4; word = word+1) begin : g_coordinates
            edrv32_ram_gpu2_tile_64x32 u_words (
                .clk_i(clk_i),
                .wr_en_i(valid_r[24]),
                .wr_addr_i(metadata_w[5:0]),
                .wr_data_i(coordinates_input_w[word*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i({read_head_w, read_row_w}),
                .rd_data_o(unused_coordinates_w[word*32 +: 32])
            );
        end
    endgenerate
    wire [31:0] unused_header_w;
    wire [31:0] unused_lambda_w;
    edrv32_ram_gpu2_tile_32x32 u_header (
        .clk_i(clk_i),
        .wr_en_i(valid_r[24] && !metadata_w[0]),
        .wr_addr_i(metadata_w[5:1]),
        .wr_data_i({15'b0, metadata_w[30:15], metadata_w[14]}),
        .rd_en_i(1'b1),
        .rd_addr_i(read_head_w),
        .rd_data_o(unused_header_w)
    );
    edrv32_ram_gpu2_tile_32x32 u_lambda (
        .clk_i(clk_i),
        .wr_en_i(lambda_valid_r[16]),
        .wr_addr_i(lambda_tail_r),
        .wr_data_i({12'b0, lambda_w}),
        .rd_en_i(1'b1),
        .rd_addr_i(read_head_w),
        .rd_data_o(unused_lambda_w)
    );
    assign sample_u_o = unused_coordinates_w[57:0];
    assign sample_v_o = unused_coordinates_w[115:58];
    assign sample_lambda_o = unused_lambda_w[19:0];
    assign sample_unit_o = unused_header_w[0];
    assign sample_tag_o = unused_header_w[16:1];
    wire unused_w;
    assign unused_w = metadata_w[31];
endmodule
