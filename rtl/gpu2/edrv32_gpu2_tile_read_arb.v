// File: edrv32_gpu2_tile_read_arb.v
// Spec: gpu-v2-unit-interfaces 4.4-4.5, one ordered T-list read channel.
// Description: Registered address ownership for two internal read clients.
//              Stop cancels unaccepted addresses and drains every accepted burst to RLAST.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_read_arb (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Client0, list traversal.
    input wire client0_arvalid_i,
    output wire client0_arready_o,
    input wire [31:0] client0_araddr_i,
    input wire [3:0] client0_arlen_i,
    output wire client0_rvalid_o,
    input wire client0_rready_i,
    output wire [255:0] client0_rdata_o,
    output wire [1:0] client0_rresp_o,
    output wire client0_rlast_o,

    // Client1, state or vertex reader.
    input wire client1_arvalid_i,
    output wire client1_arready_o,
    input wire [31:0] client1_araddr_i,
    input wire [3:0] client1_arlen_i,
    output wire client1_rvalid_o,
    input wire client1_rready_i,
    output wire [255:0] client1_rdata_o,
    output wire [1:0] client1_rresp_o,
    output wire client1_rlast_o,

    // Shared port. Its ready input comes from P's registered arbitration state.
    output wire arvalid_o,
    input wire arready_i,
    output wire [31:0] araddr_o,
    output wire [3:0] arlen_o,
    input wire rvalid_i,
    output wire rready_o,
    input wire [255:0] rdata_i,
    input wire [1:0] rresp_i,
    input wire rlast_i,
    input wire gpu_stop_i,
    output wire quiet_o
);
    localparam [2:0] S_IDLE = 3'd0;
    localparam [2:0] S_ADDRESS = 3'd1;
    localparam [2:0] S_DATA = 3'd2;
    localparam [2:0] S_DRAIN = 3'd3;
    localparam [2:0] S_STOP = 3'd4;
    reg [2:0] state_r;
    reg owner_r;
    reg next_owner_r;
    reg [31:0] address_r;
    reg [3:0] length_r;
    reg pending_r;
    wire select_owner_w;
    wire request_w;
    wire ar_fire_w;
    wire r_fire_w;
    wire data_state_w;
    assign select_owner_w = next_owner_r ? client1_arvalid_i : !client0_arvalid_i;
    assign request_w = client0_arvalid_i || client1_arvalid_i;
    assign arvalid_o = state_r == S_ADDRESS;
    assign araddr_o = address_r;
    assign arlen_o = length_r;
    assign client0_arready_o = state_r == S_ADDRESS && !owner_r && arready_i;
    assign client1_arready_o = state_r == S_ADDRESS && owner_r && arready_i;
    assign data_state_w = state_r == S_DATA || state_r == S_DRAIN;
    assign client0_rvalid_o = data_state_w && !owner_r && rvalid_i;
    assign client1_rvalid_o = data_state_w && owner_r && rvalid_i;
    assign client0_rdata_o = rdata_i;
    assign client1_rdata_o = rdata_i;
    assign client0_rresp_o = rresp_i;
    assign client1_rresp_o = rresp_i;
    assign client0_rlast_o = rlast_i;
    assign client1_rlast_o = rlast_i;
    assign rready_o = state_r == S_DRAIN ||
        (state_r == S_DATA && (owner_r ? client1_rready_i : client0_rready_i));
    assign ar_fire_w = arvalid_o && arready_i;
    assign r_fire_w = rvalid_i && rready_o;
    assign quiet_o = !pending_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            next_owner_r <= 1'b0;
            pending_r <= 1'b0;
        end else begin
            if (ar_fire_w) begin
                pending_r <= 1'b1;
                next_owner_r <= !owner_r;
            end
            if (r_fire_w && rlast_i) pending_r <= 1'b0;
            if (gpu_stop_i) begin
                if (ar_fire_w || (pending_r && !(r_fire_w && rlast_i))) state_r <= S_DRAIN;
                else state_r <= S_STOP;
            end else begin
                case (state_r)
                    S_IDLE: if (request_w) state_r <= S_ADDRESS;
                    S_ADDRESS: if (ar_fire_w) state_r <= S_DATA;
                    S_DATA: if (r_fire_w && rlast_i) state_r <= S_IDLE;
                    S_DRAIN: if (r_fire_w && rlast_i) state_r <= S_STOP;
                    S_STOP: state_r <= S_IDLE;
                    default: begin end
                endcase
            end
        end
    end
    always @(posedge clk_i) begin
        if (state_r == S_IDLE && request_w) begin
            owner_r <= select_owner_w;
            address_r <= select_owner_w ? client1_araddr_i : client0_araddr_i;
            length_r <= select_owner_w ? client1_arlen_i : client0_arlen_i;
        end
    end
endmodule
