// File: edrv32_min_soc_tb.sv
// Spec: min-soc-spec 1, 3, 4, 5, 7.1; min-soc-testplan 2, MS01; task MS-V.
// Description: Boot the unchanged BIOS into the W2/FD SRAM image, checking UART
//              through the SRAM and DDR tests; stop immediately after TEST 2.
// Clock domains: clk_sys period 6.667 ns; clk_mem period 8 ns; UART 115200 8N1.
`timescale 1ns/1ps
/* verilator lint_off BLKSEQ */
module edrv32_min_soc_tb;
    reg clk_sys_i = 0;
    reg clk_mem_i = 0;
    reg rst_board_n_i = 0;
    reg mem_ready_i = 0;
    // Alternating half periods retain exactly 6.667 ns at 1 ps precision.
    initial forever begin
        #3.333 clk_sys_i = 1;
        #3.334 clk_sys_i = 0;
    end
    initial forever #4 clk_mem_i = ~clk_mem_i;
    initial begin
        repeat (8) @(negedge clk_sys_i);
        rst_board_n_i = 1;
        repeat (8) @(negedge clk_mem_i);
        mem_ready_i = 1;
    end
    wire [3:0] ddr_awid_o;
    wire [31:0] ddr_awaddr_o;
    wire [3:0] ddr_awlen_o;
    wire ddr_awvalid_o;
    wire ddr_awready_i;
    wire [255:0] ddr_wdata_o;
    wire [31:0] ddr_wstrb_o;
    wire ddr_wlast_o;
    wire ddr_wvalid_o;
    wire ddr_wready_i;
    wire [3:0] ddr_bid_i;
    wire [1:0] ddr_bresp_i;
    wire ddr_bvalid_i;
    wire [3:0] ddr_arid_o;
    wire [31:0] ddr_araddr_o;
    wire [3:0] ddr_arlen_o;
    wire ddr_arvalid_o;
    wire ddr_arready_i;
    wire [3:0] ddr_rid_i;
    wire [255:0] ddr_rdata_i;
    wire [1:0] ddr_rresp_i;
    wire ddr_rlast_i;
    wire ddr_rvalid_i;
    wire uart0_rx_i;
    wire uart0_tx_o;
    wire [15:0] unused_gpio0_o;
    wire [15:0] unused_gpio0_oe_o;

    edrv32_min_soc_top #(
        .ISSUE_WIDTH(2),
        .FPU_FORMAT("FD")
    ) u_dut (
        // Board clocks, reset and DDR initialization.
        .clk_sys_i(clk_sys_i),
        .clk_mem_i(clk_mem_i),
        .rst_board_n_i(rst_board_n_i),
        .mem_ready_i(mem_ready_i),

        // DDR master (clk_mem).
        .ddr_awid_o(ddr_awid_o),
        .ddr_awaddr_o(ddr_awaddr_o),
        .ddr_awlen_o(ddr_awlen_o),
        .ddr_awvalid_o(ddr_awvalid_o),
        .ddr_awready_i(ddr_awready_i),
        .ddr_wdata_o(ddr_wdata_o),
        .ddr_wstrb_o(ddr_wstrb_o),
        .ddr_wlast_o(ddr_wlast_o),
        .ddr_wvalid_o(ddr_wvalid_o),
        .ddr_wready_i(ddr_wready_i),
        .ddr_bid_i(ddr_bid_i),
        .ddr_bresp_i(ddr_bresp_i),
        .ddr_bvalid_i(ddr_bvalid_i),
        .ddr_arid_o(ddr_arid_o),
        .ddr_araddr_o(ddr_araddr_o),
        .ddr_arlen_o(ddr_arlen_o),
        .ddr_arvalid_o(ddr_arvalid_o),
        .ddr_arready_i(ddr_arready_i),
        .ddr_rid_i(ddr_rid_i),
        .ddr_rdata_i(ddr_rdata_i),
        .ddr_rresp_i(ddr_rresp_i),
        .ddr_rlast_i(ddr_rlast_i),
        .ddr_rvalid_i(ddr_rvalid_i),

        // KEY1 released: BIOS automatically boots SRAM.
        .uart0_rx_i(uart0_rx_i),
        .uart0_tx_o(uart0_tx_o),
        .gpio0_i(16'hffff),
        .gpio0_o(unused_gpio0_o),
        .gpio0_oe_o(unused_gpio0_oe_o)
    );

    ddr3_axi256_model u_ddr (
        // Memory clock and model reset.
        .clk_i(clk_mem_i),
        .rst_n_i(rst_board_n_i),

        // Slave interface accepting the SoC DDR master.
        .awid_i(ddr_awid_o),
        .awaddr_i(ddr_awaddr_o),
        .awlen_i(ddr_awlen_o),
        .awvalid_i(ddr_awvalid_o),
        .awready_o(ddr_awready_i),
        .wdata_i(ddr_wdata_o),
        .wstrb_i(ddr_wstrb_o),
        .wlast_i(ddr_wlast_o),
        .wvalid_i(ddr_wvalid_o),
        .wready_o(ddr_wready_i),
        .bid_o(ddr_bid_i),
        .bresp_o(ddr_bresp_i),
        .bvalid_o(ddr_bvalid_i),
        .arid_i(ddr_arid_o),
        .araddr_i(ddr_araddr_o),
        .arlen_i(ddr_arlen_o),
        .arvalid_i(ddr_arvalid_o),
        .arready_o(ddr_arready_i),
        .rid_o(ddr_rid_i),
        .rdata_o(ddr_rdata_i),
        .rresp_o(ddr_rresp_i),
        .rlast_o(ddr_rlast_i),
        .rvalid_o(ddr_rvalid_i)
    );

    uart_model u_uart (
        .tx_i(uart0_tx_o),
        .rx_o(uart0_rx_i)
    );
    string expected[6] = '{
        "CLK_SYS_HZ: 150000000",
        "SRAM bytes: 131072",
        "Boot SRAM",
        "MIN-SOC CPU2 W2 FD CLK_SYS_HZ=150000000 CHIP_ID=0xed320003",
        "TEST 1 mem_sram PASS",
        "TEST 2 mem_ddr PASS"
    };
    int stage = 0;
    string line_text = "";
    string last_line = "<no UART line>";
    byte unsigned character;

    // BIOS has other informational lines. Compare each requested field and then
    // every application line, in order, without changing BIOS timer behavior.
    task automatic check_line(input string actual);
        bit relevant;
        relevant = stage >= 3 || actual.substr(0, 10) == "CLK_SYS_HZ:" ||
            actual.substr(0, 10) == "SRAM bytes:" || actual == "Boot SRAM" ||
            actual.substr(0, 6) == "MIN-SOC" || actual.substr(0, 4) == "TEST ";
        if (relevant) begin
            if (actual != expected[stage])
                $fatal(1, "FAIL expected='%s' actual='%s' time_ns=%.3f",
                    expected[stage], actual, $realtime);
            stage++;
            if (stage == 6) begin
                $display("PASS MS-V W2 FD time_ns=%.3f", $realtime);
                $finish;
            end
        end
    endtask

    initial begin
        forever begin
            wait (u_uart.received.size() != 0);
            while (u_uart.received.size() != 0) begin
                character = u_uart.received.pop_front();
                case (character)
                    10: begin
                        $display("%s", line_text);
                        $fflush();
                        last_line = line_text;
                        if (line_text != "") check_line(line_text);
                        line_text = "";
                    end
                    13: begin end
                    default: line_text = {line_text, string'(character)};
                endcase
            end
        end
    end

    // BIOS waits 100 ms; allow 500 ms more for UART and the two memory tests.
    initial begin
        #600000000;
        $fatal(1, "FAIL timeout expected='%s' actual_last='%s' partial='%s' time_ns=%.3f",
            expected[stage], last_line, line_text, $realtime);
    end
endmodule

