// File: edrv32_gpu2_cmdpix.v
// Spec: gpu-v2-spec 3-6; unit-interfaces 4.1-4.7.
// Description: APB/list control, ordered pixel backend and shared AXI256 ownership.
//              Regional resets are one copy from the domain reset, never software-derived.
// Clock domain: clk_gpu.
module edrv32_gpu2_cmdpix #(
    parameter COLOR_BITS = 16,
    parameter DEPTH_BITS = 16,
    parameter MAX_TEXTURE_SIZE = 256,
    parameter TEXTURE_CACHE_KIB = 64
) (
    input wire clk_i,
    input wire rst_n_i,
    input wire [31:0] s_apb_paddr_i,
    input wire [31:0] s_apb_pwdata_i,
    input wire s_apb_psel_i,
    input wire s_apb_penable_i,
    input wire s_apb_pwrite_i,
    output wire [31:0] s_apb_prdata_o,
    output wire s_apb_pready_o,
    output wire s_apb_pslverr_o,
    output wire irq_o,
    input wire grd_arvalid_i,
    output wire grd_arready_o,
    input wire [31:0] grd_araddr_i,
    input wire [3:0] grd_arlen_i,
    output wire grd_rvalid_o,
    input wire grd_rready_i,
    output wire [255:0] grd_rdata_o,
    output wire [1:0] grd_rresp_o,
    output wire grd_rlast_o,
    input wire tlist_arvalid_i,
    output wire tlist_arready_o,
    input wire [31:0] tlist_araddr_i,
    input wire [3:0] tlist_arlen_i,
    output wire tlist_rvalid_o,
    input wire tlist_rready_i,
    output wire [255:0] tlist_rdata_o,
    output wire [1:0] tlist_rresp_o,
    output wire tlist_rlast_o,
    input wire ttex_arvalid_i,
    output wire ttex_arready_o,
    input wire [31:0] ttex_araddr_i,
    input wire [3:0] ttex_arlen_i,
    output wire ttex_rvalid_o,
    input wire ttex_rready_i,
    output wire [255:0] ttex_rdata_o,
    output wire [1:0] ttex_rresp_o,
    output wire ttex_rlast_o,
    input wire gwr_awvalid_i,
    output wire gwr_awready_o,
    input wire [31:0] gwr_awaddr_i,
    input wire [3:0] gwr_awlen_i,
    input wire gwr_wvalid_i,
    output wire gwr_wready_o,
    input wire [255:0] gwr_wdata_i,
    input wire [31:0] gwr_wstrb_i,
    input wire gwr_wlast_i,
    output wire gwr_bvalid_o,
    input wire gwr_bready_i,
    output wire [1:0] gwr_bresp_o,
    output wire [31:0] m_axi_araddr_o,
    output wire [7:0] m_axi_arlen_o,
    output wire [2:0] m_axi_arsize_o,
    output wire [1:0] m_axi_arburst_o,
    output wire m_axi_arid_o,
    output wire m_axi_arvalid_o,
    input wire m_axi_arready_i,
    output wire [31:0] m_axi_awaddr_o,
    output wire [7:0] m_axi_awlen_o,
    output wire [2:0] m_axi_awsize_o,
    output wire [1:0] m_axi_awburst_o,
    output wire m_axi_awid_o,
    output wire m_axi_awvalid_o,
    input wire m_axi_awready_i,
    input wire m_axi_rid_i,
    input wire [255:0] m_axi_rdata_i,
    input wire [1:0] m_axi_rresp_i,
    input wire m_axi_rlast_i,
    input wire m_axi_rvalid_i,
    output wire m_axi_rready_o,
    output wire [255:0] m_axi_wdata_o,
    output wire [31:0] m_axi_wstrb_o,
    output wire m_axi_wlast_o,
    output wire m_axi_wvalid_o,
    input wire m_axi_wready_i,
    input wire m_axi_bid_i,
    input wire [1:0] m_axi_bresp_i,
    input wire m_axi_bvalid_i,
    output wire m_axi_bready_o,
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
    output wire gcmd_valid_o,
    input wire gcmd_ready_i,
    output wire [255:0] gcmd_data_o,
    input wire geom_idle_i,
    input wire geom_quiet_i,
    input wire geom_slot_ready_valid_i,
    input wire geom_slot_ready_slot_i,
    input wire tile_quiet_i,
    output wire gpu_stop_o,
    input wire [19:0] perf_geom_i,
    input wire [19:0] perf_tile_i
);
    localparam LOG_TEXTURE = $clog2(MAX_TEXTURE_SIZE);
    localparam [31:0] CAPS = (COLOR_BITS == 32 ? 32'd1 : 32'd0) |
        (DEPTH_BITS == 24 ? 32'd2 : 32'd0) | (LOG_TEXTURE << 2) |
        ((TEXTURE_CACHE_KIB/64-1) << 6);
    wire rst_cmd_n_w;
    wire rst_pixel_n_w;
    wire rst_bus_n_w;
    wire soft_reset_w;
    wire abort_w;
    wire doorbell_w;
    wire unused_enable_w;
    wire [31:0] desc_base_w;
    wire [31:0] desc_count_w;
    wire busy_w;
    wire idle_w;
    wire list_ready_w;
    wire [3:0] slot_status_w;
    wire list_done_w;
    wire frame_done_w;
    wire fence_done_w;
    wire fault_event_w;
    wire aborted_w;
    wire [31:0] frame_id_w;
    wire [31:0] fence_sequence_w;
    wire [1:0] fault_code_w;
    wire bus_fault_w;
    wire bus_quiet_w;
    wire backend_quiet_w;
    wire read_wait_w;
    wire write_wait_w;
    wire unused_pixel_busy_w;
    wire target_dma_busy_w;
    wire [1:0] passed_w;
    wire [59:0] perf_events_w;
    wire work_valid_w;
    wire work_ready_w;
    wire work_kind_w;
    wire [31:0] work_desc_w;
    wire [31:0] unused_work_frame_w;
    wire [19:0] work_range_w;
    wire work_done_w;

    wire prd_arvalid_w;
    wire prd_arready_w;
    wire [31:0] prd_araddr_w;
    wire [3:0] prd_arlen_w;
    wire prd_rvalid_w;
    wire prd_rready_w;
    wire [255:0] prd_rdata_w;
    wire [1:0] unused_prd_rresp_w;
    wire prd_rlast_w;
    wire cmd_arvalid_w;
    wire cmd_arready_w;
    wire [31:0] cmd_araddr_w;
    wire [3:0] cmd_arlen_w;
    wire cmd_rvalid_w;
    wire cmd_rready_w;
    wire [255:0] cmd_rdata_w;
    wire [1:0] cmd_rresp_w;
    wire cmd_rlast_w;
    wire pwr_awvalid_w;
    wire pwr_awready_w;
    wire [31:0] pwr_awaddr_w;
    wire [3:0] pwr_awlen_w;
    wire pwr_wvalid_w;
    wire pwr_wready_w;
    wire [255:0] pwr_wdata_w;
    wire [31:0] pwr_wstrb_w;
    wire pwr_wlast_w;
    wire pwr_bvalid_w;
    wire pwr_bready_w;
    wire [1:0] unused_pwr_bresp_w;
    assign cmd_arlen_w = 4'b0;
    assign perf_events_w[3:0] = {3'b0, busy_w};
    assign perf_events_w[7:4] = perf_geom_i[3:0];
    assign perf_events_w[11:8] = perf_geom_i[7:4];
    assign perf_events_w[15:12] = perf_geom_i[11:8];
    assign perf_events_w[19:16] = {2'b0, passed_w};
    assign perf_events_w[23:20] = perf_tile_i[3:0];
    assign perf_events_w[27:24] = {3'b0, read_wait_w};
    assign perf_events_w[31:28] = {3'b0, write_wait_w};
    assign perf_events_w[35:32] = perf_geom_i[15:12];
    assign perf_events_w[39:36] = perf_tile_i[7:4];
    assign perf_events_w[43:40] = perf_tile_i[11:8];
    assign perf_events_w[47:44] = perf_tile_i[15:12];
    assign perf_events_w[51:48] = {3'b0, target_dma_busy_w};
    assign perf_events_w[55:52] = perf_geom_i[19:16];
    assign perf_events_w[59:56] = perf_tile_i[19:16];

    edrv32_reset_copy u_cmd_reset (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .rst_n_o(rst_cmd_n_w)
    );
    edrv32_reset_copy u_pixel_reset (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .rst_n_o(rst_pixel_n_w)
    );
    edrv32_reset_copy u_bus_reset (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .rst_n_o(rst_bus_n_w)
    );
    edrv32_gpu2_cmd_regs u_regs (
        .clk_i(clk_i),
        .rst_n_i(rst_cmd_n_w),
        .s_apb_paddr_i(s_apb_paddr_i),
        .s_apb_pwdata_i(s_apb_pwdata_i),
        .s_apb_psel_i(s_apb_psel_i),
        .s_apb_penable_i(s_apb_penable_i),
        .s_apb_pwrite_i(s_apb_pwrite_i),
        .s_apb_prdata_o(s_apb_prdata_o),
        .s_apb_pready_o(s_apb_pready_o),
        .s_apb_pslverr_o(s_apb_pslverr_o),
        .busy_i(busy_w),
        .idle_i(idle_w),
        .list_ready_i(list_ready_w),
        .slot_status_i(slot_status_w),
        .done_i(list_done_w),
        .frame_i(frame_done_w),
        .frame_id_i(frame_id_w),
        .fence_i(fence_done_w),
        .fence_sequence_i(fence_sequence_w),
        .fault_i(fault_event_w),
        .fault_code_i(fault_code_w),
        .aborted_i(aborted_w),
        .caps_i(CAPS),
        .perf_events_i(perf_events_w),
        .enable_o(unused_enable_w),
        .abort_o(abort_w),
        .soft_reset_o(soft_reset_w),
        .doorbell_o(doorbell_w),
        .desc_base_o(desc_base_w),
        .desc_count_o(desc_count_w),
        .irq_o(irq_o)
    );
    edrv32_gpu2_cmd_control u_control (
        .clk_i(clk_i),
        .rst_n_i(rst_cmd_n_w),
        .soft_reset_i(soft_reset_w),
        .doorbell_i(doorbell_w),
        .abort_i(abort_w),
        .bus_fault_i(bus_fault_w),
        .desc_base_i(desc_base_w),
        .desc_count_i(desc_count_w),
        .geom_idle_i(geom_idle_i),
        .geom_quiet_i(geom_quiet_i),
        .tile_quiet_i(tile_quiet_i),
        .memory_quiet_i(bus_quiet_w),
        .pixel_quiet_i(backend_quiet_w),
        .geom_slot_ready_valid_i(geom_slot_ready_valid_i),
        .geom_slot_ready_slot_i(geom_slot_ready_slot_i),
        .cmd_arvalid_o(cmd_arvalid_w),
        .cmd_arready_i(cmd_arready_w),
        .cmd_araddr_o(cmd_araddr_w),
        .cmd_rvalid_i(cmd_rvalid_w),
        .cmd_rready_o(cmd_rready_w),
        .cmd_rdata_i(cmd_rdata_w),
        .gcmd_valid_o(gcmd_valid_o),
        .gcmd_ready_i(gcmd_ready_i),
        .gcmd_data_o(gcmd_data_o),
        .work_valid_o(work_valid_w),
        .work_ready_i(work_ready_w),
        .work_kind_o(work_kind_w),
        .work_desc_o(work_desc_w),
        .work_frame_o(unused_work_frame_w),
        .work_range_o(work_range_w),
        .work_done_i(work_done_w),
        .busy_o(busy_w),
        .idle_o(idle_w),
        .list_ready_o(list_ready_w),
        .gpu_stop_o(gpu_stop_o),
        .slot_status_o(slot_status_w),
        .done_o(list_done_w),
        .frame_o(frame_done_w),
        .fence_o(fence_done_w),
        .fault_o(fault_event_w),
        .aborted_o(aborted_w),
        .frame_id_o(frame_id_w),
        .fence_sequence_o(fence_sequence_w),
        .fault_code_o(fault_code_w)
    );
    edrv32_gpu2_pix_backend #(
        .COLOR_BITS(COLOR_BITS),
        .DEPTH_BITS(DEPTH_BITS)
    ) u_backend (
        .clk_i(clk_i),
        .rst_n_i(rst_pixel_n_w),
        .soft_reset_i(soft_reset_w),
        .stop_i(gpu_stop_o),
        .work_valid_i(work_valid_w),
        .work_ready_o(work_ready_w),
        .work_kind_i(work_kind_w),
        .work_desc_i(work_desc_w),
        .work_range_i(work_range_w),
        .work_done_o(work_done_w),
        .quiet_o(backend_quiet_w),
        .pixel_busy_o(unused_pixel_busy_w),
        .dma_busy_o(target_dma_busy_w),
        .passed_o(passed_w),
        .tjob_valid_o(tjob_valid_o),
        .tjob_ready_i(tjob_ready_i),
        .tjob_kind_o(tjob_kind_o),
        .tjob_tile_x_o(tjob_tile_x_o),
        .tjob_tile_y_o(tjob_tile_y_o),
        .tjob_bin_base_o(tjob_bin_base_o),
        .tjob_target_w_o(tjob_target_w_o),
        .tjob_target_h_o(tjob_target_h_o),
        .tjob_depth24_o(tjob_depth24_o),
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
        .prd_arvalid_o(prd_arvalid_w),
        .prd_arready_i(prd_arready_w),
        .prd_araddr_o(prd_araddr_w),
        .prd_arlen_o(prd_arlen_w),
        .prd_rvalid_i(prd_rvalid_w),
        .prd_rready_o(prd_rready_w),
        .prd_rdata_i(prd_rdata_w),
        .prd_rlast_i(prd_rlast_w),
        .pwr_awvalid_o(pwr_awvalid_w),
        .pwr_awready_i(pwr_awready_w),
        .pwr_awaddr_o(pwr_awaddr_w),
        .pwr_awlen_o(pwr_awlen_w),
        .pwr_wvalid_o(pwr_wvalid_w),
        .pwr_wready_i(pwr_wready_w),
        .pwr_wdata_o(pwr_wdata_w),
        .pwr_wstrb_o(pwr_wstrb_w),
        .pwr_wlast_o(pwr_wlast_w),
        .pwr_bvalid_i(pwr_bvalid_w),
        .pwr_bready_o(pwr_bready_w)
    );
    edrv32_gpu2_bus_arb u_bus (
        .clk_i(clk_i),
        .rst_n_i(rst_bus_n_w),
        .soft_reset_i(soft_reset_w),
        .grd_arvalid_i(grd_arvalid_i),
        .grd_arready_o(grd_arready_o),
        .grd_araddr_i(grd_araddr_i),
        .grd_arlen_i(grd_arlen_i),
        .grd_rvalid_o(grd_rvalid_o),
        .grd_rready_i(grd_rready_i),
        .grd_rdata_o(grd_rdata_o),
        .grd_rresp_o(grd_rresp_o),
        .grd_rlast_o(grd_rlast_o),
        .tlist_arvalid_i(tlist_arvalid_i),
        .tlist_arready_o(tlist_arready_o),
        .tlist_araddr_i(tlist_araddr_i),
        .tlist_arlen_i(tlist_arlen_i),
        .tlist_rvalid_o(tlist_rvalid_o),
        .tlist_rready_i(tlist_rready_i),
        .tlist_rdata_o(tlist_rdata_o),
        .tlist_rresp_o(tlist_rresp_o),
        .tlist_rlast_o(tlist_rlast_o),
        .ttex_arvalid_i(ttex_arvalid_i),
        .ttex_arready_o(ttex_arready_o),
        .ttex_araddr_i(ttex_araddr_i),
        .ttex_arlen_i(ttex_arlen_i),
        .ttex_rvalid_o(ttex_rvalid_o),
        .ttex_rready_i(ttex_rready_i),
        .ttex_rdata_o(ttex_rdata_o),
        .ttex_rresp_o(ttex_rresp_o),
        .ttex_rlast_o(ttex_rlast_o),
        .prd_arvalid_i(prd_arvalid_w),
        .prd_arready_o(prd_arready_w),
        .prd_araddr_i(prd_araddr_w),
        .prd_arlen_i(prd_arlen_w),
        .prd_rvalid_o(prd_rvalid_w),
        .prd_rready_i(prd_rready_w),
        .prd_rdata_o(prd_rdata_w),
        .prd_rresp_o(unused_prd_rresp_w),
        .prd_rlast_o(prd_rlast_w),
        .cmd_arvalid_i(cmd_arvalid_w),
        .cmd_arready_o(cmd_arready_w),
        .cmd_araddr_i(cmd_araddr_w),
        .cmd_arlen_i(cmd_arlen_w),
        .cmd_rvalid_o(cmd_rvalid_w),
        .cmd_rready_i(cmd_rready_w),
        .cmd_rdata_o(cmd_rdata_w),
        .cmd_rresp_o(cmd_rresp_w),
        .cmd_rlast_o(cmd_rlast_w),
        .gwr_awvalid_i(gwr_awvalid_i),
        .gwr_awready_o(gwr_awready_o),
        .gwr_awaddr_i(gwr_awaddr_i),
        .gwr_awlen_i(gwr_awlen_i),
        .gwr_wvalid_i(gwr_wvalid_i),
        .gwr_wready_o(gwr_wready_o),
        .gwr_wdata_i(gwr_wdata_i),
        .gwr_wstrb_i(gwr_wstrb_i),
        .gwr_wlast_i(gwr_wlast_i),
        .gwr_bvalid_o(gwr_bvalid_o),
        .gwr_bready_i(gwr_bready_i),
        .gwr_bresp_o(gwr_bresp_o),
        .pwr_awvalid_i(pwr_awvalid_w),
        .pwr_awready_o(pwr_awready_w),
        .pwr_awaddr_i(pwr_awaddr_w),
        .pwr_awlen_i(pwr_awlen_w),
        .pwr_wvalid_i(pwr_wvalid_w),
        .pwr_wready_o(pwr_wready_w),
        .pwr_wdata_i(pwr_wdata_w),
        .pwr_wstrb_i(pwr_wstrb_w),
        .pwr_wlast_i(pwr_wlast_w),
        .pwr_bvalid_o(pwr_bvalid_w),
        .pwr_bready_i(pwr_bready_w),
        .pwr_bresp_o(unused_pwr_bresp_w),
        .m_axi_araddr_o(m_axi_araddr_o),
        .m_axi_arlen_o(m_axi_arlen_o),
        .m_axi_arsize_o(m_axi_arsize_o),
        .m_axi_arburst_o(m_axi_arburst_o),
        .m_axi_arid_o(m_axi_arid_o),
        .m_axi_arvalid_o(m_axi_arvalid_o),
        .m_axi_arready_i(m_axi_arready_i),
        .m_axi_awaddr_o(m_axi_awaddr_o),
        .m_axi_awlen_o(m_axi_awlen_o),
        .m_axi_awsize_o(m_axi_awsize_o),
        .m_axi_awburst_o(m_axi_awburst_o),
        .m_axi_awid_o(m_axi_awid_o),
        .m_axi_awvalid_o(m_axi_awvalid_o),
        .m_axi_awready_i(m_axi_awready_i),
        .m_axi_rid_i(m_axi_rid_i),
        .m_axi_rdata_i(m_axi_rdata_i),
        .m_axi_rresp_i(m_axi_rresp_i),
        .m_axi_rlast_i(m_axi_rlast_i),
        .m_axi_rvalid_i(m_axi_rvalid_i),
        .m_axi_rready_o(m_axi_rready_o),
        .m_axi_wdata_o(m_axi_wdata_o),
        .m_axi_wstrb_o(m_axi_wstrb_o),
        .m_axi_wlast_o(m_axi_wlast_o),
        .m_axi_wvalid_o(m_axi_wvalid_o),
        .m_axi_wready_i(m_axi_wready_i),
        .m_axi_bid_i(m_axi_bid_i),
        .m_axi_bresp_i(m_axi_bresp_i),
        .m_axi_bvalid_i(m_axi_bvalid_i),
        .m_axi_bready_o(m_axi_bready_o),
        .read_wait_o(read_wait_w),
        .write_wait_o(write_wait_w),
        .fault_o(bus_fault_w),
        .quiet_o(bus_quiet_w)
    );
    wire [2:0] unused_cmd_response_w;
    assign unused_cmd_response_w = {cmd_rlast_w, cmd_rresp_w};
endmodule
