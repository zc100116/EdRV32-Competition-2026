// File: tb.sv
// Spec: gpu-soc-testplan ST-08; GPU peripheral clock reset regression.
// Description: Read the GPU UART divider after reset with an independent literal.
//              Functional coverage remains in the original UART unit tests.
// Clock domain: clk_sys.
/* verilator lint_off BLKSEQ */
module tb;
    reg clk;
    reg rst_n = 0;
    reg psel = 0;
    reg penable = 0;
    wire [31:0] rdata;
    wire unused_ready;
    wire unused_error;
    wire unused_irq;
    wire unused_tx;
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    edrv32_periph_uart_gpu u_dut (
        // Clock and reset.
        .clk_i(clk),
        .rst_n_i(rst_n),

        // APB divider read.
        .apb_paddr_i(12'h014),
        .apb_psel_i(psel),
        .apb_penable_i(penable),
        .apb_pwrite_i(1'b0),
        .apb_pwdata_i(32'b0),
        .apb_pstrb_i(4'b0),
        .apb_prdata_o(rdata),
        .apb_pready_o(unused_ready),
        .apb_pslverr_o(unused_error),

        // Idle serial peer.
        .uart0_rx_i(1'b1),
        .uart0_tx_o(unused_tx),

        // Interrupt observation.
        .irq_o(unused_irq)
    );

    initial begin
        repeat (3) @(negedge clk);
        rst_n = 1;
        @(negedge clk);
        psel = 1;
        @(negedge clk);
        penable = 1;
        #1;
        if (rdata !== 32'd13889)
            $fatal(1, "FAIL uart reset divider expected=13889 actual=%0d time=%0t",
                rdata, $time);
        $display("PASS GPU uart reset divider 13889");
        $finish;
    end
endmodule
