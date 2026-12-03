// File: edrv32_fpga_probe_gpu2_tile_top.v
// Spec: gpu-v2-spec 7 and unit-interfaces 4.2-4.7; full T package PDS probe.
// Description: Independent registered LFSR words drive every payload/control input.
//              Capture every output before registered regional folds; default T parameters.
// Clock domain: clk_gpu directly supplied at clk_i; 4.545 ns constraint.
module edrv32_fpga_probe_gpu2_tile_top (
    input wire clk_i,
    input wire rst_n_i,
    output reg fold_o
);
    wire [31:0] stimulus_w [0:33];
    reg [36:0] fold_regions_r;
    genvar stream;
    generate
        for (stream = 0; stream < 34; stream = stream+1) begin : g_stimulus
            localparam [31:0] SEED = 32'h39ac718d ^ (32'h10204081 * (stream+1));
            (* keep = "true", syn_preserve = 1 *) reg [31:0] lfsr_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) lfsr_r <= SEED;
                else lfsr_r <= {lfsr_r[30:0],
                    lfsr_r[31] ^ lfsr_r[21] ^ lfsr_r[1] ^ lfsr_r[0]};
            end
            // Output stage: a mixed (non-shift) copy, so the stimulus seen by the T package
            // always leaves a flip-flop even when the LFSR becomes a LUT shift register.
            (* keep = "true", syn_preserve = 1 *) reg [31:0] stimulus_r;
            always @(posedge clk_i) begin
                stimulus_r <= lfsr_r ^ {lfsr_r[0], lfsr_r[31:1]};
            end
            assign stimulus_w[stream] = stimulus_r;
        end
    endgenerate
    wire tjob_valid_w;
    assign tjob_valid_w = stimulus_w[0][0:0];
    wire tjob_kind_w;
    assign tjob_kind_w = stimulus_w[1][0:0];
    wire [4:0] tjob_tile_x_w;
    assign tjob_tile_x_w[0 +: 5] = stimulus_w[2][4:0];
    wire [4:0] tjob_tile_y_w;
    assign tjob_tile_y_w[0 +: 5] = stimulus_w[3][4:0];
    wire [31:0] tjob_bin_base_w;
    assign tjob_bin_base_w[0 +: 32] = stimulus_w[4];
    wire [11:0] tjob_target_w_w;
    assign tjob_target_w_w[0 +: 12] = stimulus_w[5][11:0];
    wire [11:0] tjob_target_h_w;
    assign tjob_target_h_w[0 +: 12] = stimulus_w[6][11:0];
    wire tjob_depth24_w;
    assign tjob_depth24_w = stimulus_w[7][0:0];
    wire frag_ready_w;
    assign frag_ready_w = stimulus_w[8][0:0];
    wire gpu_stop_w;
    assign gpu_stop_w = stimulus_w[9][0:0];
    wire tlist_arready_w;
    assign tlist_arready_w = stimulus_w[10][0:0];
    wire tlist_rvalid_w;
    assign tlist_rvalid_w = stimulus_w[11][0:0];
    wire [255:0] tlist_rdata_w;
    assign tlist_rdata_w[0 +: 32] = stimulus_w[12];
    assign tlist_rdata_w[32 +: 32] = stimulus_w[13];
    assign tlist_rdata_w[64 +: 32] = stimulus_w[14];
    assign tlist_rdata_w[96 +: 32] = stimulus_w[15];
    assign tlist_rdata_w[128 +: 32] = stimulus_w[16];
    assign tlist_rdata_w[160 +: 32] = stimulus_w[17];
    assign tlist_rdata_w[192 +: 32] = stimulus_w[18];
    assign tlist_rdata_w[224 +: 32] = stimulus_w[19];
    wire [1:0] tlist_rresp_w;
    assign tlist_rresp_w[0 +: 2] = stimulus_w[20][1:0];
    wire tlist_rlast_w;
    assign tlist_rlast_w = stimulus_w[21][0:0];
    wire ttex_arready_w;
    assign ttex_arready_w = stimulus_w[22][0:0];
    wire ttex_rvalid_w;
    assign ttex_rvalid_w = stimulus_w[23][0:0];
    wire [255:0] ttex_rdata_w;
    assign ttex_rdata_w[0 +: 32] = stimulus_w[24];
    assign ttex_rdata_w[32 +: 32] = stimulus_w[25];
    assign ttex_rdata_w[64 +: 32] = stimulus_w[26];
    assign ttex_rdata_w[96 +: 32] = stimulus_w[27];
    assign ttex_rdata_w[128 +: 32] = stimulus_w[28];
    assign ttex_rdata_w[160 +: 32] = stimulus_w[29];
    assign ttex_rdata_w[192 +: 32] = stimulus_w[30];
    assign ttex_rdata_w[224 +: 32] = stimulus_w[31];
    wire [1:0] ttex_rresp_w;
    assign ttex_rresp_w[0 +: 2] = stimulus_w[32][1:0];
    wire ttex_rlast_w;
    assign ttex_rlast_w = stimulus_w[33][0:0];
    wire tjob_ready_w;
    (* keep = "true", syn_preserve = 1 *) reg tjob_ready_observed_r;
    wire frag_valid_w;
    (* keep = "true", syn_preserve = 1 *) reg frag_valid_observed_r;
    wire [2:0] frag_kind_w;
    (* keep = "true", syn_preserve = 1 *) reg [2:0] frag_kind_observed_r;
    wire [1:0] frag_lane_valid_w;
    (* keep = "true", syn_preserve = 1 *) reg [1:0] frag_lane_valid_observed_r;
    wire [11:0] frag_x_w;
    (* keep = "true", syn_preserve = 1 *) reg [11:0] frag_x_observed_r;
    wire [11:0] frag_y_w;
    (* keep = "true", syn_preserve = 1 *) reg [11:0] frag_y_observed_r;
    wire [47:0] frag_depth_w;
    (* keep = "true", syn_preserve = 1 *) reg [47:0] frag_depth_observed_r;
    wire [63:0] frag_primary_w;
    (* keep = "true", syn_preserve = 1 *) reg [63:0] frag_primary_observed_r;
    wire [63:0] frag_tex0_w;
    (* keep = "true", syn_preserve = 1 *) reg [63:0] frag_tex0_observed_r;
    wire [63:0] frag_tex1_w;
    (* keep = "true", syn_preserve = 1 *) reg [63:0] frag_tex1_observed_r;
    wire [25:0] frag_fog_w;
    (* keep = "true", syn_preserve = 1 *) reg [25:0] frag_fog_observed_r;
    wire [15:0] frag_coverage_w;
    (* keep = "true", syn_preserve = 1 *) reg [15:0] frag_coverage_observed_r;
    wire tile_quiet_w;
    (* keep = "true", syn_preserve = 1 *) reg tile_quiet_observed_r;
    wire [19:0] perf_tile_w;
    (* keep = "true", syn_preserve = 1 *) reg [19:0] perf_tile_observed_r;
    wire tlist_arvalid_w;
    (* keep = "true", syn_preserve = 1 *) reg tlist_arvalid_observed_r;
    wire [31:0] tlist_araddr_w;
    (* keep = "true", syn_preserve = 1 *) reg [31:0] tlist_araddr_observed_r;
    wire [3:0] tlist_arlen_w;
    (* keep = "true", syn_preserve = 1 *) reg [3:0] tlist_arlen_observed_r;
    wire tlist_rready_w;
    (* keep = "true", syn_preserve = 1 *) reg tlist_rready_observed_r;
    wire ttex_arvalid_w;
    (* keep = "true", syn_preserve = 1 *) reg ttex_arvalid_observed_r;
    wire [31:0] ttex_araddr_w;
    (* keep = "true", syn_preserve = 1 *) reg [31:0] ttex_araddr_observed_r;
    wire [3:0] ttex_arlen_w;
    (* keep = "true", syn_preserve = 1 *) reg [3:0] ttex_arlen_observed_r;
    wire ttex_rready_w;
    (* keep = "true", syn_preserve = 1 *) reg ttex_rready_observed_r;
    edrv32_gpu2_tile u_tile (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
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
        .gpu_stop_i(gpu_stop_w),
        .tile_quiet_o(tile_quiet_w),
        .perf_tile_o(perf_tile_w),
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
        .ttex_rlast_i(ttex_rlast_w)
    );
    always @(posedge clk_i) begin
        tjob_ready_observed_r <= tjob_ready_w;
        frag_valid_observed_r <= frag_valid_w;
        frag_kind_observed_r <= frag_kind_w;
        frag_lane_valid_observed_r <= frag_lane_valid_w;
        frag_x_observed_r <= frag_x_w;
        frag_y_observed_r <= frag_y_w;
        frag_depth_observed_r <= frag_depth_w;
        frag_primary_observed_r <= frag_primary_w;
        frag_tex0_observed_r <= frag_tex0_w;
        frag_tex1_observed_r <= frag_tex1_w;
        frag_fog_observed_r <= frag_fog_w;
        frag_coverage_observed_r <= frag_coverage_w;
        tile_quiet_observed_r <= tile_quiet_w;
        perf_tile_observed_r <= perf_tile_w;
        tlist_arvalid_observed_r <= tlist_arvalid_w;
        tlist_araddr_observed_r <= tlist_araddr_w;
        tlist_arlen_observed_r <= tlist_arlen_w;
        tlist_rready_observed_r <= tlist_rready_w;
        ttex_arvalid_observed_r <= ttex_arvalid_w;
        ttex_araddr_observed_r <= ttex_araddr_w;
        ttex_arlen_observed_r <= ttex_arlen_w;
        ttex_rready_observed_r <= ttex_rready_w;
        fold_regions_r[0] <= ^tjob_ready_observed_r;
        fold_regions_r[1] <= ^frag_valid_observed_r;
        fold_regions_r[2] <= ^frag_kind_observed_r[0 +: 3];
        fold_regions_r[3] <= ^frag_lane_valid_observed_r[0 +: 2];
        fold_regions_r[4] <= ^frag_x_observed_r[0 +: 12];
        fold_regions_r[5] <= ^frag_y_observed_r[0 +: 12];
        fold_regions_r[6] <= ^frag_depth_observed_r[0 +: 16];
        fold_regions_r[7] <= ^frag_depth_observed_r[16 +: 16];
        fold_regions_r[8] <= ^frag_depth_observed_r[32 +: 16];
        fold_regions_r[9] <= ^frag_primary_observed_r[0 +: 16];
        fold_regions_r[10] <= ^frag_primary_observed_r[16 +: 16];
        fold_regions_r[11] <= ^frag_primary_observed_r[32 +: 16];
        fold_regions_r[12] <= ^frag_primary_observed_r[48 +: 16];
        fold_regions_r[13] <= ^frag_tex0_observed_r[0 +: 16];
        fold_regions_r[14] <= ^frag_tex0_observed_r[16 +: 16];
        fold_regions_r[15] <= ^frag_tex0_observed_r[32 +: 16];
        fold_regions_r[16] <= ^frag_tex0_observed_r[48 +: 16];
        fold_regions_r[17] <= ^frag_tex1_observed_r[0 +: 16];
        fold_regions_r[18] <= ^frag_tex1_observed_r[16 +: 16];
        fold_regions_r[19] <= ^frag_tex1_observed_r[32 +: 16];
        fold_regions_r[20] <= ^frag_tex1_observed_r[48 +: 16];
        fold_regions_r[21] <= ^frag_fog_observed_r[0 +: 16];
        fold_regions_r[22] <= ^frag_fog_observed_r[16 +: 10];
        fold_regions_r[23] <= ^frag_coverage_observed_r[0 +: 16];
        fold_regions_r[24] <= ^tile_quiet_observed_r;
        fold_regions_r[25] <= ^perf_tile_observed_r[0 +: 16];
        fold_regions_r[26] <= ^perf_tile_observed_r[16 +: 4];
        fold_regions_r[27] <= ^tlist_arvalid_observed_r;
        fold_regions_r[28] <= ^tlist_araddr_observed_r[0 +: 16];
        fold_regions_r[29] <= ^tlist_araddr_observed_r[16 +: 16];
        fold_regions_r[30] <= ^tlist_arlen_observed_r[0 +: 4];
        fold_regions_r[31] <= ^tlist_rready_observed_r;
        fold_regions_r[32] <= ^ttex_arvalid_observed_r;
        fold_regions_r[33] <= ^ttex_araddr_observed_r[0 +: 16];
        fold_regions_r[34] <= ^ttex_araddr_observed_r[16 +: 16];
        fold_regions_r[35] <= ^ttex_arlen_observed_r[0 +: 4];
        fold_regions_r[36] <= ^ttex_rready_observed_r;
        fold_o <= ^fold_regions_r;
    end
endmodule
