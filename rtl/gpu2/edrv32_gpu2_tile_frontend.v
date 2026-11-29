// File: edrv32_gpu2_tile_frontend.v
// Spec: gpu-v2-spec 2.2-2.3; unit-interfaces 4.2-4.5.
// Description: Ordered tile/list dispatch, state fetch, and primitive-drain barriers.
//              State/clear/end packets follow every preceding reference completion.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_frontend (
    input wire clk_i,
    input wire rst_n_i,
    input wire tjob_valid_i,
    output wire tjob_ready_o,
    input wire tjob_kind_i,
    input wire [4:0] tjob_tile_x_i,
    input wire [4:0] tjob_tile_y_i,
    input wire [31:0] tjob_bin_base_i,
    input wire [11:0] tjob_target_w_i,
    input wire [11:0] tjob_target_h_i,
    input wire tjob_depth24_i,
    output wire tile_begin_o,
    output wire [4:0] tile_x_o,
    output wire [4:0] tile_y_o,
    output wire [11:0] target_w_o,
    output wire [11:0] target_h_o,
    output wire depth24_o,
    output wire reference_valid_o,
    input wire reference_ready_i,
    input wire reference_done_i,
    output wire [1:0] reference_kind_o,
    output wire [1:0] reference_provoking_o,
    output wire [31:0] reference_addr0_o,
    output wire [31:0] reference_addr1_o,
    output wire [31:0] reference_addr2_o,
    output wire state_valid_o,
    input wire state_ready_i,
    output wire [10:0] state_flags_o,
    output wire [11:0] state_scissor_x_o,
    output wire [11:0] state_scissor_y_o,
    output wire [11:0] state_scissor_w_o,
    output wire [11:0] state_scissor_h_o,
    output wire [31:0] state_offset_factor_o,
    output wire [31:0] state_offset_units_o,
    output wire [24:0] state_texture0_o,
    output wire [31:0] state_texture0_base_o,
    output wire [24:0] state_texture1_o,
    output wire [31:0] state_texture1_base_o,
    output wire control_valid_o,
    input wire control_ready_i,
    output wire [2:0] control_kind_o,
    output wire [31:0] control_address_o,
    output wire invalidate_valid_o,
    input wire invalidate_ready_i,
    input wire invalidate_done_i,
    input wire vertex_arvalid_i,
    output wire vertex_arready_o,
    input wire [31:0] vertex_araddr_i,
    input wire [3:0] vertex_arlen_i,
    output wire vertex_rvalid_o,
    input wire vertex_rready_i,
    output wire [255:0] vertex_rdata_o,
    output wire [1:0] vertex_rresp_o,
    output wire vertex_rlast_o,
    output wire tlist_arvalid_o,
    input wire tlist_arready_i,
    output wire [31:0] tlist_araddr_o,
    output wire [3:0] tlist_arlen_o,
    input wire tlist_rvalid_i,
    output wire tlist_rready_o,
    input wire [255:0] tlist_rdata_i,
    input wire [1:0] tlist_rresp_i,
    input wire tlist_rlast_i,
    input wire gpu_stop_i,
    output wire quiet_o
);
    localparam [2:0] S_RUN = 3'd0;
    localparam [2:0] S_STATE_REQUEST = 3'd1;
    localparam [2:0] S_STATE_WAIT = 3'd2;
    localparam [2:0] S_CONTROL = 3'd3;
    localparam [2:0] S_INVALIDATE_REQUEST = 3'd4;
    localparam [2:0] S_INVALIDATE_WAIT = 3'd5;
    localparam [2:0] S_STOP = 3'd6;
    reg [2:0] state_r;
    reg [3:0] pending_r;
    reg [2:0] control_kind_r;
    reg [31:0] control_address_r;
    reg [4:0] tile_x_r;
    reg [4:0] tile_y_r;
    reg [11:0] target_w_r;
    reg [11:0] target_h_r;
    reg depth24_r;
    wire list_job_ready_w;
    wire entry_valid_w;
    wire entry_ready_w;
    wire [2:0] entry_kind_w;
    wire [1:0] entry_provoking_w;
    wire [31:0] entry_addr0_w;
    wire [31:0] entry_addr1_w;
    wire [31:0] entry_addr2_w;
    wire reader_command_ready_w;
    wire reader_state_valid_w;
    wire reader_state_ready_w;
    wire unused_reader_quiet_w;
    wire [31:0] unused_state_address_w;
    wire unused_list_quiet_w;
    wire unused_fetch_quiet_w;
    wire memory_quiet_w;
    wire job_fire_w;
    wire reference_fire_w;
    wire control_fire_w;
    assign tjob_ready_o = list_job_ready_w && state_r == S_RUN && !gpu_stop_i;
    assign job_fire_w = tjob_valid_i && tjob_ready_o;
    assign tile_begin_o = job_fire_w && !tjob_kind_i;
    assign tile_x_o = tile_x_r;
    assign tile_y_o = tile_y_r;
    assign target_w_o = target_w_r;
    assign target_h_o = target_h_r;
    assign depth24_o = depth24_r;
    assign reference_valid_o = state_r == S_RUN && entry_valid_w &&
        entry_kind_w < 3'd3 && pending_r < 4'd10 && !gpu_stop_i;
    assign reference_kind_o = entry_kind_w[1:0];
    assign reference_provoking_o = entry_provoking_w;
    assign reference_addr0_o = entry_addr0_w;
    assign reference_addr1_o = entry_addr1_w;
    assign reference_addr2_o = entry_addr2_w;
    assign reference_fire_w = reference_valid_o && reference_ready_i;
    assign state_valid_o = state_r == S_STATE_WAIT && reader_state_valid_w && !gpu_stop_i;
    assign reader_state_ready_w = state_r == S_STATE_WAIT && state_ready_i;
    assign control_valid_o = state_r == S_CONTROL && !gpu_stop_i;
    assign control_kind_o = control_kind_r;
    assign control_address_o = control_address_r;
    assign control_fire_w = control_valid_o && control_ready_i;
    assign invalidate_valid_o = state_r == S_INVALIDATE_REQUEST && !gpu_stop_i;
    assign entry_ready_w = reference_fire_w || control_fire_w ||
        (state_r == S_INVALIDATE_WAIT && invalidate_done_i);
    assign quiet_o = memory_quiet_w;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_RUN;
            pending_r <= 4'b0;
        end else if (gpu_stop_i) begin
            state_r <= S_STOP;
            pending_r <= 4'b0;
        end else begin
            pending_r <= pending_r + {3'b0,reference_fire_w} - {3'b0,reference_done_i};
            case (state_r)
                S_RUN: begin
                    if (entry_valid_w && pending_r == 4'b0) begin
                        case (entry_kind_w)
                            3'd3: state_r <= S_STATE_REQUEST;
                            3'd4: state_r <= S_CONTROL;
                            3'd5: state_r <= S_CONTROL;
                            3'd6: state_r <= S_INVALIDATE_REQUEST;
                            default: begin end
                        endcase
                    end
                end
                S_STATE_REQUEST: if (reader_command_ready_w) state_r <= S_STATE_WAIT;
                S_STATE_WAIT: if (state_valid_o && state_ready_i) state_r <= S_CONTROL;
                S_CONTROL: if (control_fire_w) state_r <= S_RUN;
                S_INVALIDATE_REQUEST: if (invalidate_ready_i) state_r <= S_INVALIDATE_WAIT;
                S_INVALIDATE_WAIT: if (invalidate_done_i) state_r <= S_RUN;
                S_STOP: if (memory_quiet_w) state_r <= S_RUN;
                default: begin end
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (tile_begin_o) begin
            tile_x_r <= tjob_tile_x_i;
            tile_y_r <= tjob_tile_y_i;
            target_w_r <= tjob_target_w_i;
            target_h_r <= tjob_target_h_i;
            depth24_r <= tjob_depth24_i;
        end
        if (state_r == S_RUN && entry_valid_w && pending_r == 4'b0) begin
            control_kind_r <= entry_kind_w == 3'd5 ? 3'd3 :
                entry_kind_w == 3'd4 ? 3'd2 : 3'd1;
            control_address_r <= entry_kind_w == 3'd5 ? 32'b0 : entry_addr0_w;
        end
    end
    wire list_arvalid_w;
    wire list_arready_w;
    wire [31:0] list_araddr_w;
    wire [3:0] list_arlen_w;
    wire list_rvalid_w;
    wire list_rready_w;
    wire [255:0] list_rdata_w;
    wire [1:0] list_rresp_w;
    wire list_rlast_w;
    wire state_read_arvalid_w;
    wire state_read_arready_w;
    wire [31:0] state_read_araddr_w;
    wire [3:0] state_read_arlen_w;
    wire state_read_rvalid_w;
    wire state_read_rready_w;
    wire [255:0] state_read_rdata_w;
    wire [1:0] state_read_rresp_w;
    wire state_read_rlast_w;
    wire fetch_arvalid_w;
    wire fetch_arready_w;
    wire [31:0] fetch_araddr_w;
    wire [3:0] fetch_arlen_w;
    wire fetch_rvalid_w;
    wire fetch_rready_w;
    wire [255:0] fetch_rdata_w;
    wire [1:0] fetch_rresp_w;
    wire fetch_rlast_w;
    edrv32_gpu2_tile_list u_list (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .tjob_valid_i(tjob_valid_i && state_r == S_RUN && !gpu_stop_i),
        .tjob_ready_o(list_job_ready_w),
        .tjob_kind_i(tjob_kind_i),
        .tjob_tile_x_i(tjob_tile_x_i),
        .tjob_tile_y_i(tjob_tile_y_i),
        .tjob_bin_base_i(tjob_bin_base_i),
        .tjob_target_w_i(tjob_target_w_i),
        .entry_valid_o(entry_valid_w),
        .entry_ready_i(entry_ready_w),
        .entry_kind_o(entry_kind_w),
        .entry_provoking_o(entry_provoking_w),
        .entry_addr0_o(entry_addr0_w),
        .entry_addr1_o(entry_addr1_w),
        .entry_addr2_o(entry_addr2_w),
        .gpu_stop_i(gpu_stop_i),
        .tile_quiet_o(unused_list_quiet_w),
        .tlist_arvalid_o(list_arvalid_w),
        .tlist_arready_i(list_arready_w),
        .tlist_araddr_o(list_araddr_w),
        .tlist_arlen_o(list_arlen_w),
        .tlist_rvalid_i(list_rvalid_w),
        .tlist_rready_o(list_rready_w),
        .tlist_rdata_i(list_rdata_w),
        .tlist_rresp_i(list_rresp_w),
        .tlist_rlast_i(list_rlast_w)
    );
    edrv32_gpu2_tile_state u_state (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .command_valid_i(state_r == S_STATE_REQUEST && !gpu_stop_i),
        .command_ready_o(reader_command_ready_w),
        .command_address_i(control_address_r),
        .state_valid_o(reader_state_valid_w),
        .state_ready_i(reader_state_ready_w),
        .state_address_o(unused_state_address_w),
        .state_flags_o(state_flags_o),
        .state_scissor_x_o(state_scissor_x_o),
        .state_scissor_y_o(state_scissor_y_o),
        .state_scissor_w_o(state_scissor_w_o),
        .state_scissor_h_o(state_scissor_h_o),
        .state_offset_factor_o(state_offset_factor_o),
        .state_offset_units_o(state_offset_units_o),
        .state_texture0_o(state_texture0_o),
        .state_texture0_base_o(state_texture0_base_o),
        .state_texture1_o(state_texture1_o),
        .state_texture1_base_o(state_texture1_base_o),
        .arvalid_o(state_read_arvalid_w),
        .arready_i(state_read_arready_w),
        .araddr_o(state_read_araddr_w),
        .arlen_o(state_read_arlen_w),
        .rvalid_i(state_read_rvalid_w),
        .rready_o(state_read_rready_w),
        .rdata_i(state_read_rdata_w),
        .rresp_i(state_read_rresp_w),
        .rlast_i(state_read_rlast_w),
        .gpu_stop_i(gpu_stop_i),
        .quiet_o(unused_reader_quiet_w)
    );
    edrv32_gpu2_tile_read_arb u_fetch_arb (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .client0_arvalid_i(state_read_arvalid_w),
        .client0_arready_o(state_read_arready_w),
        .client0_araddr_i(state_read_araddr_w),
        .client0_arlen_i(state_read_arlen_w),
        .client0_rvalid_o(state_read_rvalid_w),
        .client0_rready_i(state_read_rready_w),
        .client0_rdata_o(state_read_rdata_w),
        .client0_rresp_o(state_read_rresp_w),
        .client0_rlast_o(state_read_rlast_w),
        .client1_arvalid_i(vertex_arvalid_i),
        .client1_arready_o(vertex_arready_o),
        .client1_araddr_i(vertex_araddr_i),
        .client1_arlen_i(vertex_arlen_i),
        .client1_rvalid_o(vertex_rvalid_o),
        .client1_rready_i(vertex_rready_i),
        .client1_rdata_o(vertex_rdata_o),
        .client1_rresp_o(vertex_rresp_o),
        .client1_rlast_o(vertex_rlast_o),
        .arvalid_o(fetch_arvalid_w),
        .arready_i(fetch_arready_w),
        .araddr_o(fetch_araddr_w),
        .arlen_o(fetch_arlen_w),
        .rvalid_i(fetch_rvalid_w),
        .rready_o(fetch_rready_w),
        .rdata_i(fetch_rdata_w),
        .rresp_i(fetch_rresp_w),
        .rlast_i(fetch_rlast_w),
        .gpu_stop_i(gpu_stop_i),
        .quiet_o(unused_fetch_quiet_w)
    );
    edrv32_gpu2_tile_read_arb u_list_arb (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .client0_arvalid_i(list_arvalid_w),
        .client0_arready_o(list_arready_w),
        .client0_araddr_i(list_araddr_w),
        .client0_arlen_i(list_arlen_w),
        .client0_rvalid_o(list_rvalid_w),
        .client0_rready_i(list_rready_w),
        .client0_rdata_o(list_rdata_w),
        .client0_rresp_o(list_rresp_w),
        .client0_rlast_o(list_rlast_w),
        .client1_arvalid_i(fetch_arvalid_w),
        .client1_arready_o(fetch_arready_w),
        .client1_araddr_i(fetch_araddr_w),
        .client1_arlen_i(fetch_arlen_w),
        .client1_rvalid_o(fetch_rvalid_w),
        .client1_rready_i(fetch_rready_w),
        .client1_rdata_o(fetch_rdata_w),
        .client1_rresp_o(fetch_rresp_w),
        .client1_rlast_o(fetch_rlast_w),
        .arvalid_o(tlist_arvalid_o),
        .arready_i(tlist_arready_i),
        .araddr_o(tlist_araddr_o),
        .arlen_o(tlist_arlen_o),
        .rvalid_i(tlist_rvalid_i),
        .rready_o(tlist_rready_o),
        .rdata_i(tlist_rdata_i),
        .rresp_i(tlist_rresp_i),
        .rlast_i(tlist_rlast_i),
        .gpu_stop_i(gpu_stop_i),
        .quiet_o(memory_quiet_w)
    );
endmodule
