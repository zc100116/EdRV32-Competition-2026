// File: edrv32_fpga_probe_gpu2_cmdpix_top.v
// Spec: gpu-v2-spec 3-7; G-RP full-package PDS calibration.
// Description: Independent registered LFSR inputs and fieldwise preserved output capture.
//              This is a timing/resource stimulus, not a functional AXI/G/T service model.
// Clock domain: clk_gpu, directly supplied at clk_i; 220 MHz constraint.
module edrv32_fpga_probe_gpu2_cmdpix_top (
    input wire clk_i,
    input wire rst_n_i,
    output reg fold_o
);
    wire [31:0] stimulus_w [0:35];
    reg [52:0] observed_fold_r;
    genvar stream;
    wire [31:0] s_apb_paddr_w;
    wire [31:0] s_apb_pwdata_w;
    wire s_apb_psel_w;
    wire s_apb_penable_w;
    wire s_apb_pwrite_w;
    wire grd_arvalid_w;
    wire [31:0] grd_araddr_w;
    wire [3:0] grd_arlen_w;
    wire grd_rready_w;
    wire tlist_arvalid_w;
    wire [31:0] tlist_araddr_w;
    wire [3:0] tlist_arlen_w;
    wire tlist_rready_w;
    wire ttex_arvalid_w;
    wire [31:0] ttex_araddr_w;
    wire [3:0] ttex_arlen_w;
    wire ttex_rready_w;
    wire gwr_awvalid_w;
    wire [31:0] gwr_awaddr_w;
    wire [3:0] gwr_awlen_w;
    wire gwr_wvalid_w;
    wire [255:0] gwr_wdata_w;
    wire [31:0] gwr_wstrb_w;
    wire gwr_wlast_w;
    wire gwr_bready_w;
    wire m_axi_arready_w;
    wire m_axi_awready_w;
    wire m_axi_rid_w;
    wire [255:0] m_axi_rdata_w;
    wire [1:0] m_axi_rresp_w;
    wire m_axi_rlast_w;
    wire m_axi_rvalid_w;
    wire m_axi_wready_w;
    wire m_axi_bid_w;
    wire [1:0] m_axi_bresp_w;
    wire m_axi_bvalid_w;
    wire tjob_ready_w;
    wire frag_valid_w;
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
    wire gcmd_ready_w;
    wire geom_idle_w;
    wire geom_quiet_w;
    wire geom_slot_ready_valid_w;
    wire geom_slot_ready_slot_w;
    wire tile_quiet_w;
    wire [19:0] perf_geom_w;
    wire [19:0] perf_tile_w;
    wire [31:0] s_apb_prdata_w;
    (* keep = "true", syn_preserve = 1 *) reg [31:0] s_apb_prdata_observed_r;
    wire s_apb_pready_w;
    (* keep = "true", syn_preserve = 1 *) reg s_apb_pready_observed_r;
    wire s_apb_pslverr_w;
    (* keep = "true", syn_preserve = 1 *) reg s_apb_pslverr_observed_r;
    wire irq_w;
    (* keep = "true", syn_preserve = 1 *) reg irq_observed_r;
    wire grd_arready_w;
    (* keep = "true", syn_preserve = 1 *) reg grd_arready_observed_r;
    wire grd_rvalid_w;
    (* keep = "true", syn_preserve = 1 *) reg grd_rvalid_observed_r;
    wire [255:0] grd_rdata_w;
    (* keep = "true", syn_preserve = 1 *) reg [255:0] grd_rdata_observed_r;
    wire [1:0] grd_rresp_w;
    (* keep = "true", syn_preserve = 1 *) reg [1:0] grd_rresp_observed_r;
    wire grd_rlast_w;
    (* keep = "true", syn_preserve = 1 *) reg grd_rlast_observed_r;
    wire tlist_arready_w;
    (* keep = "true", syn_preserve = 1 *) reg tlist_arready_observed_r;
    wire tlist_rvalid_w;
    (* keep = "true", syn_preserve = 1 *) reg tlist_rvalid_observed_r;
    wire [255:0] tlist_rdata_w;
    (* keep = "true", syn_preserve = 1 *) reg [255:0] tlist_rdata_observed_r;
    wire [1:0] tlist_rresp_w;
    (* keep = "true", syn_preserve = 1 *) reg [1:0] tlist_rresp_observed_r;
    wire tlist_rlast_w;
    (* keep = "true", syn_preserve = 1 *) reg tlist_rlast_observed_r;
    wire ttex_arready_w;
    (* keep = "true", syn_preserve = 1 *) reg ttex_arready_observed_r;
    wire ttex_rvalid_w;
    (* keep = "true", syn_preserve = 1 *) reg ttex_rvalid_observed_r;
    wire [255:0] ttex_rdata_w;
    (* keep = "true", syn_preserve = 1 *) reg [255:0] ttex_rdata_observed_r;
    wire [1:0] ttex_rresp_w;
    (* keep = "true", syn_preserve = 1 *) reg [1:0] ttex_rresp_observed_r;
    wire ttex_rlast_w;
    (* keep = "true", syn_preserve = 1 *) reg ttex_rlast_observed_r;
    wire gwr_awready_w;
    (* keep = "true", syn_preserve = 1 *) reg gwr_awready_observed_r;
    wire gwr_wready_w;
    (* keep = "true", syn_preserve = 1 *) reg gwr_wready_observed_r;
    wire gwr_bvalid_w;
    (* keep = "true", syn_preserve = 1 *) reg gwr_bvalid_observed_r;
    wire [1:0] gwr_bresp_w;
    (* keep = "true", syn_preserve = 1 *) reg [1:0] gwr_bresp_observed_r;
    wire [31:0] m_axi_araddr_w;
    (* keep = "true", syn_preserve = 1 *) reg [31:0] m_axi_araddr_observed_r;
    wire [7:0] m_axi_arlen_w;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] m_axi_arlen_observed_r;
    wire [2:0] m_axi_arsize_w;
    (* keep = "true", syn_preserve = 1 *) reg [2:0] m_axi_arsize_observed_r;
    wire [1:0] m_axi_arburst_w;
    (* keep = "true", syn_preserve = 1 *) reg [1:0] m_axi_arburst_observed_r;
    wire m_axi_arid_w;
    (* keep = "true", syn_preserve = 1 *) reg m_axi_arid_observed_r;
    wire m_axi_arvalid_w;
    (* keep = "true", syn_preserve = 1 *) reg m_axi_arvalid_observed_r;
    wire [31:0] m_axi_awaddr_w;
    (* keep = "true", syn_preserve = 1 *) reg [31:0] m_axi_awaddr_observed_r;
    wire [7:0] m_axi_awlen_w;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] m_axi_awlen_observed_r;
    wire [2:0] m_axi_awsize_w;
    (* keep = "true", syn_preserve = 1 *) reg [2:0] m_axi_awsize_observed_r;
    wire [1:0] m_axi_awburst_w;
    (* keep = "true", syn_preserve = 1 *) reg [1:0] m_axi_awburst_observed_r;
    wire m_axi_awid_w;
    (* keep = "true", syn_preserve = 1 *) reg m_axi_awid_observed_r;
    wire m_axi_awvalid_w;
    (* keep = "true", syn_preserve = 1 *) reg m_axi_awvalid_observed_r;
    wire m_axi_rready_w;
    (* keep = "true", syn_preserve = 1 *) reg m_axi_rready_observed_r;
    wire [255:0] m_axi_wdata_w;
    (* keep = "true", syn_preserve = 1 *) reg [255:0] m_axi_wdata_observed_r;
    wire [31:0] m_axi_wstrb_w;
    (* keep = "true", syn_preserve = 1 *) reg [31:0] m_axi_wstrb_observed_r;
    wire m_axi_wlast_w;
    (* keep = "true", syn_preserve = 1 *) reg m_axi_wlast_observed_r;
    wire m_axi_wvalid_w;
    (* keep = "true", syn_preserve = 1 *) reg m_axi_wvalid_observed_r;
    wire m_axi_bready_w;
    (* keep = "true", syn_preserve = 1 *) reg m_axi_bready_observed_r;
    wire tjob_valid_w;
    (* keep = "true", syn_preserve = 1 *) reg tjob_valid_observed_r;
    wire tjob_kind_w;
    (* keep = "true", syn_preserve = 1 *) reg tjob_kind_observed_r;
    wire [4:0] tjob_tile_x_w;
    (* keep = "true", syn_preserve = 1 *) reg [4:0] tjob_tile_x_observed_r;
    wire [4:0] tjob_tile_y_w;
    (* keep = "true", syn_preserve = 1 *) reg [4:0] tjob_tile_y_observed_r;
    wire [31:0] tjob_bin_base_w;
    (* keep = "true", syn_preserve = 1 *) reg [31:0] tjob_bin_base_observed_r;
    wire [11:0] tjob_target_w_w;
    (* keep = "true", syn_preserve = 1 *) reg [11:0] tjob_target_w_observed_r;
    wire [11:0] tjob_target_h_w;
    (* keep = "true", syn_preserve = 1 *) reg [11:0] tjob_target_h_observed_r;
    wire tjob_depth24_w;
    (* keep = "true", syn_preserve = 1 *) reg tjob_depth24_observed_r;
    wire frag_ready_w;
    (* keep = "true", syn_preserve = 1 *) reg frag_ready_observed_r;
    wire gcmd_valid_w;
    (* keep = "true", syn_preserve = 1 *) reg gcmd_valid_observed_r;
    wire [255:0] gcmd_data_w;
    (* keep = "true", syn_preserve = 1 *) reg [255:0] gcmd_data_observed_r;
    wire gpu_stop_w;
    (* keep = "true", syn_preserve = 1 *) reg gpu_stop_observed_r;

    generate
        for (stream = 0; stream < 36; stream = stream + 1) begin : g_stimulus
            localparam SEED = 32'h1234abcd ^ (32'h9e3779b9 * stream);
            (* keep = "true", syn_preserve = 1 *) reg [31:0] word_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) word_r <= SEED;
                else word_r <= {word_r[30:0], word_r[31] ^ word_r[21] ^ word_r[1] ^ word_r[0]};
            end
            assign stimulus_w[stream] = word_r;
        end
    endgenerate

    // Static slices only: each input bit is driven directly by a stimulus flip-flop.
    assign s_apb_paddr_w = stimulus_w[0][31:0];
    assign s_apb_pwdata_w = stimulus_w[1][31:0];
    assign s_apb_psel_w = stimulus_w[2][0];
    assign s_apb_penable_w = stimulus_w[2][1];
    assign s_apb_pwrite_w = stimulus_w[2][2];
    assign grd_arvalid_w = stimulus_w[2][3];
    assign grd_araddr_w = {
        stimulus_w[3][3:0],
        stimulus_w[2][31:4]
    };
    assign grd_arlen_w = stimulus_w[3][7:4];
    assign grd_rready_w = stimulus_w[3][8];
    assign tlist_arvalid_w = stimulus_w[3][9];
    assign tlist_araddr_w = {
        stimulus_w[4][9:0],
        stimulus_w[3][31:10]
    };
    assign tlist_arlen_w = stimulus_w[4][13:10];
    assign tlist_rready_w = stimulus_w[4][14];
    assign ttex_arvalid_w = stimulus_w[4][15];
    assign ttex_araddr_w = {
        stimulus_w[5][15:0],
        stimulus_w[4][31:16]
    };
    assign ttex_arlen_w = stimulus_w[5][19:16];
    assign ttex_rready_w = stimulus_w[5][20];
    assign gwr_awvalid_w = stimulus_w[5][21];
    assign gwr_awaddr_w = {
        stimulus_w[6][21:0],
        stimulus_w[5][31:22]
    };
    assign gwr_awlen_w = stimulus_w[6][25:22];
    assign gwr_wvalid_w = stimulus_w[6][26];
    assign gwr_wdata_w = {
        stimulus_w[14][26:0],
        stimulus_w[13][31:0],
        stimulus_w[12][31:0],
        stimulus_w[11][31:0],
        stimulus_w[10][31:0],
        stimulus_w[9][31:0],
        stimulus_w[8][31:0],
        stimulus_w[7][31:0],
        stimulus_w[6][31:27]
    };
    assign gwr_wstrb_w = {
        stimulus_w[15][26:0],
        stimulus_w[14][31:27]
    };
    assign gwr_wlast_w = stimulus_w[15][27];
    assign gwr_bready_w = stimulus_w[15][28];
    assign m_axi_arready_w = stimulus_w[15][29];
    assign m_axi_awready_w = stimulus_w[15][30];
    assign m_axi_rid_w = stimulus_w[15][31];
    assign m_axi_rdata_w = {
        stimulus_w[23][31:0],
        stimulus_w[22][31:0],
        stimulus_w[21][31:0],
        stimulus_w[20][31:0],
        stimulus_w[19][31:0],
        stimulus_w[18][31:0],
        stimulus_w[17][31:0],
        stimulus_w[16][31:0]
    };
    assign m_axi_rresp_w = stimulus_w[24][1:0];
    assign m_axi_rlast_w = stimulus_w[24][2];
    assign m_axi_rvalid_w = stimulus_w[24][3];
    assign m_axi_wready_w = stimulus_w[24][4];
    assign m_axi_bid_w = stimulus_w[24][5];
    assign m_axi_bresp_w = stimulus_w[24][7:6];
    assign m_axi_bvalid_w = stimulus_w[24][8];
    assign tjob_ready_w = stimulus_w[24][9];
    assign frag_valid_w = stimulus_w[24][10];
    assign frag_kind_w = stimulus_w[24][13:11];
    assign frag_lane_valid_w = stimulus_w[24][15:14];
    assign frag_x_w = stimulus_w[24][27:16];
    assign frag_y_w = {
        stimulus_w[25][7:0],
        stimulus_w[24][31:28]
    };
    assign frag_depth_w = {
        stimulus_w[26][23:0],
        stimulus_w[25][31:8]
    };
    assign frag_primary_w = {
        stimulus_w[28][23:0],
        stimulus_w[27][31:0],
        stimulus_w[26][31:24]
    };
    assign frag_tex0_w = {
        stimulus_w[30][23:0],
        stimulus_w[29][31:0],
        stimulus_w[28][31:24]
    };
    assign frag_tex1_w = {
        stimulus_w[32][23:0],
        stimulus_w[31][31:0],
        stimulus_w[30][31:24]
    };
    assign frag_fog_w = {
        stimulus_w[33][17:0],
        stimulus_w[32][31:24]
    };
    assign frag_coverage_w = {
        stimulus_w[34][1:0],
        stimulus_w[33][31:18]
    };
    assign gcmd_ready_w = stimulus_w[34][2];
    assign geom_idle_w = stimulus_w[34][3];
    assign geom_quiet_w = stimulus_w[34][4];
    assign geom_slot_ready_valid_w = stimulus_w[34][5];
    assign geom_slot_ready_slot_w = stimulus_w[34][6];
    assign tile_quiet_w = stimulus_w[34][7];
    assign perf_geom_w = stimulus_w[34][27:8];
    assign perf_tile_w = {
        stimulus_w[35][15:0],
        stimulus_w[34][31:28]
    };

    edrv32_gpu2_cmdpix u_cmdpix (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .s_apb_paddr_i(s_apb_paddr_w),
        .s_apb_pwdata_i(s_apb_pwdata_w),
        .s_apb_psel_i(s_apb_psel_w),
        .s_apb_penable_i(s_apb_penable_w),
        .s_apb_pwrite_i(s_apb_pwrite_w),
        .s_apb_prdata_o(s_apb_prdata_w),
        .s_apb_pready_o(s_apb_pready_w),
        .s_apb_pslverr_o(s_apb_pslverr_w),
        .irq_o(irq_w),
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
        .m_axi_araddr_o(m_axi_araddr_w),
        .m_axi_arlen_o(m_axi_arlen_w),
        .m_axi_arsize_o(m_axi_arsize_w),
        .m_axi_arburst_o(m_axi_arburst_w),
        .m_axi_arid_o(m_axi_arid_w),
        .m_axi_arvalid_o(m_axi_arvalid_w),
        .m_axi_arready_i(m_axi_arready_w),
        .m_axi_awaddr_o(m_axi_awaddr_w),
        .m_axi_awlen_o(m_axi_awlen_w),
        .m_axi_awsize_o(m_axi_awsize_w),
        .m_axi_awburst_o(m_axi_awburst_w),
        .m_axi_awid_o(m_axi_awid_w),
        .m_axi_awvalid_o(m_axi_awvalid_w),
        .m_axi_awready_i(m_axi_awready_w),
        .m_axi_rid_i(m_axi_rid_w),
        .m_axi_rdata_i(m_axi_rdata_w),
        .m_axi_rresp_i(m_axi_rresp_w),
        .m_axi_rlast_i(m_axi_rlast_w),
        .m_axi_rvalid_i(m_axi_rvalid_w),
        .m_axi_rready_o(m_axi_rready_w),
        .m_axi_wdata_o(m_axi_wdata_w),
        .m_axi_wstrb_o(m_axi_wstrb_w),
        .m_axi_wlast_o(m_axi_wlast_w),
        .m_axi_wvalid_o(m_axi_wvalid_w),
        .m_axi_wready_i(m_axi_wready_w),
        .m_axi_bid_i(m_axi_bid_w),
        .m_axi_bresp_i(m_axi_bresp_w),
        .m_axi_bvalid_i(m_axi_bvalid_w),
        .m_axi_bready_o(m_axi_bready_w),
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

    // Capture every output before reduction; data observations have no reset.
    always @(posedge clk_i) begin
        s_apb_prdata_observed_r <= s_apb_prdata_w;
        s_apb_pready_observed_r <= s_apb_pready_w;
        s_apb_pslverr_observed_r <= s_apb_pslverr_w;
        irq_observed_r <= irq_w;
        grd_arready_observed_r <= grd_arready_w;
        grd_rvalid_observed_r <= grd_rvalid_w;
        grd_rdata_observed_r <= grd_rdata_w;
        grd_rresp_observed_r <= grd_rresp_w;
        grd_rlast_observed_r <= grd_rlast_w;
        tlist_arready_observed_r <= tlist_arready_w;
        tlist_rvalid_observed_r <= tlist_rvalid_w;
        tlist_rdata_observed_r <= tlist_rdata_w;
        tlist_rresp_observed_r <= tlist_rresp_w;
        tlist_rlast_observed_r <= tlist_rlast_w;
        ttex_arready_observed_r <= ttex_arready_w;
        ttex_rvalid_observed_r <= ttex_rvalid_w;
        ttex_rdata_observed_r <= ttex_rdata_w;
        ttex_rresp_observed_r <= ttex_rresp_w;
        ttex_rlast_observed_r <= ttex_rlast_w;
        gwr_awready_observed_r <= gwr_awready_w;
        gwr_wready_observed_r <= gwr_wready_w;
        gwr_bvalid_observed_r <= gwr_bvalid_w;
        gwr_bresp_observed_r <= gwr_bresp_w;
        m_axi_araddr_observed_r <= m_axi_araddr_w;
        m_axi_arlen_observed_r <= m_axi_arlen_w;
        m_axi_arsize_observed_r <= m_axi_arsize_w;
        m_axi_arburst_observed_r <= m_axi_arburst_w;
        m_axi_arid_observed_r <= m_axi_arid_w;
        m_axi_arvalid_observed_r <= m_axi_arvalid_w;
        m_axi_awaddr_observed_r <= m_axi_awaddr_w;
        m_axi_awlen_observed_r <= m_axi_awlen_w;
        m_axi_awsize_observed_r <= m_axi_awsize_w;
        m_axi_awburst_observed_r <= m_axi_awburst_w;
        m_axi_awid_observed_r <= m_axi_awid_w;
        m_axi_awvalid_observed_r <= m_axi_awvalid_w;
        m_axi_rready_observed_r <= m_axi_rready_w;
        m_axi_wdata_observed_r <= m_axi_wdata_w;
        m_axi_wstrb_observed_r <= m_axi_wstrb_w;
        m_axi_wlast_observed_r <= m_axi_wlast_w;
        m_axi_wvalid_observed_r <= m_axi_wvalid_w;
        m_axi_bready_observed_r <= m_axi_bready_w;
        tjob_valid_observed_r <= tjob_valid_w;
        tjob_kind_observed_r <= tjob_kind_w;
        tjob_tile_x_observed_r <= tjob_tile_x_w;
        tjob_tile_y_observed_r <= tjob_tile_y_w;
        tjob_bin_base_observed_r <= tjob_bin_base_w;
        tjob_target_w_observed_r <= tjob_target_w_w;
        tjob_target_h_observed_r <= tjob_target_h_w;
        tjob_depth24_observed_r <= tjob_depth24_w;
        frag_ready_observed_r <= frag_ready_w;
        gcmd_valid_observed_r <= gcmd_valid_w;
        gcmd_data_observed_r <= gcmd_data_w;
        gpu_stop_observed_r <= gpu_stop_w;
        observed_fold_r <= {
            ^s_apb_prdata_observed_r,
            ^s_apb_pready_observed_r,
            ^s_apb_pslverr_observed_r,
            ^irq_observed_r,
            ^grd_arready_observed_r,
            ^grd_rvalid_observed_r,
            ^grd_rdata_observed_r,
            ^grd_rresp_observed_r,
            ^grd_rlast_observed_r,
            ^tlist_arready_observed_r,
            ^tlist_rvalid_observed_r,
            ^tlist_rdata_observed_r,
            ^tlist_rresp_observed_r,
            ^tlist_rlast_observed_r,
            ^ttex_arready_observed_r,
            ^ttex_rvalid_observed_r,
            ^ttex_rdata_observed_r,
            ^ttex_rresp_observed_r,
            ^ttex_rlast_observed_r,
            ^gwr_awready_observed_r,
            ^gwr_wready_observed_r,
            ^gwr_bvalid_observed_r,
            ^gwr_bresp_observed_r,
            ^m_axi_araddr_observed_r,
            ^m_axi_arlen_observed_r,
            ^m_axi_arsize_observed_r,
            ^m_axi_arburst_observed_r,
            ^m_axi_arid_observed_r,
            ^m_axi_arvalid_observed_r,
            ^m_axi_awaddr_observed_r,
            ^m_axi_awlen_observed_r,
            ^m_axi_awsize_observed_r,
            ^m_axi_awburst_observed_r,
            ^m_axi_awid_observed_r,
            ^m_axi_awvalid_observed_r,
            ^m_axi_rready_observed_r,
            ^m_axi_wdata_observed_r,
            ^m_axi_wstrb_observed_r,
            ^m_axi_wlast_observed_r,
            ^m_axi_wvalid_observed_r,
            ^m_axi_bready_observed_r,
            ^tjob_valid_observed_r,
            ^tjob_kind_observed_r,
            ^tjob_tile_x_observed_r,
            ^tjob_tile_y_observed_r,
            ^tjob_bin_base_observed_r,
            ^tjob_target_w_observed_r,
            ^tjob_target_h_observed_r,
            ^tjob_depth24_observed_r,
            ^frag_ready_observed_r,
            ^gcmd_valid_observed_r,
            ^gcmd_data_observed_r,
            ^gpu_stop_observed_r
        };
        fold_o <= ^observed_fold_r;
    end
endmodule
