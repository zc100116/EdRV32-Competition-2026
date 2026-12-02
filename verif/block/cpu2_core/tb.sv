// File: tb.sv
// Spec: cpu-v2-testplan CV01/CV06/CV15; cpu-v2-spec 3.9, 3.11.
// Description: Real core with AXI64 memory models; pass/fail from the architectural
// tohost store in the retirement trace, optional PERF window and trace file.
// Clock domain: clk_sys.
/* verilator lint_off BLKSEQ */
/* verilator lint_off SYNCASYNCNET */
module tb;
    parameter ISSUE_WIDTH = 1;
    parameter [31:0] FPU_FORMAT = "NONE";
    import edrv32_axi64_memory_pkg::*;
    bit clk;
    bit rst_n;
    initial clk = 0;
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
    bit apb_sel;
    bit apb_enable;
    bit [11:0] apb_addr;
    bit [31:0] apb_wdata;
    bit [2:0] irq_lines;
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
        .apb_paddr_i(apb_addr),
        .apb_psel_i(apb_sel),
        .apb_penable_i(apb_enable),
        .apb_pwrite_i(1'b1),
        .apb_pwdata_i(apb_wdata),
        .apb_pstrb_i(4'hf),
        .apb_pready_o(apb_ready),
        .apb_prdata_o(apb_data),
        .apb_pslverr_o(apb_error),
        .cache_irq_o(cache_irq),
        .irq_meip_i(irq_lines[2]),
        .irq_msip_i(irq_lines[0]),
        .irq_mtip_i(irq_lines[1]),
        .mtime_i('0),
        .debug_o(debug)
    );

    string mem_hex;
    bit [31:0] tohost_addr;
    longint unsigned cycles;
    longint unsigned retired;
    longint unsigned cycle_limit;
    longint unsigned last_retire;
    bit perf_enabled;
    bit perf_started;
    bit [31:0] perf_begin;
    bit [31:0] perf_end;
    longint unsigned perf_start;
    longint unsigned perf_retired;
    longint unsigned perf_wait;
    longint unsigned perf_conflict;
    longint unsigned perf_int;
    longint unsigned perf_pair;
    integer trace_fd;
    string trace_path;
    bit [31:0] t_pc;
    bit [31:0] t_instr;
    bit [4:0] t_rd;
    bit [31:0] t_addr;
    bit [63:0] t_data;
    bit t_store;
    // Trace records wait behind an older DIV until its late RF write arrives.
    string pending_text [$];
    bit pending_div [$];
    initial begin
        if (!$value$plusargs("MEM_HEX=%s", mem_hex)) $fatal(1, "FAIL missing MEM_HEX");
        if (!$value$plusargs("TOHOST_ADDR=%h", tohost_addr) && !$test$plusargs("PERF_ONLY"))
            $fatal(1, "FAIL missing TOHOST_ADDR");
        if (!$value$plusargs("MAX_CYCLES=%d", cycle_limit)) cycle_limit = 1000000;
        trace_fd = 0;
        if ($value$plusargs("TRACE=%s", trace_path)) trace_fd = $fopen(trace_path, "w");
        perf_enabled = $value$plusargs("PERF_BEGIN=%h", perf_begin);
        if (perf_enabled && !$value$plusargs("PERF_END=%h", perf_end))
            $fatal(1, "FAIL missing PERF_END");
        // cpu-v2-testplan 2: variable memory latency; off for performance runs.
        delay_max = 0;
        random_stalls = $value$plusargs("STALL_MAX=%d", delay_max);
        $readmemh(mem_hex, memory);
        repeat (5) @(negedge clk);
        rst_n = 1;
    end

    // Test window (device space): word stores to 0x40008000 become cache APB writes and
    // STATUS, IRQ_STAT and ERR_ADDR can be read back there. Stores to 0x40009000 and
    // 0x40009004 select the line whose bus write or read fails. A store to 0x4000a000
    // clears the interrupt lines, then raises {meip, mtip, msip} = data[2:0] after
    // data[31:8] cycles. A store to 0x4000b000 writes data[2:0] to the cache command
    // register after data[31:8] cycles, like another bus master would. A store to
    // 0x4000c000 sets the extra cycles before every write response.
    bit [31:0] apb_mirror [3];
    bit [31:0] mirror_now [3];
    bit [31:0] dev_data;
    bit [2:0] irq_next;
    bit [23:0] irq_delay;
    bit [2:0] maint_next;
    bit [23:0] maint_delay;
    always_comb begin
        mirror_now[0] = {31'b0, dut.u_cache_ctrl.busy_w};
        mirror_now[1] = {30'b0, dut.u_cache_ctrl.irq_stat_r, 1'b0};
        mirror_now[2] = dut.u_cache_ctrl.err_addr_r;
        dev_data = u_dc.write_addr[2] ? dc.wdata[63:32] : dc.wdata[31:0];
    end
    function automatic bit [31:0] mirror_addr(int index);
        return 32'h40008000 + (index == 0 ? 32'h8 : index == 1 ? 32'h10 : 32'h14);
    endfunction
    always @(posedge clk) begin
        apb_enable <= apb_sel && !apb_enable;
        if (apb_enable)
            apb_sel <= 0;
        if (irq_delay != 0) begin
            irq_delay <= irq_delay - 1;
            if (irq_delay == 1)
                irq_lines <= irq_next;
        end
        if (maint_delay != 0) begin
            maint_delay <= maint_delay - 1;
            if (maint_delay == 1) begin
                apb_sel <= 1;
                apb_addr <= 12'h28;
                apb_wdata <= {29'b0, maint_next};
            end
        end
        if (rst_n && dc.wvalid && dc.wready) begin
            if (u_dc.write_addr[31:12] == 20'h40008) begin
                apb_sel <= 1;
                apb_addr <= u_dc.write_addr[11:0];
                apb_wdata <= dev_data;
            end
            if (u_dc.write_addr == 32'h40009000) error_write_addr = dev_data;
            if (u_dc.write_addr == 32'h40009004) error_read_addr = dev_data;
            if (u_dc.write_addr == 32'h4000c000) write_wait = dev_data;
            if (u_dc.write_addr == 32'h4000a000) begin
                irq_lines <= '0;
                irq_next <= dev_data[2:0];
                irq_delay <= dev_data[31:8];
            end
            if (u_dc.write_addr == 32'h4000b000) begin
                maint_next <= dev_data[2:0];
                maint_delay <= dev_data[31:8];
            end
        end
        for (int k = 0; k < 3; k++)
            if (!rst_n || mirror_now[k] != apb_mirror[k]) begin
                apb_mirror[k] = rst_n ? mirror_now[k] : '0;
                for (int b = 0; b < 4; b++)
                    bus_store(mirror_addr(k) + 32'(b), apb_mirror[k][8*b +: 8]);
            end
    end

    // spec fpu 7.3: E waits for an FP hazard; W waits for an FP write-back conflict; D waits
    // for an integer register while an FP result for one is pending (it may also wait for
    // another producer); FLD and FSD send their low word from E.
    wire fp_wait;
    wire fp_conflict;
    wire fp_int;
    wire fp_pair;
    generate
        if (FPU_FORMAT == "NONE") begin : g_no_fp
            assign fp_wait = 1'b0;
            assign fp_conflict = 1'b0;
            assign fp_int = 1'b0;
            assign fp_pair = 1'b0;
        end else if (ISSUE_WIDTH == 1) begin : g_fp_single
            assign fp_wait = dut.g_single.u_backend.fp_wait_w &&
                dut.g_single.u_backend.de_v_w;
            assign fp_conflict = dut.g_single.u_backend.fp_conflict_w &&
                dut.g_single.u_backend.mw_v_w;
            bit late_fp;
            always @(posedge clk)
                if (dut.g_single.u_backend.late_start_w)
                    late_fp <= !dut.g_single.u_backend.de_div_r;
            assign fp_int = dut.g_single.u_backend.ib_valid_i &&
                !dut.g_single.u_backend.flush_any_w && dut.g_single.u_backend.d_hazard_w &&
                ((dut.g_single.u_backend.late_owned_w && late_fp) ||
                (dut.g_single.u_backend.de_v_w && dut.g_single.u_backend.de_own_r &&
                !dut.g_single.u_backend.de_div_r) ||
                (dut.g_single.u_backend.de_v_w && dut.g_single.u_backend.de_fps_r &&
                dut.g_single.u_backend.de_wen_r) ||
                (dut.g_single.u_backend.em_v_w && dut.g_single.u_backend.em_fps_r &&
                dut.g_single.u_backend.em_wen_r));
            assign fp_pair = dut.g_single.u_backend.e_move_w &&
                dut.g_single.u_backend.de_low_r;
        end else begin : g_fp_dual
            assign fp_wait = dut.g_dual.u_backend.fp_wait_w &&
                dut.g_dual.u_backend.de0_v_w;
            assign fp_conflict = dut.g_dual.u_backend.fp_conflict_w &&
                dut.g_dual.u_backend.mw0_v_w;
            bit late_fp;
            always @(posedge clk)
                if (dut.g_dual.u_backend.late_start_w)
                    late_fp <= !dut.g_dual.u_backend.de0_div_r;
            assign fp_int = dut.g_dual.u_backend.ib_valid_i[0] &&
                !dut.g_dual.u_backend.flush_any_w && dut.g_dual.u_backend.d_old_hazard_w &&
                ((dut.g_dual.u_backend.late_owned_w && late_fp) ||
                (dut.g_dual.u_backend.de0_v_w && dut.g_dual.u_backend.de0_own_r &&
                !dut.g_dual.u_backend.de0_div_r) ||
                (dut.g_dual.u_backend.de0_v_w && dut.g_dual.u_backend.de0_fps_r &&
                dut.g_dual.u_backend.de0_wen_r) ||
                (dut.g_dual.u_backend.em0_v_w && dut.g_dual.u_backend.em0_fps_r &&
                dut.g_dual.u_backend.em0_wen_r));
            assign fp_pair = dut.g_dual.u_backend.e_move_w &&
                dut.g_dual.u_backend.de0_low_r;
        end
    endgenerate

    // CV12: interrupts that are pending or taken while a dirty line is written back.
    longint unsigned wb_irq_held;
    longint unsigned wb_irq_taken;
    wire wb_irq_sample;
    wire wb_irq_take;
    generate
        if (ISSUE_WIDTH == 1) begin : g_wb_single
            assign wb_irq_sample = dut.g_single.u_backend.irq_r;
            assign wb_irq_take = dut.g_single.u_backend.w_irq_w;
        end else begin : g_wb_dual
            assign wb_irq_sample = dut.g_dual.u_backend.irq_r;
            assign wb_irq_take = dut.g_dual.u_backend.w_irq_w;
        end
    endgenerate
    always @(posedge clk)
        if (rst_n && !dut.u_dcache.wb_idle_w) begin
            if (wb_irq_sample) wb_irq_held++;
            if (wb_irq_take) wb_irq_taken++;
        end
    final
        $display("WB_IRQ held=%0d taken=%0d", wb_irq_held, wb_irq_taken);

    // spec 5.5: the registered store-queue full flag equals its definition every cycle.
    always @(posedge clk)
        if (rst_n && dut.u_dcache.sq_full_o != (dut.u_dcache.sq_count_r == 3'd4 ||
            dut.u_dcache.maint_active_r || dut.u_dcache.state_r == dut.u_dcache.S_MDRAIN))
            $fatal(1, "FAIL sq_full_o=%0d count=%0d maint=%0d state=%0d cycle=%0d",
                dut.u_dcache.sq_full_o, dut.u_dcache.sq_count_r, dut.u_dcache.maint_active_r,
                dut.u_dcache.state_r, cycles);

    // spec 5.5: the LRU records only lookups that served an access: an early load in its
    // first E cycle, a memory access in M (its E read, or the S_REPLAY read of the M
    // address taken in S_CHECK, spec 5.2 3; M may hold another word by then, and in W2 an
    // older word in pipe 1 may have cancelled the load as it left E), the W request in
    // S_CHECK, or a W2 store
    // through its tag copy. lru_src_ok holds the previous cycle's answer, when lru_upd_r
    // was set; lru_dbg the previous cycle's sources for the FAIL line.
    wire lru_m_mem;
    reg lru_src_ok;
    reg lru_replay;
    reg lru_fired;
    reg [35:0] lru_dbg;
    generate
        if (ISSUE_WIDTH == 1) begin : g_lru_single
            assign lru_m_mem = dut.g_single.u_backend.em_valid_r &&
                dut.g_single.u_backend.em_mem_r;
        end else begin : g_lru_dual
            assign lru_m_mem = dut.g_dual.u_backend.em0_valid_r &&
                dut.g_dual.u_backend.em0_mem_r;
        end
    endgenerate
    always @(posedge clk) begin
        lru_replay <= dut.u_dcache.state_r == dut.u_dcache.S_REPLAY;
        lru_fired <= dut.u_dcache.e_fire_i;
        lru_dbg <= {dut.u_dcache.state_r, dut.u_dcache.e_fresh_r, lru_m_mem, lru_fired,
            lru_replay, dut.u_dcache.lk_addr_r[13:5], dut.u_dcache.m_addr_i[13:5],
            dut.u_dcache.e_early_addr_i[13:5]};
        lru_src_ok <= dut.u_dcache.st_sel_w ||
            dut.u_dcache.state_r == dut.u_dcache.S_CHECK ||
            (dut.u_dcache.e_fresh_r &&
            dut.u_dcache.lk_addr_r[13:5] == dut.u_dcache.e_early_addr_i[13:5]) ||
            lru_replay || ((lru_m_mem || lru_fired) &&
            dut.u_dcache.lk_addr_r[13:5] == dut.u_dcache.m_addr_i[13:5]);
        if (rst_n && dut.u_dcache.lru_upd_r && !lru_src_ok) begin
            $display("LRU state=%0d fresh=%0d m_mem=%0d fired=%0d replay=%0d lk=%0d m=%0d",
                lru_dbg[35:31], lru_dbg[30], lru_dbg[29], lru_dbg[28], lru_dbg[27],
                lru_dbg[26:18], lru_dbg[17:9]);
            $fatal(1, "FAIL lru update idx=%0d without an access cycle=%0d early=%0d",
                dut.u_dcache.lru_upd_idx_r, cycles, lru_dbg[8:0]);
        end
    end

    // CV12: cache lookups on the edge that writes the same RAM address. ic_ar and ic_done
    // count I$ tag writes that start and end a refill, dc_data and dc_tag D$ writes.
    longint unsigned ic_ar;
    longint unsigned ic_done;
    longint unsigned dc_data;
    longint unsigned dc_tag;
    always @(posedge clk)
        if (rst_n) begin
            if (dut.u_icache.ram_rd_en_w && dut.u_icache.tag_we_w != 0 &&
                dut.u_icache.tag_wa_w == dut.u_icache.ram_rd_addr_w[13:5]) begin
                if (dut.u_icache.axi_arvalid_o) ic_ar++;
                if (dut.u_icache.state_r == dut.u_icache.S_DONE) ic_done++;
            end
            if (dut.u_dcache.rd_en_w && dut.u_dcache.data_we_w != 0 &&
                dut.u_dcache.data_wa_w == dut.u_dcache.rd_addr_w[13:3])
                dc_data++;
            if (dut.u_dcache.rd_en_w && dut.u_dcache.tag_we_w != 0 &&
                dut.u_dcache.tag_wa_w == dut.u_dcache.rd_addr_w[13:5])
                dc_tag++;
        end
    final
        $display("COLLIDE ic_ar=%0d ic_done=%0d dc_data=%0d dc_tag=%0d",
            ic_ar, ic_done, dc_data, dc_tag);

    // spec 5.2 (W2): the registered pipe-0 rs1 equals the head's rs1 whenever a head is
    // valid. EARLY counts early loads (go), and loads that met every other rule but went
    // normally because their select changed since the cycle before (miss).
    generate
        if (ISSUE_WIDTH == 2) begin : g_early
            longint unsigned early_go;
            longint unsigned early_miss;
            always @(posedge clk)
                if (rst_n) begin
                    if (dut.g_dual.u_backend.ib_valid_i[0] &&
                        dut.g_dual.u_backend.d0_rs1_r != dut.g_dual.u_backend.d0_rs1_w)
                        $fatal(1, "FAIL d0_rs1_r=%0d d0_rs1_w=%0d cycle=%0d",
                            dut.g_dual.u_backend.d0_rs1_r, dut.g_dual.u_backend.d0_rs1_w,
                            cycles);
                    if (dut.g_dual.u_backend.d_go_w)
                        early_go++;
                    if (dut.g_dual.u_backend.d0_fire_w && dut.g_dual.u_backend.d0_load_w &&
                        !dut.g_dual.u_backend.d0_double_w &&
                        dut.g_dual.u_backend.d0_rs1_w != 5'd0 &&
                        dut.g_dual.u_backend.d0_src1_w == 3'b000 &&
                        dut.g_dual.u_backend.d0_pick1_w[6:5] == 2'b00 &&
                        !dut.g_dual.u_backend.ib_err_i &&
                        dut.g_dual.u_backend.dc_d_port_ok_i &&
                        dut.g_dual.u_backend.d0_epick_r != dut.g_dual.u_backend.d0_pick1_w[4:0])
                        early_miss++;
                end
            final
                $display("EARLY go=%0d miss=%0d", early_go, early_miss);
        end
    endgenerate

    // spec fpu 5.5: when the low word of FLD or FSD leaves W, the high word enters it; until
    // the high word leaves, no interrupt is taken and no maintenance request is accepted.
    generate
        if (FPU_FORMAT == "FD") begin : g_pair
            longint unsigned pairs;
            longint unsigned irq_held;
            longint unsigned maint_held;
            wire low_leave;
            wire w_valid;
            wire w_low;
            wire w_irq;
            wire irq_sample;
            wire [31:0] w_instr;
            wire [31:0] w_addr;
            wire maint_req;
            wire maint_ready;
            bit high;
            bit [31:0] low_instr;
            bit [31:0] low_addr;
            assign maint_req = dut.u_dcache.maint_req_valid_i;
            assign maint_ready = dut.u_dcache.maint_req_ready_o;
            if (ISSUE_WIDTH == 1) begin : g_single
                assign low_leave = dut.g_single.u_backend.w_move_w &&
                    dut.g_single.u_backend.mw_low_r;
                assign w_valid = dut.g_single.u_backend.mw_v_w;
                assign w_low = dut.g_single.u_backend.mw_low_r;
                assign w_irq = dut.g_single.u_backend.w_irq_w;
                assign irq_sample = dut.g_single.u_backend.irq_r;
                assign w_instr = dut.g_single.u_backend.mw_instr_r;
                assign w_addr = dut.g_single.u_backend.mw_addr_r;
            end else begin : g_dual
                assign low_leave = dut.g_dual.u_backend.w0_move_w &&
                    dut.g_dual.u_backend.mw0_low_r;
                assign w_valid = dut.g_dual.u_backend.mw0_v_w;
                assign w_low = dut.g_dual.u_backend.mw0_low_r;
                assign w_irq = dut.g_dual.u_backend.w_irq_w;
                assign irq_sample = dut.g_dual.u_backend.irq_r;
                assign w_instr = dut.g_dual.u_backend.mw0_instr_r;
                assign w_addr = dut.g_dual.u_backend.mw0_addr_r;
            end
            always @(posedge clk) begin
                if (!rst_n) begin
                    high <= 0;
                end else begin
                    if (high && (!w_valid || w_low || w_instr != low_instr ||
                        w_addr != low_addr + 4))
                        $fatal(1, "FAIL pair: low %08x %08x, then W %08x %08x cycle=%0d",
                            low_instr, low_addr, w_instr, w_addr, cycles);
                    if (high && w_irq)
                        $fatal(1, "FAIL pair: interrupt between the words cycle=%0d", cycles);
                    if ((high || low_leave) && maint_req && maint_ready)
                        $fatal(1, "FAIL pair: maintenance between the words cycle=%0d", cycles);
                    if (high && irq_sample) irq_held++;
                    if ((high || low_leave) && maint_req) maint_held++;
                    if (low_leave) begin
                        pairs++;
                        low_instr <= w_instr;
                        low_addr <= w_addr;
                    end
                    // W holds the high word until it leaves or traps.
                    high <= low_leave || (high && dut.dc_hold_w);
                end
            end
            final
                $display("PAIRS count=%0d irq_held=%0d maint_held=%0d", pairs, irq_held,
                    maint_held);
        end
    endgenerate

    task automatic flush_pending();
        while (pending_text.size() != 0 && !pending_div[0]) begin
            if (trace_fd != 0) begin
                $fdisplay(trace_fd, "%s", pending_text[0]);
                $fflush(trace_fd);
            end
            void'(pending_text.pop_front());
            void'(pending_div.pop_front());
        end
    endtask

    always @(posedge clk) begin
        if (!rst_n) begin
            cycles <= 0;
            retired = 0;
            last_retire = 0;
            perf_started = 0;
        end else begin
            cycles <= cycles + 1;
            if (cycles >= cycle_limit)
                $fatal(1, "FAIL timeout cycles=%0d retired=%0d", cycles, retired);
            if (cycles - last_retire > 20000)
                $fatal(1, "FAIL no retirement for 20000 cycles at %0d", cycles);
            if (dut.trace_trap_w && $test$plusargs("TRAP_LOG"))
                $display("TRAP pc=%08x cause=%08x tval=%08x cycle=%0d",
                    dut.trace_trap_pc_w, dut.trace_cause_w, dut.trace_tval_w, cycles);
            // Trace fields are ordered by age, older instruction first.
            if (fp_wait) perf_wait++;
            if (fp_conflict) perf_conflict++;
            if (fp_int) perf_int++;
            if (fp_pair) perf_pair++;
            for (int j = 0; j < ISSUE_WIDTH; j++)
                if (dut.trace_valid_w[j]) begin
                    t_pc = dut.trace_pc_w[32*j +: 32];
                    t_instr = dut.trace_instr_w[32*j +: 32];
                    t_rd = dut.trace_rd_w[5*j +: 5];
                    t_addr = dut.trace_mem_addr_w[32*j +: 32];
                    t_data = dut.trace_mem_data_w[64*j +: 64];
                    t_store = dut.trace_mem_valid_w[j] && dut.trace_mem_store_w[j];
                    retired++;
                    last_retire = cycles;
                    if (dut.trace_rd_late_w[j]) begin
                        pending_text.push_back($sformatf("%0d %08x %08x %0d", cycles,
                            t_pc, t_instr, t_rd));
                        pending_div.push_back(1);
                    end else begin
                        // A load or store also records its address and data.
                        pending_text.push_back({$sformatf("%0d %08x %08x %0d %08x", cycles,
                            t_pc, t_instr, t_rd, dut.trace_rd_data_w[64*j +: 32]),
                            dut.trace_mem_valid_w[j] ?
                            $sformatf(" %08x %08x", t_addr, t_data) : ""});
                        pending_div.push_back(0);
                    end
                    flush_pending();
                    if (perf_enabled && !perf_started && t_pc == perf_begin) begin
                        perf_started = 1;
                        perf_start = cycles;
                        perf_retired = retired;
                        perf_wait = 0;
                        perf_conflict = 0;
                        perf_int = 0;
                        perf_pair = 0;
                    end
                    if (perf_enabled && perf_started && t_pc == perf_end) begin
                        $write("PERF width=%0d cycles=%0d instructions=%0d ", ISSUE_WIDTH,
                            cycles - perf_start, retired - perf_retired);
                        $display("fp_wait=%0d fp_conflict=%0d fp_int=%0d fp_pair=%0d",
                            perf_wait, perf_conflict, perf_int, perf_pair);
                        perf_enabled = 0;
                    end
                    if (t_store &&
                        t_addr == 32'h40007000)
                        $write("%c", t_data[7:0]);
                    if (!$test$plusargs("PERF_ONLY") && t_store && t_addr == tohost_addr &&
                        t_data != 0) begin
                        if (t_data != 1)
                            $fatal(1, "FAIL tohost=%08x pc=%08x cycle=%0d",
                                t_data, t_pc, cycles);
                        $display("PASS width=%0d cycles=%0d retired=%0d", ISSUE_WIDTH, cycles,
                            retired);
                        if (trace_fd != 0) $fclose(trace_fd);
                        $finish;
                    end
                end
            // FP results come back out of order; each register keeps program order.
            if (dut.trace_fp_valid_w && trace_fd != 0)
                $fdisplay(trace_fd, "F %0d %08x", dut.trace_fp_rd_w, dut.trace_fp_data_w);
            if (dut.trace_late_valid_w) begin
                if (pending_div.size() == 0 || !pending_div[0])
                    $fatal(1, "FAIL late write without pending DIV cycle=%0d", cycles);
                pending_text[0] = $sformatf("%s %08x", pending_text[0],
                    dut.trace_late_data_w);
                pending_div[0] = 0;
                flush_pending();
            end
        end
    end

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{debug, cache_irq, apb_ready, apb_data, apb_error,
        ic.arid, ic.arburst, ic.awid, ic.awburst, ic.wlast,
        dc.arid, dc.arburst, dc.awid, dc.awburst, dc.wlast};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
