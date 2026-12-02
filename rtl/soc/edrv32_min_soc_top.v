// File: edrv32_min_soc_top.v
// Spec: min-soc-spec 2, 3.1, 4, 5.3; gpu-soc-spec 6, 8.
// Description: CPU v2 with system peripherals, 128 KiB SRAM and the DDR fabric.
//              The CPU exclusively owns memory crossbar port P2.
// Clock domains: clk_sys and clk_mem.
module edrv32_min_soc_top #(
    parameter ISSUE_WIDTH = 1,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    // Board clocks and global asynchronous reset.
    input wire clk_sys_i,
    input wire clk_mem_i,
    input wire rst_board_n_i,
    input wire mem_ready_i,

    // DDR controller AXI256 master (clk_mem), without B/R backpressure.
    output wire [3:0] ddr_awid_o,
    output wire [31:0] ddr_awaddr_o,
    output wire [3:0] ddr_awlen_o,
    output wire ddr_awvalid_o,
    input wire ddr_awready_i,
    output wire [255:0] ddr_wdata_o,
    output wire [31:0] ddr_wstrb_o,
    output wire ddr_wlast_o,
    output wire ddr_wvalid_o,
    input wire ddr_wready_i,
    input wire [3:0] ddr_bid_i,
    input wire [1:0] ddr_bresp_i,
    input wire ddr_bvalid_i,
    output wire [3:0] ddr_arid_o,
    output wire [31:0] ddr_araddr_o,
    output wire [3:0] ddr_arlen_o,
    output wire ddr_arvalid_o,
    input wire ddr_arready_i,
    input wire [3:0] ddr_rid_i,
    input wire [255:0] ddr_rdata_i,
    input wire [1:0] ddr_rresp_i,
    input wire ddr_rlast_i,
    input wire ddr_rvalid_i,

    // System peripherals.
    input wire uart0_rx_i,
    output wire uart0_tx_o,
    input wire [15:0] gpio0_i,
    output wire [15:0] gpio0_o,
    output wire [15:0] gpio0_oe_o
);
    // Subsystem buses and domain resets.
    wire rst_sys_n_w;
    wire [3:0] ic_axi_arid_w;
    wire [31:0] ic_axi_araddr_w;
    wire [7:0] ic_axi_arlen_w;
    wire [2:0] ic_axi_arsize_w;
    wire [1:0] ic_axi_arburst_w;
    wire ic_axi_arvalid_w;
    wire ic_axi_arready_w;
    wire [3:0] ic_axi_rid_w;
    wire [63:0] ic_axi_rdata_w;
    wire [1:0] ic_axi_rresp_w;
    wire ic_axi_rlast_w;
    wire ic_axi_rvalid_w;
    wire ic_axi_rready_w;
    wire [3:0] dc_axi_awid_w;
    wire [31:0] dc_axi_awaddr_w;
    wire [7:0] dc_axi_awlen_w;
    wire [2:0] dc_axi_awsize_w;
    wire [1:0] dc_axi_awburst_w;
    wire dc_axi_awvalid_w;
    wire dc_axi_awready_w;
    wire [63:0] dc_axi_wdata_w;
    wire [7:0] dc_axi_wstrb_w;
    wire dc_axi_wlast_w;
    wire dc_axi_wvalid_w;
    wire dc_axi_wready_w;
    wire [3:0] dc_axi_bid_w;
    wire [1:0] dc_axi_bresp_w;
    wire dc_axi_bvalid_w;
    wire dc_axi_bready_w;
    wire [3:0] dc_axi_arid_w;
    wire [31:0] dc_axi_araddr_w;
    wire [7:0] dc_axi_arlen_w;
    wire [2:0] dc_axi_arsize_w;
    wire [1:0] dc_axi_arburst_w;
    wire dc_axi_arvalid_w;
    wire dc_axi_arready_w;
    wire [3:0] dc_axi_rid_w;
    wire [63:0] dc_axi_rdata_w;
    wire [1:0] dc_axi_rresp_w;
    wire dc_axi_rlast_w;
    wire dc_axi_rvalid_w;
    wire dc_axi_rready_w;
    wire [11:0] cache_apb_paddr_w;
    wire cache_apb_psel_w;
    wire cache_apb_penable_w;
    wire cache_apb_pwrite_w;
    wire [31:0] cache_apb_pwdata_w;
    wire [3:0] cache_apb_pstrb_w;
    wire cache_apb_pready_w;
    wire [31:0] cache_apb_prdata_w;
    wire cache_apb_pslverr_w;
    wire irq_meip_w;
    wire irq_msip_w;
    wire irq_mtip_w;
    wire [63:0] mtime_w;
    wire irq_cache_w;
    wire unused_rst_sys_por_n_w;
    wire rst_mem_core_n_w;
    wire unused_rst_mem_n_w;
    wire [3:0] gw_awid_w;
    wire [31:0] gw_awaddr_w;
    wire [7:0] gw_awlen_w;
    wire [2:0] gw_awsize_w;
    wire [1:0] gw_awburst_w;
    wire gw_awvalid_w;
    wire gw_awready_w;
    wire [63:0] gw_wdata_w;
    wire [7:0] gw_wstrb_w;
    wire gw_wlast_w;
    wire gw_wvalid_w;
    wire gw_wready_w;
    wire [3:0] gw_bid_w;
    wire [1:0] gw_bresp_w;
    wire gw_bvalid_w;
    wire gw_bready_w;
    wire [3:0] gw_arid_w;
    wire [31:0] gw_araddr_w;
    wire [7:0] gw_arlen_w;
    wire [2:0] gw_arsize_w;
    wire [1:0] gw_arburst_w;
    wire gw_arvalid_w;
    wire gw_arready_w;
    wire [3:0] gw_rid_w;
    wire [63:0] gw_rdata_w;
    wire [1:0] gw_rresp_w;
    wire gw_rlast_w;
    wire gw_rvalid_w;
    wire gw_rready_w;
    wire [11:0] media_apb_paddr_w;
    wire [15:0] media_apb_psel_w;
    wire media_apb_penable_w;
    wire media_apb_pwrite_w;
    wire [31:0] media_apb_pwdata_w;
    wire [3:0] media_apb_pstrb_w;
    wire [511:0] media_apb_prdata_w;
    wire [15:0] media_apb_pready_w;
    wire [15:0] media_apb_pslverr_w;
    wire [15:8] irq_src_w;
    wire unused_sim_exit_valid_w;
    wire [31:0] unused_sim_exit_code_w;

    wire [63:0] unused_debug_w;
    wire [1:0] unused_i2c0_scl_w;
    wire [1:0] unused_i2c0_scl_oe_w;
    wire [1:0] unused_i2c0_sda_w;
    wire [1:0] unused_i2c0_sda_oe_w;
    wire unused_p0_arready_w;
    wire unused_p0_rid_w;
    wire [255:0] unused_p0_rdata_w;
    wire [1:0] unused_p0_rresp_w;
    wire unused_p0_rlast_w;
    wire unused_p0_rvalid_w;
    wire unused_p1_arready_w;
    wire unused_p1_rid_w;
    wire [255:0] unused_p1_rdata_w;
    wire [1:0] unused_p1_rresp_w;
    wire unused_p1_rlast_w;
    wire unused_p1_rvalid_w;
    wire unused_p3_awready_w;
    wire unused_p3_wready_w;
    wire unused_p3_bid_w;
    wire [1:0] unused_p3_bresp_w;
    wire unused_p3_bvalid_w;
    wire unused_p3_arready_w;
    wire unused_p3_rid_w;
    wire [255:0] unused_p3_rdata_w;
    wire [1:0] unused_p3_rresp_w;
    wire unused_p3_rlast_w;
    wire unused_p3_rvalid_w;
    wire unused_eth_awready_w;
    wire unused_eth_wready_w;
    wire unused_eth_bid_w;
    wire [1:0] unused_eth_bresp_w;
    wire unused_eth_bvalid_w;
    wire unused_eth_arready_w;
    wire unused_eth_rid_w;
    wire [255:0] unused_eth_rdata_w;
    wire [1:0] unused_eth_rresp_w;
    wire unused_eth_rlast_w;
    wire unused_eth_rvalid_w;

    // min-soc-spec 5.1: only media APB slot 8 and IRQ source 15 are populated.
    assign media_apb_prdata_w[0 +: 32] = 32'd0;
    assign media_apb_pready_w[0] = 1'b1;
    assign media_apb_pslverr_w[0] = 1'b1;
    assign media_apb_prdata_w[32 +: 32] = 32'd0;
    assign media_apb_pready_w[1] = 1'b1;
    assign media_apb_pslverr_w[1] = 1'b1;
    assign media_apb_prdata_w[64 +: 32] = 32'd0;
    assign media_apb_pready_w[2] = 1'b1;
    assign media_apb_pslverr_w[2] = 1'b1;
    assign media_apb_prdata_w[96 +: 32] = 32'd0;
    assign media_apb_pready_w[3] = 1'b1;
    assign media_apb_pslverr_w[3] = 1'b1;
    assign media_apb_prdata_w[128 +: 32] = 32'd0;
    assign media_apb_pready_w[4] = 1'b1;
    assign media_apb_pslverr_w[4] = 1'b1;
    assign media_apb_prdata_w[160 +: 32] = 32'd0;
    assign media_apb_pready_w[5] = 1'b1;
    assign media_apb_pslverr_w[5] = 1'b1;
    assign media_apb_prdata_w[192 +: 32] = 32'd0;
    assign media_apb_pready_w[6] = 1'b1;
    assign media_apb_pslverr_w[6] = 1'b1;
    assign media_apb_prdata_w[224 +: 32] = 32'd0;
    assign media_apb_pready_w[7] = 1'b1;
    assign media_apb_pslverr_w[7] = 1'b1;
    assign media_apb_prdata_w[288 +: 32] = 32'd0;
    assign media_apb_pready_w[9] = 1'b1;
    assign media_apb_pslverr_w[9] = 1'b1;
    assign media_apb_prdata_w[320 +: 32] = 32'd0;
    assign media_apb_pready_w[10] = 1'b1;
    assign media_apb_pslverr_w[10] = 1'b1;
    assign media_apb_prdata_w[352 +: 32] = 32'd0;
    assign media_apb_pready_w[11] = 1'b1;
    assign media_apb_pslverr_w[11] = 1'b1;
    assign media_apb_prdata_w[384 +: 32] = 32'd0;
    assign media_apb_pready_w[12] = 1'b1;
    assign media_apb_pslverr_w[12] = 1'b1;
    assign media_apb_prdata_w[416 +: 32] = 32'd0;
    assign media_apb_pready_w[13] = 1'b1;
    assign media_apb_pslverr_w[13] = 1'b1;
    assign media_apb_prdata_w[448 +: 32] = 32'd0;
    assign media_apb_pready_w[14] = 1'b1;
    assign media_apb_pslverr_w[14] = 1'b1;
    assign media_apb_prdata_w[480 +: 32] = 32'd0;
    assign media_apb_pready_w[15] = 1'b1;
    assign media_apb_pslverr_w[15] = 1'b1;
    assign irq_src_w[14:8] = 7'd0;
    wire unused_media_psel_w;
    assign unused_media_psel_w = |{media_apb_psel_w[15:9], media_apb_psel_w[7:0]};

    // SoC 5.3.5: the CPU region receives one local reset copy.
    wire rst_sys_cpu_n_w;
    edrv32_reset_copy u_reset_sys_cpu_n (
        .clk_i(clk_sys_i),
        .rst_n_i(rst_sys_n_w),
        .rst_n_o(rst_sys_cpu_n_w)
    );

    edrv32_cpu2_top #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_cpu (

        // Clock and reset domains.
        .clk_i(clk_sys_i),
        .rst_n_i(rst_sys_cpu_n_w),

        // iaxi interface.
        .ic_axi_arid_o(ic_axi_arid_w),
        .ic_axi_araddr_o(ic_axi_araddr_w),
        .ic_axi_arlen_o(ic_axi_arlen_w),
        .ic_axi_arsize_o(ic_axi_arsize_w),
        .ic_axi_arburst_o(ic_axi_arburst_w),
        .ic_axi_arvalid_o(ic_axi_arvalid_w),
        .ic_axi_arready_i(ic_axi_arready_w),
        .ic_axi_rid_i(ic_axi_rid_w),
        .ic_axi_rdata_i(ic_axi_rdata_w),
        .ic_axi_rresp_i(ic_axi_rresp_w),
        .ic_axi_rlast_i(ic_axi_rlast_w),
        .ic_axi_rvalid_i(ic_axi_rvalid_w),
        .ic_axi_rready_o(ic_axi_rready_w),

        // daxi interface.
        .dc_axi_awid_o(dc_axi_awid_w),
        .dc_axi_awaddr_o(dc_axi_awaddr_w),
        .dc_axi_awlen_o(dc_axi_awlen_w),
        .dc_axi_awsize_o(dc_axi_awsize_w),
        .dc_axi_awburst_o(dc_axi_awburst_w),
        .dc_axi_awvalid_o(dc_axi_awvalid_w),
        .dc_axi_awready_i(dc_axi_awready_w),
        .dc_axi_wdata_o(dc_axi_wdata_w),
        .dc_axi_wstrb_o(dc_axi_wstrb_w),
        .dc_axi_wlast_o(dc_axi_wlast_w),
        .dc_axi_wvalid_o(dc_axi_wvalid_w),
        .dc_axi_wready_i(dc_axi_wready_w),
        .dc_axi_bid_i(dc_axi_bid_w),
        .dc_axi_bresp_i(dc_axi_bresp_w),
        .dc_axi_bvalid_i(dc_axi_bvalid_w),
        .dc_axi_bready_o(dc_axi_bready_w),
        .dc_axi_arid_o(dc_axi_arid_w),
        .dc_axi_araddr_o(dc_axi_araddr_w),
        .dc_axi_arlen_o(dc_axi_arlen_w),
        .dc_axi_arsize_o(dc_axi_arsize_w),
        .dc_axi_arburst_o(dc_axi_arburst_w),
        .dc_axi_arvalid_o(dc_axi_arvalid_w),
        .dc_axi_arready_i(dc_axi_arready_w),
        .dc_axi_rid_i(dc_axi_rid_w),
        .dc_axi_rdata_i(dc_axi_rdata_w),
        .dc_axi_rresp_i(dc_axi_rresp_w),
        .dc_axi_rlast_i(dc_axi_rlast_w),
        .dc_axi_rvalid_i(dc_axi_rvalid_w),
        .dc_axi_rready_o(dc_axi_rready_w),

        // APB engine control.
        .apb_paddr_i(cache_apb_paddr_w),
        .apb_psel_i(cache_apb_psel_w),
        .apb_penable_i(cache_apb_penable_w),
        .apb_pwrite_i(cache_apb_pwrite_w),
        .apb_pwdata_i(cache_apb_pwdata_w),
        .apb_pstrb_i(cache_apb_pstrb_w),
        .apb_pready_o(cache_apb_pready_w),
        .apb_prdata_o(cache_apb_prdata_w),
        .apb_pslverr_o(cache_apb_pslverr_w),

        // irq interface.
        .irq_meip_i(irq_meip_w),
        .irq_msip_i(irq_msip_w),
        .irq_mtip_i(irq_mtip_w),

        // mtime interface.
        .mtime_i(mtime_w),

        // debug interface.
        .debug_o(unused_debug_w),

        // irq interface.
        .cache_irq_o(irq_cache_w)
    );

    // SYS interfaces retain their owning subsystem and engine signal stems.
    edrv32_sys_subsys_min u_sys (

        // Clock and reset domains.
        .clk_sys_i(clk_sys_i),
        .clk_mem_i(clk_mem_i),
        .rst_n_i(rst_board_n_i),
        .mem_ready_i(mem_ready_i),
        .rst_sys_por_n_o(unused_rst_sys_por_n_w),
        .rst_sys_n_o(rst_sys_n_w),
        .rst_mem_core_n_o(rst_mem_core_n_w),
        .rst_mem_n_o(unused_rst_mem_n_w),

        // m0 interface.
        .m0_arid_i(ic_axi_arid_w),
        .m0_araddr_i(ic_axi_araddr_w),
        .m0_arlen_i(ic_axi_arlen_w),
        .m0_arsize_i(ic_axi_arsize_w),
        .m0_arburst_i(ic_axi_arburst_w),
        .m0_arvalid_i(ic_axi_arvalid_w),
        .m0_arready_o(ic_axi_arready_w),
        .m0_rid_o(ic_axi_rid_w),
        .m0_rdata_o(ic_axi_rdata_w),
        .m0_rresp_o(ic_axi_rresp_w),
        .m0_rlast_o(ic_axi_rlast_w),
        .m0_rvalid_o(ic_axi_rvalid_w),
        .m0_rready_i(ic_axi_rready_w),

        // m1 interface.
        .m1_awid_i(dc_axi_awid_w),
        .m1_awaddr_i(dc_axi_awaddr_w),
        .m1_awlen_i(dc_axi_awlen_w),
        .m1_awsize_i(dc_axi_awsize_w),
        .m1_awburst_i(dc_axi_awburst_w),
        .m1_awvalid_i(dc_axi_awvalid_w),
        .m1_awready_o(dc_axi_awready_w),
        .m1_wdata_i(dc_axi_wdata_w),
        .m1_wstrb_i(dc_axi_wstrb_w),
        .m1_wlast_i(dc_axi_wlast_w),
        .m1_wvalid_i(dc_axi_wvalid_w),
        .m1_wready_o(dc_axi_wready_w),
        .m1_bid_o(dc_axi_bid_w),
        .m1_bresp_o(dc_axi_bresp_w),
        .m1_bvalid_o(dc_axi_bvalid_w),
        .m1_bready_i(dc_axi_bready_w),
        .m1_arid_i(dc_axi_arid_w),
        .m1_araddr_i(dc_axi_araddr_w),
        .m1_arlen_i(dc_axi_arlen_w),
        .m1_arsize_i(dc_axi_arsize_w),
        .m1_arburst_i(dc_axi_arburst_w),
        .m1_arvalid_i(dc_axi_arvalid_w),
        .m1_arready_o(dc_axi_arready_w),
        .m1_rid_o(dc_axi_rid_w),
        .m1_rdata_o(dc_axi_rdata_w),
        .m1_rresp_o(dc_axi_rresp_w),
        .m1_rlast_o(dc_axi_rlast_w),
        .m1_rvalid_o(dc_axi_rvalid_w),
        .m1_rready_i(dc_axi_rready_w),

        // s6 interface.
        .s6_awid_o(gw_awid_w),
        .s6_awaddr_o(gw_awaddr_w),
        .s6_awlen_o(gw_awlen_w),
        .s6_awsize_o(gw_awsize_w),
        .s6_awburst_o(gw_awburst_w),
        .s6_awvalid_o(gw_awvalid_w),
        .s6_awready_i(gw_awready_w),
        .s6_wdata_o(gw_wdata_w),
        .s6_wstrb_o(gw_wstrb_w),
        .s6_wlast_o(gw_wlast_w),
        .s6_wvalid_o(gw_wvalid_w),
        .s6_wready_i(gw_wready_w),
        .s6_bid_i(gw_bid_w),
        .s6_bresp_i(gw_bresp_w),
        .s6_bvalid_i(gw_bvalid_w),
        .s6_bready_o(gw_bready_w),
        .s6_arid_o(gw_arid_w),
        .s6_araddr_o(gw_araddr_w),
        .s6_arlen_o(gw_arlen_w),
        .s6_arsize_o(gw_arsize_w),
        .s6_arburst_o(gw_arburst_w),
        .s6_arvalid_o(gw_arvalid_w),
        .s6_arready_i(gw_arready_w),
        .s6_rid_i(gw_rid_w),
        .s6_rdata_i(gw_rdata_w),
        .s6_rresp_i(gw_rresp_w),
        .s6_rlast_i(gw_rlast_w),
        .s6_rvalid_i(gw_rvalid_w),
        .s6_rready_o(gw_rready_w),

        // APB media slots.
        .media_apb_paddr_o(media_apb_paddr_w),
        .media_apb_psel_o(media_apb_psel_w),
        .media_apb_penable_o(media_apb_penable_w),
        .media_apb_pwrite_o(media_apb_pwrite_w),
        .media_apb_pwdata_o(media_apb_pwdata_w),
        .media_apb_pstrb_o(media_apb_pstrb_w),
        .media_apb_prdata_i(media_apb_prdata_w),
        .media_apb_pready_i(media_apb_pready_w),
        .media_apb_pslverr_i(media_apb_pslverr_w),

        // APB cache control.
        .cache_apb_paddr_o(cache_apb_paddr_w),
        .cache_apb_psel_o(cache_apb_psel_w),
        .cache_apb_penable_o(cache_apb_penable_w),
        .cache_apb_pwrite_o(cache_apb_pwrite_w),
        .cache_apb_pwdata_o(cache_apb_pwdata_w),
        .cache_apb_pstrb_o(cache_apb_pstrb_w),
        .cache_apb_prdata_i(cache_apb_prdata_w),
        .cache_apb_pready_i(cache_apb_pready_w),
        .cache_apb_pslverr_i(cache_apb_pslverr_w),

        // irq interface.
        .irq_cache_i(irq_cache_w),
        .irq_src_i(irq_src_w),

        // mtime interface.
        .mtime_o(mtime_w),

        // irq interface.
        .irq_mtip_o(irq_mtip_w),
        .irq_msip_o(irq_msip_w),
        .irq_meip_o(irq_meip_w),

        // uart0 interface.
        .uart0_rx_i(uart0_rx_i),
        .uart0_tx_o(uart0_tx_o),

        // gpio interface.
        .gpio_i(gpio0_i),
        .gpio_o(gpio0_o),
        .gpio_oe_o(gpio0_oe_o),

        // i2c0 interface.
        .i2c0_scl_i(2'b11),
        .i2c0_scl_o(unused_i2c0_scl_w),
        .i2c0_scl_oe_o(unused_i2c0_scl_oe_w),
        .i2c0_sda_i(2'b11),
        .i2c0_sda_o(unused_i2c0_sda_w),
        .i2c0_sda_oe_o(unused_i2c0_sda_oe_w),

        // sim interface.
        .sim_exit_valid_o(unused_sim_exit_valid_w),
        .sim_exit_code_o(unused_sim_exit_code_w)
    );

    // MEM interfaces retain their owning subsystem and engine signal stems.
    edrv32_mem_subsys_gpu u_mem (

        // Clock and reset domains.
        .clk_sys_i(clk_sys_i),
        .clk_mem_i(clk_mem_i),
        .rst_sys_n_i(rst_sys_n_w),
        .rst_mem_core_n_i(rst_mem_core_n_w),

        // gw interface.
        .gw_awid_i(gw_awid_w),
        .gw_awaddr_i(gw_awaddr_w),
        .gw_awlen_i(gw_awlen_w),
        .gw_awvalid_i(gw_awvalid_w),
        .gw_awready_o(gw_awready_w),
        .gw_wdata_i(gw_wdata_w),
        .gw_wstrb_i(gw_wstrb_w),
        .gw_wlast_i(gw_wlast_w),
        .gw_wvalid_i(gw_wvalid_w),
        .gw_wready_o(gw_wready_w),
        .gw_bid_o(gw_bid_w),
        .gw_bresp_o(gw_bresp_w),
        .gw_bvalid_o(gw_bvalid_w),
        .gw_bready_i(gw_bready_w),
        .gw_arid_i(gw_arid_w),
        .gw_araddr_i(gw_araddr_w),
        .gw_arlen_i(gw_arlen_w),
        .gw_arvalid_i(gw_arvalid_w),
        .gw_arready_o(gw_arready_w),
        .gw_rid_o(gw_rid_w),
        .gw_rdata_o(gw_rdata_w),
        .gw_rresp_o(gw_rresp_w),
        .gw_rlast_o(gw_rlast_w),
        .gw_rvalid_o(gw_rvalid_w),
        .gw_rready_i(gw_rready_w),
        .gw_awsize_i(gw_awsize_w),
        .gw_awburst_i(gw_awburst_w),
        .gw_arsize_i(gw_arsize_w),
        .gw_arburst_i(gw_arburst_w),

        // p0 interface.
        .p0_arid_i(1'd0),
        .p0_araddr_i(32'd0),
        .p0_arlen_i(4'd0),
        .p0_arvalid_i(1'd0),
        .p0_arready_o(unused_p0_arready_w),
        .p0_rid_o(unused_p0_rid_w),
        .p0_rdata_o(unused_p0_rdata_w),
        .p0_rresp_o(unused_p0_rresp_w),
        .p0_rlast_o(unused_p0_rlast_w),
        .p0_rvalid_o(unused_p0_rvalid_w),
        .p0_rready_i(1'd0),
        .p0_urgent_i(1'd0),

        // p1 interface.
        .p1_arid_i(1'd0),
        .p1_araddr_i(32'd0),
        .p1_arlen_i(4'd0),
        .p1_arvalid_i(1'd0),
        .p1_arready_o(unused_p1_arready_w),
        .p1_rid_o(unused_p1_rid_w),
        .p1_rdata_o(unused_p1_rdata_w),
        .p1_rresp_o(unused_p1_rresp_w),
        .p1_rlast_o(unused_p1_rlast_w),
        .p1_rvalid_o(unused_p1_rvalid_w),
        .p1_rready_i(1'd0),
        .p1_urgent_i(1'd0),

        // p3 interface.
        .p3_awid_i(1'd0),
        .p3_awaddr_i(32'd0),
        .p3_awlen_i(4'd0),
        .p3_awvalid_i(1'd0),
        .p3_awready_o(unused_p3_awready_w),
        .p3_wdata_i(256'd0),
        .p3_wstrb_i(32'd0),
        .p3_wlast_i(1'd0),
        .p3_wvalid_i(1'd0),
        .p3_wready_o(unused_p3_wready_w),
        .p3_bid_o(unused_p3_bid_w),
        .p3_bresp_o(unused_p3_bresp_w),
        .p3_bvalid_o(unused_p3_bvalid_w),
        .p3_bready_i(1'd0),
        .p3_arid_i(1'd0),
        .p3_araddr_i(32'd0),
        .p3_arlen_i(4'd0),
        .p3_arvalid_i(1'd0),
        .p3_arready_o(unused_p3_arready_w),
        .p3_rid_o(unused_p3_rid_w),
        .p3_rdata_o(unused_p3_rdata_w),
        .p3_rresp_o(unused_p3_rresp_w),
        .p3_rlast_o(unused_p3_rlast_w),
        .p3_rvalid_o(unused_p3_rvalid_w),
        .p3_rready_i(1'd0),

        // eth interface.
        .eth_awid_i(1'd0),
        .eth_awaddr_i(32'd0),
        .eth_awlen_i(4'd0),
        .eth_awvalid_i(1'd0),
        .eth_awready_o(unused_eth_awready_w),
        .eth_wdata_i(256'd0),
        .eth_wstrb_i(32'd0),
        .eth_wlast_i(1'd0),
        .eth_wvalid_i(1'd0),
        .eth_wready_o(unused_eth_wready_w),
        .eth_bid_o(unused_eth_bid_w),
        .eth_bresp_o(unused_eth_bresp_w),
        .eth_bvalid_o(unused_eth_bvalid_w),
        .eth_bready_i(1'd0),
        .eth_arid_i(1'd0),
        .eth_araddr_i(32'd0),
        .eth_arlen_i(4'd0),
        .eth_arvalid_i(1'd0),
        .eth_arready_o(unused_eth_arready_w),
        .eth_rid_o(unused_eth_rid_w),
        .eth_rdata_o(unused_eth_rdata_w),
        .eth_rresp_o(unused_eth_rresp_w),
        .eth_rlast_o(unused_eth_rlast_w),
        .eth_rvalid_o(unused_eth_rvalid_w),
        .eth_rready_i(1'd0),

        // ddr interface.
        .ddr_awid_o(ddr_awid_o),
        .ddr_awaddr_o(ddr_awaddr_o),
        .ddr_awlen_o(ddr_awlen_o),
        .ddr_awvalid_o(ddr_awvalid_o),
        .ddr_awready_i(ddr_awready_i),
        .ddr_wdata_o(ddr_wdata_o),
        .ddr_wstrb_o(ddr_wstrb_o),
        .ddr_wlast_o(ddr_wlast_o),
        .ddr_wvalid_o(ddr_wvalid_o),
        .ddr_wready_i(ddr_wready_i),
        .ddr_bid_i(ddr_bid_i),
        .ddr_bresp_i(ddr_bresp_i),
        .ddr_bvalid_i(ddr_bvalid_i),
        .ddr_arid_o(ddr_arid_o),
        .ddr_araddr_o(ddr_araddr_o),
        .ddr_arlen_o(ddr_arlen_o),
        .ddr_arvalid_o(ddr_arvalid_o),
        .ddr_arready_i(ddr_arready_i),
        .ddr_rid_i(ddr_rid_i),
        .ddr_rdata_i(ddr_rdata_i),
        .ddr_rresp_i(ddr_rresp_i),
        .ddr_rlast_i(ddr_rlast_i),
        .ddr_rvalid_i(ddr_rvalid_i),

        // APB memory fabric control.
        .xbar_apb_paddr_i(media_apb_paddr_w),
        .xbar_apb_psel_i(media_apb_psel_w[8]),
        .xbar_apb_penable_i(media_apb_penable_w),
        .xbar_apb_pwrite_i(media_apb_pwrite_w),
        .xbar_apb_pwdata_i(media_apb_pwdata_w),
        .xbar_apb_pstrb_i(media_apb_pstrb_w),
        .xbar_apb_pready_o(media_apb_pready_w[8]),
        .xbar_apb_prdata_o(media_apb_prdata_w[256 +: 32]),
        .xbar_apb_pslverr_o(media_apb_pslverr_w[8]),

        // irq interface.
        .irq_mem_xbar_o(irq_src_w[15])
    );

endmodule
