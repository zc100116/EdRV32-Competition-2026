// File: edrv32_cpu2_load_format.v
// Spec: cpu-v2-spec 5.2; TC1 load formatting.
// Description: Shared decoded controls and regional byte/halfword extension.
// Clock domain: clk_sys (combinational).
(* keep_hierarchy = "yes" *) module edrv32_cpu2_load_format (
    input wire clk_i,
    input wire rst_n_i,
    input wire [31:0] word_i,
    input wire integer_i,
    input wire byte_i,
    input wire word_select_i,
    input wire byte_sign_i,
    input wire half_sign_i,
    output wire [31:0] data_o
);
    wire byte_select_w = byte_i && integer_i;
    wire word_select_w = word_select_i && integer_i;
    wire mid_fill_w;
    wire high_fill_w;
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_signed_fill u_mid_fill (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .byte_sign_i(byte_sign_i),
        .half_sign_i(half_sign_i),
        .byte_msb_i(word_i[7]),
        .half_msb_i(word_i[15]),
        .fill_o(mid_fill_w)
    );
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_signed_fill u_high_fill (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .byte_sign_i(byte_sign_i),
        .half_sign_i(half_sign_i),
        .byte_msb_i(word_i[7]),
        .half_msb_i(word_i[15]),
        .fill_o(high_fill_w)
    );
    assign data_o[7:0] = word_i[7:0];
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_mid (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i(word_i[15:8]),
        .data1_i({8{mid_fill_w}}),
        .select_i(byte_select_w),
        .data_o(data_o[15:8])
    );
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_high0 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({8{high_fill_w}}),
        .data1_i(word_i[23:16]),
        .select_i(word_select_w),
        .data_o(data_o[23:16])
    );
    (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_high1 (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .data0_i({8{high_fill_w}}),
        .data1_i(word_i[31:24]),
        .select_i(word_select_w),
        .data_o(data_o[31:24])
    );
endmodule
