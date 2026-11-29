// File: edrv32_cpu2_late_mux8.v
// Spec: cpu-v2-spec 5.2; TC1 parallel return qualification.
// Description: Eight combinational selections, packed two per carry segment.
// Clock domain: clk_sys (combinational).
(* keep_hierarchy = "yes" *) module edrv32_cpu2_late_mux8 (
    input wire clk_i,
    input wire rst_n_i,
    input wire [7:0] data0_i,
    input wire [7:0] data1_i,
    input wire select_i,
    output wire [7:0] data_o
);
    genvar pair;
    generate
        for (pair = 0; pair < 4; pair = pair+1) begin : g_pair
            // Each equal even-bit pair seeds carry with data0. At the odd bit,
            // select=0 propagates that carry and select=1 replaces it with data1.
            // The next sum bit exposes each selection without a late LUT mux.
            wire [3:0] left_w = {data1_i[2*pair+1], data0_i[2*pair+1],
                data1_i[2*pair], data0_i[2*pair]};
            wire [3:0] right_w = {data1_i[2*pair+1] ^ !select_i,
                data0_i[2*pair+1], data1_i[2*pair] ^ !select_i, data0_i[2*pair]};
            wire [4:0] sum_w = {1'b0, left_w}+{1'b0, right_w};
            assign data_o[2*pair] = sum_w[2];
            assign data_o[2*pair+1] = sum_w[4];
            wire unused_sum_w = ^{sum_w[3], sum_w[1:0]};
        end
    endgenerate
    wire unused_w = ^{clk_i, rst_n_i};
endmodule
