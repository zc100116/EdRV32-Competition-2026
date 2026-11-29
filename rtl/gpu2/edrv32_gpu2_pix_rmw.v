// File: edrv32_gpu2_pix_rmw.v
// Spec: gpu-v2-spec 2.9 steps 2-8; unit-interfaces 4.3.
// Description: Two-pixel ordered RMW, RAM read/capture, nine-edge blend, masked commit.
//              Eleven pair-address comparisons stall only pending same-word dependencies.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_rmw #(
    parameter COLOR_BITS = 16,
    parameter DEPTH_BITS = 16
) (
    // Stream, immutable state, tile RAM and control; state changes only when quiet.
    input wire clk_i,
    input wire rst_n_i,
    input wire stop_i,
    input wire valid_i,
    output wire ready_o,
    input wire [10:0] pair_addr_i,
    input wire [1:0] lane_valid_i,
    input wire [63:0] color_i,
    input wire [47:0] depth_i,
    input wire rgba8_i,
    input wire depth24_i,
    input wire alpha_enable_i,
    input wire [2:0] alpha_function_i,
    input wire [7:0] alpha_reference_i,
    input wire stencil_enable_i,
    input wire [2:0] stencil_function_i,
    input wire [7:0] stencil_reference_i,
    input wire [7:0] stencil_read_mask_i,
    input wire [7:0] stencil_write_mask_i,
    input wire [2:0] stencil_fail_i,
    input wire [2:0] depth_fail_i,
    input wire [2:0] depth_pass_i,
    input wire depth_enable_i,
    input wire [2:0] depth_function_i,
    input wire depth_mask_i,
    input wire blend_enable_i,
    input wire [3:0] source_factor_i,
    input wire [3:0] destination_factor_i,
    input wire logic_enable_i,
    input wire [3:0] logic_operation_i,
    input wire [3:0] color_mask_i,
    output wire buffer_rd_en_o,
    output wire [10:0] buffer_rd_addr_o,
    input wire [2*COLOR_BITS-1:0] buffer_rd_color_i,
    input wire [2*DEPTH_BITS-1:0] buffer_rd_depth_i,
    input wire [15:0] buffer_rd_stencil_i,
    output wire buffer_wr_en_o,
    output wire [10:0] buffer_wr_addr_o,
    output wire [2*COLOR_BITS-1:0] buffer_wr_color_o,
    output wire [2*DEPTH_BITS-1:0] buffer_wr_depth_o,
    output wire [15:0] buffer_wr_stencil_o,
    output wire quiet_o,
    output wire [1:0] passed_o
);
    reg [124:0] request_r [0:1];
    reg [1:0] request_count_r;
    reg request_head_r;
    reg request_tail_r;
    wire [124:0] unused_request_w;
    wire accept_w;
    wire issue_w;
    wire [1:0] request_change_w;
    wire [10:0] hazard_w;
    reg [10:0] valid_r;
    reg [120:0] addr_r;
    reg [3:0] lane_valid_r;
    wire [1:0] passed_w;
    wire rgba8_w;
    wire [31:0] color_mask_w;
    genvar pending;
    localparam LANE_META_BITS = COLOR_BITS + DEPTH_BITS + 9;
    localparam META_BITS = 2 * LANE_META_BITS;
    localparam META_COLUMNS = (META_BITS + 31) / 32;
    wire [META_BITS-1:0] metadata_w;
    wire [META_COLUMNS*32-1:0] metadata_padded_w;
    wire [META_COLUMNS*32-1:0] unused_metadata_w;
    reg [3:0] metadata_pointer_r;
    reg [31:0] metadata_tag_r;
    wire metadata_write_w;
    genvar lane;
    genvar column;

    assign unused_request_w = request_r[request_head_r];
    assign ready_o = request_count_r < 2'd2 && !stop_i;
    assign accept_w = valid_i && ready_o;
    assign issue_w = request_count_r != 2'd0 && !(|hazard_w) && !stop_i;
    assign request_change_w = {accept_w, issue_w};
    assign buffer_rd_en_o = issue_w;
    assign buffer_rd_addr_o = unused_request_w[10:0];
    assign buffer_wr_en_o = valid_r[10] && !stop_i;
    assign buffer_wr_addr_o = addr_r[120:110];
    assign rgba8_w = rgba8_i && COLOR_BITS == 32;
    assign color_mask_w = rgba8_w ? {{8{color_mask_i[3]}}, {8{color_mask_i[2]}},
        {8{color_mask_i[1]}}, {8{color_mask_i[0]}}} :
        {16'b0, {5{color_mask_i[0]}}, {6{color_mask_i[1]}}, {5{color_mask_i[2]}}};
    assign quiet_o = request_count_r == 2'd0 && valid_r == 11'b0;
    assign passed_o = {1'b0, passed_w[0] && buffer_wr_en_o} +
        {1'b0, passed_w[1] && buffer_wr_en_o};

    assign metadata_write_w = valid_r[1] && !stop_i;
    assign metadata_padded_w = {{(META_COLUMNS*32-META_BITS){1'b0}}, metadata_w};
    // Metadata stays in a 16-word distributed RAM for eight clocks, then is captured.
    // This removes the wide shift FFs without changing service rate or commit latency.
    always @(posedge clk_i) metadata_tag_r <= {metadata_tag_r[27:0], metadata_pointer_r};
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) metadata_pointer_r <= 4'b0;
        else if (stop_i) metadata_pointer_r <= 4'b0;
        else if (metadata_write_w) metadata_pointer_r <= metadata_pointer_r + 4'd1;
    end

    // Two entries absorb registered-ready backpressure without an II1 bubble.
    always @(posedge clk_i) begin
        if (accept_w) request_r[request_tail_r] <= {color_i, depth_i,
            lane_valid_i, pair_addr_i};
        addr_r <= {addr_r[109:0], unused_request_w[10:0]};
        lane_valid_r <= {lane_valid_r[1:0], unused_request_w[12:11]};
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            request_count_r <= 2'b0;
            request_head_r <= 1'b0;
            request_tail_r <= 1'b0;
            valid_r <= 11'b0;
        end else if (stop_i) begin
            request_count_r <= 2'b0;
            request_head_r <= 1'b0;
            request_tail_r <= 1'b0;
            valid_r <= 11'b0;
        end else begin
            valid_r <= {valid_r[9:0], issue_w};
            if (accept_w) request_tail_r <= ~request_tail_r;
            if (issue_w) request_head_r <= ~request_head_r;
            case (request_change_w)
                2'b10: request_count_r <= request_count_r + 2'd1;
                2'b01: request_count_r <= request_count_r - 2'd1;
                default: begin end
            endcase
        end
    end
    generate
        for (column = 0; column < META_COLUMNS; column = column + 1) begin : g_metadata
            edrv32_ram_gpu2_queue u_ram (
                .clk_i(clk_i),
                .wr_en_i(metadata_write_w),
                .wr_addr_i(metadata_pointer_r),
                .wr_data_i(metadata_padded_w[column*32 +: 32]),
                .rd_addr_i(metadata_tag_r[31:28]),
                .rd_data_o(unused_metadata_w[column*32 +: 32])
            );
        end
        // An address remains pending through the write edge: same-edge read sees old RAM.
        for (pending = 0; pending < 11; pending = pending + 1) begin : g_pending
            assign hazard_w[pending] = valid_r[pending] &&
                addr_r[pending*11 +: 11] == unused_request_w[10:0];
        end
        for (lane = 0; lane < 2; lane = lane + 1) begin : g_lane
            reg [31:0] source0_r;
            reg [31:0] source1_r;
            reg [DEPTH_BITS-1:0] depth0_r;
            reg [DEPTH_BITS-1:0] depth1_r;
            reg [COLOR_BITS-1:0] stored_color_r;
            reg [DEPTH_BITS-1:0] stored_depth_r;
            reg [7:0] stored_stencil_r;
            wire [23:0] source_depth_w;
            wire [23:0] stored_depth_w;
            wire [31:0] destination_w;
            wire color_pass_w;
            wire [23:0] unused_depth_w;
            wire [7:0] stencil_w;
            wire [31:0] blend_w;
            wire unused_blend_valid_w;
            reg [COLOR_BITS-1:0] old_color_r;
            reg [DEPTH_BITS-1:0] result_depth_r;
            reg [7:0] result_stencil_r;
            reg color_pass_r;
            wire [31:0] old_color_w;
            wire [31:0] logic_w;
            wire [31:0] result_color_w;
            wire [31:0] unused_masked_color_w;

            if (DEPTH_BITS == 24) begin : g_depth24
                always @(posedge clk_i) depth0_r <= depth24_i ?
                    unused_request_w[13+lane*24 +: 24] :
                    {8'b0, unused_request_w[13+lane*24 +: 16]};
                assign source_depth_w = depth1_r;
                assign stored_depth_w = depth24_i ? stored_depth_r :
                    {8'b0, stored_depth_r[15:0]};
            end else begin : g_depth16
                wire unused_depth24_w;
                assign unused_depth24_w = depth24_i;
                always @(posedge clk_i) depth0_r <= unused_request_w[13+lane*24 +: 16];
                assign source_depth_w = {8'b0, depth1_r};
                assign stored_depth_w = {8'b0, stored_depth_r};
            end
            if (COLOR_BITS == 32) begin : g_color32
                assign destination_w = stored_color_r;
                assign old_color_w = old_color_r;
            end else begin : g_color16
                assign destination_w = {16'b0, stored_color_r};
                assign old_color_w = {16'b0, old_color_r};
            end
            // E0 issues RAM; E1 only captures its output. Arithmetic starts at E2.
            always @(posedge clk_i) begin
                source0_r <= unused_request_w[61+lane*32 +: 32];
                source1_r <= source0_r;
                depth1_r <= depth0_r;
                stored_color_r <= buffer_rd_color_i[lane*COLOR_BITS +: COLOR_BITS];
                stored_depth_r <= buffer_rd_depth_i[lane*DEPTH_BITS +: DEPTH_BITS];
                stored_stencil_r <= buffer_rd_stencil_i[lane*8 +: 8];
                old_color_r <= unused_metadata_w[lane*LANE_META_BITS +: COLOR_BITS];
                result_depth_r <=
                    unused_metadata_w[lane*LANE_META_BITS+COLOR_BITS +: DEPTH_BITS];
                result_stencil_r <=
                    unused_metadata_w[lane*LANE_META_BITS+COLOR_BITS+DEPTH_BITS +: 8];
                color_pass_r <= unused_metadata_w[(lane+1)*LANE_META_BITS-1];
            end
            assign metadata_w[lane*LANE_META_BITS +: LANE_META_BITS] = {
                color_pass_w && lane_valid_r[2+lane],
                lane_valid_r[2+lane] ? stencil_w : stored_stencil_r,
                lane_valid_r[2+lane] ? unused_depth_w[DEPTH_BITS-1:0] : stored_depth_r,
                stored_color_r};
            edrv32_gpu2_pix_tests u_tests (
                .alpha_i(source1_r[31:24]),
                .depth_i(source_depth_w),
                .stored_depth_i(stored_depth_w),
                .stored_stencil_i(stored_stencil_r),
                .alpha_enable_i(alpha_enable_i),
                .alpha_function_i(alpha_function_i),
                .alpha_reference_i(alpha_reference_i),
                .stencil_enable_i(stencil_enable_i),
                .stencil_function_i(stencil_function_i),
                .stencil_reference_i(stencil_reference_i),
                .stencil_read_mask_i(stencil_read_mask_i),
                .stencil_write_mask_i(stencil_write_mask_i),
                .stencil_fail_i(stencil_fail_i),
                .depth_fail_i(depth_fail_i),
                .depth_pass_i(depth_pass_i),
                .depth_enable_i(depth_enable_i),
                .depth_function_i(depth_function_i),
                .depth_mask_i(depth_mask_i),
                .color_pass_o(color_pass_w),
                .depth_o(unused_depth_w),
                .stencil_o(stencil_w)
            );
            edrv32_gpu2_pix_blend u_blend (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .valid_i(valid_r[1] && !stop_i),
                .valid_o(unused_blend_valid_w),
                .source_i(source1_r),
                .destination_i(destination_w),
                .rgba8_i(rgba8_w),
                .enable_i(blend_enable_i && !logic_enable_i),
                .source_factor_i(source_factor_i),
                .destination_factor_i(destination_factor_i),
                .color_o(blend_w)
            );
            edrv32_gpu2_pix_logic u_logic (
                .source_i(blend_w),
                .destination_i(old_color_w),
                .operation_i(logic_operation_i),
                .value_o(logic_w)
            );
            assign result_color_w = logic_enable_i ? logic_w : blend_w;
            assign unused_masked_color_w = color_pass_r ?
                (result_color_w & color_mask_w) | (old_color_w & ~color_mask_w) : old_color_w;
            assign buffer_wr_color_o[lane*COLOR_BITS +: COLOR_BITS] =
                unused_masked_color_w[COLOR_BITS-1:0];
            assign buffer_wr_depth_o[lane*DEPTH_BITS +: DEPTH_BITS] =
                result_depth_r;
            assign buffer_wr_stencil_o[lane*8 +: 8] = result_stencil_r;
            assign passed_w[lane] = color_pass_r;
        end
    endgenerate
endmodule
