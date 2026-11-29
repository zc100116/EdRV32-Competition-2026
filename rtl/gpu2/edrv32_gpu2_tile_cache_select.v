// File: edrv32_gpu2_tile_cache_select.v
// Spec: gpu-v2-spec 2.8, ordered texture reservation scheduling.
// Description: Select the oldest eligible slot in a sixteen-entry circular queue.
//              Two explicit eight-input priority encoders avoid a serial sixteen-way scan.
// Clock domain: combinational clk_gpu control.
module edrv32_gpu2_tile_cache_select (
    // Eligible reservations and the oldest occupied slot.
    input wire [15:0] eligible_i,
    input wire [3:0] head_i,
    output wire valid_o,
    output wire [3:0] slot_o
);
    wire [15:0] forward_w;
    wire [15:0] candidates_w;
    wire [7:0] low_w;
    wire [7:0] high_w;
    wire [2:0] low_index_w;
    wire [2:0] high_index_w;
    assign forward_w = eligible_i & (16'hffff << head_i);
    assign candidates_w = (|forward_w) ? forward_w : eligible_i;
    assign low_w = candidates_w[7:0];
    assign high_w = candidates_w[15:8];
    assign low_index_w = low_w[0] ? 3'd0 : low_w[1] ? 3'd1 : low_w[2] ? 3'd2 :
        low_w[3] ? 3'd3 : low_w[4] ? 3'd4 : low_w[5] ? 3'd5 : low_w[6] ? 3'd6 : 3'd7;
    assign high_index_w = high_w[0] ? 3'd0 : high_w[1] ? 3'd1 : high_w[2] ? 3'd2 :
        high_w[3] ? 3'd3 : high_w[4] ? 3'd4 : high_w[5] ? 3'd5 : high_w[6] ? 3'd6 : 3'd7;
    assign slot_o = (|low_w) ? {1'b0,low_index_w} : {1'b1,high_index_w};
    assign valid_o = |eligible_i;
    wire unused_w;
    assign unused_w = high_w[7];
endmodule
