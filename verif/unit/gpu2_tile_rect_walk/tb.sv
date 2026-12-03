// RC09: compare requests before wrapping and pair payloads under independent backpressure.
module tb;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    reg flush = 1'b0;
    reg hold_req = 1'b0;
    reg check_vectors = 1'b1;
    always #5 clk = !clk;
    reg job_valid = 1'b0;
    wire job_ready;
    reg [319:0] job_data;
    reg [1:0] units;
    reg fog;
    wire req_valid;
    wire req_ready;
    wire unit_sel;
    wire [32:0] s0;
    wire [32:0] t0;
    wire [32:0] s1;
    wire [32:0] t1;
    wire [12:0] lod;
    wire pay_ready;
    wire pay_we;
    wire [319:0] payload;
    wire busy;
    integer cycle = 0;
    assign req_ready = !hold_req && cycle % 5 != 2;
    assign pay_ready = cycle % 7 != 3;
    edrv32_gpu2_tile_rect_walk dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .flush_i(flush),
        .job_valid_i(job_valid),
        .job_ready_o(job_ready),
        .job_data_i(job_data),
        .tex_en_i(units),
        .fog_en_i(fog),
        .width0_i(11'd8),
        .height0_i(11'd8),
        .req_valid_o(req_valid),
        .req_ready_i(req_ready),
        .req_unit_o(unit_sel),
        .req_s0_o(s0),
        .req_t0_o(t0),
        .req_s1_o(s1),
        .req_t1_o(t1),
        .req_lod_o(lod),
        .pay_ready_i(pay_ready),
        .pay_we_o(pay_we),
        .pay_data_o(payload),
        .busy_o(busy)
    );
    reg [145:0] expected_req [0:63];
    reg [319:0] expected_pay [0:31];
    reg [319:0] job_a;
    reg [319:0] job_b;
    reg [319:0] flush_job_a;
    reg [319:0] flush_job_b;
    integer nr;
    integer np;
    integer got_r = 0;
    integer got_p = 0;
    integer total_r = 0;
    integer total_p = 0;
    integer n;
    wire [145:0] request;
    assign request = {unit_sel, lod, t1, s1, t0, s0};
    always @(posedge clk) begin
        if (rst_n && check_vectors && req_valid && req_ready) begin
            if (got_r >= nr || request !== expected_req[got_r])
                $fatal(1, "FAIL case=%0d req=%0d t=%0t got=%h expected=%h",
                    n, got_r, $time, request, expected_req[got_r]);
            got_r = got_r + 1;
            total_r = total_r + 1;
        end
        if (rst_n && check_vectors && pay_we) begin
            if (got_p >= np || payload !== expected_pay[got_p])
                $fatal(1, "FAIL case=%0d pay=%0d t=%0t got=%h expected=%h",
                    n, got_p, $time, payload, expected_pay[got_p]);
            got_p = got_p + 1;
            total_p = total_p + 1;
        end
    end
    always @(negedge clk) cycle <= cycle + 1;
    integer file;
    integer count;
    integer j;
    string dir;
    task send_job(input reg [319:0] data);
        begin
            job_data = data;
            job_valid = 1'b1;
            do @(posedge clk); while (!job_ready);
            @(negedge clk);
            job_valid = 1'b0;
        end
    endtask
    initial begin
        if (!$value$plusargs("DIR=%s", dir)) $fatal(1, "FAIL missing DIR");
        file = $fopen({dir, "/vectors.txt"}, "r");
        if ($fscanf(file, "%d", count) != 1) $fatal(1, "FAIL vector count");
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        for (n = 0; n < count; n = n + 1) begin
            if ($fscanf(file, "%h %h %h %h %h %h", units, fog, nr, np, job_a, job_b) != 6)
                $fatal(1, "FAIL vector header %0d", n);
            if (n == 0) begin
                flush_job_a = job_a;
                flush_job_b = job_b;
            end
            for (j = 0; j < nr; j = j + 1)
                if ($fscanf(file, "%h", expected_req[j]) != 1) $fatal(1, "FAIL req vector");
            for (j = 0; j < np; j = j + 1)
                if ($fscanf(file, "%h", expected_pay[j]) != 1) $fatal(1, "FAIL pay vector");
            got_r = 0;
            got_p = 0;
            send_job(job_a);
            if (units[1]) send_job(job_b);
            while (busy) @(negedge clk);
            if (got_r != nr || got_p != np)
                $fatal(1, "FAIL case=%0d count req=%0d/%0d pay=%0d/%0d t=%0t",
                    n, got_r, nr, got_p, np, $time);
            @(negedge clk);
        end
        // Stop with a queued pair, and after its unit-0 request has already retired.
        check_vectors = 1'b0;
        units = 2'b11;
        for (n = 0; n < 2; n = n + 1) begin
            hold_req = n == 0;
            send_job(flush_job_a);
            send_job(flush_job_b);
            if (n == 0) begin
                while (!req_valid) @(negedge clk);
            end else begin
                do @(posedge clk); while (!(req_valid && req_ready));
                @(negedge clk);
                hold_req = 1'b1;
                if (!unit_sel) $fatal(1, "FAIL expected pending unit 1 before flush");
            end
            flush = 1'b1;
            @(negedge clk);
            flush = 1'b0;
            if (busy || req_valid || pay_we)
                $fatal(1, "FAIL flush left pending pair phase=%0d", n);
            repeat (3) @(negedge clk);
            if (busy || req_valid || pay_we)
                $fatal(1, "FAIL stale pair after flush phase=%0d", n);
        end
        $display("PASS rect_walk %0d cases %0d requests %0d payloads", count, total_r, total_p);
        $display("PASS rect_walk flush queued pair and pending unit 1");
        $finish;
    end
    initial begin
        #200000;
        $fatal(1, "FAIL rect_walk timeout case=%0d t=%0t", n, $time);
    end
endmodule
