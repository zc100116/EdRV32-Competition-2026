// File: tb.sv
// Spec: gpu-soc-testplan ST-08; GPU peripheral clock reset regression.
// Description: Read the GPU I2C divider after reset with an independent literal.
//              Functional coverage remains in the original I2C unit tests.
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
    wire [1:0] unused_scl;
    wire [1:0] unused_scl_oe;
    wire [1:0] unused_sda;
    wire [1:0] unused_sda_oe;
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    edrv32_periph_i2c_gpu u_dut (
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

        // Released open-drain pads.
        .i2c0_scl_i(2'b11),
        .i2c0_scl_o(unused_scl),
        .i2c0_scl_oe_o(unused_scl_oe),
        .i2c0_sda_i(2'b11),
        .i2c0_sda_o(unused_sda),
        .i2c0_sda_oe_o(unused_sda_oe),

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
        if (rdata !== 32'd62)
            $fatal(1, "FAIL i2c reset divider expected=62 actual=%0d time=%0t",
                rdata, $time);
        $display("PASS GPU i2c reset divider 62");
        $finish;
    end
endmodule
