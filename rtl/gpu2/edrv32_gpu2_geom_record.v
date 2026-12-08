// File: edrv32_gpu2_geom_record.v
// Spec: gpu-v2-spec 2.3/2.5 (64 B vertex records, extended 128 B with back color at +64);
//       design 2026-12-08-gpu2-geom-rewrite section 4.
// Description: Record staging and write-out. Two record buffers of three beats in LUTRAM
//              (eight word columns, row {buffer, beat}); words or column groups are written
//              in any order, a commit queues the buffer for one burst of two or three beats.
//              One transaction in flight (AW, W beats, B). An accepted AW always completes;
//              gpu_stop drops records that have no accepted AW.
// Clock domain: clk_gpu.
module edrv32_gpu2_geom_record (
    // Clock and reset.
    input wire clk_i,
    input wire rst_n_i,

    // Staging writes: columns selected by wr_mask_i get wr_data_i's matching word.
    input wire wr_valid_i,
    input wire wr_buf_i,
    input wire [1:0] wr_beat_i,
    input wire [7:0] wr_mask_i,
    input wire [255:0] wr_data_i,

    // Commit of a filled buffer; buf_free_o[b] clears at commit, sets after its W beats.
    input wire commit_valid_i,
    input wire commit_buf_i,
    input wire [31:0] commit_addr_i,
    input wire commit_three_i,
    output wire [1:0] buf_free_o,

    // Record writes.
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

    // Control and status.
    input wire gpu_stop_i,
    output wire active_o,
    output wire idle_o
);
    localparam [1:0] S_IDLE = 2'd0;
    localparam [1:0] S_AW = 2'd1;
    localparam [1:0] S_W = 2'd2;
    localparam [1:0] S_B = 2'd3;

    // Commit queue: one entry per buffer, served in commit order.
    reg [1:0] pend_r;
    reg [1:0] free_r;
    reg [31:0] addr_r [0:1];
    reg [1:0] three_r;
    reg next_r;
    reg [1:0] state_r;
    reg cur_r;
    reg [1:0] beat_r;
    reg rd_valid_r;
    reg data_valid_r;
    reg [3:0] rd_row_r;

    wire [255:0] data_w;
    genvar gc;
    generate
        for (gc = 0; gc < 8; gc = gc + 1) begin : g_col
            edrv32_ram_gpu2_tile_16x32 u_col (
                .clk_i(clk_i),
                .wr_en_i(wr_valid_i && wr_mask_i[gc]),
                .wr_addr_i({1'b0, wr_buf_i, wr_beat_i}),
                .wr_data_i(wr_data_i[gc*32 +: 32]),
                .rd_en_i(1'b1),
                .rd_addr_i(rd_row_r),
                .rd_data_o(data_w[gc*32 +: 32])
            );
        end
    endgenerate

    wire last_w = beat_r == (three_r[cur_r] ? 2'd2 : 2'd1);
    wire w_fire_w = gwr_wvalid_o && gwr_wready_i;
    assign gwr_awvalid_o = (state_r == S_AW) && !gpu_stop_i;
    assign gwr_awaddr_o = addr_r[cur_r];
    assign gwr_awlen_o = three_r[cur_r] ? 4'd2 : 4'd1;
    assign gwr_wvalid_o = (state_r == S_W) && data_valid_r;
    assign gwr_wdata_o = data_w;
    assign gwr_wstrb_o = 32'hffffffff;
    assign gwr_wlast_o = last_w;
    assign gwr_bready_o = state_r == S_B;
    assign buf_free_o = free_r;
    assign active_o = state_r != S_IDLE;
    assign idle_o = (state_r == S_IDLE) && (pend_r == 2'd0);
    wire unused_bresp_w = ^gwr_bresp_i;

    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            pend_r <= 2'd0;
            free_r <= 2'b11;
            next_r <= 1'b0;
            state_r <= S_IDLE;
            beat_r <= 2'd0;
            rd_valid_r <= 1'b0;
            data_valid_r <= 1'b0;
        end else if (gpu_stop_i && (state_r == S_IDLE || state_r == S_AW)) begin
            // Records not yet in an accepted AW are dropped on stop.
            pend_r <= 2'd0;
            free_r <= 2'b11;
            next_r <= 1'b0;
            state_r <= S_IDLE;
        end else begin
            if (commit_valid_i) begin
                pend_r[commit_buf_i] <= 1'b1;
                free_r[commit_buf_i] <= 1'b0;
            end
            // Read pipeline: row address register, then the LUTRAM output register.
            rd_valid_r <= 1'b0;
            data_valid_r <= data_valid_r ? !w_fire_w : rd_valid_r;
            case (state_r)
                S_IDLE: begin
                    if (pend_r[next_r] && !gpu_stop_i) begin
                        cur_r <= next_r;
                        state_r <= S_AW;
                    end
                end
                S_AW: if (gwr_awready_i && !gpu_stop_i) begin
                    state_r <= S_W;
                    beat_r <= 2'd0;
                    rd_valid_r <= 1'b1;
                end
                S_W: begin
                    if (w_fire_w) begin
                        beat_r <= beat_r + 2'd1;
                        if (last_w) begin
                            state_r <= S_B;
                            pend_r[cur_r] <= 1'b0;
                            free_r[cur_r] <= 1'b1;
                            next_r <= !cur_r;
                        end else begin
                            rd_valid_r <= 1'b1;
                        end
                    end
                end
                default: if (gwr_bvalid_i) state_r <= S_IDLE;
            endcase
        end
    end
    always @(posedge clk_i) begin
        if (commit_valid_i) begin
            addr_r[commit_buf_i] <= commit_addr_i;
            three_r[commit_buf_i] <= commit_three_i;
        end
        if (state_r == S_AW) rd_row_r <= {1'b0, cur_r, 2'd0};
        else if (w_fire_w) rd_row_r <= {1'b0, cur_r, beat_r + 2'd1};
    end
endmodule
