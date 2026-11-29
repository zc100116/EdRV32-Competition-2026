// File: edrv32_gpu2_pix_backend.v
// Spec: gpu-v2-spec 2.2/2.9/2.10/5; unit-interfaces 4.2-4.4.
// Description: Ordered frame/tile dispatch, pixel-state/clear DMA and native target maintenance.
//              State changes and target ownership follow drained pixel-pipeline boundaries.
// Clock domain: clk_gpu.
module edrv32_gpu2_pix_backend #(
    parameter COLOR_BITS = 16,
    parameter DEPTH_BITS = 16
) (
    input wire clk_i,
    input wire rst_n_i,
    input wire soft_reset_i,
    input wire stop_i,
    input wire work_valid_i,
    output wire work_ready_o,
    input wire work_kind_i,
    input wire [31:0] work_desc_i,
    input wire [19:0] work_range_i,
    output reg work_done_o,
    output wire quiet_o,
    output wire pixel_busy_o,
    output wire dma_busy_o,
    output wire [1:0] passed_o,
    output wire tjob_valid_o,
    input wire tjob_ready_i,
    output wire tjob_kind_o,
    output wire [4:0] tjob_tile_x_o,
    output wire [4:0] tjob_tile_y_o,
    output wire [31:0] tjob_bin_base_o,
    output wire [11:0] tjob_target_w_o,
    output wire [11:0] tjob_target_h_o,
    output wire tjob_depth24_o,
    input wire frag_valid_i,
    output wire frag_ready_o,
    input wire [2:0] frag_kind_i,
    input wire [1:0] frag_lane_valid_i,
    input wire [11:0] frag_x_i,
    input wire [11:0] frag_y_i,
    input wire [47:0] frag_depth_i,
    input wire [63:0] frag_primary_i,
    input wire [63:0] frag_tex0_i,
    input wire [63:0] frag_tex1_i,
    input wire [25:0] frag_fog_i,
    input wire [15:0] frag_coverage_i,
    output wire prd_arvalid_o,
    input wire prd_arready_i,
    output wire [31:0] prd_araddr_o,
    output wire [3:0] prd_arlen_o,
    input wire prd_rvalid_i,
    output wire prd_rready_o,
    input wire [255:0] prd_rdata_i,
    input wire prd_rlast_i,
    output wire pwr_awvalid_o,
    input wire pwr_awready_i,
    output wire [31:0] pwr_awaddr_o,
    output wire [3:0] pwr_awlen_o,
    output wire pwr_wvalid_o,
    input wire pwr_wready_i,
    output wire [255:0] pwr_wdata_o,
    output wire [31:0] pwr_wstrb_o,
    output wire pwr_wlast_o,
    input wire pwr_bvalid_i,
    output wire pwr_bready_o
);
    localparam S_IDLE = 4'd0;
    localparam S_META_AR = 4'd1;
    localparam S_META_R = 4'd2;
    localparam S_TILE_START = 4'd3;
    localparam S_LOAD = 4'd4;
    localparam S_FRAGMENT = 4'd5;
    localparam S_CLEAR = 4'd6;
    localparam S_CLEAR_DRAIN = 4'd7;
    localparam S_STORE_START = 4'd8;
    localparam S_STORE = 4'd9;
    localparam S_INVALIDATE = 4'd10;
    localparam S_INVALIDATE_WAIT = 4'd11;
    localparam M_TARGET = 2'd0;
    localparam M_STATE = 2'd1;
    localparam M_CLEAR = 2'd2;
    reg [3:0] state_r;
    reg [1:0] meta_kind_r;
    reg [1:0] meta_beat_r;
    reg [31:0] meta_address_r;
    reg [255:0] unused_target_r;
    reg [255:0] unused_pixel0_r;
    reg [255:0] unused_pixel1_r;
    reg [119:0] unused_clear_r;
    reg [12:0] clear_right_r;
    reg [12:0] clear_bottom_r;
    reg [10:0] clear_pair_r;
    reg [10:0] clear_issue_pair_r;
    reg [1:0] clear_issue_lanes_r;
    reg clear_issue_last_r;
    reg clear_issue_valid_r;
    reg clear_scan_done_r;
    (* keep = "true", syn_preserve = 1 *) reg clear_mode_r;
    reg [4:0] tile_x_r;
    reg [4:0] tile_y_r;
    reg [4:0] tile_x0_r;
    reg [4:0] tile_x1_r;
    reg [4:0] tile_y1_r;
    reg job_sent_r;
    wire [255:0] unused_operation_state_w;
    wire operation_load_w;
    reg env0_enable_r;
    reg env1_enable_r;
    reg fog_enable_r;
    reg alpha_enable_r;
    reg stencil_enable_r;
    reg [2:0] stencil_function_r;
    reg [7:0] stencil_reference_r;
    reg [7:0] stencil_read_mask_r;
    reg [7:0] stencil_write_mask_r;
    reg [2:0] stencil_fail_r;
    reg [2:0] depth_fail_r;
    reg [2:0] depth_pass_r;
    reg depth_enable_r;
    reg [2:0] depth_function_r;
    reg depth_mask_r;
    reg blend_enable_r;
    reg logic_enable_r;
    reg [3:0] color_mask_r;
    wire cancel_w;
    wire work_accept_w;
    wire job_accept_w;
    wire head_valid_w;
    wire head_ready_w;
    wire [2:0] head_kind_w;
    wire [1:0] head_lane_valid_w;

    wire [11:0] head_x_w;
    wire [11:0] head_y_w;
    wire [47:0] head_depth_w;
    wire [63:0] head_primary_w;
    wire [63:0] head_tex0_w;
    wire [63:0] head_tex1_w;
    wire [25:0] head_fog_w;
    wire [15:0] head_coverage_w;
    wire [12:0] unused_coordinates_w;
    wire stream_quiet_w;
    wire path_quiet_w;
    wire path_ready_w;
    wire path_valid_w;
    wire state_update_w;
    wire normal_accept_w;
    wire special_accept_w;
    wire clear_mode_w;
    wire clear_advance_w;
    wire clear_prepare_w;
    wire clear_begin_w;
    wire clear_end_w;
    wire [1:0] clear_lanes_w;
    wire [11:0] clear_x_w;
    wire [11:0] clear_y_w;
    wire [12:0] clear_x1_w;
    wire clear_row_w;
    wire clear_scissor_row_w;
    wire dma_owner_w;
    wire dma_start_w;
    wire dma_quiet_w;
    wire unused_dma_done_w;
    wire dma_arvalid_w;
    wire dma_arready_w;
    wire [31:0] dma_araddr_w;
    wire [3:0] dma_arlen_w;
    wire dma_rready_w;
    wire dma_rvalid_w;
    wire tile_wr_en_w;
    wire [10:0] tile_wr_addr_w;
    wire [2*COLOR_BITS-1:0] tile_wr_color_w;
    wire [2*DEPTH_BITS-1:0] tile_wr_depth_w;
    wire [15:0] tile_wr_stencil_w;
    wire tile_rd_en_w;
    wire [10:0] tile_rd_addr_w;
    wire [2*COLOR_BITS-1:0] tile_rd_color_w;
    wire [2*DEPTH_BITS-1:0] tile_rd_depth_w;
    wire [15:0] tile_rd_stencil_w;
    wire [31:0] unused_pixel_flags_w;
    wire [31:0] pixel_refs_w;
    wire [31:0] unused_pixel_stencil_w;
    wire [31:0] unused_pixel_ops_w;
    wire [31:0] unused_env0_flags_w;
    wire [31:0] unused_env1_flags_w;
    wire [31:0] unused_clear_flags_w;
    wire meta_accept_w;
    wire meta_last_w;
    wire last_tile_w;

    assign unused_coordinates_w = {head_x_w[11:6], head_x_w[0], head_y_w[11:6]};
    assign cancel_w = stop_i || soft_reset_i;
    assign work_ready_o = state_r == S_IDLE && !cancel_w;
    assign work_accept_w = work_valid_i && work_ready_o;
    assign quiet_o = state_r == S_IDLE && dma_quiet_w && path_quiet_w && stream_quiet_w;
    assign pixel_busy_o = !path_quiet_w;
    assign dma_busy_o = !dma_quiet_w;
    assign tjob_valid_o = !cancel_w && (state_r == S_INVALIDATE ||
        ((state_r == S_TILE_START || state_r == S_LOAD) && !job_sent_r));
    assign tjob_kind_o = state_r == S_INVALIDATE;
    assign tjob_tile_x_o = tile_x_r;
    assign tjob_tile_y_o = tile_y_r;
    assign tjob_bin_base_o = unused_target_r[255:224];
    assign tjob_target_w_o = unused_target_r[171:160];
    assign tjob_target_h_o = unused_target_r[183:172];
    assign tjob_depth24_o = unused_target_r[185];
    assign job_accept_w = tjob_valid_o && tjob_ready_i;
    assign last_tile_w = tile_x_r == tile_x1_r && tile_y_r == tile_y1_r;
    assign dma_owner_w = state_r == S_TILE_START || state_r == S_LOAD ||
        state_r == S_STORE_START || state_r == S_STORE;
    assign dma_start_w = (state_r == S_TILE_START || state_r == S_STORE_START) && !cancel_w;
    assign prd_arvalid_o = dma_owner_w ? dma_arvalid_w : state_r == S_META_AR;
    assign prd_araddr_o = dma_owner_w ? dma_araddr_w : meta_address_r;
    assign prd_arlen_o = dma_owner_w ? dma_arlen_w : meta_kind_r == M_STATE ? 4'd3 : 4'd0;
    assign prd_rready_o = dma_owner_w ? dma_rready_w : state_r == S_META_R;
    assign dma_arready_w = dma_owner_w && prd_arready_i;
    assign dma_rvalid_w = dma_owner_w && prd_rvalid_i;
    assign meta_accept_w = state_r == S_META_R && prd_rvalid_i;
    assign meta_last_w = meta_accept_w && prd_rlast_i;
    assign clear_mode_w = clear_mode_r;
    assign unused_pixel_flags_w = unused_pixel0_r[31:0];
    assign pixel_refs_w = unused_pixel0_r[191:160];
    assign unused_pixel_stencil_w = unused_pixel0_r[223:192];
    assign unused_pixel_ops_w = unused_pixel0_r[255:224];
    assign unused_env0_flags_w = unused_pixel1_r[31:0];
    assign unused_env1_flags_w = unused_pixel1_r[159:128];
    assign unused_clear_flags_w = unused_clear_r[95:64];
    assign clear_x_w = {1'b0, tile_x_r, clear_pair_r[4:0], 1'b0};
    assign clear_y_w = {1'b0, tile_y_r, clear_pair_r[10:5]};
    assign clear_x1_w = {1'b0, clear_x_w} + 13'd1;
    assign clear_row_w = clear_y_w < tjob_target_h_o;
    assign clear_scissor_row_w = {1'b0, clear_y_w} >= {1'b0, unused_clear_r[119:108]} &&
        {1'b0, clear_y_w} < clear_bottom_r;
    assign clear_lanes_w[0] = clear_row_w && clear_x_w < tjob_target_w_o &&
        (!unused_clear_flags_w[16] || (clear_scissor_row_w &&
        clear_x_w >= unused_clear_r[107:96] && {1'b0, clear_x_w} < clear_right_r));
    assign clear_lanes_w[1] = clear_row_w && clear_x1_w < {1'b0, tjob_target_w_o} &&
        (!unused_clear_flags_w[16] || (clear_scissor_row_w &&
        clear_x1_w >= {1'b0, unused_clear_r[107:96]} && clear_x1_w < clear_right_r));
    assign path_valid_w = !cancel_w && (clear_mode_r ?
        (clear_issue_valid_r && |clear_issue_lanes_r) :
        state_r == S_FRAGMENT && head_valid_w && head_kind_w == 3'd0);
    assign clear_advance_w = state_r == S_CLEAR && clear_issue_valid_r &&
        (clear_issue_lanes_r == 2'b0 || path_ready_w);
    assign clear_prepare_w = state_r == S_CLEAR && !clear_scan_done_r &&
        (!clear_issue_valid_r || clear_advance_w);
    assign clear_begin_w = meta_last_w && meta_kind_r == M_CLEAR && !cancel_w;
    assign clear_end_w = state_r == S_CLEAR_DRAIN && path_quiet_w && !cancel_w;

    // ROI is evaluated in the existing state-profile warmup edge, then one pair
    // ahead of issue. It never gates color preparation through the scan counter.
    always @(posedge clk_i) begin
        if (clear_prepare_w) begin
            clear_issue_pair_r <= clear_pair_r;
            clear_issue_lanes_r <= clear_lanes_w;
            clear_issue_last_r <= clear_pair_r == 11'd2047;
        end
    end
    // The remaining clear mode only selects metadata, not color/depth operands.
    (* keep = "true" *) always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            clear_mode_r <= 1'b0;
        end else if (cancel_w || clear_end_w) begin
            clear_mode_r <= 1'b0;
        end else if (clear_begin_w) begin
            clear_mode_r <= 1'b1;
        end
    end
    assign normal_accept_w = state_r == S_FRAGMENT && head_valid_w &&
        head_kind_w == 3'd0 && path_ready_w && !cancel_w;
    assign special_accept_w = state_r == S_FRAGMENT && head_valid_w &&
        head_kind_w != 3'd0 && path_quiet_w && !cancel_w;
    assign head_ready_w = normal_accept_w || special_accept_w;
    assign state_update_w = !cancel_w && ((meta_accept_w && meta_kind_r == M_STATE && meta_beat_r ==
        2'd1) ||
        (meta_last_w && meta_kind_r == M_CLEAR) ||
        (state_r == S_CLEAR_DRAIN && path_quiet_w));

    // State/clear selection is done at the immutable-state boundary, never on
    // the per-pixel operand/test path. Clearing restores the saved normal state.
    assign operation_load_w = meta_accept_w && meta_kind_r == M_STATE && meta_beat_r == 2'd0;
    assign unused_operation_state_w = operation_load_w ? prd_rdata_i : unused_pixel0_r;
    always @(posedge clk_i) begin
        if (operation_load_w || clear_begin_w || clear_end_w) begin
            fog_enable_r <= clear_begin_w ? 1'b0 : unused_operation_state_w[10];
            alpha_enable_r <= clear_begin_w ? 1'b0 : unused_operation_state_w[11];
            stencil_enable_r <= clear_begin_w ? prd_rdata_i[66] : unused_operation_state_w[14];
            stencil_function_r <= clear_begin_w ? 3'd7 : unused_operation_state_w[194:192];
            stencil_reference_r <= clear_begin_w ?
                prd_rdata_i[63:56] : unused_operation_state_w[202:195];
            stencil_read_mask_r <= clear_begin_w ? 8'hff : unused_operation_state_w[210:203];
            stencil_write_mask_r <= clear_begin_w ?
                prd_rdata_i[79:72] : unused_operation_state_w[218:211];
            stencil_fail_r <= clear_begin_w ? 3'd0 : unused_operation_state_w[221:219];
            depth_fail_r <= clear_begin_w ? 3'd0 : unused_operation_state_w[226:224];
            depth_pass_r <= clear_begin_w ? 3'd2 : unused_operation_state_w[229:227];
            depth_enable_r <= clear_begin_w ?
                prd_rdata_i[65] && prd_rdata_i[71] : unused_operation_state_w[12];
            depth_function_r <= clear_begin_w ? 3'd7 : unused_operation_state_w[27:25];
            depth_mask_r <= clear_begin_w ? prd_rdata_i[71] : unused_operation_state_w[13];
            blend_enable_r <= clear_begin_w ? 1'b0 : unused_operation_state_w[15];
            logic_enable_r <= clear_begin_w ? 1'b0 : unused_operation_state_w[16];
            color_mask_r <= clear_begin_w ?
                prd_rdata_i[70:67] & {4{prd_rdata_i[64]}} : unused_operation_state_w[21:18];
        end
        if ((meta_accept_w && meta_kind_r == M_STATE && meta_beat_r == 2'd1) ||
            clear_begin_w || clear_end_w) begin
            env0_enable_r <= !clear_begin_w && (clear_end_w ?
                unused_pixel1_r[0] : prd_rdata_i[0]);
            env1_enable_r <= !clear_begin_w && (clear_end_w ?
                unused_pixel1_r[128] : prd_rdata_i[128]);
        end
    end

    edrv32_gpu2_pix_stream u_stream (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .stop_i(cancel_w),
        .receive_i(state_r == S_FRAGMENT),
        .clear_begin_i(clear_begin_w),
        .clear_end_i(clear_end_w),
        .clear_primary_i(prd_rdata_i[31:0]),
        .clear_depth_i(prd_rdata_i[55:32]),
        .frag_valid_i(frag_valid_i),
        .frag_ready_o(frag_ready_o),
        .frag_kind_i(frag_kind_i),
        .frag_lane_valid_i(frag_lane_valid_i),
        .frag_x_i(frag_x_i),
        .frag_y_i(frag_y_i),
        .frag_depth_i(frag_depth_i),
        .frag_primary_i(frag_primary_i),
        .frag_tex0_i(frag_tex0_i),
        .frag_tex1_i(frag_tex1_i),
        .frag_fog_i(frag_fog_i),
        .frag_coverage_i(frag_coverage_i),
        .head_valid_o(head_valid_w),
        .head_ready_i(head_ready_w),
        .head_kind_o(head_kind_w),
        .head_lane_valid_o(head_lane_valid_w),
        .head_x_o(head_x_w),
        .head_y_o(head_y_w),
        .head_depth_o(head_depth_w),
        .head_primary_o(head_primary_w),
        .head_tex0_o(head_tex0_w),
        .head_tex1_o(head_tex1_w),
        .head_fog_o(head_fog_w),
        .head_coverage_o(head_coverage_w),
        .quiet_o(stream_quiet_w)
    );
    edrv32_gpu2_pix_path #(
        .COLOR_BITS(COLOR_BITS),
        .DEPTH_BITS(DEPTH_BITS)
    ) u_path (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .stop_i(cancel_w),
        .state_update_i(state_update_w),
        .valid_i(path_valid_w),
        .ready_o(path_ready_w),
        .pair_addr_i(clear_mode_w ? clear_issue_pair_r : {head_y_w[5:0], head_x_w[5:1]}),
        .lane_valid_i(clear_mode_w ? clear_issue_lanes_r : head_lane_valid_w),
        .depth_i(head_depth_w),
        .primary_i(head_primary_w),
        .tex0_i(head_tex0_w),
        .tex1_i(head_tex1_w),
        .fog_factor_i(head_fog_w),
        .coverage_i(head_coverage_w),
        .env0_enable_i(env0_enable_r),
        .env0_base_format_i(unused_env0_flags_w[6:4]),
        .env0_mode_i(unused_env0_flags_w[27:25]),
        .env0_constant_i(unused_pixel1_r[95:64]),
        .env0_combine_i(unused_pixel1_r[126:96]),
        .env1_enable_i(env1_enable_r),
        .env1_base_format_i(unused_env1_flags_w[6:4]),
        .env1_mode_i(unused_env1_flags_w[27:25]),
        .env1_constant_i(unused_pixel1_r[223:192]),
        .env1_combine_i(unused_pixel1_r[254:224]),
        .fog_enable_i(fog_enable_r),
        .fog_color_i(pixel_refs_w[31:8]),
        .rgba8_i(unused_target_r[184]),
        .depth24_i(unused_target_r[185]),
        .alpha_enable_i(alpha_enable_r),
        .alpha_function_i(unused_pixel_flags_w[24:22]),
        .alpha_reference_i(pixel_refs_w[7:0]),
        .stencil_enable_i(stencil_enable_r),
        .stencil_function_i(stencil_function_r),
        .stencil_reference_i(stencil_reference_r),
        .stencil_read_mask_i(stencil_read_mask_r),
        .stencil_write_mask_i(stencil_write_mask_r),
        .stencil_fail_i(stencil_fail_r),
        .depth_fail_i(depth_fail_r),
        .depth_pass_i(depth_pass_r),
        .depth_enable_i(depth_enable_r),
        .depth_function_i(depth_function_r),
        .depth_mask_i(depth_mask_r),
        .blend_enable_i(blend_enable_r),
        .source_factor_i(unused_pixel_ops_w[9:6]),
        .destination_factor_i(unused_pixel_ops_w[13:10]),
        .logic_enable_i(logic_enable_r),
        .logic_operation_i(unused_pixel_flags_w[31:28]),
        .color_mask_i(color_mask_r),
        .maintenance_i(dma_owner_w),
        .maintenance_wr_en_i(tile_wr_en_w),
        .maintenance_wr_addr_i(tile_wr_addr_w),
        .maintenance_wr_color_i(tile_wr_color_w),
        .maintenance_wr_depth_i(tile_wr_depth_w),
        .maintenance_wr_stencil_i(tile_wr_stencil_w),
        .maintenance_rd_en_i(tile_rd_en_w),
        .maintenance_rd_addr_i(tile_rd_addr_w),
        .maintenance_rd_color_o(tile_rd_color_w),
        .maintenance_rd_depth_o(tile_rd_depth_w),
        .maintenance_rd_stencil_o(tile_rd_stencil_w),
        .quiet_o(path_quiet_w),
        .passed_o(passed_o)
    );
    edrv32_gpu2_pix_dma #(
        .COLOR_BITS(COLOR_BITS),
        .DEPTH_BITS(DEPTH_BITS)
    ) u_dma (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .soft_reset_i(soft_reset_i),
        .stop_i(stop_i),
        .start_i(dma_start_w),
        .store_i(state_r == S_STORE_START || state_r == S_STORE),
        .color_base_i(unused_target_r[31:0]),
        .depth_base_i(unused_target_r[63:32]),
        .stencil_base_i(unused_target_r[95:64]),
        .color_pitch_i(unused_target_r[111:96]),
        .depth_pitch_i(unused_target_r[143:128]),
        .stencil_pitch_i(unused_target_r[159:144]),
        .width_i(tjob_target_w_o),
        .height_i(tjob_target_h_o),
        .tile_x_i(tile_x_r),
        .tile_y_i(tile_y_r),
        .rgba8_i(unused_target_r[184]),
        .depth24_i(unused_target_r[185]),
        .load_fields_i(unused_target_r[188:186]),
        .store_fields_i(unused_target_r[191:189]),
        .quiet_o(dma_quiet_w),
        .done_o(unused_dma_done_w),
        .tile_wr_en_o(tile_wr_en_w),
        .tile_wr_addr_o(tile_wr_addr_w),
        .tile_wr_color_o(tile_wr_color_w),
        .tile_wr_depth_o(tile_wr_depth_w),
        .tile_wr_stencil_o(tile_wr_stencil_w),
        .tile_rd_en_o(tile_rd_en_w),
        .tile_rd_addr_o(tile_rd_addr_w),
        .tile_rd_color_i(tile_rd_color_w),
        .tile_rd_depth_i(tile_rd_depth_w),
        .tile_rd_stencil_i(tile_rd_stencil_w),
        .prd_arvalid_o(dma_arvalid_w),
        .prd_arready_i(dma_arready_w),
        .prd_araddr_o(dma_araddr_w),
        .prd_arlen_o(dma_arlen_w),
        .prd_rvalid_i(dma_rvalid_w),
        .prd_rready_o(dma_rready_w),
        .prd_rdata_i(prd_rdata_i),
        .prd_rlast_i(prd_rlast_i),
        .pwr_awvalid_o(pwr_awvalid_o),
        .pwr_awready_i(pwr_awready_i),
        .pwr_awaddr_o(pwr_awaddr_o),
        .pwr_awlen_o(pwr_awlen_o),
        .pwr_wvalid_o(pwr_wvalid_o),
        .pwr_wready_i(pwr_wready_i),
        .pwr_wdata_o(pwr_wdata_o),
        .pwr_wstrb_o(pwr_wstrb_o),
        .pwr_wlast_o(pwr_wlast_o),
        .pwr_bvalid_i(pwr_bvalid_i),
        .pwr_bready_o(pwr_bready_o)
    );

    always @(posedge clk_i) begin
        if (work_accept_w && !work_kind_i) meta_address_r <= work_desc_i;
        else if (special_accept_w && (head_kind_w == 3'd1 || head_kind_w == 3'd2))
            meta_address_r <= head_primary_w[31:0];
        if (meta_accept_w && !cancel_w) begin
            if (meta_kind_r == M_TARGET) unused_target_r <= prd_rdata_i;
            if (meta_kind_r == M_STATE) begin
                if (meta_beat_r == 2'd0) unused_pixel0_r <= prd_rdata_i;
                if (meta_beat_r == 2'd1) unused_pixel1_r <= prd_rdata_i;
            end
            if (meta_kind_r == M_CLEAR) begin
                unused_clear_r <= prd_rdata_i[119:0];
                clear_right_r <= {1'b0, prd_rdata_i[107:96]} +
                    {1'b0, prd_rdata_i[139:128]};
                clear_bottom_r <= {1'b0, prd_rdata_i[119:108]} +
                    {1'b0, prd_rdata_i[151:140]};
            end
        end
    end

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            meta_kind_r <= M_TARGET;
            meta_beat_r <= 2'b0;
            clear_pair_r <= 11'b0;
            clear_issue_valid_r <= 1'b0;
            clear_scan_done_r <= 1'b0;
            tile_x_r <= 5'b0;
            tile_y_r <= 5'b0;
            tile_x0_r <= 5'b0;
            tile_x1_r <= 5'b0;
            tile_y1_r <= 5'b0;
            job_sent_r <= 1'b0;
            work_done_o <= 1'b0;
        end else if (soft_reset_i) begin
            state_r <= S_IDLE;
            meta_kind_r <= M_TARGET;
            meta_beat_r <= 2'b0;
            clear_pair_r <= 11'b0;
            clear_issue_valid_r <= 1'b0;
            clear_scan_done_r <= 1'b0;
            tile_x_r <= 5'b0;
            tile_y_r <= 5'b0;
            tile_x0_r <= 5'b0;
            tile_x1_r <= 5'b0;
            tile_y1_r <= 5'b0;
            job_sent_r <= 1'b0;
            work_done_o <= 1'b0;
        end else begin
            work_done_o <= 1'b0;
            if (job_accept_w) job_sent_r <= 1'b1;
            if (clear_prepare_w) begin
                clear_issue_valid_r <= 1'b1;
                if (clear_pair_r == 11'd2047) clear_scan_done_r <= 1'b1;
            end else if (clear_advance_w) clear_issue_valid_r <= 1'b0;
            if (clear_begin_w || stop_i) begin
                clear_issue_valid_r <= 1'b0;
                clear_scan_done_r <= 1'b0;
            end
            if (stop_i) begin
                // Held metadata AR and all accepted metadata/DMA transactions must drain.
                case (state_r)
                    S_META_AR: if (prd_arready_i) begin
                        meta_beat_r <= 2'b0;
                        state_r <= S_META_R;
                    end
                    S_META_R: if (meta_last_w) state_r <= S_IDLE;
                    S_LOAD, S_STORE: if (dma_quiet_w) state_r <= S_IDLE;
                    S_TILE_START, S_STORE_START: state_r <= S_IDLE;
                    default: state_r <= S_IDLE;
                endcase
            end else begin
                case (state_r)
                    S_IDLE: if (work_accept_w) begin
                        job_sent_r <= 1'b0;
                        if (work_kind_i) state_r <= S_INVALIDATE;
                        else begin
                            tile_x_r <= work_range_i[4:0];
                            tile_y_r <= work_range_i[9:5];
                            tile_x0_r <= work_range_i[4:0];
                            tile_x1_r <= work_range_i[14:10];
                            tile_y1_r <= work_range_i[19:15];
                            meta_kind_r <= M_TARGET;
                            state_r <= S_META_AR;
                        end
                    end
                    S_META_AR: if (prd_arready_i) begin
                        meta_beat_r <= 2'b0;
                        state_r <= S_META_R;
                    end
                    S_META_R: if (meta_accept_w) begin
                        meta_beat_r <= meta_beat_r + 2'd1;
                        if (prd_rlast_i) begin
                            if (meta_kind_r == M_TARGET) state_r <= S_TILE_START;
                            else if (meta_kind_r == M_CLEAR) begin
                                clear_pair_r <= 11'b0;
                                state_r <= S_CLEAR;
                            end else state_r <= S_FRAGMENT;
                        end
                    end
                    S_TILE_START: state_r <= S_LOAD;
                    S_LOAD: if (dma_quiet_w && job_sent_r) state_r <= S_FRAGMENT;
                    S_FRAGMENT: if (special_accept_w) begin
                        case (head_kind_w)
                            3'd1: begin
                                meta_kind_r <= M_STATE;
                                state_r <= S_META_AR;
                            end
                            3'd2: begin
                                meta_kind_r <= M_CLEAR;
                                state_r <= S_META_AR;
                            end
                            3'd3: state_r <= S_STORE_START;
                            default: begin end
                        endcase
                    end
                    S_CLEAR: begin
                        if (clear_prepare_w) clear_pair_r <= clear_pair_r + 11'd1;
                        if (clear_advance_w && clear_issue_last_r) state_r <= S_CLEAR_DRAIN;
                    end
                    S_CLEAR_DRAIN: if (path_quiet_w) state_r <= S_FRAGMENT;
                    S_STORE_START: state_r <= S_STORE;
                    S_STORE: if (dma_quiet_w) begin
                        if (last_tile_w) begin
                            state_r <= S_IDLE;
                            work_done_o <= 1'b1;
                        end else begin
                            job_sent_r <= 1'b0;
                            if (tile_x_r == tile_x1_r) begin
                                tile_x_r <= tile_x0_r;
                                tile_y_r <= tile_y_r + 5'd1;
                            end else tile_x_r <= tile_x_r + 5'd1;
                            state_r <= S_TILE_START;
                        end
                    end
                    S_INVALIDATE: if (job_accept_w) state_r <= S_INVALIDATE_WAIT;
                    S_INVALIDATE_WAIT: if (tjob_ready_i) begin
                        state_r <= S_IDLE;
                        work_done_o <= 1'b1;
                    end
                    default: begin end
                endcase
            end
        end
    end
endmodule

