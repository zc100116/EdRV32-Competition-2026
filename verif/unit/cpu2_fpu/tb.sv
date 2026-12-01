// File: tb.sv
// Spec: cpu-v2-spec 5.6; fpu-spec 2, 5; fpu-testplan FV02-FV08, FV10-FV12.
// Description: Runs reference vectors through the FPU from a small D/E/M/W pipeline.
// Each batch loads its operands with FLW, issues the operations back to back, stores the
// results with FSW and then reads the accumulated flags. FD uses FLD and FSD, which pass
// the pipeline as two words and also check the NaN boxing. +STRESS adds random stalls and
// flushes that replay from W. +LATENCY prints dependent issue intervals.
// Clock domain: simulation clk_sys.
module tb;
    import edrv32_fpu_vectors_pkg::*;
    parameter [31:0] FPU_FORMAT = "F";
    localparam HAS_D = FPU_FORMAT == "FD";
    localparam QUEUE = 4096;
    typedef enum logic [2:0] {LOAD, OP_FP, OP_INT, OP_CVT, STORE, FLAGS} kind_t;
    typedef struct packed {
        logic [31:0] instr;
        logic [31:0] int_src;
        logic [63:0] data;
        logic [4:0] flags;
        kind_t kind;
    } entry_t;

    reg clk;
    /* verilator lint_off SYNCASYNCNET */
    reg rst_n;
    /* verilator lint_on SYNCASYNCNET */
    initial begin
        clk = 0;
        forever #5 clk = ~clk;
    end

    entry_t program_r [0:QUEUE-1];
    integer total;
    integer d_idx;
    integer e_idx;
    integer m_idx;
    integer w_idx;
    reg e_v;
    reg m_v;
    reg w_v;
    // Low word of a two-word access: still to be sent in E, or held in M or W.
    reg e_low;
    reg m_low;
    reg w_low;
    reg [31:0] w_data;
    reg go_d;
    reg go_e;
    reg go_w;
    reg irq;
    reg take_cvt;
    reg late_busy;
    reg [2:0] frm;

    wire e_wait;
    wire e_illegal;
    wire [31:0] e_store;
    wire [31:0] m_data;
    wire w_conflict;
    wire cvt_valid;
    wire [31:0] cvt_data;
    wire [4:0] flags;
    wire dirty;
    wire fp_valid;
    wire [4:0] fp_rd;
    wire [63:0] fp_data;

    wire flush;
    wire w_commit;
    wire w_low_leave;
    wire m_fire;
    wire e_move;
    wire e_fire;
    wire d_fire;
    wire cvt_take;
    /* verilator lint_off UNUSEDSIGNAL */
    entry_t d_entry;
    entry_t e_entry;
    entry_t m_entry;
    entry_t w_entry;
    /* verilator lint_on UNUSEDSIGNAL */
    assign d_entry = program_r[d_idx % QUEUE];
    assign e_entry = program_r[e_idx % QUEUE];
    assign m_entry = program_r[m_idx % QUEUE];
    assign w_entry = program_r[w_idx % QUEUE];
    function automatic logic two_words(input kind_t kind);
        two_words = HAS_D && (kind == LOAD || kind == STORE);
    endfunction
    // No flush after the low word left W; the low word waits for the high word in M.
    assign flush = w_v && irq && !(two_words(w_entry.kind) && !w_low);
    assign w_commit = w_v && !w_low && go_w && !w_conflict && !flush;
    assign w_low_leave = w_v && w_low && m_v && go_w && !w_conflict && !flush;
    assign m_fire = m_v && (!w_v || w_commit || w_low_leave) && !flush;
    assign e_move = e_v && !e_wait && go_e && (!m_v || m_fire) && !flush;
    assign e_fire = e_move && !e_low;
    assign d_fire = d_idx < total && go_d && (!e_v || e_fire) && !flush;
    assign cvt_take = cvt_valid && take_cvt;

    edrv32_cpu2_fpu #(
        .FPU_FORMAT(FPU_FORMAT)
    ) u_dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .d_instr_i(d_entry.instr),
        .d_fire_i(d_fire),
        .e_valid_i(e_v && !flush),
        .e_instr_i(e_entry.instr),
        .e_fire_i(e_move),
        .m_valid_i(m_v && !flush),
        .m_fire_i(m_fire),
        .w_valid_i(w_v && !flush),
        .w_commit_i(w_commit),
        .e_high_i(two_words(e_entry.kind) && !e_low),
        .w_low_i(w_low_leave && w_entry.kind == LOAD),
        .e_int_i(e_entry.int_src),
        .frm_i(frm),
        .fs_off_i(1'b0),
        .e_wait_o(e_wait),
        .e_illegal_o(e_illegal),
        .e_store_o(e_store),
        .m_data_o(m_data),
        .w_data_i(w_data),
        .w_conflict_o(w_conflict),
        .late_busy_i(late_busy),
        .cvt_valid_o(cvt_valid),
        .cvt_data_o(cvt_data),
        .cvt_take_i(cvt_take),
        .flags_o(flags),
        .dirty_o(dirty),
        .trace_fp_valid_o(fp_valid),
        .trace_fp_rd_o(fp_rd),
        .trace_fp_data_o(fp_data)
    );

    // Expected write-back values of committed instructions, per register. The hazard
    // rules allow only one outstanding write for each register.
    reg pending_v [0:31];
    reg [63:0] pending_data [0:31];
    reg cvt_v;
    reg [31:0] cvt_expected;
    reg [4:0] expected_flags;
    reg [4:0] actual_flags;
    reg stress;
    integer checked;
    integer commits;
    integer flushes;
    integer conflicts;
    integer waits;
    integer idle;
    integer cycle;
    integer e_cycle [0:15];

    task automatic fail(input string what, input logic [31:0] instr,
                        input logic [63:0] expected, input logic [63:0] actual);
        $display("FAIL %s time=%0t instr=%08h expected=%016h actual=%016h", what, $time,
                 instr, expected, actual);
        $fatal(1);
    endtask

    always @(posedge clk) begin
        cycle <= cycle + 1;
        go_d <= !stress || $urandom_range(7) != 0;
        go_e <= !stress || $urandom_range(7) != 0;
        go_w <= !stress || $urandom_range(3) != 0;
        irq <= stress && $urandom_range(31) == 0;
        take_cvt <= !stress || $urandom_range(1) != 0;
        if (rst_n) begin
            // Stages.
            if (flush) begin
                e_v <= 1'b0;
                m_v <= 1'b0;
                w_v <= 1'b0;
                d_idx <= w_idx;
                flushes <= flushes + 1;
            end else begin
                if (d_fire) begin
                    e_idx <= d_idx;
                    d_idx <= d_idx + 1;
                    e_low <= two_words(d_entry.kind);
                end else if (e_move) begin
                    e_low <= 1'b0;
                end
                if (d_fire || e_fire) e_v <= d_fire;
                if (e_move) begin
                    m_idx <= e_idx;
                    m_low <= e_low;
                    // The first word gives the issue cycle.
                    if (e_low || !two_words(e_entry.kind)) e_cycle[e_idx % 16] <= cycle;
                end
                if (e_move || m_fire) m_v <= e_move;
                if (m_fire) begin
                    w_idx <= m_idx;
                    w_low <= m_low;
                    w_data <= m_entry.kind != LOAD ? m_data :
                        two_words(m_entry.kind) && !m_low ? m_entry.data[63:32] :
                        m_entry.data[31:0];
                end
                if (m_fire || w_commit || w_low_leave) w_v <= m_fire;
            end
            if (w_v && w_conflict) conflicts <= conflicts + 1;
            if (e_v && e_wait) waits <= waits + 1;

            // FCVT.W owns the late integer write from E until its result is taken.
            if (e_fire && e_entry.kind == OP_CVT) late_busy <= 1'b1;
            else if (flush && !cvt_v) late_busy <= 1'b0;
            else if (cvt_take) late_busy <= 1'b0;

            // E: FSW data and legality.
            if (e_move) begin
                if (e_illegal) fail("illegal", e_entry.instr, 0, 1);
                if (e_entry.kind == STORE && e_store !== (two_words(e_entry.kind) && !e_low ?
                    e_entry.data[63:32] : e_entry.data[31:0]))
                    fail("store", e_entry.instr, e_entry.data, {32'b0, e_store});
            end

            // Several results can be checked in one cycle.
            checked <= checked + 32'(fp_valid) + 32'(cvt_take) +
                32'(w_commit && w_entry.kind == OP_INT);

            // Results come back in any order; flags accumulate.
            if (fp_valid) begin
                if (!pending_v[fp_rd]) fail("unexpected write", 0, 0, {59'b0, fp_rd});
                if (pending_data[fp_rd] !== fp_data)
                    fail("write", {27'b0, fp_rd}, pending_data[fp_rd], fp_data);
                pending_v[fp_rd] <= 1'b0;
            end
            if (cvt_take) begin
                if (!cvt_v || cvt_data !== cvt_expected)
                    fail("integer conversion", 0, {32'b0, cvt_expected}, {32'b0, cvt_data});
                cvt_v <= 1'b0;
            end

            // Commit in program order.
            if (w_commit) begin
                commits <= commits + 1;
                idle <= 0;
                case (w_entry.kind)
                    LOAD, OP_FP: begin
                        if (pending_v[w_entry.instr[11:7]])
                            fail("two pending writes", w_entry.instr, 0, 1);
                        pending_v[w_entry.instr[11:7]] <= 1'b1;
                        pending_data[w_entry.instr[11:7]] <= w_entry.data;
                        if (!dirty) fail("dirty", w_entry.instr, 1, 0);
                    end
                    OP_INT: begin
                        if (w_data !== w_entry.data[31:0])
                            fail("integer result", w_entry.instr, w_entry.data,
                                {32'b0, w_data});
                    end
                    OP_CVT: begin
                        if (cvt_v) fail("two conversions", w_entry.instr, 0, 1);
                        cvt_v <= 1'b1;
                        cvt_expected <= w_entry.data[31:0];
                    end
                    default: begin end
                endcase
            end else begin
                idle <= idle + 1;
                if (idle > 2000 && w_idx != total - 1)
                    fail("no progress", e_entry.instr, 0, 0);
            end
            if (w_commit && w_entry.kind == FLAGS) begin
                if (expected_flags !== actual_flags)
                    fail("flags", w_entry.instr, {59'b0, expected_flags},
                         {59'b0, actual_flags});
                if (|flags) fail("late flags", w_entry.instr, 0, {59'b0, flags});
                expected_flags <= 5'b0;
                actual_flags <= 5'b0;
            end else begin
                expected_flags <= expected_flags | (w_commit ? w_entry.flags : 5'b0);
                actual_flags <= actual_flags | flags;
            end
        end
    end

    task automatic add(input kind_t kind, input logic [31:0] instr,
                       input logic [31:0] int_src, input logic [63:0] data,
                       input logic [4:0] op_flags);
        // Leave room so that a flush can replay from W.
        while (total - w_idx > QUEUE - 64) @(negedge clk);
        program_r[total % QUEUE] = '{instr, int_src, data, op_flags, kind};
        total = total + 1;
    endtask

    // FLD and FSD in FD.
    function automatic logic [31:0] flw(input logic [4:0] rd);
        flw = {12'b0, 5'd1, 2'b01, HAS_D, rd, 7'h07};
    endfunction
    function automatic logic [31:0] fsw(input logic [4:0] rs2);
        fsw = {7'b0, rs2, 5'd1, 2'b01, HAS_D, 5'b0, 7'h27};
    endfunction
    localparam [31:0] CSRRW_FFLAGS = 32'h00101073;

    /* verilator lint_off UNUSEDSIGNAL */
    function automatic bit uses_rm(input logic [31:0] instr);
        uses_rm = instr[6:4] == 3'b100 || (instr[6:2] == 5'b10100 && !instr[29]);
    endfunction
    /* verilator lint_on UNUSEDSIGNAL */

    integer fd;
    string path;
    fpu_vector_t v [0:3];
    bit available;

    task automatic batch(input integer count);
        logic [4:0] base;
        logic [4:0] rd;
        logic [31:0] instr;
        logic [63:0] final_data [0:31];
        bit final_v [0:31];
        for (int j = 0; j < 32; j++) final_v[j] = 0;
        // Registers 0-11 hold the sources and 12-15 the results, which may collide.
        for (int j = 0; j < count; j++) begin
            base = 5'(3 * j);
            add(LOAD, flw(base), 0, v[j].src1, 0);
            add(LOAD, flw(base + 5'd1), 0, v[j].src2, 0);
            add(LOAD, flw(base + 5'd2), 0, v[j].src3, 0);
        end
        for (int j = 0; j < count; j++) begin
            base = 5'(3 * j);
            rd = 5'(12 + $urandom_range(3));
            instr = v[j].instr;
            instr[11:7] = rd;
            instr[19:15] = base;
            if (instr[6:4] == 3'b100) instr[31:27] = base + 5'd2;
            if (instr[6:4] == 3'b100 || !instr[30]) instr[24:20] = base + 5'd1;
            // Dynamic rounding when the vector agrees with frm.
            if (uses_rm(instr) && v[j].rm == frm && $urandom_range(1) != 0)
                instr[14:12] = 3'b111;
            if (!v[j].int_dest) begin
                final_v[rd] = 1;
                final_data[rd] = v[j].result;
            end
            add(!v[j].int_dest ? OP_FP : instr[31:27] == 5'b11000 ? OP_CVT : OP_INT,
                instr, v[j].int_src, v[j].result, v[j].flags);
        end
        for (int j = 12; j < 16; j++)
            if (final_v[j]) add(STORE, fsw(5'(j)), 0, final_data[j], 0);
        if ($urandom_range(3) != 0 || count == 1)
            add(FLAGS, CSRRW_FFLAGS, 0, 0, 0);
    endtask

    // Interval between a producer and a dependent FSW entering E; every operand is 1.0.
    task automatic latency(input string name, input logic [31:0] producer,
                           input logic [63:0] result);
        integer first;
        first = total;
        add(producer[6:2] == 5'b00001 ? LOAD : OP_FP, producer, 32'd1, result, 0);
        add(STORE, fsw(5'd20), 0, result, 0);
        while (w_idx != total - 1 || w_v) @(negedge clk);
        repeat (40) @(negedge clk);
        $display("LATENCY %-8s interval=%0d", name,
                 e_cycle[(first + 1) % 16] - e_cycle[first % 16]);
    endtask

    integer count;
    initial begin
        rst_n = 0;
        total = 0;
        d_idx = 0;
        e_idx = 0;
        m_idx = 0;
        w_idx = -1;
        e_v = 0;
        m_v = 0;
        w_v = 0;
        e_low = 0;
        m_low = 0;
        w_low = 0;
        w_data = 0;
        late_busy = 0;
        cvt_v = 0;
        expected_flags = 0;
        actual_flags = 0;
        checked = 0;
        commits = 0;
        flushes = 0;
        conflicts = 0;
        waits = 0;
        idle = 0;
        cycle = 0;
        frm = 3'd4;
        for (int j = 0; j < 32; j++) pending_v[j] = 0;
        stress = $test$plusargs("STRESS");
        repeat (3) @(negedge clk);
        rst_n = 1;
        if ($test$plusargs("LATENCY")) begin
            add(LOAD, flw(5'd1), 0, {{32{HAS_D}}, 32'h3f800000}, 0);
            if (!HAS_D) latency("flw", flw(5'd20), 64'h3f800000);
            latency("fsgnj", 32'h20108a53, {{32{HAS_D}}, 32'h3f800000});
            latency("fadd", 32'h00108a53, {{32{HAS_D}}, 32'h40000000});
            latency("fmul", 32'h10108a53, {{32{HAS_D}}, 32'h3f800000});
            latency("fmadd", 32'h08108a43, {{32{HAS_D}}, 32'h40000000});
            latency("fcvt.s.w", 32'hd0008a53, {{32{HAS_D}}, 32'h3f800000});
            latency("fdiv", 32'h18108a53, {{32{HAS_D}}, 32'h3f800000});
            latency("fsqrt", 32'h58008a53, {{32{HAS_D}}, 32'h3f800000});
            if (HAS_D) begin
                latency("fcvt.d.s", 32'h42008a53, 64'h3ff0000000000000);
                add(LOAD, flw(5'd1), 0, 64'h3ff0000000000000, 0);
                latency("fld", flw(5'd20), 64'h3ff0000000000000);
                latency("fsgnj.d", 32'h22108a53, 64'h3ff0000000000000);
                latency("fadd.d", 32'h02108a53, 64'h4000000000000000);
                latency("fmul.d", 32'h12108a53, 64'h3ff0000000000000);
                latency("fmadd.d", 32'h0a108a43, 64'h4000000000000000);
                latency("fcvt.d.w", 32'hd2008a53, 64'h3ff0000000000000);
                latency("fcvt.s.d", 32'h40108a53, 64'hffffffff3f800000);
                latency("fdiv.d", 32'h1a108a53, 64'h3ff0000000000000);
                latency("fsqrt.d", 32'h5a008a53, 64'h3ff0000000000000);
            end
        end
        if (!$value$plusargs("VECTORS=%s", path)) $fatal(1, "Missing VECTORS");
        open_vectors(path, fd);
        available = 1;
        while (available) begin
            count = 0;
            for (int j = 0; j < 1 + $urandom_range(3); j++) begin
                read_vector(fd, v[count], available);
                if (!available) break;
                count = count + 1;
            end
            if (count != 0) batch(count);
        end
        add(FLAGS, CSRRW_FFLAGS, 0, 0, 0);
        while (w_idx != total - 1 || w_v) @(negedge clk);
        repeat (40) @(negedge clk);
        for (int j = 0; j < 32; j++)
            if (pending_v[j]) fail("lost write", 0, 64'(j), 0);
        if (cvt_v) fail("lost conversion", 0, 1, 0);
        $display("PASS FPU: checked=%0d commits=%0d cycles=%0d flushes=%0d conflicts=%0d waits=%0d",
                 checked, commits, cycle, flushes, conflicts, waits);
        $finish;
    end
endmodule
