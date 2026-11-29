// File: edrv32_fpga_probe_gpu2_tile_cache_top.v
// Spec: gpu-v2-spec 2.8 and 7; G-RT cache PDS calibration.
// Description: Independent registered 32-bit LFSR streams drive every cache input.
//              Fieldwise registered output folds preserve all observation boundaries.
// Clock domain: clk_gpu; external clk_i constrained to 220 MHz.
module edrv32_fpga_probe_gpu2_tile_cache_top (
    input wire clk_i,
    input wire rst_n_i,
    output reg fold_o
);
    wire [31:0] stimulus_w [0:25];
    (* keep = "true", syn_preserve = 1 *) reg [12:0] observed_r;
    genvar stream;
    generate
        for (stream = 0; stream < 26; stream = stream+1) begin : g_stream
            localparam [31:0] SEED = 32'h39ac718d ^ (32'h10204081 * (stream+1));
            (* keep = "true", syn_preserve = 1 *) reg [31:0] lfsr_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) lfsr_r <= SEED;
                else lfsr_r <= {lfsr_r[30:0],
                    lfsr_r[31] ^ lfsr_r[21] ^ lfsr_r[1] ^ lfsr_r[0]};
            end
            assign stimulus_w[stream] = lfsr_r;
        end
    endgenerate
    wire request_valid_w;
    assign request_valid_w = stimulus_w[0][0:0];
    wire request_ready_w;
    wire [255:0] request_addresses_w;
    assign request_addresses_w[0 +: 32] = stimulus_w[1];
    assign request_addresses_w[32 +: 32] = stimulus_w[2];
    assign request_addresses_w[64 +: 32] = stimulus_w[3];
    assign request_addresses_w[96 +: 32] = stimulus_w[4];
    assign request_addresses_w[128 +: 32] = stimulus_w[5];
    assign request_addresses_w[160 +: 32] = stimulus_w[6];
    assign request_addresses_w[192 +: 32] = stimulus_w[7];
    assign request_addresses_w[224 +: 32] = stimulus_w[8];
    wire [7:0] request_mask_w;
    assign request_mask_w[0 +: 8] = stimulus_w[9][7:0];
    wire request_layout_w;
    assign request_layout_w = stimulus_w[10][0:0];
    wire response_valid_w;
    wire response_ready_w;
    assign response_ready_w = stimulus_w[11][0:0];
    wire [255:0] response_words_w;
    wire [7:0] response_mask_w;
    wire response_layout_w;
    wire arvalid_w;
    wire arready_w;
    assign arready_w = stimulus_w[12][0:0];
    wire [31:0] araddr_w;
    wire [3:0] arlen_w;
    wire rvalid_w;
    assign rvalid_w = stimulus_w[13][0:0];
    wire rready_w;
    wire [255:0] rdata_w;
    assign rdata_w[0 +: 32] = stimulus_w[14];
    assign rdata_w[32 +: 32] = stimulus_w[15];
    assign rdata_w[64 +: 32] = stimulus_w[16];
    assign rdata_w[96 +: 32] = stimulus_w[17];
    assign rdata_w[128 +: 32] = stimulus_w[18];
    assign rdata_w[160 +: 32] = stimulus_w[19];
    assign rdata_w[192 +: 32] = stimulus_w[20];
    assign rdata_w[224 +: 32] = stimulus_w[21];
    wire [1:0] rresp_w;
    assign rresp_w[0 +: 2] = stimulus_w[22][1:0];
    wire rlast_w;
    assign rlast_w = stimulus_w[23][0:0];
    wire invalidate_valid_w;
    assign invalidate_valid_w = stimulus_w[24][0:0];
    wire invalidate_ready_w;
    wire invalidate_done_w;
    wire gpu_stop_w;
    assign gpu_stop_w = stimulus_w[25][0:0];
    wire idle_w;
    wire miss_w;
    edrv32_gpu2_tile_cache u_cache (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .request_valid_i(request_valid_w),
        .request_ready_o(request_ready_w),
        .request_addresses_i(request_addresses_w),
        .request_mask_i(request_mask_w),
        .request_layout_i(request_layout_w),
        .response_valid_o(response_valid_w),
        .response_ready_i(response_ready_w),
        .response_words_o(response_words_w),
        .response_mask_o(response_mask_w),
        .response_layout_o(response_layout_w),
        .arvalid_o(arvalid_w),
        .arready_i(arready_w),
        .araddr_o(araddr_w),
        .arlen_o(arlen_w),
        .rvalid_i(rvalid_w),
        .rready_o(rready_w),
        .rdata_i(rdata_w),
        .rresp_i(rresp_w),
        .rlast_i(rlast_w),
        .invalidate_valid_i(invalidate_valid_w),
        .invalidate_ready_o(invalidate_ready_w),
        .invalidate_done_o(invalidate_done_w),
        .gpu_stop_i(gpu_stop_w),
        .idle_o(idle_w),
        .miss_o(miss_w)
    );
    always @(posedge clk_i) begin
        observed_r[0] <= ^request_ready_w;
        observed_r[1] <= ^response_valid_w;
        observed_r[2] <= ^response_words_w;
        observed_r[3] <= ^response_mask_w;
        observed_r[4] <= ^response_layout_w;
        observed_r[5] <= ^arvalid_w;
        observed_r[6] <= ^araddr_w;
        observed_r[7] <= ^arlen_w;
        observed_r[8] <= ^rready_w;
        observed_r[9] <= ^invalidate_ready_w;
        observed_r[10] <= ^invalidate_done_w;
        observed_r[11] <= ^idle_w;
        observed_r[12] <= ^miss_w;
        fold_o <= ^observed_r;
    end
endmodule
