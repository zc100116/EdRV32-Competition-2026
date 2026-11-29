// Lint-only frozen package ports; functional substitutes are in package_tb.sv.
/* verilator lint_off UNUSEDSIGNAL */
/* verilator lint_off UNUSEDPARAM */
module edrv32_gpu2_tile #(parameter MAX_TEXTURE_SIZE=256, TEXTURE_CACHE_KIB=64) (
    input wire clk_i,
    input wire rst_n_i,
    output wire tlist_arvalid_o,
    input wire tlist_arready_i,
    output wire [31:0] tlist_araddr_o,
    output wire [3:0] tlist_arlen_o,
    input wire tlist_rvalid_i,
    output wire tlist_rready_o,
    input wire [255:0] tlist_rdata_i,
    input wire [1:0] tlist_rresp_i,
    input wire tlist_rlast_i,
    output wire ttex_arvalid_o,
    input wire ttex_arready_i,
    output wire [31:0] ttex_araddr_o,
    output wire [3:0] ttex_arlen_o,
    input wire ttex_rvalid_i,
    output wire ttex_rready_o,
    input wire [255:0] ttex_rdata_i,
    input wire [1:0] ttex_rresp_i,
    input wire ttex_rlast_i,
    input wire tjob_valid_i,
    output wire tjob_ready_o,
    input wire tjob_kind_i,
    input wire [4:0] tjob_tile_x_i,
    input wire [4:0] tjob_tile_y_i,
    input wire [31:0] tjob_bin_base_i,
    input wire [11:0] tjob_target_w_i,
    input wire [11:0] tjob_target_h_i,
    input wire tjob_depth24_i,
    output wire frag_valid_o,
    input wire frag_ready_i,
    output wire [2:0] frag_kind_o,
    output wire [1:0] frag_lane_valid_o,
    output wire [11:0] frag_x_o,
    output wire [11:0] frag_y_o,
    output wire [47:0] frag_depth_o,
    output wire [63:0] frag_primary_o,
    output wire [63:0] frag_tex0_o,
    output wire [63:0] frag_tex1_o,
    output wire [25:0] frag_fog_o,
    output wire [15:0] frag_coverage_o,
    output wire tile_quiet_o,
    output wire [19:0] perf_tile_o,
    input wire gpu_stop_i
);
    assign tlist_arvalid_o = 0;
    assign tlist_araddr_o = 0;
    assign tlist_arlen_o = 0;
    assign tlist_rready_o = 0;
    assign ttex_arvalid_o = 0;
    assign ttex_araddr_o = 0;
    assign ttex_arlen_o = 0;
    assign ttex_rready_o = 0;
    assign tjob_ready_o = 0;
    assign frag_valid_o = 0;
    assign frag_kind_o = 0;
    assign frag_lane_valid_o = 0;
    assign frag_x_o = 0;
    assign frag_y_o = 0;
    assign frag_depth_o = 0;
    assign frag_primary_o = 0;
    assign frag_tex0_o = 0;
    assign frag_tex1_o = 0;
    assign frag_fog_o = 0;
    assign frag_coverage_o = 0;
    assign tile_quiet_o = 0;
    assign perf_tile_o = 0;
endmodule
