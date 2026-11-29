// Lint-only frozen package ports; functional substitutes are in package_tb.sv.
/* verilator lint_off UNUSEDSIGNAL */
/* verilator lint_off UNUSEDPARAM */
module edrv32_gpu2_geom (
    input wire clk_i,
    input wire rst_n_i,
    output wire grd_arvalid_o,
    input wire grd_arready_i,
    output wire [31:0] grd_araddr_o,
    output wire [3:0] grd_arlen_o,
    input wire grd_rvalid_i,
    output wire grd_rready_o,
    input wire [255:0] grd_rdata_i,
    input wire [1:0] grd_rresp_i,
    input wire grd_rlast_i,
    output wire gwr_awvalid_o,
    input wire gwr_awready_i,
    output wire [31:0] gwr_awaddr_o,
    output wire [3:0] gwr_awlen_o,
    output wire gwr_wvalid_o,
    input wire gwr_wready_i,
    output wire [255:0] gwr_wdata_o,
    output wire [31:0] gwr_wstrb_o,
    output wire gwr_wlast_o,
    input wire gwr_bvalid_i,
    output wire gwr_bready_o,
    input wire [1:0] gwr_bresp_i,
    input wire gcmd_valid_i,
    output wire gcmd_ready_o,
    input wire [255:0] gcmd_data_i,
    output wire geom_idle_o,
    output wire geom_quiet_o,
    output wire geom_slot_ready_valid_o,
    output wire geom_slot_ready_slot_o,
    output wire [19:0] perf_geom_o,
    input wire gpu_stop_i
);
    assign grd_arvalid_o = 0;
    assign grd_araddr_o = 0;
    assign grd_arlen_o = 0;
    assign grd_rready_o = 0;
    assign gwr_awvalid_o = 0;
    assign gwr_awaddr_o = 0;
    assign gwr_awlen_o = 0;
    assign gwr_wvalid_o = 0;
    assign gwr_wdata_o = 0;
    assign gwr_wstrb_o = 0;
    assign gwr_wlast_o = 0;
    assign gwr_bready_o = 0;
    assign gcmd_ready_o = 0;
    assign geom_idle_o = 0;
    assign geom_quiet_o = 0;
    assign geom_slot_ready_valid_o = 0;
    assign geom_slot_ready_slot_o = 0;
    assign perf_geom_o = 0;
endmodule
