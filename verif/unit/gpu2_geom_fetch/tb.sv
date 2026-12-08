// Attribute fetch unit test: random draw states and misses, random AR acceptance and R
// latency with R backpressure, random engine start acceptance and out-of-order done.
// Each start must find exactly the expected rows of the used attributes in its load slot,
// and no row may be written to a slot the engine is running.
module tb;
    localparam MAXD = 4096;
    localparam MAXM = 200000;
    localparam WORDS = 16384;
    localparam [31:0] MEM_BASE = 32'h20000000;
    reg clk = 1'b0;
    always #5 clk = ~clk;
    reg rst_n = 1'b0;

    reg draw_begin = 1'b0;
    reg [5:0] used = 6'd0;
    reg [191:0] base = 192'd0;
    reg [47:0] stride = 48'd0;
    reg [11:0] comps = 12'd0;
    reg miss_valid = 1'b0;
    wire miss_ready;
    reg [31:0] miss_index = 32'd0;
    reg [6:0] miss_vslot = 7'd0;
    wire ar_valid;
    reg ar_ready = 1'b0;
    wire [31:0] ar_addr;
    wire ar_len;
    reg r_valid = 1'b0;
    wire r_ready;
    reg [255:0] r_data = 256'd0;
    wire attr_valid;
    wire [5:0] attr_aslot;
    wire [2:0] attr_index;
    wire [127:0] attr_data;
    wire start_valid;
    reg start_ready = 1'b0;
    wire [5:0] start_aslot;
    wire [6:0] start_vslot;
    reg done_valid = 1'b0;
    reg [5:0] done_aslot = 6'd0;
    wire idle;

    edrv32_gpu2_geom_fetch dut (
        .clk_i(clk), .rst_n_i(rst_n),
        .draw_begin_i(draw_begin), .used_i(used), .base_i(base), .stride_i(stride),
        .comps_i(comps),
        .miss_valid_i(miss_valid), .miss_ready_o(miss_ready), .miss_index_i(miss_index),
        .miss_vslot_i(miss_vslot),
        .ard_arvalid_o(ar_valid), .ard_arready_i(ar_ready), .ard_araddr_o(ar_addr),
        .ard_arlen_o(ar_len), .ard_rvalid_i(r_valid), .ard_rready_o(r_ready),
        .ard_rdata_i(r_data),
        .attr_wr_valid_o(attr_valid), .attr_wr_aslot_o(attr_aslot),
        .attr_wr_index_o(attr_index), .attr_wr_data_o(attr_data),
        .start_valid_o(start_valid), .start_ready_i(start_ready),
        .start_aslot_o(start_aslot), .start_vslot_o(start_vslot),
        .done_valid_i(done_valid), .done_aslot_i(done_aslot),
        .idle_o(idle)
    );

    reg [31:0] mem [0:WORDS-1];
    reg [5:0] d_used [0:MAXD-1];
    reg [191:0] d_base [0:MAXD-1];
    reg [47:0] d_stride [0:MAXD-1];
    reg [11:0] d_comps [0:MAXD-1];
    int d_count [0:MAXD-1];
    reg [31:0] m_index [0:MAXM-1];
    reg [127:0] m_row [0:6*MAXM-1];
    int m_draw [0:MAXM-1];
    int nd, nm;
    longint cycle = 0;
    string dir;
    // Load slot model: rows written since allocation, running flag, done time.
    reg [127:0] slot_row [0:63][0:5];
    reg [5:0] slot_written [0:63];
    bit slot_running [0:63];
    longint slot_done_at [0:63];
    int sent = 0;
    int allowed = 0;
    int started = 0;
    int beats_read = 0;
    longint ar_time [$];
    reg [31:0] ar_q [$];
    bit ar_two [$];
    int r_second = 0;

    always @(posedge clk) cycle <= cycle + 1;

    task automatic fail(input string what);
        $display("FAIL %s at cycle %0d (sent %0d started %0d)", what, cycle, sent, started);
        $finish;
    endtask

    // Memory: AR accepted at random, beats returned in order after 1-30 clocks.
    always @(posedge clk) begin
        int w;
        ar_ready <= ($urandom % 3) != 0;
        if (ar_valid && ar_ready) begin
            if (ar_addr[4:0] != 0) fail("unaligned AR");
            ar_time.push_back(cycle + 1 + ($urandom % 30));
            ar_q.push_back(ar_addr);
            ar_two.push_back(ar_len);
        end
        if (r_valid && r_ready) r_valid <= 1'b0;
        if ((!r_valid || r_ready) && ar_time.size() != 0 && ar_time[0] <= cycle &&
            ($urandom % 4) != 0) begin
            w = (ar_q[0] + 32 * r_second - MEM_BASE) >> 2;
            if (w < 0 || w + 8 > WORDS) fail("AR outside memory");
            r_valid <= 1'b1;
            for (int j = 0; j < 8; j++) r_data[32*j +: 32] <= mem[w + j];
            beats_read <= beats_read + 1;
            if (ar_two[0] && r_second == 0) begin
                r_second = 1;
            end else begin
                r_second = 0;
                void'(ar_time.pop_front());
                void'(ar_q.pop_front());
                void'(ar_two.pop_front());
            end
        end
    end

    // Misses of the current draw, offered at random.
    always @(posedge clk) begin
        int next;
        next = sent;
        if (miss_valid && miss_ready) begin
            next = sent + 1;
            sent <= next;
            miss_valid <= 1'b0;
        end
        if ((!miss_valid || miss_ready) && next < allowed && ($urandom % 3) != 0) begin
            miss_valid <= 1'b1;
            miss_index <= m_index[next];
            miss_vslot <= next[6:0];
        end
    end

    // Engine: rows, starts in miss order, done after 5-200 clocks in any order.
    always @(posedge clk) begin
        start_ready <= ($urandom % 3) != 0;
        if (attr_valid) begin
            if (slot_running[attr_aslot]) fail("row written to a running slot");
            if (attr_index > 5) fail("attribute index");
            slot_row[attr_aslot][attr_index] = attr_data;
            slot_written[attr_aslot][attr_index] = 1'b1;
        end
        if (start_valid && start_ready) begin
            int d;
            if (started >= nm) fail("extra start");
            if (slot_running[start_aslot]) fail("start on a running slot");
            if (start_vslot != started % 128) begin
                $display("FAIL start vslot %0d expected %0d draw %0d used %b", start_vslot,
                         started % 128, m_draw[started], d_used[m_draw[started]]);
                $finish;
            end
            d = m_draw[started];
            if (slot_written[start_aslot] != d_used[d]) begin
                $display("FAIL miss %0d slot %0d rows %b, expected %b", started, start_aslot,
                         slot_written[start_aslot], d_used[d]);
                $finish;
            end
            for (int k = 0; k < 6; k++) begin
                if (d_used[d][k] && slot_row[start_aslot][k] != m_row[6*started+k]) begin
                    $display("FAIL miss %0d index %08x attribute %0d: %032x expected %032x",
                             started, m_index[started], k, slot_row[start_aslot][k],
                             m_row[6*started+k]);
                    $finish;
                end
            end
            slot_written[start_aslot] = 6'd0;
            slot_running[start_aslot] = 1'b1;
            slot_done_at[start_aslot] = cycle + 5 + ($urandom % 200);
            started <= started + 1;
        end
        done_valid <= 1'b0;
        for (int s = 0; s < 64; s++) begin
            int t = (s + int'($urandom % 64)) % 64;
            if (slot_running[t] && slot_done_at[t] <= cycle) begin
                slot_running[t] = 1'b0;
                done_valid <= 1'b1;
                done_aslot <= t[5:0];
                break;
            end
        end
    end

    initial begin
        int fd;
        int a, n;
        reg [31:0] b [0:5];
        int s [0:5];
        int c [0:5];
        reg [127:0] row [0:5];
        reg [31:0] index;
        int mi;
        if (!$value$plusargs("DIR=%s", dir)) fail("no DIR");
        fd = $fopen({dir, "/counts.txt"}, "r");
        void'($fscanf(fd, "%d %d", nd, nm));
        $fclose(fd);
        if (nd > MAXD || nm > MAXM) fail("too many vectors");
        $readmemh({dir, "/mem.txt"}, mem);
        fd = $fopen({dir, "/draws.txt"}, "r");
        mi = 0;
        for (int i = 0; i < nd; i++) begin
            void'($fscanf(fd, "%h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h",
                          a, b[0], b[1], b[2], b[3], b[4], b[5], s[0], s[1], s[2], s[3],
                          s[4], s[5], c[0], c[1], c[2], c[3], c[4], c[5], n));
            d_used[i] = a[5:0];
            for (int k = 0; k < 6; k++) begin
                d_base[i][32*k +: 32] = b[k];
                d_stride[i][8*k +: 8] = s[k][7:0];
                d_comps[i][2*k +: 2] = c[k][1:0];
            end
            d_count[i] = n;
            for (int j = 0; j < n; j++) m_draw[mi + j] = i;
            mi += n;
        end
        $fclose(fd);
        fd = $fopen({dir, "/misses.txt"}, "r");
        for (int i = 0; i < nm; i++) begin
            void'($fscanf(fd, "%h %h %h %h %h %h %h", index, row[0], row[1], row[2], row[3],
                          row[4], row[5]));
            m_index[i] = index;
            for (int k = 0; k < 6; k++) m_row[6*i+k] = row[k];
        end
        $fclose(fd);
        for (int i = 0; i < 64; i++) begin
            slot_written[i] = 6'd0;
            slot_running[i] = 1'b0;
        end
        repeat (3) @(posedge clk);
        @(negedge clk);
        rst_n = 1'b1;
        for (int d = 0; d < nd; d++) begin
            // Draws are serialized: the state changes only while the unit is idle.
            while (!(idle && started == allowed && !miss_valid)) @(negedge clk);
            used = d_used[d];
            base = d_base[d];
            stride = d_stride[d];
            comps = d_comps[d];
            draw_begin = 1'b1;
            @(negedge clk);
            draw_begin = 1'b0;
            allowed += d_count[d];
        end
        while (!(idle && started == nm)) begin
            @(posedge clk);
            if (cycle > 50000000) fail("timeout");
        end
        $display("PASS draws %0d misses %0d beats %0d cycles %0d", nd, nm, beats_read, cycle);
        $finish;
    end
endmodule
