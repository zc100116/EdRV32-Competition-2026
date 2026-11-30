// File: edrv32_gpu2_tile_fixed_front.v
// Spec: gpu-v2-spec 2.6/2.7; G2-08 B1 common setup front end.
// Description: Fixed 30/32-clock frames share one exact multiply and one raw add.
//              Ten geometry operations, Q31 reciprocal, fixed-field context RFs.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_fixed_front (
    input wire clk_i,
    input wire rst_n_i,
    input wire header_valid_i,
    output wire header_ready_o,
    input wire [3:0] header_context_i,
    input wire [5:0] header_frame_i,
    input wire [17:0] header_dx1_i,
    input wire [17:0] header_dy1_i,
    input wire [17:0] header_dx2_i,
    input wire [17:0] header_dy2_i,
    input wire [17:0] header_offset_x_i,
    input wire [17:0] header_offset_y_i,
    input wire [6:0] header_tile_x_i,
    input wire [6:0] header_tile_y_i,
    input wire header_clockwise_i,
    output wire orientation_valid_o,
    output wire [3:0] orientation_context_o,
    output wire orientation_back_o,
    output wire orientation_degenerate_o,
    output wire orientation_swapped_o,
    output wire geometry_valid_o,
    output wire [3:0] geometry_context_o,
    output wire geometry_degenerate_o,
    output wire inverse_valid_o,
    output wire [3:0] inverse_context_o,
    output wire [17:0] dx1_o,
    output wire [17:0] dy1_o,
    output wire [17:0] dx2_o,
    output wire [17:0] dy2_o,
    output wire [17:0] offset_x_o,
    output wire [17:0] offset_y_o,
    output wire [13:0] tile_relative_o,
    output wire [31:0] inverse_o,
    output wire [9:0] inverse_exponent_o,
    output wire [36:0] edge0_o,
    output wire [36:0] edge1_o,
    output wire [36:0] edge2_o,
    output wire [21:0] step_x0_o,
    output wire [21:0] step_y0_o,
    output wire [21:0] step_x1_o,
    output wire [21:0] step_y1_o,
    output wire [21:0] step_x2_o,
    output wire [21:0] step_y2_o,
    output wire [2:0] top_left_o,
    input wire offset_valid_i,
    output wire offset_ready_o,
    input wire [48:0] offset_a_i,
    input wire [32:0] offset_b_i,
    output wire offset_result_valid_o,
    output wire [81:0] offset_product_o,
    output wire busy_o,
    input wire gpu_stop_i
);
    reg [5:0] phase_r;
    reg [5:0] frame_r;
    reg [41:0] valid_r;
    reg [3:0] current_context_r;
    reg [3:0] previous_context_r;
    reg offset_pending_r;
    reg offset_busy_r;
    reg [5:0] offset_return_r;
    reg [48:0] offset_a_r;
    reg [32:0] offset_b_r;
    reg [17:0] second_dx_r;
    reg [17:0] first_dy_r;
    reg clockwise_r;
    reg [35:0] first_product_r;
    reg [35:0] second_product_r;
    reg [36:0] absolute_area_r;
    wire accept_w;
    wire offset_accept_w;
    wire offset_issue_w;
    assign header_ready_o = phase_r == 6'b0 && !gpu_stop_i;
    assign accept_w = header_valid_i && header_ready_o;
    assign offset_ready_o = !offset_busy_r && !gpu_stop_i;
    assign offset_accept_w = offset_valid_i && offset_ready_o;
    assign offset_issue_w = offset_pending_r && (phase_r == 6'd2 || phase_r == 6'd3)
        && !gpu_stop_i;
    assign offset_result_valid_o = offset_return_r[5] && !gpu_stop_i;
    assign busy_o = (|valid_r) || offset_busy_r;
    assign orientation_valid_o = valid_r[8] && !gpu_stop_i;
    assign orientation_context_o = current_context_r;
    assign geometry_valid_o = valid_r[37] && !gpu_stop_i;
    assign geometry_context_o = previous_context_r;
    assign inverse_valid_o = valid_r[41] && !gpu_stop_i;
    assign inverse_context_o = previous_context_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            phase_r <= 6'b0; frame_r <= 6'd30; valid_r <= 42'b0;
            offset_pending_r <= 1'b0; offset_busy_r <= 1'b0; offset_return_r <= 6'b0;
        end else if (gpu_stop_i) begin
            phase_r <= 6'b0; frame_r <= 6'd30; valid_r <= 42'b0;
            offset_pending_r <= 1'b0; offset_busy_r <= 1'b0; offset_return_r <= 6'b0;
        end else begin
            phase_r <= phase_r == frame_r-6'd1 ? 6'b0 : phase_r+6'd1;
            if (accept_w) frame_r <= header_frame_i;
            valid_r <= {valid_r[40:0],accept_w};
            offset_return_r <= {offset_return_r[4:0],offset_issue_w};
            if (offset_accept_w) begin offset_pending_r <= 1'b1; offset_busy_r <= 1'b1; end
            else if (offset_issue_w) offset_pending_r <= 1'b0;
            if (offset_result_valid_o) offset_busy_r <= 1'b0;
        end
    end
    always @(posedge clk_i) begin
        // Only two 30/32-clock epochs overlap the 42-clock common pipeline.
        if (phase_r == 6'b0) begin
            current_context_r <= header_context_i;
            previous_context_r <= current_context_r;
        end
        if (accept_w) begin
            second_dx_r <= header_dx2_i;
            first_dy_r <= header_dy1_i;
            clockwise_r <= header_clockwise_i;
        end
        if (offset_accept_w) begin offset_a_r <= offset_a_i; offset_b_r <= offset_b_i; end
    end
    wire [122:0] header_w;
    wire [3:0] header_read_context_w;
    wire [36:0] absolute_area_w;
    wire [38:0] flags_w;
    wire [3:0] flags_read_context_w;
    wire [36:0] edge0_w;
    wire [3:0] edge0_read_context_w;
    wire [36:0] edge02_w;
    wire [3:0] edge02_read_context_w;
    wire [36:0] edge1_w;
    wire [3:0] edge1_read_context_w;
    wire [31:0] mantissa_w;
    wire [3:0] mantissa_read_context_w;
    wire [31:0] seed_w;
    wire [3:0] seed_read_context_w;
    wire [31:0] newton_y_w;
    wire [3:0] newton_y_read_context_w;
    wire [9:0] exponent_w;
    wire [3:0] exponent_read_context_w;
    wire [31:0] area_mantissa_w;
    wire [31:0] area_seed_w;
    wire [9:0] area_exponent_w;
    wire [81:0] multiply_product_w;
    wire [9:0] multiply_exponent_w;
    wire [32:0] multiply_q31_w;
    wire [81:0] add_sum_w;
    wire [9:0] add_exponent_w;
    wire [0:0] add_passthrough_w;
    wire [48:0] mul_a_w;
    wire [32:0] mul_b_w;
    wire [81:0] add_a_w;
    wire [81:0] add_b_w;
    wire [17:0] raster_px_w;
    wire [17:0] raster_py_w;
    wire [17:0] header_dx1_w;
    wire [17:0] header_dy1_w;
    wire [17:0] header_dx2_w;
    wire [17:0] header_dy2_w;
    reg [31:0] area_mantissa_r;
    reg [31:0] area_seed_r;
    reg [9:0] area_exponent_r;
    wire unused_area_valid_w;
    wire [36:0] first_edge_w;
    wire [36:0] other_edge_w;
    wire [17:0] edge_dx0_w;
    wire [17:0] edge_dy0_w;
    wire [17:0] edge_dx1_w;
    wire [17:0] edge_dy1_w;
    wire [17:0] edge_dx2_w;
    wire [17:0] edge_dy2_w;
    wire unused_w;
    assign header_read_context_w = ({4{valid_r[8]}}&current_context_r) |
            ({4{valid_r[9]}}&current_context_r) | ({4{valid_r[18]}}&current_context_r) |
            ({4{valid_r[19]}}&current_context_r) | ({4{valid_r[36]}}&previous_context_r);
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(123),
        .ROWS(16)) u_header (
        .clk_i(clk_i),
        .write_i(accept_w && !gpu_stop_i),
        .write_row_i({2'b0,header_context_i}),
        .data_i({header_clockwise_i,header_tile_y_i,header_tile_x_i,header_offset_y_i,
            header_offset_x_i,header_dy2_i,header_dx2_i,header_dy1_i,header_dx1_i}),
        .read_row_i({2'b0,header_read_context_w}),
        .data_o(header_w)
    );
    assign absolute_area_w = add_sum_w[36] ? -add_sum_w[36:0] : add_sum_w[36:0];
    assign orientation_back_o = !add_sum_w[36] != clockwise_r;
    assign orientation_swapped_o = add_sum_w[36];
    assign orientation_degenerate_o = add_sum_w[36:0] == 37'b0;
    always @(posedge clk_i) begin
        if (valid_r[8]) absolute_area_r <= absolute_area_w;
        if (valid_r[5] || valid_r[15] || valid_r[25]) first_product_r <= multiply_product_w[35:0];
        if (valid_r[16] || valid_r[26]) second_product_r <= multiply_product_w[35:0];
    end
    assign flags_read_context_w = ({4{valid_r[28]}}&current_context_r) |
            ({4{valid_r[30]}}&(phase_r == 6'd31 ? current_context_r : previous_context_r)) |
            ({4{valid_r[36]}}&previous_context_r);
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(39),
        .ROWS(16)) u_flags (
        .clk_i(clk_i),
        .write_i(valid_r[8] && !gpu_stop_i),
        .write_row_i({2'b0,current_context_r}),
        .data_i({(add_sum_w[36:0] == 37'b0),add_sum_w[36],absolute_area_w}),
        .read_row_i({2'b0,flags_read_context_w}),
        .data_o(flags_w)
    );
    assign edge0_read_context_w = ({4{valid_r[28]}}&current_context_r) |
            ({4{valid_r[30]}}&(phase_r == 6'd31 ? current_context_r : previous_context_r)) |
            ({4{valid_r[36]}}&previous_context_r);
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(37),
        .ROWS(16)) u_edge0 (
        .clk_i(clk_i),
        .write_i(valid_r[19] && !gpu_stop_i),
        .write_row_i({2'b0,current_context_r}),
        .data_i(add_sum_w[36:0]),
        .read_row_i({2'b0,edge0_read_context_w}),
        .data_o(edge0_w)
    );
    assign edge02_read_context_w = ({4{valid_r[30]}}&(phase_r == 6'd31 ? current_context_r :
            previous_context_r)) | ({4{valid_r[36]}}&previous_context_r);
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(37),
        .ROWS(16)) u_edge02 (
        .clk_i(clk_i),
        .write_i(valid_r[29] && !gpu_stop_i),
        .write_row_i({2'b0,current_context_r}),
        .data_i(add_sum_w[36:0]),
        .read_row_i({2'b0,edge02_read_context_w}),
        .data_o(edge02_w)
    );
    assign edge1_read_context_w = ({4{valid_r[36]}}&previous_context_r);
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(37),
        .ROWS(16)) u_edge1 (
        .clk_i(clk_i),
        .write_i(valid_r[33] && !gpu_stop_i),
        .write_row_i({2'b0,previous_context_r}),
        .data_i(add_sum_w[36:0]),
        .read_row_i({2'b0,edge1_read_context_w}),
        .data_o(edge1_w)
    );
    assign mantissa_read_context_w = ({4{valid_r[26]}}&current_context_r);
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(32),
        .ROWS(16)) u_mantissa (
        .clk_i(clk_i),
        .write_i(valid_r[13] && !gpu_stop_i),
        .write_row_i({2'b0,current_context_r}),
        .data_i(area_mantissa_r),
        .read_row_i({2'b0,mantissa_read_context_w}),
        .data_o(mantissa_w)
    );
    assign seed_read_context_w = ({4{valid_r[20]}}&current_context_r);
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(32),
        .ROWS(16)) u_seed (
        .clk_i(clk_i),
        .write_i(valid_r[13] && !gpu_stop_i),
        .write_row_i({2'b0,current_context_r}),
        .data_i(area_seed_r),
        .read_row_i({2'b0,seed_read_context_w}),
        .data_o(seed_w)
    );
    assign newton_y_read_context_w = ({4{valid_r[34]}}&previous_context_r);
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(32),
        .ROWS(16)) u_newton_y (
        .clk_i(clk_i),
        .write_i(valid_r[27] && !gpu_stop_i),
        .write_row_i({2'b0,current_context_r}),
        .data_i(multiply_q31_w[31:0]),
        .read_row_i({2'b0,newton_y_read_context_w}),
        .data_o(newton_y_w)
    );
    assign exponent_read_context_w = ({4{valid_r[40]}}&previous_context_r);
    edrv32_gpu2_tile_fixed_rf #(.WIDTH(10),
        .ROWS(16)) u_exponent (
        .clk_i(clk_i),
        .write_i(valid_r[13] && !gpu_stop_i),
        .write_row_i({2'b0,current_context_r}),
        .data_i(area_exponent_r),
        .read_row_i({2'b0,exponent_read_context_w}),
        .data_o(exponent_w)
    );
    edrv32_gpu2_tile_setup_area u_area (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(1'b1),
        .area_i(absolute_area_r),
        .write_valid_o(unused_area_valid_w),
        .write_mantissa_o(area_mantissa_w),
        .write_seed_o(area_seed_w),
        .write_exponent_o(area_exponent_w)
    );
    always @(posedge clk_i) begin
        area_mantissa_r <= area_mantissa_w; area_seed_r <= area_seed_w;
        area_exponent_r <= area_exponent_w;
    end
    assign header_dx1_w = header_w[17:0];
    assign header_dy1_w = header_w[35:18];
    assign header_dx2_w = header_w[53:36];
    assign header_dy2_w = header_w[71:54];
    assign raster_px_w = header_w[89:72]+{1'b0,header_w[114:108],10'b0};
    assign raster_py_w = header_w[107:90]+{1'b0,header_w[121:115],10'b0};
    assign mul_a_w = ({49{accept_w}}&{{31{header_dx1_i[17]}},header_dx1_i}) |
            ({49{valid_r[0]}}&{{31{second_dx_r[17]}},second_dx_r}) |
            ({49{valid_r[9]}}&{{31{header_dx1_w[17]}},header_dx1_w}) |
            ({49{valid_r[10]}}&{{31{header_dy1_w[17]}},header_dy1_w}) |
            ({49{valid_r[19]}}&{{31{header_dx2_w[17]}},header_dx2_w}) |
            ({49{valid_r[20]}}&{{31{header_dy2_w[17]}},header_dy2_w}) |
            ({49{valid_r[13]}}&{17'b0,area_mantissa_r}) | ({49{valid_r[21]}}&{17'b0,seed_w}) |
            ({49{valid_r[27]}}&{17'b0,mantissa_w}) | ({49{valid_r[35]}}&{17'b0,newton_y_w}) |
            ({49{offset_issue_w}}&offset_a_r);
    assign mul_b_w = ({33{accept_w}}&{{15{header_dy2_i[17]}},header_dy2_i}) |
            ({33{valid_r[0]}}&{{15{first_dy_r[17]}},first_dy_r}) |
            ({33{valid_r[9]}}&{{15{raster_py_w[17]}},raster_py_w}) |
            ({33{valid_r[10]}}&{{15{raster_px_w[17]}},raster_px_w}) |
            ({33{valid_r[19]}}&{{15{raster_py_w[17]}},raster_py_w}) |
            ({33{valid_r[20]}}&{{15{raster_px_w[17]}},raster_px_w}) | ({33{valid_r[13]}}&{1'b0,
            area_seed_r}) | ({33{valid_r[21]}}&add_sum_w[32:0]) | ({33{valid_r[27]}}&{1'b0,
            multiply_q31_w[31:0]}) | ({33{valid_r[35]}}&add_sum_w[32:0]) |
            ({33{offset_issue_w}}&offset_b_r);
    edrv32_gpu2_tile_fixed_multiply u_multiply (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .a_i(mul_a_w),
        .b_i(mul_b_w),
        .exponent_a_i(10'b0),
        .exponent_b_i(10'b0),
        .product_o(multiply_product_w),
        .exponent_o(multiply_exponent_w),
        .q31_o(multiply_q31_w)
    );
    assign offset_product_o = multiply_product_w;
    assign first_edge_w = flags_w[37] ? add_sum_w[36:0] : edge0_w;
    assign other_edge_w = flags_w[37] ? edge0_w : edge02_w;
    assign add_a_w = ({82{valid_r[6]}}&{{46{first_product_r[35]}},first_product_r}) |
            ({82{valid_r[17]}}&{{46{first_product_r[35]}},first_product_r}) |
            ({82{valid_r[27]}}&{{46{first_product_r[35]}},first_product_r}) |
            ({82{valid_r[19]}}&82'd4294967296) | ({82{valid_r[33]}}&82'd4294967296) |
            ({82{valid_r[29]}}&{{45{flags_w[36]}},flags_w[36:0]}) | ({82{valid_r[31]}}&add_sum_w);
    assign add_b_w = ({82{valid_r[6]}}&{{46{multiply_product_w[35]}},
            multiply_product_w[35:0]}) | ({82{valid_r[17]}}&{{46{second_product_r[35]}},
            second_product_r}) | ({82{valid_r[27]}}&{{46{second_product_r[35]}},
            second_product_r}) | ({82{valid_r[19]}}&{49'b0,multiply_q31_w}) |
            ({82{valid_r[33]}}&{49'b0,multiply_q31_w}) |
            ({82{valid_r[29]}}&{{45{first_edge_w[36]}},first_edge_w}) |
            ({82{valid_r[31]}}&{{45{other_edge_w[36]}},other_edge_w});
    edrv32_gpu2_tile_fixed_add u_add (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .bf_i(1'b0),
        .difference_i(1'b0),
        .subtract_i(!valid_r[31]),
        .a_i(add_a_w),
        .b_i(add_b_w),
        .exponent_a_i(10'b0),
        .exponent_b_i(10'b0),
        .common_exponent_i(10'b0),
        .sum_o(add_sum_w),
        .exponent_o(add_exponent_w),
        .passthrough_o(add_passthrough_w)
    );
    assign geometry_degenerate_o = flags_w[38];
    assign dx1_o = flags_w[37] ? header_dx2_w : header_dx1_w;
    assign dy1_o = flags_w[37] ? header_dy2_w : header_dy1_w;
    assign dx2_o = flags_w[37] ? header_dx1_w : header_dx2_w;
    assign dy2_o = flags_w[37] ? header_dy1_w : header_dy2_w;
    assign offset_x_o = header_w[89:72];
    assign offset_y_o = header_w[107:90];
    assign tile_relative_o = header_w[121:108];
    assign inverse_o = multiply_q31_w[31:0];
    assign inverse_exponent_o = exponent_w;
    assign edge0_o = flags_w[37] ? edge02_w : edge0_w;
    assign edge1_o = edge1_w;
    assign edge2_o = flags_w[37] ? -edge0_w : -edge02_w;
    assign edge_dx0_w = dx1_o;
    assign edge_dy0_w = dy1_o;
    assign step_x0_o = -{edge_dy0_w,4'b0};
    assign step_y0_o = {edge_dx0_w,4'b0};
    assign top_left_o[0] = edge_dy0_w[17] ||
        (edge_dy0_w == 18'b0 && !edge_dx0_w[17] && edge_dx0_w != 18'b0);
    assign edge_dx1_w = (dx2_o-dx1_o);
    assign edge_dy1_w = (dy2_o-dy1_o);
    assign step_x1_o = -{edge_dy1_w,4'b0};
    assign step_y1_o = {edge_dx1_w,4'b0};
    assign top_left_o[1] = edge_dy1_w[17] ||
        (edge_dy1_w == 18'b0 && !edge_dx1_w[17] && edge_dx1_w != 18'b0);
    assign edge_dx2_w = (-dx2_o);
    assign edge_dy2_w = (-dy2_o);
    assign step_x2_o = -{edge_dy2_w,4'b0};
    assign step_y2_o = {edge_dx2_w,4'b0};
    assign top_left_o[2] = edge_dy2_w[17] ||
        (edge_dy2_w == 18'b0 && !edge_dx2_w[17] && edge_dx2_w != 18'b0);
    assign unused_w = ^{multiply_product_w[81:36],multiply_exponent_w,
        multiply_q31_w[32],add_exponent_w,add_passthrough_w,add_sum_w[81:37],
        unused_area_valid_w,header_w[122]};
endmodule
