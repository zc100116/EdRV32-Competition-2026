// File: edrv32_gpu2_top.v
// Spec: gpu-v2-spec 3; gpu-v2-unit-interfaces 4.1-4.7.
// Description: Geometry, tile and command/pixel package interconnect.
// Clock domain: clk_gpu.
module edrv32_gpu2_top #(
    parameter COLOR_BITS = 16,
    parameter DEPTH_BITS = 16,
    parameter MAX_TEXTURE_SIZE = 256,
    parameter TEXTURE_CACHE_KIB = 64
) (
    input wire clk_gpu_i,
    input wire rst_gpu_n_i,
    input wire [31:0] s_apb_paddr_i,
    input wire [31:0] s_apb_pwdata_i,
    input wire s_apb_psel_i,
    input wire s_apb_penable_i,
    input wire s_apb_pwrite_i,
    output wire [31:0] s_apb_prdata_o,
    output wire s_apb_pready_o,
    output wire s_apb_pslverr_o,
    output wire irq_o,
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
    output wire m_axi_bready_o
);
    wire rst_geom_n_w;
    wire rst_tile_n_w;
    wire grd_arvalid_w;
    wire grd_arready_w;
    wire [31:0] grd_araddr_w;
    wire [3:0] grd_arlen_w;
    wire grd_rvalid_w;
    wire grd_rready_w;
    wire [255:0] grd_rdata_w;
    wire [1:0] grd_rresp_w;
    wire grd_rlast_w;
    wire tlist_arvalid_w;
    wire tlist_arready_w;
    wire [31:0] tlist_araddr_w;
    wire [3:0] tlist_arlen_w;
    wire tlist_rvalid_w;
    wire tlist_rready_w;
    wire [255:0] tlist_rdata_w;
    wire [1:0] tlist_rresp_w;
    wire tlist_rlast_w;
    wire ttex_arvalid_w;
    wire ttex_arready_w;
    wire [31:0] ttex_araddr_w;
    wire [3:0] ttex_arlen_w;
    wire ttex_rvalid_w;
    wire ttex_rready_w;
    wire [255:0] ttex_rdata_w;
    wire [1:0] ttex_rresp_w;
    wire ttex_rlast_w;
    wire gwr_awvalid_w;
    wire gwr_awready_w;
    wire [31:0] gwr_awaddr_w;
    wire [3:0] gwr_awlen_w;
    wire gwr_wvalid_w;
    wire gwr_wready_w;
    wire [255:0] gwr_wdata_w;
    wire [31:0] gwr_wstrb_w;
    wire gwr_wlast_w;
    wire gwr_bvalid_w;
    wire gwr_bready_w;
    wire [1:0] gwr_bresp_w;
    wire tjob_valid_w;
    wire tjob_ready_w;
    wire tjob_kind_w;
    wire [4:0] tjob_tile_x_w;
    wire [4:0] tjob_tile_y_w;
    wire [31:0] tjob_bin_base_w;
    wire [11:0] tjob_target_w_w;
    wire [11:0] tjob_target_h_w;
    wire tjob_depth24_w;
    wire frag_valid_w;
    wire frag_ready_w;
    wire [2:0] frag_kind_w;
    wire [1:0] frag_lane_valid_w;
    wire [11:0] frag_x_w;
    wire [11:0] frag_y_w;
    wire [47:0] frag_depth_w;
    wire [63:0] frag_primary_w;
    wire [63:0] frag_tex0_w;
    wire [63:0] frag_tex1_w;
    wire [25:0] frag_fog_w;
    wire [15:0] frag_coverage_w;
    wire gcmd_valid_w;
    wire gcmd_ready_w;
    wire [255:0] gcmd_data_w;
    wire geom_idle_w;
    wire geom_quiet_w;
    wire geom_slot_ready_valid_w;
    wire geom_slot_ready_slot_w;
    wire tile_quiet_w;
    wire gpu_stop_w;
    wire [19:0] perf_geom_w;
    wire [19:0] perf_tile_w;

    edrv32_reset_copy u_reset_geom (
        .clk_i(clk_gpu_i),
        .rst_n_i(rst_gpu_n_i),
        .rst_n_o(rst_geom_n_w)
    );

    edrv32_reset_copy u_reset_tile (
        .clk_i(clk_gpu_i),
        .rst_n_i(rst_gpu_n_i),
        .rst_n_o(rst_tile_n_w)
    );

    edrv32_gpu2_cmdpix #(
        .COLOR_BITS(COLOR_BITS),
        .DEPTH_BITS(DEPTH_BITS),
        .MAX_TEXTURE_SIZE(MAX_TEXTURE_SIZE),
        .TEXTURE_CACHE_KIB(TEXTURE_CACHE_KIB)
    ) u_cmdpix (
        .clk_i(clk_gpu_i),
        .rst_n_i(rst_gpu_n_i),
        .s_apb_paddr_i(s_apb_paddr_i),
        .s_apb_pwdata_i(s_apb_pwdata_i),
        .s_apb_psel_i(s_apb_psel_i),
        .s_apb_penable_i(s_apb_penable_i),
        .s_apb_pwrite_i(s_apb_pwrite_i),
        .s_apb_prdata_o(s_apb_prdata_o),
        .s_apb_pready_o(s_apb_pready_o),
        .s_apb_pslverr_o(s_apb_pslverr_o),
        .irq_o(irq_o),
        .grd_arvalid_i(grd_arvalid_w),
        .grd_arready_o(grd_arready_w),
        .grd_araddr_i(grd_araddr_w),
        .grd_arlen_i(grd_arlen_w),
        .grd_rvalid_o(grd_rvalid_w),
        .grd_rready_i(grd_rready_w),
        .grd_rdata_o(grd_rdata_w),
        .grd_rresp_o(grd_rresp_w),
        .grd_rlast_o(grd_rlast_w),
        .tlist_arvalid_i(tlist_arvalid_w),
        .tlist_arready_o(tlist_arready_w),
        .tlist_araddr_i(tlist_araddr_w),
        .tlist_arlen_i(tlist_arlen_w),
        .tlist_rvalid_o(tlist_rvalid_w),
        .tlist_rready_i(tlist_rready_w),
        .tlist_rdata_o(tlist_rdata_w),
        .tlist_rresp_o(tlist_rresp_w),
        .tlist_rlast_o(tlist_rlast_w),
        .ttex_arvalid_i(ttex_arvalid_w),
        .ttex_arready_o(ttex_arready_w),
        .ttex_araddr_i(ttex_araddr_w),
        .ttex_arlen_i(ttex_arlen_w),
        .ttex_rvalid_o(ttex_rvalid_w),
        .ttex_rready_i(ttex_rready_w),
        .ttex_rdata_o(ttex_rdata_w),
        .ttex_rresp_o(ttex_rresp_w),
        .ttex_rlast_o(ttex_rlast_w),
        .gwr_awvalid_i(gwr_awvalid_w),
        .gwr_awready_o(gwr_awready_w),
        .gwr_awaddr_i(gwr_awaddr_w),
        .gwr_awlen_i(gwr_awlen_w),
        .gwr_wvalid_i(gwr_wvalid_w),
        .gwr_wready_o(gwr_wready_w),
        .gwr_wdata_i(gwr_wdata_w),
        .gwr_wstrb_i(gwr_wstrb_w),
        .gwr_wlast_i(gwr_wlast_w),
        .gwr_bvalid_o(gwr_bvalid_w),
        .gwr_bready_i(gwr_bready_w),
        .gwr_bresp_o(gwr_bresp_w),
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
        .tjob_valid_o(tjob_valid_w),
        .tjob_ready_i(tjob_ready_w),
        .tjob_kind_o(tjob_kind_w),
        .tjob_tile_x_o(tjob_tile_x_w),
        .tjob_tile_y_o(tjob_tile_y_w),
        .tjob_bin_base_o(tjob_bin_base_w),
        .tjob_target_w_o(tjob_target_w_w),
        .tjob_target_h_o(tjob_target_h_w),
        .tjob_depth24_o(tjob_depth24_w),
        .frag_valid_i(frag_valid_w),
        .frag_ready_o(frag_ready_w),
        .frag_kind_i(frag_kind_w),
        .frag_lane_valid_i(frag_lane_valid_w),
        .frag_x_i(frag_x_w),
        .frag_y_i(frag_y_w),
        .frag_depth_i(frag_depth_w),
        .frag_primary_i(frag_primary_w),
        .frag_tex0_i(frag_tex0_w),
        .frag_tex1_i(frag_tex1_w),
        .frag_fog_i(frag_fog_w),
        .frag_coverage_i(frag_coverage_w),
        .gcmd_valid_o(gcmd_valid_w),
        .gcmd_ready_i(gcmd_ready_w),
        .gcmd_data_o(gcmd_data_w),
        .geom_idle_i(geom_idle_w),
        .geom_quiet_i(geom_quiet_w),
        .geom_slot_ready_valid_i(geom_slot_ready_valid_w),
        .geom_slot_ready_slot_i(geom_slot_ready_slot_w),
        .tile_quiet_i(tile_quiet_w),
        .gpu_stop_o(gpu_stop_w),
        .perf_geom_i(perf_geom_w),
        .perf_tile_i(perf_tile_w)
    );

    edrv32_gpu2_geom u_geom (
        .clk_i(clk_gpu_i),
        .rst_n_i(rst_geom_n_w),
        .grd_arvalid_o(grd_arvalid_w),
        .grd_arready_i(grd_arready_w),
        .grd_araddr_o(grd_araddr_w),
        .grd_arlen_o(grd_arlen_w),
        .grd_rvalid_i(grd_rvalid_w),
        .grd_rready_o(grd_rready_w),
        .grd_rdata_i(grd_rdata_w),
        .grd_rresp_i(grd_rresp_w),
        .grd_rlast_i(grd_rlast_w),
        .gwr_awvalid_o(gwr_awvalid_w),
        .gwr_awready_i(gwr_awready_w),
        .gwr_awaddr_o(gwr_awaddr_w),
        .gwr_awlen_o(gwr_awlen_w),
        .gwr_wvalid_o(gwr_wvalid_w),
        .gwr_wready_i(gwr_wready_w),
        .gwr_wdata_o(gwr_wdata_w),
        .gwr_wstrb_o(gwr_wstrb_w),
        .gwr_wlast_o(gwr_wlast_w),
        .gwr_bvalid_i(gwr_bvalid_w),
        .gwr_bready_o(gwr_bready_w),
        .gwr_bresp_i(gwr_bresp_w),
        .gcmd_valid_i(gcmd_valid_w),
        .gcmd_ready_o(gcmd_ready_w),
        .gcmd_data_i(gcmd_data_w),
        .geom_idle_o(geom_idle_w),
        .geom_quiet_o(geom_quiet_w),
        .geom_slot_ready_valid_o(geom_slot_ready_valid_w),
        .geom_slot_ready_slot_o(geom_slot_ready_slot_w),
        .perf_geom_o(perf_geom_w),
        .gpu_stop_i(gpu_stop_w)
    );

    edrv32_gpu2_tile #(
        .MAX_TEXTURE_SIZE(MAX_TEXTURE_SIZE),
        .TEXTURE_CACHE_KIB(TEXTURE_CACHE_KIB)
    ) u_tile (
        .clk_i(clk_gpu_i),
        .rst_n_i(rst_tile_n_w),
        .tlist_arvalid_o(tlist_arvalid_w),
        .tlist_arready_i(tlist_arready_w),
        .tlist_araddr_o(tlist_araddr_w),
        .tlist_arlen_o(tlist_arlen_w),
        .tlist_rvalid_i(tlist_rvalid_w),
        .tlist_rready_o(tlist_rready_w),
        .tlist_rdata_i(tlist_rdata_w),
        .tlist_rresp_i(tlist_rresp_w),
        .tlist_rlast_i(tlist_rlast_w),
        .ttex_arvalid_o(ttex_arvalid_w),
        .ttex_arready_i(ttex_arready_w),
        .ttex_araddr_o(ttex_araddr_w),
        .ttex_arlen_o(ttex_arlen_w),
        .ttex_rvalid_i(ttex_rvalid_w),
        .ttex_rready_o(ttex_rready_w),
        .ttex_rdata_i(ttex_rdata_w),
        .ttex_rresp_i(ttex_rresp_w),
        .ttex_rlast_i(ttex_rlast_w),
        .tjob_valid_i(tjob_valid_w),
        .tjob_ready_o(tjob_ready_w),
        .tjob_kind_i(tjob_kind_w),
        .tjob_tile_x_i(tjob_tile_x_w),
        .tjob_tile_y_i(tjob_tile_y_w),
        .tjob_bin_base_i(tjob_bin_base_w),
        .tjob_target_w_i(tjob_target_w_w),
        .tjob_target_h_i(tjob_target_h_w),
        .tjob_depth24_i(tjob_depth24_w),
        .frag_valid_o(frag_valid_w),
        .frag_ready_i(frag_ready_w),
        .frag_kind_o(frag_kind_w),
        .frag_lane_valid_o(frag_lane_valid_w),
        .frag_x_o(frag_x_w),
        .frag_y_o(frag_y_w),
        .frag_depth_o(frag_depth_w),
        .frag_primary_o(frag_primary_w),
        .frag_tex0_o(frag_tex0_w),
        .frag_tex1_o(frag_tex1_w),
        .frag_fog_o(frag_fog_w),
        .frag_coverage_o(frag_coverage_w),
        .tile_quiet_o(tile_quiet_w),
        .perf_tile_o(perf_tile_w),
        .gpu_stop_i(gpu_stop_w)
    );
endmodule
