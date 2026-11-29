// File: edrv32_gpu_scenario.sv
// Spec: gpu-soc-testplan ST-08; edrv32-soc-spec 7.5.
// Description: Observe real BIOS startup/menu and select Run over the UART pins.
//              The preloaded application checks CHIP_ID and writes SIM_EXIT.
//              After system information finishes, accelerate only the 100 ms
//              BIOS button window through CLINT reads; printing stays at 115200.
// Clock domain: asynchronous UART; common SoC clocks.
`timescale 1ns/1ps
/* verilator lint_off BLKSEQ */
module edrv32_gpu_scenario (
    output bit checks_complete_o = 0,
    output wire [1:0] model_sda_oe_o
);
    assign model_sda_oe_o = 2'b00;
    string line_text = "";
    string banner_prefix = "\r\n  EEEEEEE   DDDD    RRRRR   V   V   3333   2222 \r\n";
    bit boot_seen = 0;
    bit chip_seen = 0;
    bit clock_seen = 0;
    bit memory_seen = 0;
    bit system_info_seen = 0;
    bit menu_seen = 0;
    bit run_prompt_seen = 0;
    int observed = 0;
    initial begin
        $root.edrv32_gpu_soc_tb.gpio_i[0] = 0;
        forever begin
            wait ($root.edrv32_gpu_soc_tb.uart_log.len() > observed);
            while ($root.edrv32_gpu_soc_tb.uart_log.len() > observed) begin
                if (observed < banner_prefix.len() &&
                    $root.edrv32_gpu_soc_tb.uart_log[observed] !== banner_prefix[observed])
                    $fatal(1, "FAIL UART prefix byte=%0d expected=%02h actual=%02h time=%0t",
                        observed, banner_prefix[observed],
                        $root.edrv32_gpu_soc_tb.uart_log[observed], $time);
                case ($root.edrv32_gpu_soc_tb.uart_log[observed])
                    10: begin
                        if (line_text == "  EdRV32 Boot ROM - UART 115200 8N1") boot_seen = 1;
                        if (line_text == "CHIP_ID: 0xed320002") chip_seen = 1;
                        if (line_text == "CLK_SYS_HZ: 100000000") clock_seen = 1;
                        if (line_text == "MEM_READY: 1") memory_seen = 1;
                        if (line_text.len() >= 18 &&
                            line_text.substr(0, 17) == "Compiler version: ")
                            system_info_seen = 1;
                        if (line_text == "BIOS menu: 1=UART load 2=ETH load 3=Run 4=Baud")
                            menu_seen = 1;
                        if (line_text == "Run address:") run_prompt_seen = 1;
                        if (line_text == "GPU CHIP_ID ed320002 PASS")
                            checks_complete_o = boot_seen && chip_seen && clock_seen &&
                                memory_seen && menu_seen;
                        line_text = "";
                    end
                    13: begin end
                    default: line_text = {line_text,
                        string'($root.edrv32_gpu_soc_tb.uart_log[observed])};
                endcase
                observed++;
            end
        end
    end
    reg [63:0] bios_next_time;
    initial begin
        forever begin
            @(negedge $root.edrv32_gpu_soc_tb.clk_sys_i);
            if (system_info_seen && !menu_seen &&
                $root.edrv32_gpu_soc_tb.u_dut.u_sys.u_clint.axi_arvalid_i &&
                $root.edrv32_gpu_soc_tb.u_dut.u_sys.u_clint.axi_arready_o &&
                $root.edrv32_gpu_soc_tb.u_dut.u_sys.u_clint.axi_araddr_i[15:3] == 13'h17ff) begin
                bios_next_time = $root.edrv32_gpu_soc_tb.u_dut.u_sys.u_clint.mtime_r + 10000;
                force $root.edrv32_gpu_soc_tb.u_dut.u_sys.u_clint.mtime_next_w = bios_next_time;
                @(negedge $root.edrv32_gpu_soc_tb.clk_sys_i);
                release $root.edrv32_gpu_soc_tb.u_dut.u_sys.u_clint.mtime_next_w;
            end
        end
    end
    initial begin
        wait (menu_seen);
        $root.edrv32_gpu_soc_tb.u_uart.send("3");
        $root.edrv32_gpu_soc_tb.u_uart.send(13);
        wait (run_prompt_seen);
        send_address();
    end
    task automatic send_address();
        string address_text = "0x10000000";
        foreach (address_text[index])
            $root.edrv32_gpu_soc_tb.u_uart.send(address_text[index]);
        $root.edrv32_gpu_soc_tb.u_uart.send(13);
    endtask
endmodule
