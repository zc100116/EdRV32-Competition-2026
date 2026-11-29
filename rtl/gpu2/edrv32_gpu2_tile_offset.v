// File: edrv32_gpu2_tile_offset.v
// Spec: gpu-v2-spec 2.9 PolygonOffset, exact finite FP32 factor/units and source48 slope.
// Description: Stream twenty-three signed64 chunks of O+1/2 at binary point -704.
//              Extract a bounded depth packet without a wide whole-record datapath or RAM.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_offset (
    input wire clk_i,
    input wire rst_n_i,
    input wire load_valid_i,
    output wire load_ready_o,
    input wire [3:0] load_context_i,
    input wire [47:0] load_gx_i,
    input wire [47:0] load_gy_i,
    input wire [9:0] load_exponent_i,
    input wire load_enable_i,
    input wire load_depth24_i,
    input wire [31:0] load_factor_i,
    input wire [31:0] load_units_i,
    output wire multiply_valid_o,
    input wire multiply_ready_i,
    output wire [3:0] multiply_context_o,
    output wire [48:0] multiply_a_o,
    output wire [32:0] multiply_b_o,
    input wire product_valid_i,
    input wire [81:0] product_i,
    output wire packet_valid_o,
    output wire [2:0] packet_mode_o,
    output wire [111:0] packet_a_o,
    output wire [23:0] packet_b_o,
    input wire gpu_stop_i
);
    localparam [3:0] S_IDLE = 4'd0;
    localparam [3:0] S_NORMAL = 4'd1;
    localparam [3:0] S_REQUEST = 4'd2;
    localparam [3:0] S_WAIT = 4'd3;
    localparam [3:0] S_PREPARE = 4'd4;
    localparam [3:0] S_STREAM = 4'd5;
    localparam [3:0] S_FLUSH = 4'd6;
    localparam [3:0] S_PACKET = 4'd7;
    localparam [3:0] S_OUTPUT = 4'd8;
    reg [3:0] state_r;
    reg [3:0] context_r;
    reg [47:0] slope_r;
    reg [9:0] exponent_r;
    reg depth24_r;
    reg [31:0] factor_r;
    reg [31:0] units_r;
    reg [95:0] scaled_slope_r;
    reg [10:0] slope_exponent_r;
    wire [47:0] abs_x_w;
    wire [47:0] abs_y_w;
    wire [23:0] factor_magnitude_w;
    wire [23:0] units_magnitude_w;
    wire [24:0] signed_units_w;
    wire [9:0] factor_exponent_w;
    wire [9:0] units_exponent_w;
    wire [11:0] product_exponent_w;
    wire [95:0] scaled_product_w;
    wire [11:0] slope_position_w;
    wire [11:0] units_position_w;
    wire [11:0] target_position_w;
    reg [191:0] slope_shifted_r;
    reg [127:0] units_shifted_r;
    reg [4:0] slope_start_r;
    reg [4:0] units_start_r;
    reg [10:0] target_r;
    reg [2:0] mode_r;
    reg [4:0] chunk_r;
    reg [1:0] carry_r;
    reg [63:0] slope_chunk_w;
    reg [63:0] units_chunk_w;
    wire half_w;
    wire [63:0] biased_units_w;
    wire [65:0] sum_w;
    reg stream_valid_r;
    reg [63:0] sum_chunk_r;
    reg [4:0] sum_index_r;
    reg delta_sign_r;
    reg biased_sign_r;
    wire [63:0] extract_chunk_w;
    reg [63:0] previous_chunk_r;
    wire [127:0] window_w;
    wire [127:0] shifted_window_w;
    reg [63:0] a_low_r;
    reg [47:0] a_high_r;
    wire [111:0] raw_a_w;
    wire [10:0] chunk_start_w;
    wire [10:0] chunk_end_w;
    wire [10:0] extract_end_w;
    reg [63:0] upper_mask_w;
    reg [63:0] remainder_mask_w;
    reg upper_or_r;
    reg upper_and_r;
    reg remainder_or_r;
    reg [31:0] integer_r;
    reg integer_or_r;
    reg integer_and_r;
    wire a_sign_w;
    wire a_overflow_w;
    wire [111:0] bounded_a_w;
    wire [32:0] offset_integer_w;
    wire [23:0] maximum_w;
    wire [9:0] normal_shift_w;
    reg [2:0] packet_mode_r;
    reg [111:0] packet_a_r;
    reg [23:0] packet_b_r;
    assign load_ready_o = state_r == S_IDLE;
    assign multiply_valid_o = state_r == S_REQUEST && !gpu_stop_i;
    assign multiply_context_o = context_r;
    assign multiply_a_o = {1'b0,slope_r};
    assign factor_magnitude_w = {(|factor_r[30:23]),factor_r[22:0]};
    assign units_magnitude_w = {(|units_r[30:23]),units_r[22:0]};
    assign multiply_b_o = factor_r[31] ? -{9'b0,factor_magnitude_w} :
        {9'b0,factor_magnitude_w};
    assign signed_units_w = units_r[31] ? -{1'b0,units_magnitude_w} :
        {1'b0,units_magnitude_w};
    assign factor_exponent_w = ((|factor_r[30:23]) ? {2'b0,factor_r[30:23]} :
        10'd1) - 10'd150;
    assign units_exponent_w = ((|units_r[30:23]) ? {2'b0,units_r[30:23]} :
        10'd1) - 10'd150;
    assign product_exponent_w = {{2{exponent_r[9]}},exponent_r} +
        {{2{factor_exponent_w[9]}},factor_exponent_w};
    assign scaled_product_w = (depth24_r ? {product_i[71:0],24'b0} :
        {{8{product_i[71]}},product_i[71:0],16'b0}) -
        {{24{product_i[71]}},product_i[71:0]};
    assign slope_position_w = {slope_exponent_r[10],slope_exponent_r} + 12'd704;
    assign units_position_w = {{2{units_exponent_w[9]}},units_exponent_w} + 12'd704;
    assign target_position_w = {{2{exponent_r[9]}},exponent_r} + 12'd704;
    assign abs_x_w = load_gx_i[47] ? -load_gx_i : load_gx_i;
    assign abs_y_w = load_gy_i[47] ? -load_gy_i : load_gy_i;
    assign packet_valid_o = state_r == S_OUTPUT && !gpu_stop_i;
    assign packet_mode_o = packet_mode_r;
    assign packet_a_o = packet_a_r;
    assign packet_b_o = packet_b_r;
    assign maximum_w = depth24_r ? 24'hffffff : 24'h00ffff;
    assign normal_shift_w = -exponent_r - 10'd1;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) state_r <= S_IDLE;
        else if (gpu_stop_i) state_r <= S_IDLE;
        else begin
            case (state_r)
                S_IDLE: if (load_valid_i) state_r <= load_enable_i ? S_REQUEST : S_NORMAL;
                S_NORMAL: state_r <= S_OUTPUT;
                S_REQUEST: if (multiply_ready_i) state_r <= S_WAIT;
                S_WAIT: if (product_valid_i) state_r <= S_PREPARE;
                S_PREPARE: state_r <= S_STREAM;
                S_STREAM: if (chunk_r == 5'd22) state_r <= S_FLUSH;
                S_FLUSH: state_r <= S_PACKET;
                S_PACKET: state_r <= S_OUTPUT;
                S_OUTPUT: state_r <= S_IDLE;
                default: begin end
            endcase
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) stream_valid_r <= 1'b0;
        else if (gpu_stop_i) stream_valid_r <= 1'b0;
        else stream_valid_r <= state_r == S_STREAM;
    end
    always @(posedge clk_i) begin
        if (load_valid_i && load_ready_o) begin
            context_r <= load_context_i; slope_r <= abs_x_w > abs_y_w ? abs_x_w : abs_y_w;
            exponent_r <= load_exponent_i; depth24_r <= load_depth24_i;
            factor_r <= load_factor_i; units_r <= load_units_i;
        end
        if (state_r == S_WAIT && product_valid_i) begin
            scaled_slope_r <= scaled_product_w;
            slope_exponent_r <= product_exponent_w[10:0];
        end
        if (state_r == S_PREPARE) begin
            slope_shifted_r <= {{96{scaled_slope_r[95]}},scaled_slope_r} << slope_position_w[5:0];
            units_shifted_r <= {{103{signed_units_w[24]}},signed_units_w} << units_position_w[5:0];
            slope_start_r <= slope_position_w[10:6]; units_start_r <= units_position_w[10:6];
            if ($signed(exponent_r) >= 10'sd0 && $signed(exponent_r) < 10'sd24)
                target_r <= 11'd704;
            else target_r <= target_position_w[10:0];
            if ($signed(exponent_r) < -10'sd85) mode_r <= 3'd3;
            else if (exponent_r[9]) mode_r <= 3'd0;
            else if (exponent_r < 10'd24) mode_r <= 3'd1;
            else mode_r <= 3'd2;
            chunk_r <= 5'b0; carry_r <= 2'b0;
        end else if (state_r == S_STREAM) begin
            chunk_r <= chunk_r + 5'd1;
            carry_r <= sum_w[65:64] + {1'b0,half_w && units_chunk_w[63]};
        end
        sum_chunk_r <= sum_w[63:0]; sum_index_r <= chunk_r;
    end
    always @(*) begin
        slope_chunk_w = {64{slope_shifted_r[191]}};
        if (chunk_r < slope_start_r) slope_chunk_w = 64'b0;
        else if (chunk_r == slope_start_r) slope_chunk_w = slope_shifted_r[63:0];
        else if (chunk_r == slope_start_r + 5'd1) slope_chunk_w = slope_shifted_r[127:64];
        else if (chunk_r == slope_start_r + 5'd2) slope_chunk_w = slope_shifted_r[191:128];
        units_chunk_w = {64{units_shifted_r[127]}};
        if (chunk_r < units_start_r) units_chunk_w = 64'b0;
        else if (chunk_r == units_start_r) units_chunk_w = units_shifted_r[63:0];
        else if (chunk_r == units_start_r + 5'd1) units_chunk_w = units_shifted_r[127:64];
    end
    assign half_w = chunk_r == 5'd10;
    assign biased_units_w = {units_chunk_w[63]^half_w,units_chunk_w[62:0]};
    assign sum_w = {2'b0,slope_chunk_w} + {2'b0,biased_units_w} + {64'b0,carry_r};
    assign extract_chunk_w = mode_r == 3'd3 && sum_index_r >= 5'd11 ?
        {64{delta_sign_r}} : sum_chunk_r;
    assign window_w = {extract_chunk_w,previous_chunk_r};
    assign shifted_window_w = window_w >> target_r[5:0];
    assign raw_a_w = {a_high_r,a_low_r};
    assign chunk_start_w = {sum_index_r,6'b0};
    assign chunk_end_w = chunk_start_w + 11'd64;
    assign extract_end_w = target_r + 11'd112;
    always @(*) begin
        upper_mask_w = 64'b0;
        if (chunk_start_w >= extract_end_w) upper_mask_w = 64'hffffffffffffffff;
        else if (chunk_end_w > extract_end_w)
            upper_mask_w = 64'hffffffffffffffff << extract_end_w[5:0];
        remainder_mask_w = 64'b0;
        if (target_r >= chunk_end_w) remainder_mask_w = 64'hffffffffffffffff;
        else if (target_r > chunk_start_w)
            remainder_mask_w = 64'hffffffffffffffff >> (7'd64 - {1'b0,target_r[5:0]});
        if (sum_index_r < 5'd11) remainder_mask_w = 64'b0;
        else if (sum_index_r == 5'd11) remainder_mask_w = remainder_mask_w & 64'hffffffffff000000;
    end
    always @(posedge clk_i) begin
        if (state_r == S_PREPARE) begin
            upper_or_r <= 1'b0; upper_and_r <= 1'b1; remainder_or_r <= 1'b0;
            integer_or_r <= 1'b0; integer_and_r <= 1'b1;
        end else if (stream_valid_r) begin
            previous_chunk_r <= extract_chunk_w;
            if (sum_index_r == target_r[10:6] + 5'd1) a_low_r <= shifted_window_w[63:0];
            if (sum_index_r == target_r[10:6] + 5'd2) a_high_r <= shifted_window_w[47:0];
            upper_or_r <= upper_or_r || |(extract_chunk_w & upper_mask_w);
            upper_and_r <= upper_and_r && &(extract_chunk_w | ~upper_mask_w);
            remainder_or_r <= remainder_or_r || |(sum_chunk_r & remainder_mask_w);
            if (sum_index_r == 5'd10) delta_sign_r <= sum_chunk_r[63];
            if (sum_index_r == 5'd11) begin
                integer_r <= sum_chunk_r[31:0];
                integer_or_r <= |sum_chunk_r[63:32];
                integer_and_r <= &sum_chunk_r[63:32];
            end else if (sum_index_r > 5'd11) begin
                integer_or_r <= integer_or_r || |sum_chunk_r;
                integer_and_r <= integer_and_r && &sum_chunk_r;
            end
            if (sum_index_r == 5'd22) biased_sign_r <= sum_chunk_r[63];
        end
    end
    assign a_sign_w = mode_r == 3'd3 ? delta_sign_r : biased_sign_r;
    assign a_overflow_w = a_sign_w ? (!upper_and_r || !raw_a_w[111] || !raw_a_w[110]) :
        (upper_or_r || raw_a_w[111] || raw_a_w[110]);
    assign bounded_a_w = a_overflow_w ? (a_sign_w ? -112'h4000000000000000000000000000 :
        112'h4000000000000000000000000000) : raw_a_w;
    assign offset_integer_w = {1'b0,integer_r} - {32'b0,!delta_sign_r};
    always @(posedge clk_i) begin
        if (state_r == S_NORMAL) begin
            packet_a_r <= 112'b0; packet_b_r <= 24'b0;
            if ($signed(exponent_r) < -10'sd85) packet_mode_r <= 3'd4;
            else if (exponent_r[9]) begin
                packet_mode_r <= 3'd0;
                packet_a_r <= 112'b1 << normal_shift_w[6:0];
            end else if (exponent_r < 10'd24) packet_mode_r <= 3'd1;
            else packet_mode_r <= 3'd2;
        end else if (state_r == S_PACKET) begin
            packet_mode_r <= mode_r; packet_a_r <= bounded_a_w; packet_b_r <= 24'b0;
            if (mode_r == 3'd2) packet_b_r <= remainder_or_r || integer_r[23:0] > maximum_w ?
                maximum_w : integer_r[23:0];
            else if (mode_r == 3'd3) begin
                if (biased_sign_r) begin
                    packet_mode_r <= 3'd4; packet_a_r <= 112'b0; packet_b_r <= 24'b0;
                end else if (integer_or_r || integer_r[31]) begin
                    packet_mode_r <= 3'd4; packet_a_r <= 112'b0; packet_b_r <= maximum_w;
                end else if (offset_integer_w[32]) begin
                    packet_mode_r <= 3'd4; packet_a_r <= 112'b0; packet_b_r <= 24'b0;
                end else if (offset_integer_w >= {9'b0,maximum_w}) begin
                    packet_mode_r <= 3'd4; packet_a_r <= 112'b0; packet_b_r <= maximum_w;
                end else packet_b_r <= offset_integer_w[23:0];
            end
        end
    end
    wire unused_w;
    assign unused_w = ^product_i[81:72] ^ product_exponent_w[11] ^
        slope_position_w[11] ^ units_position_w[11] ^ target_position_w[11] ^
        ^shifted_window_w[127:64] ^ ^normal_shift_w[9:7] ^ integer_and_r;
endmodule
