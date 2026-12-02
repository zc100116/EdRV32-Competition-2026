// File: tb.sv
// Spec: cpu-v3-testplan CW02-CW16; cpu-v3-spec 3.3.
// Description: Real W3 core with AXI64 memory models. The commit record of spec 3.3 is
// collected here by ROB number from the core's internal signals and printed at commit;
// pass/fail comes from the committed tohost store. Optional PERF window and trace file.
// Clock domain: clk_sys.
/* verilator lint_off BLKSEQ */
/* verilator lint_off SYNCASYNCNET */
module tb;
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
    edrv32_cpu3_top dut (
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
    integer trace_fd;
    string trace_path;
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
        // Variable memory latency; off for performance runs.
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
    // register after data[31:8] cycles, like another bus master would.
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


    // ------------------------------------------------------------------
    // Commit record (spec 3.3), kept by ROB number.
    // ------------------------------------------------------------------
    bit [31:0] r_pc [64];
    bit [31:0] r_instr [64];
    bit r_wr [64];
    bit [4:0] r_rd [64];
    bit [7:0] r_pd [64];
    bit r_mem [64];
    bit r_store [64];
    bit [31:0] r_addr [64];
    bit [31:0] r_data [64];
    bit [31:0] prf [256];
    bit [5:0] sq_rob [16];
    bit [5:0] cptr;
    // Rename: PC and raw encoding of the accepted instructions.
    wire [31:0] rn_a_instr = dut.u_rename.s_instr_i[31:0];
    wire rn_a_long = dut.u_rename.s_class_i[0];
    wire [31:0] rn_a_pc = {dut.u_rename.a_pc_i, 1'b0};
    // Slots B and C may follow a taken branch, so their PC comes from the FTQ group of their
    // last halfword, like the core's own PC (edrv32_cpu3_exec).
    bit [31:4] ftq_pc [32];
    always @(posedge clk) begin
        if (dut.u_fetch.f2_push_w)
            ftq_pc[dut.u_fetch.tail_r] <= dut.u_fetch.f2_pc_r[31:4];
    end
    function automatic bit [31:0] rn_pc(int j);
        bit [4:0] f = dut.u_rename.s_ftq_i[j*5 +: 5];
        return {ftq_pc[f], dut.u_rename.s_pos_i[j*3 +: 3], 1'b0} -
            (dut.u_rename.s_class_i[j*4] ? 32'd2 : 32'd0);
    endfunction
    function automatic bit [31:0] rn_instr(int j);
        bit [31:0] w = dut.u_rename.s_instr_i[j*32 +: 32];
        return dut.u_rename.s_class_i[j*4] ? w : {16'b0, w[15:0]};
    endfunction
    always @(posedge clk) begin
        for (int j = 0; j < 3; j++)
            if (dut.u_rename.go_w[j]) begin
                r_pc[dut.u_rename.rob_w[j*7 +: 6]] <= j == 0 ? rn_a_pc : rn_pc(j);
                r_instr[dut.u_rename.rob_w[j*7 +: 6]] <= rn_instr(j);
            end
    end
    // DP: destination and store queue entry.
    wire dp_put = dut.iq_dp_fire_w && !dut.ex_redir_w && !dut.rob_walk_w;
    always @(posedge clk) begin
        for (int j = 0; j < 3; j++)
            if (dp_put && dut.dp_valid_w[j]) begin
                r_wr[dut.dp_rob_w[j*7 +: 6]] <= dut.dp_wr_w[j];
                r_rd[dut.dp_rob_w[j*7 +: 6]] <= dut.dp_rd_w[j*5 +: 5];
                r_pd[dut.dp_rob_w[j*7 +: 6]] <= dut.dp_pd_w[j*8 +: 8];
                r_mem[dut.dp_rob_w[j*7 +: 6]] <= 0;
                r_store[dut.dp_rob_w[j*7 +: 6]] <= dut.dp_store_w[j];
                if (dut.dp_store_w[j])
                    sq_rob[dut.dp_sq_w[j*5 +: 4]] <= dut.dp_rob_w[j*7 +: 6];
            end
        // Results: a copy of every register file write. ALU group k writes {k, 0, idx}.
        for (int j = 0; j < 3; j++)
            if (dut.u_prf.wr_en_i[j])
                prf[{2'(j), 1'b0, dut.u_prf.wr_reg_i[j*5 +: 5]}] <=
                    dut.u_prf.wr_data_i[j*32 +: 32];
        if (dut.u_prf.wrl_en_i) prf[{2'b11, dut.u_prf.wrl_reg_i}] <= dut.u_prf.wrl_data_i;
        // Memory: load address in confirm, store address in AG and data from the queue.
        if (dut.u_lsu.cf_ok_w) begin
            r_mem[dut.u_lsu.cf_rob_r[5:0]] <= 1;
            r_addr[dut.u_lsu.cf_rob_r[5:0]] <= dut.u_lsu.cf_addr_r;
        end
        if (dut.u_lsu.ag_st_w) begin
            r_mem[dut.u_lsu.ag_rob_r[5:0]] <= 1;
            r_addr[dut.u_lsu.ag_rob_r[5:0]] <= dut.u_lsu.ag_addr_w;
        end
        if (dut.u_lsu.sd_go_w)
            r_data[sq_rob[dut.u_lsu.sd_ptr_r[3:0]]] <= dut.u_lsu.sd_data_w;
    end

    task automatic emit(bit [31:0] pc, bit [31:0] instr, bit [4:0] rd, bit [31:0] value,
        bit mem, bit store, bit [31:0] addr, bit [31:0] data);
        retired++;
        last_retire = cycles;
        if (trace_fd != 0) begin
            if (mem)
                $fdisplay(trace_fd, "%0d %08x %08x %0d %08x %08x %08x", cycles, pc, instr, rd,
                    value, addr, store ? data : 32'b0);
            else
                $fdisplay(trace_fd, "%0d %08x %08x %0d %08x", cycles, pc, instr, rd, value);
        end
        if (perf_enabled && !perf_started && pc == perf_begin) begin
            perf_started = 1;
            perf_start = cycles;
            perf_retired = retired;
        end
        if (perf_enabled && perf_started && pc == perf_end) begin
            $display("PERF cycles=%0d instructions=%0d", cycles - perf_start,
                retired - perf_retired);
            perf_enabled = 0;
        end
        if (store && addr == 32'h40007000)
            $write("%c", data[7:0]);
        if (!$test$plusargs("PERF_ONLY") && store && addr == tohost_addr && data != 0) begin
            if (data != 1)
                $fatal(1, "FAIL tohost=%08x pc=%08x cycle=%0d", data, pc, cycles);
            $display("PASS cycles=%0d retired=%0d", cycles, retired);
            if (trace_fd != 0) $fclose(trace_fd);
            $finish;
        end
    endtask

    // State summary printed before a timeout or hang failure.
    task automatic dump_state();
        $display("DUMP rob head=%0d tail=%0d walk=%0d rec=%0d rec_rob=%0d kind=%0d head_pc=%08x",
            dut.u_rob.head_r, dut.u_rob.tail_r, dut.u_rob.walk_r, dut.u_rob.rec_r,
            dut.u_rob.rec_rob_r, dut.u_rob.rec_kind_r, r_pc[dut.u_rob.head_r[5:0]]);
        $display("DUMP rename s_valid=%0d space=%0d go=%0d ser_valid=%0d csr_state=%0d",
            dut.u_rename.s_valid_i, dut.u_rename.space_w, dut.u_rename.go_w,
            dut.u_rename.ser_valid_o, dut.u_csr.state_r);
        $display("DUMP lsu lt_valid=%04x lt_ready=%04x sq_alloc=%04x addr_ok=%04x data_ok=%04x",
            dut.u_lsu.lt_valid_w, dut.u_lsu.lt_ready_w, dut.u_lsu.sq_alloc_w,
            dut.u_lsu.sq_addr_ok_w, dut.u_lsu.sq_data_ok_w);
        $display("DUMP lsu sd=%0d dn=%0d dr=%0d load_hold=%0d mem_hold=%0d",
            dut.u_lsu.sd_ptr_r, dut.u_lsu.dn_ptr_r, dut.u_lsu.dr_ptr_r,
            dut.u_lsu.load_hold_o, dut.u_lsu.mem_hold_o);
        $display("DUMP dcache state=%0d mr_valid=%0d wb=%0d dev=%0d",
            dut.u_dcache.state_r, dut.u_dcache.mr_valid_r, dut.u_dcache.wb_state_r,
            dut.u_dcache.dev_state_r);
        $display("DUMP drain head=%0d commit=%0d wait=%0d reason=%0d d123=%0d%0d%0d d0_go=%0d",
            dut.u_lsu.sq_head_o, dut.u_lsu.sq_commit_i, dut.u_lsu.dr_wait_r,
            dut.u_lsu.dr_reason_r, dut.u_lsu.d1_valid_r, dut.u_lsu.d2_valid_r,
            dut.u_lsu.d3_valid_r, dut.u_lsu.d0_go_w);
        $display("DUMP drain block=%0d alloc_ok=%0d wb_free=%0d flush_all=%0d foreign=%0d",
            dut.u_lsu.drain_block_i, dut.u_lsu.alloc_ok_i, dut.u_lsu.wb_free_i,
            dut.u_lsu.flush_all_w, dut.u_lsu.tw_foreign_i);
        $display("DUMP dev req=%0d ok=%0d idx=%0d st_ev=%0d",
            dut.u_lsu.dev_req_o, dut.u_lsu.dev_ok_r, dut.u_lsu.dev_idx_r, dut.u_lsu.st_ev_r);
        // Wait reasons of load table entries 15 down to 0.
        $display("DUMP lt %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d %0d",
            dut.u_lsu.g_lt[15].reason_r, dut.u_lsu.g_lt[14].reason_r,
            dut.u_lsu.g_lt[13].reason_r, dut.u_lsu.g_lt[12].reason_r,
            dut.u_lsu.g_lt[11].reason_r, dut.u_lsu.g_lt[10].reason_r,
            dut.u_lsu.g_lt[9].reason_r, dut.u_lsu.g_lt[8].reason_r,
            dut.u_lsu.g_lt[7].reason_r, dut.u_lsu.g_lt[6].reason_r,
            dut.u_lsu.g_lt[5].reason_r, dut.u_lsu.g_lt[4].reason_r,
            dut.u_lsu.g_lt[3].reason_r, dut.u_lsu.g_lt[2].reason_r,
            dut.u_lsu.g_lt[1].reason_r, dut.u_lsu.g_lt[0].reason_r);
        for (int q = 0; q < 8; q++)
            if (mq_valid[q])
                $display("DUMP mq %0d rob=%0d store=%0d issued=%0d req=%0d block=%0d %s", q,
                    mq_rob[q], mq_store[q], mq_issued[q], mq_req[q], mq_block[q],
                    $sformatf("wait=%0d ps=%0d mark=%0d", mq_wait[q], mq_ps[q], mq_mark[q]));
        for (int q = 0; q < 18; q++)
            if (iq_valid[q])
                $display("DUMP iq %0d rob=%0d unit=%0d issued=%0d req=%0d wait=%b ps=%0d,%0d",
                    q, iq_rob[q], iq_unit[q], iq_issued[q], iq_req[q], iq_wait[q],
                    iq_ps1[q], iq_ps2[q]);
        $display("DUMP rob done=%0d entry=%08x", dut.u_rob.done0_w, dut.u_rob.e0_w);
        foreach (ev_ring[e]) $display("EV %s", ev_ring[e]);
        $display("DUMP iq load_hold=%0d mem_hold=%0d fail=%0d int_cnt=%0d mem_cnt=%0d",
            dut.u_lsu.load_hold_o, dut.u_lsu.mem_hold_o, dut.u_lsu.fail_o, dut.iq_int_cnt_w,
            dut.u_iq.mem_cnt_o);
    endtask

    // +DRAIN_LOG: one line per drain D2 cycle, load allocation and miss register change.
    always @(posedge clk) begin
        if (rst_n && $test$plusargs("DRAIN_LOG")) begin
            if (dut.u_lsu.d2_valid_r)
                $display("DRAIN %0d d2 ptr=%0d addr=%08x hit=%0d dev=%0d stale=%0d fl=%0d al=%0d",
                    cycles, dut.u_lsu.d2_ptr_r, dut.u_lsu.d2_addr_r, dut.u_lsu.d2_hit_r,
                    dut.u_lsu.d2_dev_r, dut.u_lsu.d2_stale_r, dut.u_lsu.flush_all_w,
                    dut.u_lsu.dr_alloc_w);
            if (dut.u_lsu.ld_alloc_w)
                $display("DRAIN %0d ld_alloc line=%08x", cycles,
                    {dut.u_lsu.alloc_line_o, 5'b0});
            if (dut.u_lsu.cf_valid_r && !dut.u_lsu.cf_store_r)
                $display("DRAIN %0d cf load addr=%08x kind=%0d m2_reason=%0d",
                    cycles, dut.u_lsu.cf_addr_r, dut.u_lsu.cf_kind_r,
                    dut.u_lsu.cf_m2_reason_r);
        end
    end

    // Event counts for the statistics line (spec 4.3 bits).
    longint unsigned n_mispredict;
    longint unsigned n_control;
    longint unsigned n_fail;
    longint unsigned n_icmiss;
    longint unsigned n_dcmiss;
    bit [5:0] k;
    always @(posedge clk) begin
        if (!rst_n) begin
            cycles <= 0;
            retired = 0;
            last_retire = 0;
            perf_started = 0;
            cptr = 0;
        end else begin
            cycles <= cycles + 1;
            if (cycles >= cycle_limit || cycles - last_retire > 20000)
                dump_state();
            if (cycles >= cycle_limit)
                $fatal(1, "FAIL timeout cycles=%0d retired=%0d", cycles, retired);
            if (cycles - last_retire > 20000)
                $fatal(1, "FAIL no retirement for 20000 cycles at %0d", cycles);
            n_mispredict += 64'(debug[16]);
            n_control += 64'(debug[17]);
            n_fail += 64'(debug[18]);
            n_icmiss += 64'(debug[19]);
            n_dcmiss += 64'(debug[20]);
            if (dut.u_csr.trap_w && $test$plusargs("TRAP_LOG"))
                $display("TRAP pc=%08x cause=%08x cycle=%0d", {dut.u_csr.trap_pc_w, 1'b0},
                    dut.u_csr.trap_cause_w, cycles);
            // Instructions that never enter the ROB retire when serial control drops them.
            if (dut.u_csr.ser_drop_o)
                emit(rn_a_pc, rn_a_long ? rn_a_instr : {16'b0, rn_a_instr[15:0]}, 0, 0, 0, 0,
                    0, 0);
            for (int j = 0; j < 3; j++)
                if (dut.rob_cm_cnt_w > 2'(j)) begin
                    k = cptr + 6'(j);
                    emit(r_pc[k], r_instr[k], r_wr[k] ? r_rd[k] : 5'd0,
                        r_wr[k] && r_rd[k] != 0 ? prf[r_pd[k]] : 32'b0, r_mem[k], r_store[k],
                        r_addr[k], r_data[k]);
                end
            cptr = cptr + 6'(dut.rob_cm_cnt_w);
        end
    end

    // Cycle accounting inside the PERF window: one class per cycle from the commit slot,
    // and rename stall reasons counted separately (several can hold at once).
    longint unsigned a_cyc, a_c3, a_c2, a_c1, a_walk, a_rec, a_fe_redir, a_fe_icm, a_fe_other;
    longint unsigned a_rn_empty, a_alu0, a_alu1, a_alu2, a_ldm, a_ld, a_st;
    longint unsigned r_room, r_free, r_iq, r_ck, r_ser, r_fix, r_fe;
    longint unsigned q_int, q_int_room, q_mem, ld_alias, ld_part, ld_sdata, st_noaddr, st_nodata;
    bit redir_wait;
    // Where the memory operation at the ROB head is: issue queue (operands not ready, or
    // ready but not granted), RR, AG, M1, M2, CF, load table (picked, or by reason), none.
    longint unsigned hl_loc[16], hs_loc[16], port_new, port_rp;
    wire [6:0] hd_rob = dut.u_rob.head_r;
    wire [7:0] hq_req;
    wire [7:0] hq_noreq;
    wire [15:0] hl_fly;
    wire [15:0] hl_wait;
    wire [16*3-1:0] hl_reason;
    genvar gq;
    for (gq = 0; gq < 8; gq++) begin : g_hq
        wire here = dut.u_iq.g_mem[gq].valid_r && !dut.u_iq.g_mem[gq].issued_r &&
            dut.u_iq.g_mem[gq].rob_r == hd_rob;
        assign hq_req[gq] = here && dut.u_iq.g_mem[gq].req_r;
        assign hq_noreq[gq] = here && !dut.u_iq.g_mem[gq].req_r;
    end
    // Last memory-path events, printed with the hang dump: queue grant and free, each
    // pipeline stage (live or cancelled), confirm kind, confirm failure, redirect.
    string ev_ring[$];
    bit [7:0] mq_free;
    for (gq = 0; gq < 8; gq++) begin : g_mqf
        assign mq_free[gq] = dut.u_iq.g_mem[gq].valid_r && dut.u_iq.g_mem[gq].free_w;
    end
    task automatic ev(string text);
        ev_ring.push_back($sformatf("%0d %s", cycles, text));
        if (ev_ring.size() > 400) void'(ev_ring.pop_front());
    endtask
    always @(posedge clk) begin
        if (rst_n) begin
            for (int q = 0; q < 8; q++)
                if (mq_free[q]) ev($sformatf("free q%0d rob=%0d mark=%0d", q, mq_rob[q], mq_mark[q]));
            if (dut.iq_rrm_valid_w)
                ev($sformatf("rr rob=%0d mark=%0d", dut.iq_rrm_data_w[39:33], dut.u_iq.rrm_mark_o));
            if (dut.u_lsu.ag_valid_r)
                ev($sformatf("ag rob=%0d rp=%0d store=%0d live=%0d mark=%0d",
                    dut.u_lsu.ag_rob_r, dut.u_lsu.ag_rp_r, dut.u_lsu.ag_store_r,
                    dut.u_lsu.ag_live_w, dut.u_lsu.ag_mark_r));
            if (dut.u_lsu.m1_valid_r)
                ev($sformatf("m1 rob=%0d live=%0d", dut.u_lsu.m1_rob_r, dut.u_lsu.m1_live_w));
            if (dut.u_lsu.m2_valid_r)
                ev($sformatf("m2 rob=%0d live=%0d kind=%0d", dut.u_lsu.m2_rob_r,
                    dut.u_lsu.m2_live_w, dut.u_lsu.m2_kind_w));
            if (dut.u_lsu.cf_valid_r)
                ev($sformatf("cf rob=%0d store=%0d live=%0d kind=%0d rp=%0d idx=%0d",
                    dut.u_lsu.cf_rob_r, dut.u_lsu.cf_store_r, dut.u_lsu.cf_live_w,
                    dut.u_lsu.cf_kind_r, dut.u_lsu.cf_rp_r, dut.u_lsu.cf_idx_r));
            if (dut.u_lsu.fail_o) ev("fail");
            if (dut.ex_redir_w) ev($sformatf("redir rob=%0d", dut.ex_br_rob_w));
            if (dut.u_rob.walk_r) ev("walk");
        end
    end

    // Integer sources are flattened here for the timeout summary.
    wire [17:0] iq_valid, iq_issued;
    wire [6:0] iq_rob[18];
    wire [1:0] iq_unit[18], iq_wait[18];
    wire [2:0] iq_req[18];
    wire [7:0] iq_ps1[18], iq_ps2[18];
    for (gq = 0; gq < 18; gq++) begin : g_iq_dump
        assign iq_valid[gq] = dut.u_iq.g_int[gq].valid_r;
        assign iq_issued[gq] = dut.u_iq.g_int[gq].issued_r;
        assign iq_rob[gq] = dut.u_iq.g_int[gq].rob_r;
        assign iq_unit[gq] = dut.u_iq.g_int[gq].unit_r;
        assign iq_req[gq] = dut.u_iq.g_int[gq].req_r;
        assign iq_wait[gq] = {dut.u_iq.g_int[gq].u_src2.wait_r,
            dut.u_iq.g_int[gq].u_src1.wait_r};
        assign iq_ps1[gq] = dut.u_iq.g_int[gq].u_src1.ps_r;
        assign iq_ps2[gq] = dut.u_iq.g_int[gq].u_src2.ps_r;
    end

    // Memory queue entries for the hang dump.
    bit [7:0] mq_valid, mq_issued, mq_req, mq_block, mq_store, mq_wait;
    bit [6:0] mq_rob[8];
    bit [7:0] mq_ps[8];
    bit [2:0] mq_mark[8];
    for (gq = 0; gq < 8; gq++) begin : g_mq
        assign mq_valid[gq] = dut.u_iq.g_mem[gq].valid_r;
        assign mq_issued[gq] = dut.u_iq.g_mem[gq].issued_r;
        assign mq_req[gq] = dut.u_iq.g_mem[gq].req_r;
        assign mq_block[gq] = dut.u_iq.g_mem[gq].block_r;
        assign mq_store[gq] = dut.u_iq.g_mem[gq].store_r;
        assign mq_wait[gq] = dut.u_iq.g_mem[gq].u_src.wait_r;
        assign mq_rob[gq] = dut.u_iq.g_mem[gq].rob_r;
        assign mq_ps[gq] = dut.u_iq.g_mem[gq].u_src.ps_r;
        assign mq_mark[gq] = dut.u_iq.g_mem[gq].u_src.mark_o;
    end
    for (gq = 0; gq < 16; gq++) begin : g_hl
        wire here = dut.u_lsu.g_lt[gq].valid_r && dut.u_lsu.g_lt[gq].rob_r == hd_rob;
        assign hl_fly[gq] = here && dut.u_lsu.g_lt[gq].fly_r;
        assign hl_wait[gq] = here && !dut.u_lsu.g_lt[gq].fly_r;
        assign hl_reason[gq*3 +: 3] = dut.u_lsu.g_lt[gq].reason_r;
    end
    bit [3:0] hloc;
    function automatic bit [3:0] head_loc();
        if (|hq_noreq) return 0;
        if (|hq_req) return 1;
        if (dut.iq_rrm_valid_w && dut.iq_rrm_data_w[39:33] == hd_rob) return 2;
        if (dut.u_lsu.ag_valid_r && dut.u_lsu.ag_rob_r == hd_rob) return 3;
        if (dut.u_lsu.m1_valid_r && dut.u_lsu.m1_rob_r == hd_rob) return 4;
        if (dut.u_lsu.m2_valid_r && dut.u_lsu.m2_rob_r == hd_rob) return 5;
        if (dut.u_lsu.cf_valid_r && dut.u_lsu.cf_rob_r == hd_rob) return 6;
        if (|hl_fly) return 7;
        for (int j = 0; j < 16; j++)
            if (hl_wait[j]) return 4'd8 + {1'b0, hl_reason[j*3 +: 3]};
        return 15;
    endfunction
    wire rob_empty_acct = dut.u_rob.head_r == dut.u_rob.tail_r;
    always @(posedge clk) begin
        if (rst_n && dut.f_redir_valid_w)
            redir_wait <= 1;
        else if (rst_n && dut.u_rename.go_w[0])
            redir_wait <= 0;
        if (rst_n && perf_enabled && perf_started) begin
            hloc = head_loc();
            a_cyc++;
            if (dut.u_rob.cm2_w) a_c3++;
            else if (dut.u_rob.cm1_w) a_c2++;
            else if (dut.u_rob.cm0_w) a_c1++;
            else if (dut.u_rob.walk_r) a_walk++;
            else if (rob_empty_acct) begin
                if (dut.u_rename.s_valid_i[0]) a_rn_empty++;
                else if (redir_wait) a_fe_redir++;
                else if (dut.u_fetch.f2_miss_w) a_fe_icm++;
                else a_fe_other++;
            end else if (dut.u_rob.hit0_w) a_rec++;
            else case (dut.u_rob.e0_w[29:27])
                3'd0: a_alu0++;
                3'd1: a_alu1++;
                3'd2: a_alu2++;
                3'd3: if (dut.u_dcache.mr_valid_r != 0) a_ldm++;
                    else begin a_ld++; hl_loc[hloc]++; end
                default: begin
                    a_st++;
                    hs_loc[hloc]++;
                    if (!dut.u_lsu.sq_addr_ok_w[dut.u_lsu.dn_idx_w]) st_noaddr++;
                    else if (!dut.u_lsu.sq_data_ok_w[dut.u_lsu.dn_idx_w]) st_nodata++;
                end
            endcase
            // Which issue queue refused DP; int_room: the int queue had free entries.
            if (dut.u_rename.s_valid_i[0] && !dut.u_rename.dp_ready_i) begin
                if (!dut.u_iq.int_ok_w) q_int++;
                if (!dut.u_iq.int_ok_w && dut.iq_int_cnt_w < 5'd18) q_int_room++;
                if (!dut.u_iq.mem_ok_w) q_mem++;
            end
            // Loads in M2 that wait for an older store: other line, same word but wider,
            // or same bytes with the data not read yet.
            if (dut.u_lsu.m2_live_w && !dut.u_lsu.m2_store_r && dut.u_lsu.fwd_live_w &&
                !dut.u_lsu.fwd_ok_w) begin
                if (dut.u_lsu.st_addr_w[31:2] != dut.u_lsu.m2_addr_r[31:2]) ld_alias++;
                else if (!dut.u_lsu.fwd_same_w) ld_part++;
                else ld_sdata++;
            end
            if (dut.u_lsu.ag_valid_r) begin
                if (dut.u_lsu.ag_rp_r) port_rp++;
                else port_new++;
            end
            if (!dut.u_rename.s_valid_i[0]) r_fe++;
            else if (!dut.u_rename.go_w[0]) begin
                if (!dut.u_rename.room_r) r_room++;
                if (!dut.u_rename.free_ok_w[0]) r_free++;
                if (!dut.u_rename.dp_ready_i) r_iq++;
                if (dut.u_rename.ck_full_w) r_ck++;
                if (dut.u_rename.a_ser_w || dut.u_rename.block_r) r_ser++;
                if (dut.u_rename.fix_busy_w) r_fix++;
            end
        end
    end
    function automatic string loc_str(longint unsigned v[16]);
        return $sformatf("%s lt_now=%0d lt_mr0=%0d lt_mr1=%0d lt_res=%0d lt_st=%0d %s",
            $sformatf("iq_wait=%0d iq_req=%0d rr=%0d ag=%0d m1=%0d m2=%0d cf=%0d lt_picked=%0d",
            v[0], v[1], v[2], v[3], v[4], v[5], v[6], v[7]), v[8], v[9], v[10], v[11], v[12],
            $sformatf("lt_dev=%0d lt_devw=%0d none=%0d", v[13], v[14], v[15]));
    endfunction
    final if (a_cyc != 0) begin
        $display("ACCT cycles=%0d commit3=%0d commit2=%0d commit1=%0d walk=%0d rec=%0d %s",
            a_cyc, a_c3, a_c2, a_c1, a_walk, a_rec, $sformatf("fe_redirect=%0d fe_icmiss=%0d fe_other=%0d",
            a_fe_redir, a_fe_icm, a_fe_other));
        $display("ACCT empty_rename_stall=%0d head_alu0=%0d head_alu1=%0d head_alu2=%0d %s",
            a_rn_empty, a_alu0, a_alu1, a_alu2, $sformatf("head_load_miss=%0d head_load=%0d head_store=%0d",
            a_ldm, a_ld, a_st));
        $display("ACCT rename no_input=%0d room=%0d free=%0d iq=%0d ck=%0d serial=%0d fix=%0d",
            r_fe, r_room, r_free, r_iq, r_ck, r_ser, r_fix);
        $display("ACCT iq_int=%0d iq_int_with_room=%0d iq_mem=%0d %s", q_int, q_int_room, q_mem,
            $sformatf("st_head_noaddr=%0d st_head_nodata=%0d", st_noaddr, st_nodata));
        $display("ACCT load_wait_store alias=%0d partial=%0d data=%0d", ld_alias, ld_part,
            ld_sdata);
        $display("ACCT mem_port new=%0d replay=%0d", port_new, port_rp);
        $display("ACCT head_load_at %s", loc_str(hl_loc));
        $display("ACCT head_store_at %s", loc_str(hs_loc));
    end
    final
        $display("STATS cycles=%0d retired=%0d mispredict=%0d control=%0d load_fail=%0d %s",
            cycles, retired, n_mispredict, n_control, n_fail,
            $sformatf("icache_miss=%0d dcache_miss=%0d", n_icmiss, n_dcmiss));

    /* verilator lint_off UNUSEDSIGNAL */
    wire unused_w = ^{debug, cache_irq, apb_ready, apb_data, apb_error,
        ic.arid, ic.arburst, ic.awid, ic.awburst, ic.wlast,
        dc.arid, dc.arburst, dc.awid, dc.awburst, dc.wlast};
    /* verilator lint_on UNUSEDSIGNAL */
endmodule
