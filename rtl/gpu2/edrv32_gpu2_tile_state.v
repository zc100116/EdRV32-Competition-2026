// File: edrv32_gpu2_tile_state.v
// Spec: gpu-v2-spec 2.2, tile-side fields of the pixel state packet.
// Description: Fetch the two populated 32-byte beats, publish decoded fields together.
//              The packet address remains available for the ordered P state item.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_state (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Ordered pixel-state address.
    input wire command_valid_i,
    output wire command_ready_o,
    input wire [31:0] command_address_i,
    output wire state_valid_o,
    input wire state_ready_i,
    output wire [31:0] state_address_o,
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

    // Internal read port, sharing T-list with list and vertex reads.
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
    localparam [2:0] S_PUBLISH = 3'd3;
    localparam [2:0] S_DRAIN = 3'd4;
    localparam [2:0] S_STOP = 3'd5;
    reg [2:0] state_r;
    reg pending_r;
    reg beat_r;
    reg [31:0] address_r;
    reg [10:0] flags_r;
    reg [11:0] scissor_x_r;
    reg [11:0] scissor_y_r;
    reg [11:0] scissor_w_r;
    reg [11:0] scissor_h_r;
    reg [31:0] offset_factor_r;
    reg [31:0] offset_units_r;
    reg [24:0] texture0_r;
    reg [31:0] texture0_base_r;
    reg [24:0] texture1_r;
    reg [31:0] texture1_base_r;
    wire ar_fire_w;
    wire r_fire_w;
    wire last_fire_w;
    assign command_ready_o = state_r == S_IDLE;
    assign state_valid_o = state_r == S_PUBLISH;
    assign arvalid_o = state_r == S_ADDRESS;
    assign araddr_o = address_r;
    assign arlen_o = 4'd1;
    assign rready_o = state_r == S_DATA || state_r == S_DRAIN;
    assign ar_fire_w = arvalid_o && arready_i;
    assign r_fire_w = rvalid_i && rready_o;
    assign last_fire_w = r_fire_w && rlast_i;
    assign quiet_o = !pending_r;
    assign state_address_o = address_r;
    assign state_flags_o = flags_r;
    assign state_scissor_x_o = scissor_x_r;
    assign state_scissor_y_o = scissor_y_r;
    assign state_scissor_w_o = scissor_w_r;
    assign state_scissor_h_o = scissor_h_r;
    assign state_offset_factor_o = offset_factor_r;
    assign state_offset_units_o = offset_units_r;
    assign state_texture0_o = texture0_r;
    assign state_texture0_base_o = texture0_base_r;
    assign state_texture1_o = texture1_r;
    assign state_texture1_base_o = texture1_base_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            pending_r <= 1'b0;
            beat_r <= 1'b0;
        end else begin
            if (ar_fire_w) pending_r <= 1'b1;
            if (last_fire_w) pending_r <= 1'b0;
            if (gpu_stop_i) begin
                if (ar_fire_w || (pending_r && !last_fire_w)) state_r <= S_DRAIN;
                else state_r <= S_STOP;
            end else begin
                case (state_r)
                    S_IDLE: begin
                        if (command_valid_i) begin
                            state_r <= S_ADDRESS;
                            beat_r <= 1'b0;
                        end
                    end
                    S_ADDRESS: if (ar_fire_w) state_r <= S_DATA;
                    S_DATA: begin
                        if (r_fire_w) begin
                            beat_r <= 1'b1;
                            if (rlast_i) state_r <= S_PUBLISH;
                        end
                    end
                    S_PUBLISH: if (state_ready_i) state_r <= S_IDLE;
                    S_DRAIN: if (last_fire_w) state_r <= S_STOP;
                    S_STOP: state_r <= S_IDLE;
                    default: begin end
                endcase
            end
        end
    end
    always @(posedge clk_i) begin
        if (command_valid_i && command_ready_o) address_r <= command_address_i;
        if (state_r == S_DATA && r_fire_w && !beat_r) begin
            flags_r <= rdata_i[10:0];
            scissor_x_r <= rdata_i[43:32];
            scissor_y_r <= rdata_i[55:44];
            scissor_w_r <= rdata_i[75:64];
            scissor_h_r <= rdata_i[87:76];
            offset_factor_r <= rdata_i[127:96];
            offset_units_r <= rdata_i[159:128];
        end
        if (state_r == S_DATA && r_fire_w && beat_r) begin
            texture0_r <= rdata_i[24:0];
            texture0_base_r <= rdata_i[63:32];
            texture1_r <= rdata_i[152:128];
            texture1_base_r <= rdata_i[191:160];
        end
    end
    wire unused_w;
    assign unused_w = ^{rresp_i,rdata_i[255:192],rdata_i[159:153],rdata_i[127:64],
        rdata_i[31:25]};
endmodule
