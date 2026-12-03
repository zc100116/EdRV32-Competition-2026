// Texture unit test: requests and expected results from vectors.py, DDR read model with
// random in-order latency, random result backpressure. Prints PASS or FAIL.
module tb;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = !clk;

    reg req_valid;
    wire req_ready;
    reg [1:0] req_kind;
    reg req_unit;
    reg req_pair;
    reg [32:0] req_s0;
    reg [32:0] req_t0;
    reg [32:0] req_s1;
    reg [32:0] req_t1;
    reg [10:0] req_amount_s;
    reg [10:0] req_amount_t;
    reg req_normalized;
    reg [12:0] req_lod;
    reg [97:0] req_state0;
    reg [97:0] req_state1;
    wire res_valid;
    reg res_ready;
    wire [1:0] res_lanes;
    wire res_unit;
    wire [63:0] res_color;
    wire arvalid;
    reg arready;
    wire [31:0] araddr;
    wire [3:0] arlen;
    reg rvalid;
    wire rready;
    reg [255:0] rdata;
    wire [2:0] perf_miss;

    edrv32_gpu2_tile_tex dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .flush_i(1'b0),
        .req_valid_i(req_valid),
        .req_ready_o(req_ready),
        .req_kind_i(req_kind),
        .req_unit_i(req_unit),
        .req_pair_i(req_pair),
        .req_s0_i(req_s0),
        .req_t0_i(req_t0),
        .req_s1_i(req_s1),
        .req_t1_i(req_t1),
        .req_amount_s_i(req_amount_s),
        .req_amount_t_i(req_amount_t),
        .req_normalized_i(req_normalized),
        .req_lod_i(req_lod),
        .req_state0_i(req_state0),
        .req_state1_i(req_state1),
        .res_valid_o(res_valid),
        .res_ready_i(res_ready),
        .res_lanes_o(res_lanes),
        .res_unit_o(res_unit),
        .res_color_o(res_color),
        .ttex_arvalid_o(arvalid),
        .ttex_arready_i(arready),
        .ttex_araddr_o(araddr),
        .ttex_arlen_o(arlen),
        .ttex_rvalid_i(rvalid),
        .ttex_rready_o(rready),
        .ttex_rdata_i(rdata),
        .perf_miss_o(perf_miss),
        .idle_o()
    );

    reg [255:0] memory [0:262143];
    string dir;
    integer seed;
    integer rf, ef, fields;
    integer req_total, exp_total, req_sent, exp_seen;
    integer cycle, misses, beats, bp_ready;
    reg [31:0] f_kind, f_unit, f_pair, f_norm;
    reg [32:0] f_s0, f_t0, f_s1, f_t1;
    reg [10:0] f_as, f_at;
    reg [12:0] f_lod;
    reg [97:0] f_st0, f_st1;
    reg [31:0] e_lanes, e_unit;
    reg [63:0] e_color;
    reg [63:0] check_mask;

    // DDR read model: AR queue with ready times, returned strictly in order.
    reg [31:0] q_addr [0:255];
    reg [3:0] q_len [0:255];
    integer q_time [0:255];
    integer q_head, q_tail, beat, last_time;

    task automatic load_request;
        begin
            fields = $fscanf(rf, "%h %h %h %h %h %h %h %h %h %h %h %h %h", f_kind, f_unit,
                             f_pair, f_s0, f_t0, f_s1, f_t1, f_as, f_at, f_norm, f_lod, f_st0,
                             f_st1);
            req_kind <= f_kind[1:0];
            req_unit <= f_unit[0];
            req_pair <= f_pair[0];
            req_s0 <= f_s0;
            req_t0 <= f_t0;
            req_s1 <= f_s1;
            req_t1 <= f_t1;
            req_amount_s <= f_as;
            req_amount_t <= f_at;
            req_normalized <= f_norm[0];
            req_lod <= f_lod;
            req_state0 <= f_st0;
            req_state1 <= f_st1;
        end
    endtask

    initial begin
        if (!$value$plusargs("DIR=%s", dir)) dir = "build/gpu2rw/tex";
        if (!$value$plusargs("SEED=%d", seed)) seed = 1;
        if (!$value$plusargs("READY=%d", bp_ready)) bp_ready = 70;
        $readmemh({dir, "/memory.hex"}, memory);
        rf = $fopen({dir, "/requests.txt"}, "r");
        ef = $fopen({dir, "/expects.txt"}, "r");
        fields = $fscanf(rf, "%d", req_total);
        fields = $fscanf(ef, "%d", exp_total);
        req_sent = 0;
        exp_seen = 0;
        cycle = 0;
        misses = 0;
        beats = 0;
        q_head = 0;
        q_tail = 0;
        beat = 0;
        last_time = 0;
        req_valid = 1'b0;
        res_ready = 1'b0;
        arready = 1'b0;
        rvalid = 1'b0;
        rdata = 256'd0;
        repeat (4) @(posedge clk);
        rst_n <= 1'b1;
        @(negedge clk);
        if (req_total > 0) begin
            load_request();
            req_valid = 1'b1;
        end
    end

    always @(posedge clk) begin
        if (rst_n) begin
            cycle = cycle + 1;
            misses = misses + perf_miss;
            // Requests.
            if (req_valid && req_ready) begin
                req_sent = req_sent + 1;
                if (req_sent < req_total) load_request();
                else req_valid <= 1'b0;
            end
            // Results.
            if (res_valid && res_ready) begin
                fields = $fscanf(ef, "%h %h %h", e_lanes, e_unit, e_color);
                check_mask = e_lanes[1] ? 64'hffffffffffffffff : 64'h00000000ffffffff;
                if (res_lanes !== e_lanes[1:0] || res_unit !== e_unit[0] ||
                    (res_color & check_mask) !== e_color) begin
                    $display("FAIL result %0d at cycle %0d: lanes %b unit %0d color %h, expected lanes %b unit %0d color %h",
                             exp_seen, cycle, res_lanes, res_unit, res_color, e_lanes[1:0],
                             e_unit[0], e_color);
                    $finish;
                end
                exp_seen = exp_seen + 1;
                if (exp_seen == exp_total) begin
                    $display("PASS tex results=%0d requests=%0d cycles=%0d line_misses=%0d beats=%0d",
                             exp_seen, req_total, cycle, misses, beats);
                    $finish;
                end
            end
            res_ready <= ($urandom % 100) < bp_ready;
            // AR acceptance.
            if (arvalid && arready) begin
                q_addr[q_tail[7:0]] = araddr;
                q_len[q_tail[7:0]] = arlen;
                last_time = (cycle + 8 + $urandom % 50 > last_time) ?
                            cycle + 8 + $urandom % 50 : last_time;
                q_time[q_tail[7:0]] = last_time;
                q_tail = q_tail + 1;
            end
            arready <= ($urandom % 100) < 85;
            // R beats.
            if (rvalid && rready) begin
                beats = beats + 1;
                if (beat == q_len[q_head[7:0]]) begin
                    beat = 0;
                    q_head = q_head + 1;
                end else begin
                    beat = beat + 1;
                end
            end
            if (q_head != q_tail && q_time[q_head[7:0]] <= cycle && ($urandom % 100) < 90) begin
                rvalid <= 1'b1;
                rdata <= memory[(q_addr[q_head[7:0]] >> 5) + beat];
            end else begin
                rvalid <= 1'b0;
            end
            if (cycle > 50000000) begin
                $display("FAIL timeout: results %0d of %0d", exp_seen, exp_total);
                $finish;
            end
        end
    end
endmodule
