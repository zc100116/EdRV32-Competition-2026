// Index lookup unit test: random draws, random AR/R latency, miss backpressure and slow
// primitive pops. Misses and primitive slots are compared with the model; at each pop every
// referenced slot must still hold the expected miss (no slot reused too early).
module tb;
    localparam MAXD = 1024;
    localparam MAXM = 300000;
    localparam BEATS = 4096;
    localparam [31:0] INDEX_BASE = 32'h10000000;
    reg clk = 1'b0;
    always #5 clk = ~clk;
    reg rst_n = 1'b0;

    reg draw_valid = 1'b0;
    wire draw_ready;
    reg [2:0] draw_kind = 3'd0;
    reg draw_indexed = 1'b0;
    reg [31:0] draw_base = 32'd0;
    reg [31:0] draw_first = 32'd0;
    reg [31:0] draw_count = 32'd0;
    wire ar_valid;
    reg ar_ready = 1'b0;
    wire [31:0] ar_addr;
    reg r_valid = 1'b0;
    reg [255:0] r_data = 256'd0;
    wire miss_valid;
    reg miss_ready = 1'b0;
    wire [31:0] miss_index;
    wire [6:0] miss_vslot;
    wire prim_valid;
    reg pop_req = 1'b0;
    wire prim_pop;
    wire [20:0] prim_vslot;
    wire busy;

    edrv32_gpu2_geom_lookup dut (
        .clk_i(clk), .rst_n_i(rst_n),
        .draw_valid_i(draw_valid), .draw_ready_o(draw_ready), .draw_kind_i(draw_kind),
        .draw_indexed_i(draw_indexed), .draw_base_i(draw_base), .draw_first_i(draw_first),
        .draw_count_i(draw_count),
        .ird_arvalid_o(ar_valid), .ird_arready_i(ar_ready), .ird_araddr_o(ar_addr),
        .ird_rvalid_i(r_valid), .ird_rdata_i(r_data),
        .miss_valid_o(miss_valid), .miss_ready_i(miss_ready), .miss_index_o(miss_index),
        .miss_vslot_o(miss_vslot),
        .prim_valid_o(prim_valid), .prim_pop_i(prim_pop), .prim_vslot_o(prim_vslot),
        .prim_miss_o(),
        .busy_o(busy)
    );

    reg [255:0] beats [0:BEATS-1];
    reg [31:0] dk [0:MAXD-1];
    reg [31:0] dx [0:MAXD-1];
    reg [31:0] db [0:MAXD-1];
    reg [31:0] df [0:MAXD-1];
    reg [31:0] dc [0:MAXD-1];
    reg [31:0] em [0:MAXM-1];
    reg [1:0] pn [0:MAXM-1];
    reg [31:0] pm [0:3*MAXM-1];
    int owner [0:127];
    int nd, nm, np;
    int di = 0;
    int mi = 0;
    int pi = 0;
    int pop_rate;
    int errors = 0;
    longint cycle = 0;
    longint stall = 0;
    longint r_time [$];
    reg [31:0] r_addr [$];
    string dir;

    always @(posedge clk) cycle <= cycle + 1;

    task automatic fail(input string what);
        $display("FAIL %s at cycle %0d (draw %0d miss %0d prim %0d)", what, cycle, di, mi, pi);
        $finish;
    endtask

    // Draw issue.
    always @(posedge clk) begin
        if (rst_n) begin
            if (draw_valid && draw_ready) begin
                di <= di + 1;
                draw_valid <= 1'b0;
            end else if (!draw_valid && di < nd) begin
                draw_valid <= 1'b1;
                draw_kind <= dk[di][2:0];
                draw_indexed <= dx[di][0];
                draw_base <= db[di];
                draw_first <= df[di];
                draw_count <= dc[di];
            end
        end
    end

    // Index reads: random AR acceptance, in-order R after 1-20 clocks.
    always @(posedge clk) begin
        int beat;
        ar_ready <= ($urandom % 3) != 0;
        if (ar_valid && ar_ready) begin
            r_time.push_back(cycle + 1 + ($urandom % 20));
            r_addr.push_back(ar_addr);
        end
        r_valid <= 1'b0;
        if (r_time.size() != 0 && r_time[0] <= cycle) begin
            beat = (r_addr[0] - INDEX_BASE) >> 5;
            if (beat < 0 || beat >= BEATS || r_addr[0][4:0] != 0) fail("index address");
            r_valid <= 1'b1;
            r_data <= beats[beat];
            void'(r_time.pop_front());
            void'(r_addr.pop_front());
        end
    end

    // Misses.
    always @(posedge clk) begin
        miss_ready <= ($urandom % 4) != 0;
        if (miss_valid && miss_ready) begin
            if (mi >= nm) fail("extra miss");
            if (miss_index != em[mi] || miss_vslot != mi[6:0]) begin
                $display("FAIL miss %0d: index %08x slot %0d, expected %08x slot %0d", mi,
                         miss_index, miss_vslot, em[mi], mi % 128);
                $finish;
            end
            owner[miss_vslot] = mi;
            mi <= mi + 1;
        end
    end

    // Primitive pops: rate 1/POP_RATE, with occasional long stalls; like post, a primitive
    // is retired only after its vertices' misses were taken by the fetch.
    wire pop_ok = pi < np && pm[3*pi] < mi && (pn[pi] < 2 || pm[3*pi+1] < mi) &&
        (pn[pi] < 3 || pm[3*pi+2] < mi);
    assign prim_pop = pop_req && pop_ok;
    always @(posedge clk) begin
        if (stall != 0) stall <= stall - 1;
        else if (($urandom % 2000) == 0) stall <= 200 + ($urandom % 400);
        pop_req <= (stall == 0) && (($urandom % pop_rate) == 0);
        if (prim_valid && prim_pop) begin
            if (pi >= np) fail("extra primitive");
            for (int v = 0; v < 3; v++) begin
                if (v < pn[pi]) begin
                    int m = pm[3*pi+v];
                    if (prim_vslot[7*v +: 7] != m[6:0] || owner[m % 128] != m) begin
                        $display("FAIL prim %0d vertex %0d: slot %0d owner %0d, expected %0d",
                                 pi, v, prim_vslot[7*v +: 7], owner[prim_vslot[7*v +: 7]], m);
                        $finish;
                    end
                end
            end
            pi <= pi + 1;
        end
    end

    initial begin
        int fd;
        int a, b, c, d, e;
        if (!$value$plusargs("DIR=%s", dir)) fail("no DIR");
        if (!$value$plusargs("POP_RATE=%d", pop_rate)) pop_rate = 3;
        fd = $fopen({dir, "/counts.txt"}, "r");
        void'($fscanf(fd, "%d %d %d", nd, nm, np));
        $fclose(fd);
        if (nd > MAXD || nm > MAXM || np > MAXM) fail("too many vectors");
        $readmemh({dir, "/beats.txt"}, beats);
        $readmemh({dir, "/misses.txt"}, em);
        fd = $fopen({dir, "/draws.txt"}, "r");
        for (int i = 0; i < nd; i++) begin
            void'($fscanf(fd, "%h %h %h %h %h", a, b, c, d, e));
            dk[i] = a; dx[i] = b; db[i] = c; df[i] = d; dc[i] = e;
        end
        $fclose(fd);
        fd = $fopen({dir, "/prims.txt"}, "r");
        for (int i = 0; i < np; i++) begin
            void'($fscanf(fd, "%h %h %h %h", a, b, c, d));
            pn[i] = a[1:0]; pm[3*i] = b; pm[3*i+1] = c; pm[3*i+2] = d;
        end
        $fclose(fd);
        for (int i = 0; i < 128; i++) owner[i] = -1;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        while (!(di == nd && !draw_valid && !busy && mi == nm && pi == np)) begin
            @(posedge clk);
            if (cycle > 40000000) fail("timeout");
        end
        repeat (20) @(posedge clk);
        if (busy || miss_valid || prim_valid) fail("not idle");
        $display("PASS draws %0d misses %0d prims %0d cycles %0d", nd, nm, np, cycle);
        $finish;
    end
endmodule
