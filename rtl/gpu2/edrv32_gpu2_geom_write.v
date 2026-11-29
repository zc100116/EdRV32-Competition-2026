// File: edrv32_gpu2_geom_write.v
// Spec: gpu-v2-spec 2.3/5/6; complete an accepted AW even after gpu_stop.
// Description: Buffer the two/three record beats before AW, preserving W payload during abort.
// Clock domain: clk_gpu. Data registers are not reset; only occupancy/state are reset.
module edrv32_gpu2_geom_write (
    input wire clk_i,
    input wire rst_n_i,
    input wire in_valid_i,
    output wire in_ready_o,
    input wire [31:0] in_addr_i,
    input wire [255:0] in_data_i,
    input wire in_last_i,
    output reg done_o,
    output wire active_o,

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
    input wire gpu_stop_i,
    output wire quiet_o
);
    localparam S_LOAD = 2'd0;
    localparam S_AW = 2'd1;
    localparam S_W = 2'd2;
    localparam S_B = 2'd3;
    reg [1:0] state_r;
    reg [1:0] write_r;
    reg [1:0] last_r;
    reg [1:0] read_r;
    reg [31:0] address_r;
    reg [255:0] beat_r [0:2];
    reg [255:0] data_w;
    assign in_ready_o = state_r == S_LOAD && !gpu_stop_i;
    assign active_o = state_r != S_LOAD;
    assign quiet_o = state_r != S_W && state_r != S_B;
    assign gwr_awvalid_o = state_r == S_AW && !gpu_stop_i;
    assign gwr_awaddr_o = address_r;
    assign gwr_awlen_o = {2'b0, last_r};
    assign gwr_wvalid_o = state_r == S_W;
    assign gwr_wdata_o = data_w;
    assign gwr_wstrb_o = 32'hffffffff;
    assign gwr_wlast_o = read_r == last_r;
    assign gwr_bready_o = state_r == S_B;
    wire unused_bresp_w;
    assign unused_bresp_w = ^gwr_bresp_i;
    always @(*) begin
        data_w = beat_r[0];
        case (read_r)
            2'd0: data_w = beat_r[0];
            2'd1: data_w = beat_r[1];
            2'd2: data_w = beat_r[2];
            default: data_w = beat_r[0];
        endcase
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_LOAD;
            write_r <= 2'b0;
            read_r <= 2'b0;
            last_r <= 2'b0;
            done_o <= 1'b0;
        end else begin
            done_o <= 1'b0;
            case (state_r)
                S_LOAD: begin
                    if (in_valid_i && in_ready_o) begin
                        write_r <= write_r + 2'd1;
                        if (in_last_i) begin
                            last_r <= write_r;
                            read_r <= 2'b0;
                            state_r <= S_AW;
                        end
                    end
                    if (gpu_stop_i) write_r <= 2'b0;
                end
                S_AW: begin
                    if (gpu_stop_i) begin
                        state_r <= S_LOAD;
                        write_r <= 2'b0;
                    end else if (gwr_awready_i) state_r <= S_W;
                end
                S_W: begin
                    if (gwr_wready_i) begin
                        read_r <= read_r + 2'd1;
                        if (read_r == last_r) state_r <= S_B;
                    end
                end
                S_B: begin
                    if (gwr_bvalid_i) begin
                        state_r <= S_LOAD;
                        write_r <= 2'b0;
                        done_o <= !gpu_stop_i;
                    end
                end
                default: state_r <= S_LOAD;
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (in_valid_i && in_ready_o) begin
            beat_r[write_r] <= in_data_i;
            if (write_r == 0) address_r <= in_addr_i;
        end
    end
endmodule
