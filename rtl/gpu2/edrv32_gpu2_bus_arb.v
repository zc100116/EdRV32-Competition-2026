// File: edrv32_gpu2_bus_arb.v
// Spec: gpu-v2-spec 3/6; unit-interfaces 4.5-4.6.
// Description: Two read IDs, per-source read ordering, transaction round-robin.
//              One write burst at a time; two-beat R/W elasticity keeps burst II1.
// Clock domain: clk_gpu.
module edrv32_gpu2_bus_arb (
    // Clock, package memory clients, external AXI256 and control status.
    input wire clk_i,
    input wire rst_n_i,
    input wire soft_reset_i,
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
    input wire prd_arvalid_i,
    output wire prd_arready_o,
    input wire [31:0] prd_araddr_i,
    input wire [3:0] prd_arlen_i,
    output wire prd_rvalid_o,
    input wire prd_rready_i,
    output wire [255:0] prd_rdata_o,
    output wire [1:0] prd_rresp_o,
    output wire prd_rlast_o,
    input wire cmd_arvalid_i,
    output wire cmd_arready_o,
    input wire [31:0] cmd_araddr_i,
    input wire [3:0] cmd_arlen_i,
    output wire cmd_rvalid_o,
    input wire cmd_rready_i,
    output wire [255:0] cmd_rdata_o,
    output wire [1:0] cmd_rresp_o,
    output wire cmd_rlast_o,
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
    input wire pwr_awvalid_i,
    output wire pwr_awready_o,
    input wire [31:0] pwr_awaddr_i,
    input wire [3:0] pwr_awlen_i,
    input wire pwr_wvalid_i,
    output wire pwr_wready_o,
    input wire [255:0] pwr_wdata_i,
    input wire [31:0] pwr_wstrb_i,
    input wire pwr_wlast_i,
    output wire pwr_bvalid_o,
    input wire pwr_bready_i,
    output wire [1:0] pwr_bresp_o,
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
    output wire read_wait_o,
    output wire write_wait_o,
    output reg fault_o,
    output wire quiet_o
);
    localparam S_FREE = 2'd0;
    localparam S_WAIT = 2'd1;
    localparam S_ACTIVE = 2'd2;
    localparam S_WRITE_FREE = 3'd0;
    localparam S_WRITE_ADDR = 3'd1;
    localparam S_WRITE_DATA = 3'd2;
    localparam S_WRITE_DRAIN = 3'd3;
    localparam S_WRITE_RESP = 3'd4;
    localparam S_WRITE_RETURN = 3'd5;
    wire [4:0] read_request_w;
    wire [4:0] read_accept_w;
    wire [4:0] read_ready_w;
    wire [4:0] read_response_ready_w;
    wire [4:0] read_release_w;
    wire [1:0] read_state_r [0:4];
    wire [31:0] read_address_w [0:4];
    wire [3:0] read_length_w [0:4];
    wire [31:0] read_addr_r [0:4];
    wire [3:0] read_len_r [0:4];
    reg [2:0] read_pointer_r;
    reg [2:0] read_grant_w;
    reg read_grant_valid_w;
    reg [1:0] id_busy_r;
    reg [2:0] id_owner_r [0:1];
    wire allocate_w;
    wire allocate_id_w;
    reg ar_valid_r;
    reg ar_id_r;
    reg [31:0] ar_addr_r;
    reg [3:0] ar_len_r;
    reg [1:0] response_count_r;
    reg response_head_r;
    reg response_tail_r;
    reg [255:0] response_data_r [0:1];
    reg [1:0] response_resp_r [0:1];
    reg response_last_r [0:1];
    reg [2:0] response_owner_r [0:1];
    wire response_take_w;
    wire response_push_w;
    wire [2:0] response_owner_w;
    reg [2:0] write_state_r;
    reg write_owner_r;
    reg [31:0] write_addr_r;
    reg [3:0] write_len_r;
    reg [1:0] write_count_r;
    reg write_head_r;
    reg write_tail_r;
    reg [255:0] write_data_r [0:1];
    reg [31:0] write_strb_r [0:1];
    reg write_last_r [0:1];
    reg [1:0] write_resp_r;
    wire [1:0] write_request_w;
    wire [1:0] write_data_valid_w;
    wire [1:0] write_data_last_w;
    wire [1:0] write_response_ready_w;
    wire write_push_w;
    wire write_take_w;
    wire write_addr_accept_w;
    wire write_data_room_w;
    wire unused_bid_w;
    genvar r;
    assign read_request_w[0] = grd_arvalid_i;
    assign read_response_ready_w[0] = grd_rready_i;
    assign grd_arready_o = read_ready_w[0];
    assign grd_rvalid_o = response_count_r != 2'd0 && response_owner_w == 3'd0;
    assign grd_rdata_o = response_data_r[response_head_r];
    assign grd_rresp_o = response_resp_r[response_head_r];
    assign grd_rlast_o = response_last_r[response_head_r];
    assign read_request_w[1] = tlist_arvalid_i;
    assign read_response_ready_w[1] = tlist_rready_i;
    assign tlist_arready_o = read_ready_w[1];
    assign tlist_rvalid_o = response_count_r != 2'd0 && response_owner_w == 3'd1;
    assign tlist_rdata_o = response_data_r[response_head_r];
    assign tlist_rresp_o = response_resp_r[response_head_r];
    assign tlist_rlast_o = response_last_r[response_head_r];
    assign read_request_w[2] = ttex_arvalid_i;
    assign read_response_ready_w[2] = ttex_rready_i;
    assign ttex_arready_o = read_ready_w[2];
    assign ttex_rvalid_o = response_count_r != 2'd0 && response_owner_w == 3'd2;
    assign ttex_rdata_o = response_data_r[response_head_r];
    assign ttex_rresp_o = response_resp_r[response_head_r];
    assign ttex_rlast_o = response_last_r[response_head_r];
    assign read_request_w[3] = prd_arvalid_i;
    assign read_response_ready_w[3] = prd_rready_i;
    assign prd_arready_o = read_ready_w[3];
    assign prd_rvalid_o = response_count_r != 2'd0 && response_owner_w == 3'd3;
    assign prd_rdata_o = response_data_r[response_head_r];
    assign prd_rresp_o = response_resp_r[response_head_r];
    assign prd_rlast_o = response_last_r[response_head_r];
    assign read_request_w[4] = cmd_arvalid_i;
    assign read_response_ready_w[4] = cmd_rready_i;
    assign cmd_arready_o = read_ready_w[4];
    assign cmd_rvalid_o = response_count_r != 2'd0 && response_owner_w == 3'd4;
    assign cmd_rdata_o = response_data_r[response_head_r];
    assign cmd_rresp_o = response_resp_r[response_head_r];
    assign cmd_rlast_o = response_last_r[response_head_r];
    assign write_request_w[0] = gwr_awvalid_i;
    assign write_data_valid_w[0] = gwr_wvalid_i;
    assign write_data_last_w[0] = gwr_wlast_i;
    assign write_response_ready_w[0] = gwr_bready_i;
    assign gwr_awready_o = write_state_r == S_WRITE_FREE && write_owner_r == 1'd0;
    assign gwr_wready_o = write_data_room_w && write_owner_r == 1'd0;
    assign gwr_bvalid_o = write_state_r == S_WRITE_RETURN && write_owner_r == 1'd0;
    assign gwr_bresp_o = write_resp_r;
    assign write_request_w[1] = pwr_awvalid_i;
    assign write_data_valid_w[1] = pwr_wvalid_i;
    assign write_data_last_w[1] = pwr_wlast_i;
    assign write_response_ready_w[1] = pwr_bready_i;
    assign pwr_awready_o = write_state_r == S_WRITE_FREE && write_owner_r == 1'd1;
    assign pwr_wready_o = write_data_room_w && write_owner_r == 1'd1;
    assign pwr_bvalid_o = write_state_r == S_WRITE_RETURN && write_owner_r == 1'd1;
    assign pwr_bresp_o = write_resp_r;
    assign allocate_w = !ar_valid_r && read_grant_valid_w && id_busy_r != 2'b11;
    assign allocate_id_w = id_busy_r[0];
    assign m_axi_arvalid_o = ar_valid_r;
    assign m_axi_arid_o = ar_id_r;
    assign m_axi_araddr_o = ar_addr_r;
    assign m_axi_arlen_o = {4'b0, ar_len_r};
    assign m_axi_arsize_o = 3'd5;
    assign m_axi_arburst_o = 2'b01;
    assign response_owner_w = response_owner_r[response_head_r];
    assign m_axi_rready_o = response_count_r < 2'd2;
    assign response_push_w = m_axi_rvalid_i && m_axi_rready_o;
    assign response_take_w = response_count_r != 2'd0 &&
        read_response_ready_w[response_owner_w];
    assign m_axi_awvalid_o = write_state_r == S_WRITE_ADDR;
    assign m_axi_awid_o = write_owner_r;
    assign m_axi_awaddr_o = write_addr_r;
    assign m_axi_awlen_o = {4'b0, write_len_r};
    assign m_axi_awsize_o = 3'd5;
    assign m_axi_awburst_o = 2'b01;
    assign m_axi_wvalid_o = write_count_r != 2'd0;
    assign m_axi_wdata_o = write_data_r[write_head_r];
    assign m_axi_wstrb_o = write_strb_r[write_head_r];
    assign m_axi_wlast_o = write_last_r[write_head_r];
    assign m_axi_bready_o = write_state_r == S_WRITE_RESP;
    assign write_addr_accept_w = write_state_r == S_WRITE_FREE &&
        write_request_w[write_owner_r];
    assign write_data_room_w = write_state_r == S_WRITE_DATA && write_count_r < 2'd2;
    assign write_push_w = write_data_room_w && write_data_valid_w[write_owner_r];
    assign write_take_w = m_axi_wvalid_o && m_axi_wready_i;
    assign unused_bid_w = m_axi_bid_i;
    // Statistics observe bus waits and never feed arbitration or functional state.
    assign read_wait_o = (m_axi_arvalid_o && !m_axi_arready_i) ||
        (id_busy_r != 2'b0 && m_axi_rready_o && !m_axi_rvalid_i);
    assign write_wait_o = (m_axi_awvalid_o && !m_axi_awready_i) ||
        (m_axi_wvalid_o && !m_axi_wready_i) || (m_axi_bready_o && !m_axi_bvalid_i);
    assign quiet_o = id_busy_r == 2'b00 && !ar_valid_r && response_count_r == 2'd0 &&
        read_state_r[0] == S_FREE && read_state_r[1] == S_FREE &&
        read_state_r[2] == S_FREE && read_state_r[3] == S_FREE &&
        read_state_r[4] == S_FREE && write_state_r == S_WRITE_FREE;

    // Read requests remain owned by a client until its last buffered beat is consumed.
    assign read_address_w[0] = grd_araddr_i;
    assign read_length_w[0] = grd_arlen_i;
    assign read_address_w[1] = tlist_araddr_i;
    assign read_length_w[1] = tlist_arlen_i;
    assign read_address_w[2] = ttex_araddr_i;
    assign read_length_w[2] = ttex_arlen_i;
    assign read_address_w[3] = prd_araddr_i;
    assign read_length_w[3] = prd_arlen_i;
    assign read_address_w[4] = cmd_araddr_i;
    assign read_length_w[4] = cmd_arlen_i;
    generate
        for (r = 0; r < 5; r = r + 1) begin : g_read_client
            reg [1:0] state_r;
            reg [31:0] address_r;
            reg [3:0] length_r;
            assign read_state_r[r] = state_r;
            assign read_addr_r[r] = address_r;
            assign read_len_r[r] = length_r;
            assign read_ready_w[r] = state_r == S_FREE;
            assign read_accept_w[r] = read_request_w[r] && read_ready_w[r];
            assign read_release_w[r] = response_take_w &&
                response_last_r[response_head_r] && response_owner_w == r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) state_r <= S_FREE;
                else if (soft_reset_i) state_r <= S_FREE;
                else if (read_release_w[r]) state_r <= S_FREE;
                else if (read_accept_w[r]) state_r <= S_WAIT;
                else if (allocate_w && read_grant_w == r) state_r <= S_ACTIVE;
            end
            always @(posedge clk_i) begin
                if (read_accept_w[r]) begin
                    address_r <= read_address_w[r];
                    length_r <= read_length_w[r];
                end
            end
        end
    endgenerate
    always @(posedge clk_i) begin
        if (allocate_w) begin
            ar_addr_r <= read_addr_r[read_grant_w];
            ar_len_r <= read_len_r[read_grant_w];
            ar_id_r <= allocate_id_w;
            id_owner_r[allocate_id_w] <= read_grant_w;
        end
        if (response_push_w) begin
            response_data_r[response_tail_r] <= m_axi_rdata_i;
            response_resp_r[response_tail_r] <= m_axi_rresp_i;
            response_last_r[response_tail_r] <= m_axi_rlast_i;
            response_owner_r[response_tail_r] <= id_owner_r[m_axi_rid_i];
        end
        if (write_addr_accept_w) begin
            write_addr_r <= write_owner_r ? pwr_awaddr_i : gwr_awaddr_i;
            write_len_r <= write_owner_r ? pwr_awlen_i : gwr_awlen_i;
        end
        if (write_push_w) begin
            write_data_r[write_tail_r] <= write_owner_r ? pwr_wdata_i : gwr_wdata_i;
            write_strb_r[write_tail_r] <= write_owner_r ? pwr_wstrb_i : gwr_wstrb_i;
            write_last_r[write_tail_r] <= write_data_last_w[write_owner_r];
        end
        if (m_axi_bvalid_i && m_axi_bready_o) write_resp_r <= m_axi_bresp_i;
    end
    always @(*) begin
        read_grant_w = read_pointer_r;
        read_grant_valid_w = 1'b0;
        case (read_pointer_r)
            3'd0: begin
                if (read_state_r[0] == S_WAIT) begin
                    read_grant_w = 3'd0;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[1] == S_WAIT) begin
                    read_grant_w = 3'd1;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[2] == S_WAIT) begin
                    read_grant_w = 3'd2;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[3] == S_WAIT) begin
                    read_grant_w = 3'd3;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[4] == S_WAIT) begin
                    read_grant_w = 3'd4;
                    read_grant_valid_w = 1'b1;
                end
            end
            3'd1: begin
                if (read_state_r[1] == S_WAIT) begin
                    read_grant_w = 3'd1;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[2] == S_WAIT) begin
                    read_grant_w = 3'd2;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[3] == S_WAIT) begin
                    read_grant_w = 3'd3;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[4] == S_WAIT) begin
                    read_grant_w = 3'd4;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[0] == S_WAIT) begin
                    read_grant_w = 3'd0;
                    read_grant_valid_w = 1'b1;
                end
            end
            3'd2: begin
                if (read_state_r[2] == S_WAIT) begin
                    read_grant_w = 3'd2;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[3] == S_WAIT) begin
                    read_grant_w = 3'd3;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[4] == S_WAIT) begin
                    read_grant_w = 3'd4;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[0] == S_WAIT) begin
                    read_grant_w = 3'd0;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[1] == S_WAIT) begin
                    read_grant_w = 3'd1;
                    read_grant_valid_w = 1'b1;
                end
            end
            3'd3: begin
                if (read_state_r[3] == S_WAIT) begin
                    read_grant_w = 3'd3;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[4] == S_WAIT) begin
                    read_grant_w = 3'd4;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[0] == S_WAIT) begin
                    read_grant_w = 3'd0;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[1] == S_WAIT) begin
                    read_grant_w = 3'd1;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[2] == S_WAIT) begin
                    read_grant_w = 3'd2;
                    read_grant_valid_w = 1'b1;
                end
            end
            3'd4: begin
                if (read_state_r[4] == S_WAIT) begin
                    read_grant_w = 3'd4;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[0] == S_WAIT) begin
                    read_grant_w = 3'd0;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[1] == S_WAIT) begin
                    read_grant_w = 3'd1;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[2] == S_WAIT) begin
                    read_grant_w = 3'd2;
                    read_grant_valid_w = 1'b1;
                end
                else if (read_state_r[3] == S_WAIT) begin
                    read_grant_w = 3'd3;
                    read_grant_valid_w = 1'b1;
                end
            end
            default: begin end
        endcase
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            read_pointer_r <= 3'd2;
            id_busy_r <= 2'b0;
            ar_valid_r <= 1'b0;
            response_count_r <= 2'b0;
            response_head_r <= 1'b0;
            response_tail_r <= 1'b0;
            write_state_r <= S_WRITE_FREE;
            write_owner_r <= 1'b1;
            write_count_r <= 2'b0;
            write_head_r <= 1'b0;
            write_tail_r <= 1'b0;
            fault_o <= 1'b0;
        end else if (soft_reset_i) begin
            read_pointer_r <= 3'd2;
            id_busy_r <= 2'b0;
            ar_valid_r <= 1'b0;
            response_count_r <= 2'b0;
            response_head_r <= 1'b0;
            response_tail_r <= 1'b0;
            write_state_r <= S_WRITE_FREE;
            write_owner_r <= 1'b1;
            write_count_r <= 2'b0;
            write_head_r <= 1'b0;
            write_tail_r <= 1'b0;
            fault_o <= 1'b0;
        end else begin
            fault_o <= (response_push_w && m_axi_rresp_i != 2'b00) ||
                (m_axi_bvalid_i && m_axi_bready_o && m_axi_bresp_i != 2'b00);
            if (response_push_w && m_axi_rlast_i) id_busy_r[m_axi_rid_i] <= 1'b0;
            if (allocate_w) begin
                id_busy_r[allocate_id_w] <= 1'b1;
                ar_valid_r <= 1'b1;
                read_pointer_r <= read_grant_w == 3'd4 ? 3'b0 : read_grant_w + 3'd1;
            end else if (ar_valid_r && m_axi_arready_i) ar_valid_r <= 1'b0;
            case ({response_push_w, response_take_w})
                2'b10: response_count_r <= response_count_r + 2'd1;
                2'b01: response_count_r <= response_count_r - 2'd1;
                default: begin end
            endcase
            begin
                if (response_push_w) response_tail_r <= ~response_tail_r;
                if (response_take_w) response_head_r <= ~response_head_r;
            end
            case ({write_push_w, write_take_w})
                2'b10: write_count_r <= write_count_r + 2'd1;
                2'b01: write_count_r <= write_count_r - 2'd1;
                default: begin end
            endcase
            begin
                if (write_push_w) write_tail_r <= ~write_tail_r;
                if (write_take_w) write_head_r <= ~write_head_r;
            end
            case (write_state_r)
                S_WRITE_FREE: begin
                    if (write_addr_accept_w) write_state_r <= S_WRITE_ADDR;
                    else if (|write_request_w) write_owner_r <= ~write_owner_r;
                end
                S_WRITE_ADDR: if (m_axi_awready_i) write_state_r <= S_WRITE_DATA;
                S_WRITE_DATA: begin
                    if (write_push_w && write_data_last_w[write_owner_r])
                        write_state_r <= S_WRITE_DRAIN;
                end
                S_WRITE_DRAIN: if (write_take_w && m_axi_wlast_o)
                    write_state_r <= S_WRITE_RESP;
                S_WRITE_RESP: if (m_axi_bvalid_i) write_state_r <= S_WRITE_RETURN;
                S_WRITE_RETURN: if (write_response_ready_w[write_owner_r]) begin
                    write_state_r <= S_WRITE_FREE;
                    write_owner_r <= ~write_owner_r;
                end
                default: begin end
            endcase
        end
    end
endmodule
