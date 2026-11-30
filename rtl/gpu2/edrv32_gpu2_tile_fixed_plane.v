// File: edrv32_gpu2_tile_fixed_plane.v
// Spec: gpu-v2-spec 2.6; G2-08 B1 fixed setup pipeline.
// Description: Two-clock attribute initiation, fixed stage wiring, exact source48 S/gx/gy.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fixed_plane (
    input wire clk_i,
    input wire rst_n_i,
    input wire row_valid_i,
    output wire row_ready_o,
    input wire [7:0] row_tag_i,
    input wire [95:0] row_values_i,
    input wire [17:0] dx1_i,
    input wire [17:0] dy1_i,
    input wire [17:0] dx2_i,
    input wire [17:0] dy2_i,
    input wire [17:0] offset_x_i,
    input wire [17:0] offset_y_i,
    input wire [31:0] inverse_i,
    input wire [9:0] inverse_exponent_i,
    output wire plane_valid_o,
    output wire [7:0] plane_tag_o,
    output wire [47:0] plane_start_o,
    output wire [47:0] plane_gx_o,
    output wire [47:0] plane_gy_o,
    output wire [9:0] plane_exponent_o,
    output wire busy_o,
    input wire gpu_stop_i
);
    function [3:0] bit_length_eight;
        input [7:0] bits_i;
        begin
            bit_length_eight = bits_i[7] ? 4'd8 : bits_i[6] ? 4'd7 :
                bits_i[5] ? 4'd6 : bits_i[4] ? 4'd5 : bits_i[3] ? 4'd4 :
                bits_i[2] ? 4'd3 : bits_i[1] ? 4'd2 : {3'b0,bits_i[0]};
        end
    endfunction
    reg [6:0] clock_r;
    reg [64:0] valid_r;
    wire accept_w;
    wire phase_w;
    assign phase_w = clock_r[0];
    assign row_ready_o = !phase_w && !gpu_stop_i;
    assign accept_w = row_valid_i && row_ready_o;
    assign busy_o = |valid_r;
    assign plane_valid_o = valid_r[64] && !gpu_stop_i;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin clock_r <= 7'b0; valid_r <= 65'b0; end
        else if (gpu_stop_i) begin clock_r <= 7'b0; valid_r <= 65'b0; end
        else begin clock_r <= clock_r + 7'd1; valid_r <= {valid_r[63:0],accept_w}; end
    end
    wire [31:0] p0_fp_w;
    wire [7:0] p0_fp_exponent_w;
    wire [23:0] p0_fp_magnitude_w;
    wire [4:0] p0_length_w;
    wire [9:0] p0_fp_physical_w;
    wire [9:0] p0_fp_normal_w;
    wire [47:0] p0_fp_signed_w;
    wire [47:0] p0_mantissa_w;
    wire [9:0] p0_exponent_w;
    wire [58:0] input0_w;
    wire [6:0] input0_write_clock_w;
    wire [6:0] input0_read_clock_w;
    wire [31:0] p1_fp_w;
    wire [7:0] p1_fp_exponent_w;
    wire [23:0] p1_fp_magnitude_w;
    wire [4:0] p1_length_w;
    wire [9:0] p1_fp_physical_w;
    wire [9:0] p1_fp_normal_w;
    wire [47:0] p1_fp_signed_w;
    wire [47:0] p1_mantissa_w;
    wire [9:0] p1_exponent_w;
    wire [58:0] input1_w;
    wire [6:0] input1_write_clock_w;
    wire [6:0] input1_read_clock_w;
    wire [31:0] p2_fp_w;
    wire [7:0] p2_fp_exponent_w;
    wire [23:0] p2_fp_magnitude_w;
    wire [4:0] p2_length_w;
    wire [9:0] p2_fp_physical_w;
    wire [9:0] p2_fp_normal_w;
    wire [47:0] p2_fp_signed_w;
    wire [47:0] p2_mantissa_w;
    wire [9:0] p2_exponent_w;
    wire [58:0] input2_w;
    wire [6:0] input2_write_clock_w;
    wire [6:0] input2_read_clock_w;
    reg [9:0] common01_r;
    reg [9:0] third_exponent_r;
    reg [9:0] common_r;
    reg [0:0] any01_r;
    reg [0:0] third_nonzero_r;
    wire [47:0] p3_mantissa_w;
    wire [9:0] p3_exponent_w;
    wire [57:0] v0_w;
    wire [6:0] v0_write_clock_w;
    wire [6:0] v0_read_clock_w;
    wire [81:0] a0_sum_w;
    wire [9:0] a0_exponent_w;
    wire [0:0] a0_passthrough_w;
    reg [48:0] first_difference_r;
    reg [48:0] d1_r;
    reg [48:0] d2_r;
    reg [9:0] difference_exponent_r;
    wire [71:0] geometry_w;
    wire [6:0] geometry_write_clock_w;
    wire [6:0] geometry_read_clock_w;
    wire [41:0] inverse_w;
    wire [6:0] inverse_write_clock_w;
    wire [6:0] inverse_read_clock_w;
    wire [35:0] offset_w;
    wire [6:0] offset_write_clock_w;
    wire [6:0] offset_read_clock_w;
    wire [17:0] m0_b_w;
    wire [81:0] m0_product_w;
    wire [9:0] m0_exponent_w;
    wire [32:0] m0_q31_w;
    wire [17:0] m1_b_w;
    wire [81:0] m1_product_w;
    wire [9:0] m1_exponent_w;
    wire [32:0] m1_q31_w;
    wire [81:0] a1_sum_w;
    wire [9:0] a1_exponent_w;
    wire [0:0] a1_passthrough_w;
    wire [47:0] n0_mantissa_w;
    wire [9:0] n0_exponent_w;
    wire [9:0] n0_key_w;
    wire [81:0] m2_product_w;
    wire [9:0] m2_exponent_w;
    wire [32:0] m2_q31_w;
    wire [47:0] n1_mantissa_w;
    wire [9:0] n1_exponent_w;
    wire [9:0] n1_key_w;
    wire [17:0] local_offset_w;
    wire [81:0] m3_product_w;
    wire [9:0] m3_exponent_w;
    wire [32:0] m3_q31_w;
    wire [47:0] n2_mantissa_w;
    wire [9:0] n2_exponent_w;
    wire [9:0] n2_key_w;
    reg [57:0] first_local_r;
    reg [57:0] local_x_r;
    reg [57:0] local_y_r;
    reg [57:0] sum_r;
    wire [81:0] a2_sum_w;
    wire [9:0] a2_exponent_w;
    wire [0:0] a2_passthrough_w;
    wire [47:0] n3_mantissa_w;
    wire [9:0] n3_exponent_w;
    wire [9:0] n3_key_w;
    wire [57:0] gx_w;
    wire [6:0] gx_write_clock_w;
    wire [6:0] gx_read_clock_w;
    wire [57:0] gy_w;
    wire [6:0] gy_write_clock_w;
    wire [6:0] gy_read_clock_w;
    wire [57:0] s_w;
    wire [6:0] s_write_clock_w;
    wire [6:0] s_read_clock_w;
    wire [9:0] start_candidate_w;
    wire [10:0] gx_key_w;
    wire [6:0] gx_key_write_clock_w;
    wire [6:0] gx_key_read_clock_w;
    wire [10:0] gy_key_w;
    wire [6:0] gy_key_write_clock_w;
    wire [6:0] gy_key_read_clock_w;
    wire [10:0] s_key_w;
    wire [6:0] s_key_write_clock_w;
    wire [6:0] s_key_read_clock_w;
    reg [9:0] final01_r;
    reg [0:0] final_any01_r;
    reg [9:0] final_common_r;
    wire [7:0] tag_w;
    wire [6:0] tag_write_clock_w;
    wire [6:0] tag_read_clock_w;
    wire unused_w;
    assign p0_fp_w = row_values_i[0 +:32];
    assign p0_fp_exponent_w = p0_fp_w[30:23];
    assign p0_fp_magnitude_w = {(|p0_fp_exponent_w),p0_fp_w[22:0]};
    assign p0_length_w = (|p0_fp_magnitude_w[23:16]) ?
        5'd16+{1'b0,bit_length_eight(p0_fp_magnitude_w[23:16])} :
        (|p0_fp_magnitude_w[15:8]) ? 5'd8+{1'b0,bit_length_eight(p0_fp_magnitude_w[15:8])} :
        {1'b0,bit_length_eight(p0_fp_magnitude_w[7:0])};
    assign p0_fp_physical_w = ((|p0_fp_exponent_w) ? {2'b0,p0_fp_exponent_w} : 10'd1)-10'd150;
    assign p0_fp_normal_w = p0_fp_magnitude_w == 24'b0 ? 10'b0 :
        (|p0_fp_exponent_w) ? {2'b0,p0_fp_exponent_w}-10'd173 : {5'b0,p0_length_w}-10'd196;
    assign p0_fp_signed_w = p0_fp_w[31] ? -{24'b0,p0_fp_magnitude_w} : {24'b0,p0_fp_magnitude_w};
    edrv32_gpu2_tile_fixed_pack48 u_p0 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .mantissa_i(phase_w ? s_w[47:0] : p0_fp_signed_w),
                .exponent_i(phase_w ? s_w[57:48] : p0_fp_physical_w),
                .common_exponent_i(phase_w ? final_common_r : p0_fp_normal_w),
                .mantissa_o(p0_mantissa_w),
                .exponent_o(p0_exponent_w)
    );
    assign input0_write_clock_w = clock_r - 7'd4;
    assign input0_read_clock_w = clock_r - 7'd5;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(59),
                .ROWS(16)) u_input0 (
        .clk_i(clk_i),
                .write_i(valid_r[3] && !gpu_stop_i),
                .write_row_i(input0_write_clock_w[6:1]),
                .data_i({(|p0_mantissa_w),p0_exponent_w,p0_mantissa_w}),
                .read_row_i(input0_read_clock_w[6:1]),
                .data_o(input0_w)
    );
    assign p1_fp_w = row_values_i[32 +:32];
    assign p1_fp_exponent_w = p1_fp_w[30:23];
    assign p1_fp_magnitude_w = {(|p1_fp_exponent_w),p1_fp_w[22:0]};
    assign p1_length_w = (|p1_fp_magnitude_w[23:16]) ?
        5'd16+{1'b0,bit_length_eight(p1_fp_magnitude_w[23:16])} :
        (|p1_fp_magnitude_w[15:8]) ? 5'd8+{1'b0,bit_length_eight(p1_fp_magnitude_w[15:8])} :
        {1'b0,bit_length_eight(p1_fp_magnitude_w[7:0])};
    assign p1_fp_physical_w = ((|p1_fp_exponent_w) ? {2'b0,p1_fp_exponent_w} : 10'd1)-10'd150;
    assign p1_fp_normal_w = p1_fp_magnitude_w == 24'b0 ? 10'b0 :
        (|p1_fp_exponent_w) ? {2'b0,p1_fp_exponent_w}-10'd173 : {5'b0,p1_length_w}-10'd196;
    assign p1_fp_signed_w = p1_fp_w[31] ? -{24'b0,p1_fp_magnitude_w} : {24'b0,p1_fp_magnitude_w};
    edrv32_gpu2_tile_fixed_pack48 u_p1 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .mantissa_i(phase_w ? gx_w[47:0] : p1_fp_signed_w),
                .exponent_i(phase_w ? gx_w[57:48] : p1_fp_physical_w),
                .common_exponent_i(phase_w ? final_common_r : p1_fp_normal_w),
                .mantissa_o(p1_mantissa_w),
                .exponent_o(p1_exponent_w)
    );
    assign input1_write_clock_w = clock_r - 7'd4;
    assign input1_read_clock_w = clock_r - 7'd5;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(59),
                .ROWS(16)) u_input1 (
        .clk_i(clk_i),
                .write_i(valid_r[3] && !gpu_stop_i),
                .write_row_i(input1_write_clock_w[6:1]),
                .data_i({(|p1_mantissa_w),p1_exponent_w,p1_mantissa_w}),
                .read_row_i(input1_read_clock_w[6:1]),
                .data_o(input1_w)
    );
    assign p2_fp_w = row_values_i[64 +:32];
    assign p2_fp_exponent_w = p2_fp_w[30:23];
    assign p2_fp_magnitude_w = {(|p2_fp_exponent_w),p2_fp_w[22:0]};
    assign p2_length_w = (|p2_fp_magnitude_w[23:16]) ?
        5'd16+{1'b0,bit_length_eight(p2_fp_magnitude_w[23:16])} :
        (|p2_fp_magnitude_w[15:8]) ? 5'd8+{1'b0,bit_length_eight(p2_fp_magnitude_w[15:8])} :
        {1'b0,bit_length_eight(p2_fp_magnitude_w[7:0])};
    assign p2_fp_physical_w = ((|p2_fp_exponent_w) ? {2'b0,p2_fp_exponent_w} : 10'd1)-10'd150;
    assign p2_fp_normal_w = p2_fp_magnitude_w == 24'b0 ? 10'b0 :
        (|p2_fp_exponent_w) ? {2'b0,p2_fp_exponent_w}-10'd173 : {5'b0,p2_length_w}-10'd196;
    assign p2_fp_signed_w = p2_fp_w[31] ? -{24'b0,p2_fp_magnitude_w} : {24'b0,p2_fp_magnitude_w};
    edrv32_gpu2_tile_fixed_pack48 u_p2 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .mantissa_i(phase_w ? gy_w[47:0] : p2_fp_signed_w),
                .exponent_i(phase_w ? gy_w[57:48] : p2_fp_physical_w),
                .common_exponent_i(phase_w ? final_common_r : p2_fp_normal_w),
                .mantissa_o(p2_mantissa_w),
                .exponent_o(p2_exponent_w)
    );
    assign input2_write_clock_w = clock_r - 7'd4;
    assign input2_read_clock_w = clock_r - 7'd5;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(59),
                .ROWS(16)) u_input2 (
        .clk_i(clk_i),
                .write_i(valid_r[3] && !gpu_stop_i),
                .write_row_i(input2_write_clock_w[6:1]),
                .data_i({(|p2_mantissa_w),p2_exponent_w,p2_mantissa_w}),
                .read_row_i(input2_read_clock_w[6:1]),
                .data_o(input2_w)
    );
    always @(posedge clk_i) begin
        if (valid_r[3]) begin
            common01_r <= p0_mantissa_w == 48'b0 ? p1_exponent_w :
                (p1_mantissa_w == 48'b0 || $signed(p0_exponent_w) > $signed(p1_exponent_w) ?
            p0_exponent_w : p1_exponent_w);
            third_exponent_r <= p2_exponent_w; any01_r <= |{p0_mantissa_w,p1_mantissa_w};
            third_nonzero_r <= |p2_mantissa_w;
        end
        if (valid_r[4]) common_r <= !any01_r ? (third_nonzero_r ? third_exponent_r : 10'b0) :
            (!third_nonzero_r || $signed(common01_r) > $signed(third_exponent_r) ?
            common01_r : third_exponent_r);
    end
    edrv32_gpu2_tile_fixed_pack48 u_p3 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .mantissa_i(input0_w[47:0]),
                .exponent_i(input0_w[57:48]),
                .common_exponent_i(common_r),
                .mantissa_o(p3_mantissa_w),
                .exponent_o(p3_exponent_w)
    );
    assign v0_write_clock_w = clock_r - 7'd10;
    assign v0_read_clock_w = clock_r - 7'd50;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(58),
                .ROWS(64)) u_v0 (
        .clk_i(clk_i),
                .write_i(valid_r[9] && !gpu_stop_i),
                .write_row_i(v0_write_clock_w[6:1]),
                .data_i({p3_exponent_w,p3_mantissa_w}),
                .read_row_i(v0_read_clock_w[6:1]),
                .data_o(v0_w)
    );
    edrv32_gpu2_tile_fixed_add u_a0 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .bf_i(1'b1),
                .difference_i(1'b1),
                .subtract_i(1'b1),
                .a_i(phase_w ? {{34{input2_w[47]}},input2_w[47:0]} : {{34{input1_w[47]}},
            input1_w[47:0]}),
                .b_i({{34{input0_w[47]}},input0_w[47:0]}),
                .exponent_a_i(phase_w ? input2_w[57:48] : input1_w[57:48]),
                .exponent_b_i(input0_w[57:48]),
                .common_exponent_i(common_r),
                .sum_o(a0_sum_w),
                .exponent_o(a0_exponent_w),
                .passthrough_o(a0_passthrough_w)
    );
    always @(posedge clk_i) begin
        if (valid_r[7]) first_difference_r <= a0_sum_w[48:0];
        if (valid_r[8]) begin d1_r <= first_difference_r; d2_r <= a0_sum_w[48:0];
            difference_exponent_r <= a0_exponent_w; end
    end
    assign geometry_write_clock_w = clock_r - 7'd0;
    assign geometry_read_clock_w = clock_r - 7'd9;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(72),
                .ROWS(16)) u_geometry (
        .clk_i(clk_i),
                .write_i(accept_w && !gpu_stop_i),
                .write_row_i(geometry_write_clock_w[6:1]),
                .data_i({dy2_i,dx2_i,dy1_i,dx1_i}),
                .read_row_i(geometry_read_clock_w[6:1]),
                .data_o(geometry_w)
    );
    assign inverse_write_clock_w = clock_r - 7'd0;
    assign inverse_read_clock_w = clock_r - 7'd21;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(42),
                .ROWS(16)) u_inverse (
        .clk_i(clk_i),
                .write_i(accept_w && !gpu_stop_i),
                .write_row_i(inverse_write_clock_w[6:1]),
                .data_i({inverse_exponent_i,inverse_i}),
                .read_row_i(inverse_read_clock_w[6:1]),
                .data_o(inverse_w)
    );
    assign offset_write_clock_w = clock_r - 7'd0;
    assign offset_read_clock_w = clock_r - 7'd31;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(36),
                .ROWS(16)) u_offset (
        .clk_i(clk_i),
                .write_i(accept_w && !gpu_stop_i),
                .write_row_i(offset_write_clock_w[6:1]),
                .data_i({offset_y_i,offset_x_i}),
                .read_row_i(offset_read_clock_w[6:1]),
                .data_o(offset_w)
    );
    assign m0_b_w = phase_w ? geometry_w[17:0] : geometry_w[71:54];
    edrv32_gpu2_tile_fixed_multiply u_m0 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .a_i(phase_w ? d2_r : d1_r),
                .b_i({{15{m0_b_w[17]}},m0_b_w}),
                .exponent_a_i(difference_exponent_r+10'd4),
                .exponent_b_i(10'b0),
                .product_o(m0_product_w),
                .exponent_o(m0_exponent_w),
                .q31_o(m0_q31_w)
    );
    assign m1_b_w = phase_w ? geometry_w[53:36] : geometry_w[35:18];
    edrv32_gpu2_tile_fixed_multiply u_m1 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .a_i(phase_w ? d1_r : d2_r),
                .b_i({{15{m1_b_w[17]}},m1_b_w}),
                .exponent_a_i(difference_exponent_r+10'd4),
                .exponent_b_i(10'b0),
                .product_o(m1_product_w),
                .exponent_o(m1_exponent_w),
                .q31_o(m1_q31_w)
    );
    edrv32_gpu2_tile_fixed_add u_a1 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .bf_i(1'b0),
                .difference_i(1'b0),
                .subtract_i(1'b1),
                .a_i(m0_product_w),
                .b_i(m1_product_w),
                .exponent_a_i(m0_exponent_w),
                .exponent_b_i(m1_exponent_w),
                .common_exponent_i(10'b0),
                .sum_o(a1_sum_w),
                .exponent_o(a1_exponent_w),
                .passthrough_o(a1_passthrough_w)
    );
    edrv32_gpu2_tile_fixed_normalize48 u_n0 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .passthrough_i(1'b0),
                .mantissa_i(a1_sum_w),
                .exponent_i(a1_exponent_w),
                .mantissa_o(n0_mantissa_w),
                .exponent_o(n0_exponent_w),
                .key_o(n0_key_w)
    );
    edrv32_gpu2_tile_fixed_multiply u_m2 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .a_i({n0_mantissa_w[47],n0_mantissa_w}),
                .b_i({1'b0,inverse_w[31:0]}),
                .exponent_a_i(n0_exponent_w),
                .exponent_b_i(inverse_w[41:32]),
                .product_o(m2_product_w),
                .exponent_o(m2_exponent_w),
                .q31_o(m2_q31_w)
    );
    edrv32_gpu2_tile_fixed_normalize48 u_n1 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .passthrough_i(1'b0),
                .mantissa_i(m2_product_w),
                .exponent_i(m2_exponent_w),
                .mantissa_o(n1_mantissa_w),
                .exponent_o(n1_exponent_w),
                .key_o(n1_key_w)
    );
    assign local_offset_w = phase_w ? offset_w[35:18] : offset_w[17:0];
    edrv32_gpu2_tile_fixed_multiply u_m3 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .a_i({n1_mantissa_w[47],n1_mantissa_w}),
                .b_i({{15{local_offset_w[17]}},local_offset_w}),
                .exponent_a_i(n1_exponent_w),
                .exponent_b_i(-10'd4),
                .product_o(m3_product_w),
                .exponent_o(m3_exponent_w),
                .q31_o(m3_q31_w)
    );
    edrv32_gpu2_tile_fixed_normalize48 u_n2 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .passthrough_i(1'b0),
                .mantissa_i(m3_product_w),
                .exponent_i(m3_exponent_w),
                .mantissa_o(n2_mantissa_w),
                .exponent_o(n2_exponent_w),
                .key_o(n2_key_w)
    );
    always @(posedge clk_i) begin
        if (valid_r[41]) first_local_r <= {n2_exponent_w,n2_mantissa_w};
        if (valid_r[42]) begin local_x_r <= first_local_r;
            local_y_r <= {n2_exponent_w,n2_mantissa_w}; end
    end
    always @(posedge clk_i) begin
        if (valid_r[49]) sum_r <= {n3_exponent_w,n3_mantissa_w};
    end
    edrv32_gpu2_tile_fixed_add u_a2 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .bf_i(1'b1),
                .difference_i(1'b0),
                .subtract_i(1'b0),
                .a_i(phase_w ? {{34{v0_w[47]}},v0_w[47:0]} : {{34{local_x_r[47]}},local_x_r[47:0]}),
                .b_i(phase_w ? {{34{sum_r[47]}},sum_r[47:0]} : {{34{local_y_r[47]}},
            local_y_r[47:0]}),
                .exponent_a_i(phase_w ? v0_w[57:48] : local_x_r[57:48]),
                .exponent_b_i(phase_w ? sum_r[57:48] : local_y_r[57:48]),
                .common_exponent_i(10'b0),
                .sum_o(a2_sum_w),
                .exponent_o(a2_exponent_w),
                .passthrough_o(a2_passthrough_w)
    );
    edrv32_gpu2_tile_fixed_normalize48 u_n3 (
        .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .passthrough_i(a2_passthrough_w),
                .mantissa_i(a2_sum_w),
                .exponent_i(a2_exponent_w),
                .mantissa_o(n3_mantissa_w),
                .exponent_o(n3_exponent_w),
                .key_o(n3_key_w)
    );
    assign gx_write_clock_w = clock_r - 7'd32;
    assign gx_read_clock_w = clock_r - 7'd60;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(58),
                .ROWS(16)) u_gx (
        .clk_i(clk_i),
                .write_i(valid_r[31] && !gpu_stop_i),
                .write_row_i(gx_write_clock_w[6:1]),
                .data_i({n1_exponent_w,n1_mantissa_w}),
                .read_row_i(gx_read_clock_w[6:1]),
                .data_o(gx_w)
    );
    assign gy_write_clock_w = clock_r - 7'd33;
    assign gy_read_clock_w = clock_r - 7'd60;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(58),
                .ROWS(16)) u_gy (
        .clk_i(clk_i),
                .write_i(valid_r[32] && !gpu_stop_i),
                .write_row_i(gy_write_clock_w[6:1]),
                .data_i({n1_exponent_w,n1_mantissa_w}),
                .read_row_i(gy_read_clock_w[6:1]),
                .data_o(gy_w)
    );
    assign s_write_clock_w = clock_r - 7'd57;
    assign s_read_clock_w = clock_r - 7'd60;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(58),
                .ROWS(16)) u_s (
        .clk_i(clk_i),
                .write_i(valid_r[56] && !gpu_stop_i),
                .write_row_i(s_write_clock_w[6:1]),
                .data_i({n3_exponent_w,n3_mantissa_w}),
                .read_row_i(s_read_clock_w[6:1]),
                .data_o(s_w)
    );
    assign start_candidate_w = n3_key_w-10'd47;
    assign gx_key_write_clock_w = clock_r - 7'd32;
    assign gx_key_read_clock_w = clock_r - 7'd58;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(11),
                .ROWS(16)) u_gx_key (
        .clk_i(clk_i),
                .write_i(valid_r[31] && !gpu_stop_i),
                .write_row_i(gx_key_write_clock_w[6:1]),
                .data_i({(|n1_mantissa_w),n1_exponent_w}),
                .read_row_i(gx_key_read_clock_w[6:1]),
                .data_o(gx_key_w)
    );
    assign gy_key_write_clock_w = clock_r - 7'd33;
    assign gy_key_read_clock_w = clock_r - 7'd58;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(11),
                .ROWS(16)) u_gy_key (
        .clk_i(clk_i),
                .write_i(valid_r[32] && !gpu_stop_i),
                .write_row_i(gy_key_write_clock_w[6:1]),
                .data_i({(|n1_mantissa_w),n1_exponent_w}),
                .read_row_i(gy_key_read_clock_w[6:1]),
                .data_o(gy_key_w)
    );
    assign s_key_write_clock_w = clock_r - 7'd57;
    assign s_key_read_clock_w = clock_r - 7'd58;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(11),
                .ROWS(16)) u_s_key (
        .clk_i(clk_i),
                .write_i(valid_r[56] && !gpu_stop_i),
                .write_row_i(s_key_write_clock_w[6:1]),
                .data_i({(|n3_mantissa_w),start_candidate_w}),
                .read_row_i(s_key_read_clock_w[6:1]),
                .data_o(s_key_w)
    );
    always @(posedge clk_i) begin
        if (valid_r[58]) begin
            final01_r <= !gx_key_w[10] ? gy_key_w[9:0] :
                (!gy_key_w[10] || $signed(gx_key_w[9:0]) > $signed(gy_key_w[9:0]) ?
            gx_key_w[9:0] : gy_key_w[9:0]);
            final_any01_r <= gx_key_w[10] || gy_key_w[10]; end
        if (valid_r[59]) final_common_r <= !final_any01_r ? (s_key_w[10] ? s_key_w[9:0] : 10'b0) :
            (!s_key_w[10] || $signed(final01_r) > $signed(s_key_w[9:0]) ? final01_r : s_key_w[9:0]);
    end
    assign tag_write_clock_w = clock_r - 7'd0;
    assign tag_read_clock_w = clock_r - 7'd64;
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(8),
                .ROWS(64)) u_tag (
        .clk_i(clk_i),
                .write_i(accept_w && !gpu_stop_i),
                .write_row_i(tag_write_clock_w[6:1]),
                .data_i(row_tag_i),
                .read_row_i(tag_read_clock_w[6:1]),
                .data_o(tag_w)
    );
    assign plane_tag_o = tag_w;
    assign plane_start_o = p0_mantissa_w;
    assign plane_gx_o = p1_mantissa_w;
    assign plane_gy_o = p2_mantissa_w;
    assign plane_exponent_o = p0_exponent_w;
    assign unused_w = ^{p1_exponent_w,p2_exponent_w,input0_w[58],input1_w[58],input2_w[58],
            a0_sum_w[81:49],a0_passthrough_w,a1_passthrough_w,n0_key_w,n1_key_w,n2_key_w,
            m0_q31_w,m1_q31_w,m2_q31_w,m3_q31_w,input0_write_clock_w[0],input0_read_clock_w[0],
            input1_write_clock_w[0],input1_read_clock_w[0],input2_write_clock_w[0],
            input2_read_clock_w[0],v0_write_clock_w[0],v0_read_clock_w[0],
            geometry_write_clock_w[0],geometry_read_clock_w[0],inverse_write_clock_w[0],
            inverse_read_clock_w[0],offset_write_clock_w[0],offset_read_clock_w[0],
            gx_write_clock_w[0],gx_read_clock_w[0],gy_write_clock_w[0],gy_read_clock_w[0],
            s_write_clock_w[0],s_read_clock_w[0],gx_key_write_clock_w[0],
            gx_key_read_clock_w[0],gy_key_write_clock_w[0],gy_key_read_clock_w[0],
            s_key_write_clock_w[0],s_key_read_clock_w[0],tag_write_clock_w[0],tag_read_clock_w[0]};
endmodule
