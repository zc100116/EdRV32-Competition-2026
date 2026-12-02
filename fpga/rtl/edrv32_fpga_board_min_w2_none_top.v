// File: edrv32_fpga_board_min_w2_none_top.v
// Spec: min-soc-spec 3.2.
// Description: Fixed W2/NONE board configuration for the minimal CPU v2 SoC.
// Clock domains: clk_sys (150 MHz) and clk_mem (125 MHz).
module edrv32_fpga_board_min_w2_none_top (
    // Board oscillator, reset key and DDR reference clock.
    input wire clk_i,
    input wire rst_n_i,
    input wire ddr_ref_clk_p_i,
    input wire ddr_ref_clk_n_i,

    // UART and GPIO keys/LEDs.
    input wire uart_rx_i,
    output wire uart_tx_o,
    input wire [3:0] key_n_i,
    output wire [4:0] led_o,

    // DDR3 physical bus; inout ports use the repository-required _o suffix.
    output wire mem_cs_n_o,
    output wire mem_rst_n_o,
    output wire mem_ck_o,
    output wire mem_ck_n_o,
    output wire mem_cke_o,
    output wire mem_ras_n_o,
    output wire mem_cas_n_o,
    output wire mem_we_n_o,
    output wire mem_odt_o,
    output wire [14:0] mem_a_o,
    output wire [2:0] mem_ba_o,
    inout wire [3:0] mem_dqs_o,
    inout wire [3:0] mem_dqs_n_o,
    inout wire [31:0] mem_dq_o,
    output wire [3:0] mem_dm_o
);
    edrv32_fpga_board_min_top #(
        .ISSUE_WIDTH(2),
        .FPU_FORMAT("NONE")
    ) u_board (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .ddr_ref_clk_p_i(ddr_ref_clk_p_i),
        .ddr_ref_clk_n_i(ddr_ref_clk_n_i),
        .uart_rx_i(uart_rx_i),
        .uart_tx_o(uart_tx_o),
        .key_n_i(key_n_i),
        .led_o(led_o),
        .mem_cs_n_o(mem_cs_n_o),
        .mem_rst_n_o(mem_rst_n_o),
        .mem_ck_o(mem_ck_o),
        .mem_ck_n_o(mem_ck_n_o),
        .mem_cke_o(mem_cke_o),
        .mem_ras_n_o(mem_ras_n_o),
        .mem_cas_n_o(mem_cas_n_o),
        .mem_we_n_o(mem_we_n_o),
        .mem_odt_o(mem_odt_o),
        .mem_a_o(mem_a_o),
        .mem_ba_o(mem_ba_o),
        .mem_dqs_o(mem_dqs_o),
        .mem_dqs_n_o(mem_dqs_n_o),
        .mem_dq_o(mem_dq_o),
        .mem_dm_o(mem_dm_o)
    );
endmodule
