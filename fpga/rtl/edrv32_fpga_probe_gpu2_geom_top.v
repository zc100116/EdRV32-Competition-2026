// File: edrv32_fpga_probe_gpu2_geom_top.v
// Spec: gpu-v2-spec 2.2-2.5/5/6; full G package PDS calibration.
// Description: Registered command/LFSR sources and single-outstanding DDR responders.
//              Capture every DUT output before regional folding; no arithmetic is replicated.
// Clock domain: clk_gpu directly supplied at clk_i; 6.061 ns (165 MHz) constraint.
module edrv32_fpga_probe_gpu2_geom_top (
    input wire clk_i,
    input wire rst_n_i,
    output reg fold_o
);
    wire [31:0] stimulus_w [0:15];
    reg command_valid_r;
    reg [255:0] command_data_r;
    reg [7:0] command_opcode_w;
    reg stop_r;
    reg read_address_ready_r;
    reg read_pending_r;
    reg [3:0] read_remaining_r;
    reg read_valid_r;
    reg [255:0] read_data_r;
    reg [1:0] read_response_r;
    reg read_last_r;
    reg write_address_ready_r;
    reg write_pending_r;
    reg write_complete_r;
    reg write_ready_r;
    reg write_response_valid_r;
    reg [1:0] write_response_r;
    wire command_ready_w;
    wire slot_valid_w;
    wire slot_w;
    wire idle_w;
    wire read_address_valid_w;
    wire [31:0] read_address_w;
    wire [3:0] read_length_w;
    wire read_ready_w;
    wire write_address_valid_w;
    wire [31:0] write_address_w;
    wire [3:0] write_length_w;
    wire write_valid_w;
    wire [255:0] write_data_w;
    wire [31:0] write_mask_w;
    wire write_last_w;
    wire write_response_ready_w;
    wire quiet_w;
    wire [19:0] performance_w;
    (* keep = "true", syn_preserve = 1 *) reg [255:0] data_observed_r;
    (* keep = "true", syn_preserve = 1 *) reg [31:0] mask_observed_r;
    (* keep = "true", syn_preserve = 1 *) reg [71:0] address_observed_r;
    (* keep = "true", syn_preserve = 1 *) reg [30:0] status_observed_r;
    reg [24:0] fold_regions_r;
    genvar stream;
    generate
        for (stream = 0; stream < 16; stream = stream + 1) begin : g_stimulus
            localparam SEED = 32'h1234abcd ^ (32'h9e3779b9 * stream);
            (* keep = "true", syn_preserve = 1 *) reg [31:0] word_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) word_r <= SEED;
                else word_r <= {word_r[30:0], word_r[31] ^ word_r[21] ^ word_r[1] ^ word_r[0]};
            end
            assign stimulus_w[stream] = word_r;
        end
    endgenerate

    // Exercise every geometry command decode; pending payload stays unchanged until ready.
    always @(*) begin
        command_opcode_w = 8'h01;
        case (stimulus_w[0][2:0])
            3'd0: command_opcode_w = 8'h01;
            3'd1: command_opcode_w = 8'h02;
            3'd2: command_opcode_w = 8'h03;
            3'd3: command_opcode_w = 8'h10;
            3'd4: command_opcode_w = 8'h11;
            3'd5: command_opcode_w = 8'h20;
            3'd6: command_opcode_w = 8'h21;
            3'd7: command_opcode_w = 8'h41;
            default: command_opcode_w = 8'h01;
        endcase
    end
    always @(posedge clk_i) begin
        if (!command_valid_r || command_ready_w)
            command_data_r <= {stimulus_w[7], stimulus_w[6], stimulus_w[5], stimulus_w[4],
                stimulus_w[3], stimulus_w[2], stimulus_w[1], stimulus_w[0][31:8], command_opcode_w};
        if (read_pending_r && !read_valid_r) begin
            read_data_r <= {stimulus_w[15], stimulus_w[14], stimulus_w[13], stimulus_w[12],
                stimulus_w[11], stimulus_w[10], stimulus_w[9], stimulus_w[8]};
            read_response_r <= stimulus_w[14][1:0];
            read_last_r <= read_remaining_r == 0;
        end
        if (write_complete_r && !write_response_valid_r)
            write_response_r <= stimulus_w[15][17:16];
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            command_valid_r <= 1'b0;
            stop_r <= 1'b0;
            read_address_ready_r <= 1'b0;
            read_pending_r <= 1'b0;
            read_remaining_r <= 4'b0;
            read_valid_r <= 1'b0;
            write_address_ready_r <= 1'b0;
            write_pending_r <= 1'b0;
            write_complete_r <= 1'b0;
            write_ready_r <= 1'b0;
            write_response_valid_r <= 1'b0;
        end else begin
            if (!command_valid_r || command_ready_w) command_valid_r <= stimulus_w[9][0];
            stop_r <= stimulus_w[15][31:24] == 8'hff && stimulus_w[15][7:0] == 8'h5a;
            if (read_address_valid_w && read_address_ready_r) begin
                read_address_ready_r <= 1'b0;
                read_pending_r <= 1'b1;
                read_remaining_r <= read_length_w;
            end else if (!read_pending_r && !read_valid_r)
                read_address_ready_r <= stimulus_w[10][1];
            if (read_pending_r && !read_valid_r) read_valid_r <= stimulus_w[11][2];
            if (read_valid_r && read_ready_w) begin
                read_valid_r <= 1'b0;
                read_remaining_r <= read_remaining_r - 4'd1;
                if (read_last_r) read_pending_r <= 1'b0;
            end
            if (write_address_valid_w && write_address_ready_r) begin
                write_address_ready_r <= 1'b0;
                write_pending_r <= 1'b1;
            end else if (!write_pending_r)
                write_address_ready_r <= stimulus_w[12][3];
            write_ready_r <= write_pending_r && !write_complete_r && stimulus_w[13][4];
            if (write_valid_w && write_ready_r && write_last_w) begin
                write_complete_r <= 1'b1;
                write_ready_r <= 1'b0;
            end
            if (write_complete_r && !write_response_valid_r)
                write_response_valid_r <= stimulus_w[14][5];
            if (write_response_valid_r && write_response_ready_w) begin
                write_response_valid_r <= 1'b0;
                write_complete_r <= 1'b0;
                write_pending_r <= 1'b0;
            end
        end
    end
    edrv32_gpu2_geom u_geom (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .gcmd_valid_i(command_valid_r),
        .gcmd_ready_o(command_ready_w),
        .gcmd_data_i(command_data_r),
        .geom_slot_ready_valid_o(slot_valid_w),
        .geom_slot_ready_slot_o(slot_w),
        .geom_idle_o(idle_w),
        .grd_arvalid_o(read_address_valid_w),
        .grd_arready_i(read_address_ready_r),
        .grd_araddr_o(read_address_w),
        .grd_arlen_o(read_length_w),
        .grd_rvalid_i(read_valid_r),
        .grd_rready_o(read_ready_w),
        .grd_rdata_i(read_data_r),
        .grd_rresp_i(read_response_r),
        .grd_rlast_i(read_last_r),
        .gwr_awvalid_o(write_address_valid_w),
        .gwr_awready_i(write_address_ready_r),
        .gwr_awaddr_o(write_address_w),
        .gwr_awlen_o(write_length_w),
        .gwr_wvalid_o(write_valid_w),
        .gwr_wready_i(write_ready_r),
        .gwr_wdata_o(write_data_w),
        .gwr_wstrb_o(write_mask_w),
        .gwr_wlast_o(write_last_w),
        .gwr_bvalid_i(write_response_valid_r),
        .gwr_bready_o(write_response_ready_w),
        .gwr_bresp_i(write_response_r),
        .gpu_stop_i(stop_r),
        .geom_quiet_o(quiet_w),
        .perf_geom_o(performance_w)
    );
    // Full-width boundary capture, followed by <=16-bit fold leaves and one final register.
    integer region;
    always @(posedge clk_i) begin
        data_observed_r <= write_data_w;
        mask_observed_r <= write_mask_w;
        address_observed_r <= {read_address_w, read_length_w, write_address_w, write_length_w};
        status_observed_r <= {performance_w, command_ready_w, slot_valid_w, slot_w, idle_w,
            read_address_valid_w, read_ready_w, write_address_valid_w, write_valid_w,
            write_last_w, write_response_ready_w, quiet_w};
        for (region = 0; region < 16; region = region + 1)
            fold_regions_r[region] <= ^data_observed_r[region*16 +: 16];
        fold_regions_r[16] <= ^mask_observed_r[15:0];
        fold_regions_r[17] <= ^mask_observed_r[31:16];
        for (region = 0; region < 4; region = region + 1)
            fold_regions_r[18+region] <= ^address_observed_r[region*16 +: 16];
        fold_regions_r[22] <= ^address_observed_r[71:64];
        fold_regions_r[23] <= ^status_observed_r[15:0];
        fold_regions_r[24] <= ^status_observed_r[30:16];
        fold_o <= ^fold_regions_r;
    end
endmodule
