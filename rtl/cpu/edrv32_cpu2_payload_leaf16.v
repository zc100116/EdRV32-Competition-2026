// File: edrv32_cpu2_payload_leaf16.v
// Spec: cpu-v2-spec 5.2; TC1 parallel return qualification.
// Description: Regional qualification with at most sixteen carry-select loads.
// Clock domain: clk_sys (combinational).
(* keep_hierarchy = "yes" *) module edrv32_cpu2_payload_leaf16 (
    input wire clk_i,
    input wire rst_n_i,
    input wire [15:0] data0_i,
    input wire [15:0] data1_i,
    input wire live_i,
    input wire known_way1_i,
    input wire late_way1_i,
    output wire [15:0] data_o
);
    wire select_w = live_i ? late_way1_i : known_way1_i;
    genvar half;
    generate
        for (half = 0; half < 2; half = half+1) begin : g_half
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_select (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i(data0_i[8*half +: 8]),
                .data1_i(data1_i[8*half +: 8]),
                .select_i(select_w),
                .data_o(data_o[8*half +: 8])
            );
        end
    endgenerate
endmodule
