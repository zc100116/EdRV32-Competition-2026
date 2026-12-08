// Vertex engine unit test: program/constant load, attribute-use scan, vertices against the
// Python v2 model outputs; a stand-in SFU replies from the model's table after a latency.
module tb;
    localparam MAXV = 20000;
    reg clk = 1'b0;
    always #5 clk = ~clk;
    reg rst_n = 1'b0;

    reg prog_wr_valid = 1'b0;
    reg [9:0] prog_wr_addr = 10'd0;
    reg [63:0] prog_wr_data = 64'd0;
    reg const_wr_valid = 1'b0;
    reg [6:0] const_wr_addr = 7'd0;
    reg [127:0] const_wr_data = 128'd0;
    reg scan_valid = 1'b0;
    reg [9:0] scan_pc = 10'd0;
    wire scan_done;
    wire [5:0] scan_attr;
    wire [6:0] scan_out;
    reg attr_wr_valid = 1'b0;
    reg [5:0] attr_wr_aslot = 6'd0;
    reg [2:0] attr_wr_index = 3'd0;
    reg [127:0] attr_wr_data = 128'd0;
    reg start_valid = 1'b0;
    wire start_ready;
    reg [5:0] start_aslot = 6'd0;
    reg [6:0] start_vslot = 7'd0;
    reg [9:0] start_pc = 10'd0;
    wire store_valid;
    wire [6:0] store_vslot;
    wire [2:0] store_out;
    wire [127:0] store_data;
    wire done_valid;
    wire [5:0] done_aslot;
    wire [6:0] done_vslot;
    wire sfu_req_valid;
    wire [1:0] sfu_req_op;
    wire [31:0] sfu_req_data;
    wire [3:0] sfu_req_tag;
    reg sfu_resp_valid = 1'b0;
    reg [3:0] sfu_resp_tag = 4'd0;
    reg [31:0] sfu_resp_data = 32'd0;
    wire idle;

    edrv32_gpu2_geom_engine dut (
        .clk_i(clk), .rst_n_i(rst_n),
        .prog_wr_valid_i(prog_wr_valid), .prog_wr_addr_i(prog_wr_addr),
        .prog_wr_data_i(prog_wr_data),
        .const_wr_valid_i(const_wr_valid), .const_wr_addr_i(const_wr_addr),
        .const_wr_data_i(const_wr_data),
        .scan_valid_i(scan_valid), .scan_pc_i(scan_pc), .scan_done_o(scan_done),
        .scan_attr_o(scan_attr), .scan_out_o(scan_out),
        .attr_wr_valid_i(attr_wr_valid), .attr_wr_aslot_i(attr_wr_aslot),
        .attr_wr_index_i(attr_wr_index), .attr_wr_data_i(attr_wr_data),
        .start_valid_i(start_valid), .start_ready_o(start_ready),
        .start_aslot_i(start_aslot), .start_vslot_i(start_vslot), .start_pc_i(start_pc),
        .store_valid_o(store_valid), .store_vslot_o(store_vslot), .store_out_o(store_out),
        .store_data_o(store_data), .done_valid_o(done_valid), .done_aslot_o(done_aslot),
        .done_vslot_o(done_vslot),
        .sfu_req_valid_o(sfu_req_valid), .sfu_req_op_o(sfu_req_op),
        .sfu_req_data_o(sfu_req_data), .sfu_req_tag_o(sfu_req_tag),
        .sfu_resp_valid_i(sfu_resp_valid), .sfu_resp_tag_i(sfu_resp_tag),
        .sfu_resp_data_i(sfu_resp_data), .idle_o(idle)
    );

    reg [63:0] prog [0:1023];
    reg [127:0] consts [0:127];
    reg [9:0] vpc [0:MAXV-1];
    reg [127:0] vattr [0:MAXV*6-1];
    reg [7:0] vvalid [0:MAXV-1];
    reg [127:0] vexp [0:MAXV*8-1];
    reg [9:0] scan_entry [0:15];
    reg [5:0] scan_expect [0:15];
    reg [6:0] scan_out_expect [0:15];
    logic [31:0] sfu_tab [logic [33:0]];
    int nverts;
    int nentries;
    int nsfu;
    int sfu_min;
    int sfu_span;
    int gaps;
    string dir;

    // Per output-cache entry: vertex id, busy, written slots and rows.
    int ent_vert [0:127];
    reg ent_busy [0:127];
    reg [7:0] ent_written [0:127];
    reg [127:0] outmem [0:1023];
    reg aslot_busy [0:63];
    int done_count = 0;
    longint cycle = 0;
    longint first_start = -1;
    longint last_done = 0;
    int errors = 0;

    always @(posedge clk) cycle <= cycle + 1;

    task automatic fail(input string what);
        $display("FAIL %s at cycle %0d", what, cycle);
        errors++;
        $finish;
    endtask

    // Output monitor and per-vertex check.
    always @(posedge clk) begin
        if (store_valid) begin
            outmem[store_vslot*8 + store_out] <= store_data;
            ent_written[store_vslot] <= ent_written[store_vslot] | (8'd1 << store_out);
        end
        if (done_valid) begin
            int vid;
            vid = ent_vert[done_vslot];
            if (!ent_busy[done_vslot]) fail($sformatf("done for idle entry %0d", done_vslot));
            if (ent_written[done_vslot] != vvalid[vid]) begin
                fail($sformatf("vertex %0d entry %0d slots written %02x expected %02x", vid,
                     done_vslot, ent_written[done_vslot], vvalid[vid]));
            end
            for (int s = 0; s < 8; s++) begin
                if (vvalid[vid][s] && outmem[done_vslot*8 + s] !== vexp[vid*8 + s]) begin
                    fail($sformatf("vertex %0d slot %0d got %032x expected %032x", vid, s,
                         outmem[done_vslot*8 + s], vexp[vid*8 + s]));
                end
            end
            if (!aslot_busy[done_aslot]) fail("done for an idle load slot");
            aslot_busy[done_aslot] = 1'b0;
            ent_written[done_vslot] <= 8'd0;
            ent_busy[done_vslot] <= 1'b0;
            done_count <= done_count + 1;
            last_done <= cycle;
        end
    end

    // Stand-in SFU: model table, random latency, at most one reply per clock.
    typedef struct {longint due; logic [3:0] tag; logic [31:0] data;} reply_t;
    reply_t pending [$];
    int seen_tag [0:15];
    always @(posedge clk) begin
        sfu_resp_valid <= 1'b0;
        if (sfu_req_valid) begin
            reply_t r;
            logic [33:0] key;
            key = {sfu_req_op, sfu_req_data};
            if (!sfu_tab.exists(key)) begin
                fail($sformatf("SFU op %0d input %08x not in model table", sfu_req_op,
                     sfu_req_data));
            end
            if (seen_tag[sfu_req_tag] != 0) fail("two SFU requests outstanding for a context");
            seen_tag[sfu_req_tag] = 1;
            r.due = cycle + sfu_min + $urandom_range(0, sfu_span);
            r.tag = sfu_req_tag;
            r.data = sfu_tab[key];
            pending.push_back(r);
        end
        for (int i = 0; i < pending.size(); i++) begin
            if (pending[i].due <= cycle) begin
                sfu_resp_valid <= 1'b1;
                sfu_resp_tag <= pending[i].tag;
                sfu_resp_data <= pending[i].data;
                seen_tag[pending[i].tag] = 0;
                pending.delete(i);
                break;
            end
        end
    end

    initial begin
        int fd;
        int code;
        int lat;
        logic [3:0] op4;
        logic [31:0] x;
        logic [31:0] y;
        if (!$value$plusargs("DIR=%s", dir)) dir = ".";
        if (!$value$plusargs("SFU_MIN=%d", sfu_min)) sfu_min = 30;
        if (!$value$plusargs("SFU_SPAN=%d", sfu_span)) sfu_span = 60;
        if (!$value$plusargs("GAPS=%d", gaps)) gaps = 1;
        $readmemh({dir, "/prog.txt"}, prog);
        $readmemh({dir, "/const.txt"}, consts);
        fd = $fopen({dir, "/counts.txt"}, "r");
        code = $fscanf(fd, "%d %d %d", nverts, nentries, nsfu);
        $fclose(fd);
        fd = $fopen({dir, "/scan.txt"}, "r");
        for (int i = 0; i < nentries; i++) code = $fscanf(fd, "%h %h %h", scan_entry[i],
                                                         scan_expect[i], scan_out_expect[i]);
        $fclose(fd);
        fd = $fopen({dir, "/sfu.txt"}, "r");
        for (int i = 0; i < nsfu; i++) begin
            code = $fscanf(fd, "%h %h %h", op4, x, y);
            sfu_tab[{op4[1:0], x}] = y;
        end
        $fclose(fd);
        fd = $fopen({dir, "/verts.txt"}, "r");
        for (int i = 0; i < nverts; i++) begin
            code = $fscanf(fd, "%h", vpc[i]);
            for (int a = 0; a < 6; a++) code = $fscanf(fd, "%h", vattr[i*6 + a]);
            code = $fscanf(fd, "%h", vvalid[i]);
            for (int s = 0; s < 8; s++) code = $fscanf(fd, "%h", vexp[i*8 + s]);
        end
        $fclose(fd);
        for (int e = 0; e < 128; e++) begin
            ent_busy[e] = 1'b0;
            ent_written[e] = 8'd0;
        end
        for (int e = 0; e < 64; e++) aslot_busy[e] = 1'b0;
        for (int t = 0; t < 16; t++) seen_tag[t] = 0;

        repeat (5) @(posedge clk);
        rst_n <= 1'b1;
        repeat (3) @(posedge clk);
        for (int a = 0; a < 1024; a++) begin
            prog_wr_valid <= 1'b1;
            prog_wr_addr <= a[9:0];
            prog_wr_data <= prog[a];
            @(posedge clk);
        end
        prog_wr_valid <= 1'b0;
        for (int a = 0; a < 128; a++) begin
            const_wr_valid <= 1'b1;
            const_wr_addr <= a[6:0];
            const_wr_data <= consts[a];
            @(posedge clk);
        end
        const_wr_valid <= 1'b0;
        repeat (3) @(posedge clk);
        if (!idle) fail("engine not idle after loads");

        for (int i = 0; i < nentries; i++) begin
            scan_valid <= 1'b1;
            scan_pc <= scan_entry[i];
            @(posedge clk);
            scan_valid <= 1'b0;
            while (!scan_done) @(posedge clk);
            if (scan_attr !== scan_expect[i] || scan_out !== scan_out_expect[i]) begin
                fail($sformatf("scan entry %0d attrs %02x outs %02x expected %02x %02x",
                     scan_entry[i], scan_attr, scan_out, scan_expect[i], scan_out_expect[i]));
            end
        end

        for (int vtx = 0; vtx < nverts; vtx++) begin
            int e;
            int la;
            e = (vtx * 37) % 128;
            la = vtx % 64;
            while (ent_busy[e] || aslot_busy[la]) @(posedge clk);
            for (int a = 0; a < 6; a++) begin
                attr_wr_valid <= 1'b1;
                attr_wr_aslot <= la[5:0];
                attr_wr_index <= a[2:0];
                attr_wr_data <= vattr[vtx*6 + a];
                @(posedge clk);
            end
            attr_wr_valid <= 1'b0;
            if (gaps != 0) repeat ($urandom_range(0, 3)) @(posedge clk);
            start_valid <= 1'b1;
            start_aslot <= la[5:0];
            start_vslot <= e[6:0];
            start_pc <= vpc[vtx];
            @(posedge clk);
            while (!start_ready) @(posedge clk);
            start_valid <= 1'b0;
            ent_vert[e] = vtx;
            ent_busy[e] = 1'b1;
            aslot_busy[la] = 1'b1;
            if (first_start < 0) first_start = cycle;
            // A scan mid-run pauses issue only; results must not change.
            if (gaps != 0 && vtx % 97 == 50) begin
                scan_valid <= 1'b1;
                scan_pc <= scan_entry[0];
                @(posedge clk);
                scan_valid <= 1'b0;
                while (!scan_done) @(posedge clk);
                if (scan_attr !== scan_expect[0]) fail("scan during run");
            end
        end
        while (done_count < nverts) @(posedge clk);
        repeat (20) @(posedge clk);
        if (!idle) fail("engine not idle at the end");
        if (errors == 0) $display("PASS geom_engine vertices=%0d cycles=%0d clocks_per_vertex=%.2f", nverts,
                 last_done - first_start, real'(last_done - first_start) / nverts);
        $finish;
    end

    initial begin
        #(64'd400000000);
        $display("FAIL timeout done=%0d", done_count);
        $finish;
    end
endmodule
