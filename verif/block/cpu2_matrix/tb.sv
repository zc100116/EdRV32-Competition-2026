// File: tb.sv; cpu-v2-spec 3.9/3.11; cpu-v2-testplan CV01-CV14.
// Independent core harness: public bus memory and architectural trace only.
// Clock: clk_sys. Signature stores are observed at architectural retirement.
/* verilator lint_off BLKSEQ */
/* verilator lint_off SYNCASYNCNET */
module tb;
    parameter ISSUE_WIDTH = 2;
    parameter [31:0] FPU_FORMAT = "NONE";
    parameter TRACE_COMPARE = 1;
    import edrv32_axi64_memory_pkg::*;
    bit clk;
    initial clk = 0;
    bit rst_n = 0;
    bit done;
    always #5 clk = !clk;
    edrv32_axi64_if ic();
    edrv32_axi64_if dc();
    edrv32_axi64_memory u_ic (.clk_i(clk), .rst_n_i(rst_n), .bus(ic));
    edrv32_axi64_memory u_dc (.clk_i(clk), .rst_n_i(rst_n), .bus(dc));
    wire [63:0] debug;
    wire cache_irq;
    wire apb_ready;
    wire [31:0] apb_data;
    wire apb_error;
    bit [31:0] bus_write_addr;
    bit [2:0] bus_write_size;
    wire bus_cached = (bus_write_addr >= 32'h10000000 &&
        bus_write_addr < 32'h10010000) || (bus_write_addr >= 32'h80000000 &&
        bus_write_addr < 32'hc0000000);
    wire bfm_valid = dc.wvalid && dc.wready && !bus_cached &&
        {bus_write_addr[31:5], 5'b0} != error_write_addr;
    always @(posedge clk) begin
        if (dc.awvalid && dc.awready) begin
            bus_write_addr <= dc.awaddr;
            bus_write_size <= dc.awsize;
        end else if (dc.wvalid && dc.wready)
            bus_write_addr <= bus_write_addr + (32'b1 << bus_write_size);
    end
    bit [31:0] trace_entry;
    bit trace_started;
    wire trace_window = trace_started ||
        (dut.trace_valid_w[0] && dut.trace_pc_w[31:0] == trace_entry);
    wire end_slot0 = !perf_mode && dut.trace_valid_w[0] && dut.trace_mem_valid_w[0] &&
        dut.trace_mem_store_w[0] && dut.trace_mem_addr_w[31:0] == tohost &&
        dut.trace_mem_data_w[31:0] != 0;
    wire [ISSUE_WIDTH-1:0] check_valid = done ? '0 :
        (dut.trace_valid_w[ISSUE_WIDTH-1:0] & (end_slot0 ? ISSUE_WIDTH'(1) : '1));
    edrv32_cpu2_top #(.ISSUE_WIDTH(ISSUE_WIDTH), .FPU_FORMAT(FPU_FORMAT)) dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .ic_axi_arid_o(ic.arid),
        .ic_axi_araddr_o(ic.araddr),
        .ic_axi_arlen_o(ic.arlen),
        .ic_axi_arsize_o(ic.arsize),
        .ic_axi_arburst_o(ic.arburst),
        .ic_axi_arvalid_o(ic.arvalid),
        .ic_axi_arready_i(ic.arready),
        .ic_axi_rid_i(ic.rid),
        .ic_axi_rdata_i(ic.rdata),
        .ic_axi_rresp_i(ic.rresp),
        .ic_axi_rlast_i(ic.rlast),
        .ic_axi_rvalid_i(ic.rvalid),
        .ic_axi_rready_o(ic.rready),
        .dc_axi_arid_o(dc.arid),
        .dc_axi_araddr_o(dc.araddr),
        .dc_axi_arlen_o(dc.arlen),
        .dc_axi_arsize_o(dc.arsize),
        .dc_axi_arburst_o(dc.arburst),
        .dc_axi_arvalid_o(dc.arvalid),
        .dc_axi_arready_i(dc.arready),
        .dc_axi_rid_i(dc.rid),
        .dc_axi_rdata_i(dc.rdata),
        .dc_axi_rresp_i(dc.rresp),
        .dc_axi_rlast_i(dc.rlast),
        .dc_axi_rvalid_i(dc.rvalid),
        .dc_axi_rready_o(dc.rready),
        .dc_axi_awid_o(dc.awid),
        .dc_axi_awaddr_o(dc.awaddr),
        .dc_axi_awlen_o(dc.awlen),
        .dc_axi_awsize_o(dc.awsize),
        .dc_axi_awburst_o(dc.awburst),
        .dc_axi_awvalid_o(dc.awvalid),
        .dc_axi_awready_i(dc.awready),
        .dc_axi_wdata_o(dc.wdata),
        .dc_axi_wstrb_o(dc.wstrb),
        .dc_axi_wlast_o(dc.wlast),
        .dc_axi_wvalid_o(dc.wvalid),
        .dc_axi_wready_i(dc.wready),
        .dc_axi_bid_i(dc.bid),
        .dc_axi_bresp_i(dc.bresp),
        .dc_axi_bvalid_i(dc.bvalid),
        .dc_axi_bready_o(dc.bready),
        .apb_paddr_i('0),
        .apb_psel_i('0),
        .apb_penable_i('0),
        .apb_pwrite_i('0),
        .apb_pwdata_i('0),
        .apb_pstrb_i('0),
        .apb_pready_o(apb_ready),
        .apb_prdata_o(apb_data),
        .apb_pslverr_o(apb_error),
        .cache_irq_o(cache_irq),
        .irq_meip_i(1'b0),
        .irq_msip_i('0),
        .irq_mtip_i('0),
        .mtime_i('0),
        .debug_o(debug)
    );
    generate if (TRACE_COMPARE != 0) begin : g_trace
    edrv32_cpu2_trace_check #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) u_check (
        .clk_i(clk),
        .rst_n_i(rst_n && trace_window),
        .finish_i(done),
        .trace_valid_i(check_valid),
        .trace_pc_i(dut.trace_pc_w[32*ISSUE_WIDTH-1:0]),
        .trace_instr_i(dut.trace_instr_w[32*ISSUE_WIDTH-1:0]),
        .trace_rd_i(dut.trace_rd_w[5*ISSUE_WIDTH-1:0]),
        .trace_rd_domain_i(dut.trace_rd_domain_w[2*ISSUE_WIDTH-1:0]),
        .trace_rd_data_i(dut.trace_rd_data_w[64*ISSUE_WIDTH-1:0]),
        .trace_flags_i(dut.trace_flags_w[5*ISSUE_WIDTH-1:0]),
        .trace_csr_valid_i(dut.trace_csr_valid_w[1*ISSUE_WIDTH-1:0]),
        .trace_csr_addr_i(dut.trace_csr_addr_w[12*ISSUE_WIDTH-1:0]),
        .trace_csr_data_i(dut.trace_csr_data_w[32*ISSUE_WIDTH-1:0]),
        .trace_mem_valid_i(dut.trace_mem_valid_w[1*ISSUE_WIDTH-1:0]),
        .trace_mem_store_i(dut.trace_mem_store_w[1*ISSUE_WIDTH-1:0]),
        .trace_mem_addr_i(dut.trace_mem_addr_w[32*ISSUE_WIDTH-1:0]),
        .trace_mem_data_i(dut.trace_mem_data_w[64*ISSUE_WIDTH-1:0]),
        .trace_mem_mask_i(dut.trace_mem_mask_w[8*ISSUE_WIDTH-1:0]),
        .trace_fflags_i(dut.trace_fflags_w),
        .trace_frm_i(dut.trace_frm_w),
        .trace_fs_i(dut.trace_fs_w),
        .trace_trap_i(!done && !end_slot0 && dut.trace_trap_w),
        .trace_cause_i(dut.trace_cause_w),
        .trace_trap_pc_i(dut.trace_trap_pc_w),
        .trace_tval_i(dut.trace_tval_w),
        .trace_mem_effect_valid_i(dut.trace_mem_effect_valid_w),
        .trace_mem_effect_tag_i(dut.trace_mem_effect_tag_w),
        .trace_mem_effect_addr_i(dut.trace_mem_effect_addr_w),
        .trace_mem_effect_data_i(dut.trace_mem_effect_data_w),
        .trace_mem_effect_mask_i(dut.trace_mem_effect_mask_w),
        .trace_redirect_valid_i(dut.trace_redirect_valid_w),
        .trace_redirect_tag_i(dut.trace_redirect_tag_w),
        .trace_redirect_pc_i(dut.trace_redirect_pc_w),
        .trace_redirect_target_i(dut.trace_redirect_target_w),
        .trace_redirect_stage_i(dut.trace_redirect_stage_w),
        .trace_redirect_cause_i(dut.trace_redirect_cause_w),
        .trace_source0_valid_i(dut.trace_source0_valid_w),
        .trace_source0_tag_i(dut.trace_source0_tag_w),
        .trace_source0_domain_i(dut.trace_source0_domain_w),
        .trace_source1_valid_i(dut.trace_source1_valid_w),
        .trace_source1_tag_i(dut.trace_source1_tag_w),
        .trace_source1_domain_i(dut.trace_source1_domain_w),
        .trace_source2_valid_i(dut.trace_source2_valid_w),
        .trace_source2_tag_i(dut.trace_source2_tag_w),
        .trace_source2_domain_i(dut.trace_source2_domain_w),
        .trace_source3_valid_i(dut.trace_source3_valid_w),
        .trace_source3_tag_i(dut.trace_source3_tag_w),
        .trace_source3_domain_i(dut.trace_source3_domain_w),
        .trace_source4_valid_i(1'b0),
        .trace_source4_tag_i((ISSUE_WIDTH == 2 || FPU_FORMAT == "FD" ? 4 : 3)'(0)),
        .trace_source4_domain_i(1'b0),
        .bfm_valid_i(bfm_valid),
        .bfm_addr_i(bus_write_addr),
        .bfm_data_i(32'(dc.wdata >> (8*bus_write_addr[2:0]))),
        .bfm_mask_i(4'(dc.wstrb >> bus_write_addr[2:0]))
    );
    end endgenerate
    string image;
    string signature_file;
    bit [31:0] tohost;
    bit [31:0] signature_begin;
    bit [31:0] signature_end;
    integer signature_fd;
    integer seed;
    integer delay_value;
    integer unused_seed;
    integer cycles;
    integer retired;
    integer limit_cycles;
    bit perf_mode;
    bit [31:0] perf_begin;
    bit [31:0] perf_end;
    integer perf_start;
    initial begin
        done = 0;
        trace_started = 0;
        cycles = 0;
        retired = 0;
        perf_start = 0;
        if (!$value$plusargs("MEM_HEX=%s", image)) $fatal(1, "FAIL missing MEM_HEX");
        perf_mode = $test$plusargs("PERF_ONLY");
        if (!$value$plusargs("TOHOST_ADDR=%h", tohost) && !perf_mode)
            $fatal(1, "FAIL missing TOHOST");
        if (perf_mode && (!$value$plusargs("PERF_BEGIN=%h", perf_begin) ||
            !$value$plusargs("PERF_END=%h", perf_end))) $fatal(1, "FAIL missing perf window");
        if (!$value$plusargs("MAX_CYCLES=%d", limit_cycles)) limit_cycles = 1000000;
        if (!$value$plusargs("SEED=%d", seed)) seed = 0;
        unused_seed = $urandom(seed);
        if (!$value$plusargs("DELAY=%d", delay_value)) delay_value = 0;
        if (TRACE_COMPARE != 0 && !$value$plusargs("TRACE_ENTRY=%h", trace_entry))
            $fatal(1, "FAIL missing TRACE_ENTRY");
        random_stalls = delay_value != 0;
        delay_max = delay_value;
        $readmemh(image, memory);
        foreach (memory[a]) reference_memory[a] = memory[a];
        if (TRACE_COMPARE == 0 && !perf_mode) begin
            if (!$value$plusargs("SIGNATURE_FILE=%s", signature_file))
                $fatal(1, "FAIL missing signature file");
            if (!$value$plusargs("SIGNATURE_BEGIN=%h", signature_begin))
                $fatal(1, "FAIL missing signature begin");
            if (!$value$plusargs("SIGNATURE_END=%h", signature_end))
                $fatal(1, "FAIL missing signature end");
        end
        repeat (5) @(negedge clk);
        rst_n = 1;
    end
    always @(posedge clk) begin
        if (rst_n) begin
            if (trace_window) trace_started <= 1;
            cycles++;
            if (cycles >= limit_cycles)
                $fatal(1, "FAIL timeout seed=%0d cycles=%0d pc=%08x",
                    seed, cycles, debug[63:32]);
            if (!done) begin
                for (int j=0; j<ISSUE_WIDTH; j++) begin
                    if (dut.trace_valid_w[j]) begin
                        retired++;
                        if (perf_mode && dut.trace_pc_w[j*32 +:32] == perf_begin)
                            perf_start = cycles;
                        if (perf_mode && dut.trace_pc_w[j*32 +:32] == perf_end) begin
                            $display("PERF width=%0d cycles=%0d", ISSUE_WIDTH, cycles-perf_start);
                            done <= 1;
                        end
                        if (dut.trace_mem_valid_w[j] && dut.trace_mem_store_w[j]) begin
                            for (int b=0; b<8; b++)
                                if (dut.trace_mem_mask_w[j*8+b])
                                    reference_memory[dut.trace_mem_addr_w[j*32 +:32]+32'(b)] =
                                        dut.trace_mem_data_w[j*64+b*8 +:8];
                            if (!perf_mode && dut.trace_mem_addr_w[j*32 +:32] == tohost &&
                                dut.trace_mem_data_w[j*64 +:32] != 0) begin
                                if (dut.trace_mem_data_w[j*64 +:32] != 1)
                                    $fatal(1, "FAIL tohost seed=%0d pc=%08x value=%08x",
                                        seed, dut.trace_pc_w[j*32 +:32],
                                        dut.trace_mem_data_w[j*64 +:32]);
                                done <= 1;
                                break;
                            end
                        end
                    end
                end
            end
        end
    end
    initial begin
        wait(done);
        @(negedge clk);
        if (TRACE_COMPARE == 0 && !perf_mode) begin
            signature_fd = $fopen(signature_file, "w");
            for (bit [31:0] addr=signature_begin; addr<signature_end; addr=addr+4)
                $fdisplay(signature_fd, "%08x", 32'(read_data(addr, 4, 1)));
            $fclose(signature_fd);
        end
        // Check EOF at the next retirement edge, with trace suppressed after tohost.
        @(posedge clk);
        @(negedge clk);
        $display("PASS width=%0d seed=%0d cycles=%0d retired=%0d",
            ISSUE_WIDTH, seed, cycles, retired);
        $finish;
    end
    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{debug, cache_irq, apb_ready, apb_data, apb_error, unused_seed,
        bfm_valid, check_valid,
        ic.arid, ic.arburst, ic.awid, ic.awburst, ic.wlast,
        dc.arid, dc.arburst, dc.awid, dc.awburst, dc.wlast};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
