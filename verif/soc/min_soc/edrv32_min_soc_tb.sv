// File: edrv32_min_soc_tb.sv
// Spec: min-soc-spec 1, 3, 4, 5, 7.1; min-soc-testplan 2, MS01; task MS-V.
// Description: W2/FD smoke stops after TEST 2; full mode runs to SUMMARY and
//              records retirement and stalled handshakes for timeout diagnosis.
// Clock domains: clk_sys period 6.667 ns; clk_mem period 8 ns; UART 115200 8N1.
`timescale 1ns/1ps
/* verilator lint_off BLKSEQ */
module edrv32_min_soc_tb #(
    parameter bit W1_NONE = 0,
    parameter bit FULL_PROGRAM = W1_NONE
);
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
        .ISSUE_WIDTH(W1_NONE ? 1 : 2),
        .FPU_FORMAT(W1_NONE ? "NONE" : "FD")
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
        int passes;
        int failures;
        if (FULL_PROGRAM) begin
            if (actual.substr(0, 13) == "INPUT irq_plic") u_uart.send("x");
            if (actual.substr(0, 6) == "SUMMARY") begin
                if ($sscanf(actual, "SUMMARY pass=%d fail=%d", passes, failures) != 2 ||
                    failures != 0 || passes != (W1_NONE ? 12 : 13))
                    $fatal(1, "FAIL %s time_ns=%.3f", actual, $realtime);
                $display("PASS MS-V W%0d %s time_ns=%.3f",
                    W1_NONE ? 1 : 2, W1_NONE ? "NONE" : "FD", $realtime);
                $finish;
            end
            return;
        end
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
                        if (FULL_PROGRAM)
                            $display("UART time_ns=%.3f line='%s'", $realtime, line_text);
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

    generate
        if (FULL_PROGRAM) begin : g_full
            reg [31:0] recent_pc[64];
            reg [31:0] recent_instr[64];
            realtime recent_time[64];
            int next_pc;
            int pc_count;
            wire [12:0] valid_w;
            wire [12:0] ready_w;
            int blocked_cycles[13];
            string channel[13] = '{"I$.AR", "I$.R", "D$.AR", "D$.R", "D$.AW",
                "D$.W", "D$.B", "D$.maint", "mem.AR", "mem.AW", "mem.W",
                "mem.R", "mem.B"};
            assign valid_w = {ddr_bvalid_i, ddr_rvalid_i, ddr_wvalid_o,
                ddr_awvalid_o, ddr_arvalid_o, u_dut.u_cpu.maint_req_valid_w,
                u_dut.dc_axi_bvalid_w, u_dut.dc_axi_wvalid_w, u_dut.dc_axi_awvalid_w,
                u_dut.dc_axi_rvalid_w, u_dut.dc_axi_arvalid_w,
                u_dut.ic_axi_rvalid_w, u_dut.ic_axi_arvalid_w};
            // The board DDR interface consumes R/B unconditionally (no ready ports).
            assign ready_w = {2'b11, ddr_wready_i, ddr_awready_i, ddr_arready_i,
                u_dut.u_cpu.maint_req_ready_w, u_dut.dc_axi_bready_w,
                u_dut.dc_axi_wready_w, u_dut.dc_axi_awready_w, u_dut.dc_axi_rready_w,
                u_dut.dc_axi_arready_w, u_dut.ic_axi_rready_w, u_dut.ic_axi_arready_w};
            always @(posedge clk_sys_i) begin
                if (!rst_board_n_i) begin
                    next_pc = 0;
                    pc_count = 0;
                end else if (u_dut.u_cpu.trace_valid_w[0]) begin
                    recent_pc[next_pc] = u_dut.u_cpu.trace_pc_w[31:0];
                    recent_instr[next_pc] = u_dut.u_cpu.trace_instr_w[31:0];
                    recent_time[next_pc] = $realtime;
                    next_pc = (next_pc + 1) % 64;
                    if (pc_count < 64) pc_count++;
                end
                for (int i = 0; i < 8; i++)
                    blocked_cycles[i] = rst_board_n_i && valid_w[i] && !ready_w[i] ?
                        blocked_cycles[i]+1 : 0;
            end
            always @(posedge clk_mem_i) begin
                for (int i = 8; i < 13; i++)
                    blocked_cycles[i] = rst_board_n_i && valid_w[i] && !ready_w[i] ?
                        blocked_cycles[i]+1 : 0;
            end
            wire [31:0] mcause_w;
            wire [31:0] mepc_w;
            wire [31:0] mtval_w;
            wire [31:0] mstatus_w;
            wire w_valid_w;
            wire [31:0] w_pc_w;
            wire [31:0] w_instr_w;
            wire [1:0] fencei_state_w;
            if (W1_NONE) begin : g_single_debug
                assign mcause_w =
                    u_dut.u_cpu.g_single.u_backend.u_csr.mcause_r;
                assign mepc_w =
                    u_dut.u_cpu.g_single.u_backend.u_csr.mepc_r;
                assign mtval_w =
                    u_dut.u_cpu.g_single.u_backend.u_csr.mtval_r;
                assign mstatus_w =
                    u_dut.u_cpu.g_single.u_backend.u_csr.mstatus_w;
                assign w_valid_w =
                    u_dut.u_cpu.g_single.u_backend.mw_v_w;
                assign w_pc_w =
                    u_dut.u_cpu.g_single.u_backend.mw_pc_r;
                assign w_instr_w =
                    u_dut.u_cpu.g_single.u_backend.mw_instr_r;
                assign fencei_state_w =
                    u_dut.u_cpu.g_single.u_backend.fencei_st_r;
            end else begin : g_dual_debug
                assign mcause_w =
                    u_dut.u_cpu.g_dual.u_backend.u_csr.mcause_r;
                assign mepc_w =
                    u_dut.u_cpu.g_dual.u_backend.u_csr.mepc_r;
                assign mtval_w =
                    u_dut.u_cpu.g_dual.u_backend.u_csr.mtval_r;
                assign mstatus_w =
                    u_dut.u_cpu.g_dual.u_backend.u_csr.mstatus_w;
                assign w_valid_w =
                    u_dut.u_cpu.g_dual.u_backend.mw0_v_w;
                assign w_pc_w =
                    u_dut.u_cpu.g_dual.u_backend.mw0_pc_r;
                assign w_instr_w =
                    u_dut.u_cpu.g_dual.u_backend.mw0_instr_r;
                assign fencei_state_w =
                    u_dut.u_cpu.g_dual.u_backend.fencei_st_r;
            end
            initial begin
                #2000000000;
                $display("TIMEOUT last='%s' partial='%s' time_ns=%.3f",
                    last_line, line_text, $realtime);
                for (int i = 0; i < pc_count; i++)
                    $display("RETIRE pc=%08x instr=%08x time_ns=%.3f",
                        recent_pc[(next_pc-pc_count+i+64)%64],
                        recent_instr[(next_pc-pc_count+i+64)%64],
                        recent_time[(next_pc-pc_count+i+64)%64]);
                $display("CSR mcause=%08x mepc=%08x mtval=%08x mstatus=%08x",
                    mcause_w, mepc_w, mtval_w, mstatus_w);
                $display("W valid=%b pc=%08x instr=%08x fencei_state=%0d",
                    w_valid_w, w_pc_w, w_instr_w, fencei_state_w);
                for (int i = 0; i < 13; i++)
                    $display("HANDSHAKE %s valid=%b ready=%b blocked_cycles=%0d",
                        channel[i], valid_w[i], ready_w[i], blocked_cycles[i]);
                $display("D$ W req=%b busy=%b done=%b addr=%08x",
                    u_dut.u_cpu.dc_w_req_w, u_dut.u_cpu.dc_w_busy_w,
                    u_dut.u_cpu.dc_w_done_w, u_dut.u_cpu.dc_w_req_addr_w);
                $display("CACHE I_state=%0d D_state=%0d D_wb_state=%0d D_dev_state=%0d",
                    u_dut.u_cpu.u_icache.state_r, u_dut.u_cpu.u_dcache.state_r,
                    u_dut.u_cpu.u_dcache.wb_state_r, u_dut.u_cpu.u_dcache.dev_state_r);
                $display("FENCEI D_req=%b D_done=%b I_req=%b I_done=%b",
                    u_dut.u_cpu.dc_fencei_req_w, u_dut.u_cpu.dc_fencei_done_w,
                    u_dut.u_cpu.ic_inv_req_w, u_dut.u_cpu.ic_inv_done_w);
                $fatal(1, "FAIL full program timeout");
            end
        end else begin : g_smoke
            // BIOS waits 100 ms; allow 500 ms more for UART and two memory tests.
            initial begin
                #600000000;
                $fatal(1, "FAIL timeout expected='%s' actual_last='%s' partial='%s' time_ns=%.3f",
                    expected[stage], last_line, line_text, $realtime);
            end
        end
    endgenerate
endmodule

