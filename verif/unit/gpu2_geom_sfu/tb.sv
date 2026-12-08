// SFU unit test: random engine (tags 0-11, one outstanding each) and post requests; results
// compared with the model sfu.sfu bit patterns.
module tb;
    localparam MAXN = 400000;
    reg clk = 1'b0;
    always #5 clk = ~clk;
    reg rst_n = 1'b0;
    reg eng_valid = 1'b0;
    reg [1:0] eng_op = 2'd0;
    reg [31:0] eng_data = 32'd0;
    reg [3:0] eng_tag = 4'd0;
    reg post_valid = 1'b0;
    wire post_ready;
    reg [1:0] post_op = 2'd0;
    reg [31:0] post_data = 32'd0;
    reg [3:0] post_tag = 4'd0;
    wire res_valid;
    wire res_post;
    wire [3:0] res_tag;
    wire [31:0] res_data;
    wire idle;

    edrv32_gpu2_geom_sfu dut (
        .clk_i(clk), .rst_n_i(rst_n),
        .eng_valid_i(eng_valid), .eng_op_i(eng_op), .eng_data_i(eng_data),
        .eng_tag_i(eng_tag),
        .post_valid_i(post_valid), .post_ready_o(post_ready), .post_op_i(post_op),
        .post_data_i(post_data), .post_tag_i(post_tag),
        .res_valid_o(res_valid), .res_post_o(res_post), .res_tag_o(res_tag),
        .res_data_o(res_data), .idle_o(idle)
    );

    reg [1:0] vop [0:MAXN-1];
    reg [31:0] vx [0:MAXN-1];
    reg [31:0] vy [0:MAXN-1];
    int count;
    int next = 0;
    int done = 0;
    longint cycle = 0;
    longint lat_sum = 0;
    int lat_max = 0;
    int eng_busy [0:15];
    int post_busy [0:15];
    int exp_index [0:31];
    longint issued_at [0:31];
    string dir;
    int eng_rate;
    int post_rate;

    always @(posedge clk) cycle <= cycle + 1;

    task automatic fail(input string what);
        $display("FAIL %s at cycle %0d", what, cycle);
        $finish;
    endtask

    always @(posedge clk) begin
        if (res_valid) begin
            int k;
            int key;
            key = {27'd0, res_post, res_tag};
            if (res_post ? post_busy[res_tag] == 0 : eng_busy[res_tag] == 0) begin
                fail($sformatf("unexpected result post=%0d tag=%0d", res_post, res_tag));
            end
            k = exp_index[key];
            if (res_data !== vy[k]) begin
                fail($sformatf("op %0d x %08x got %08x expected %08x", vop[k], vx[k],
                     res_data, vy[k]));
            end
            lat_sum += cycle - issued_at[key];
            if (cycle - issued_at[key] > lat_max) lat_max = int'(cycle - issued_at[key]);
            if (res_post) post_busy[res_tag] = 0;
            else eng_busy[res_tag] = 0;
            done++;
        end
    end

    // Engine requests: random free tag 0-11.
    always @(posedge clk) begin
        eng_valid <= 1'b0;
        if (rst_n && next < count && $urandom_range(1, eng_rate) == 1) begin
            int t;
            t = $urandom_range(0, 11);
            if (eng_busy[t] == 0) begin
                eng_busy[t] = 1;
                exp_index[t] = next;
                issued_at[t] = cycle;
                eng_valid <= 1'b1;
                eng_op <= vop[next];
                eng_data <= vx[next];
                eng_tag <= t[3:0];
                next++;
            end
        end
    end

    // Post requests: valid/ready, tags 0-15.
    always @(posedge clk) begin
        if (post_valid && post_ready) post_valid <= 1'b0;
        if (rst_n && next < count && (!post_valid || post_ready) &&
            $urandom_range(1, post_rate) == 1) begin
            int t;
            t = $urandom_range(0, 15);
            if (post_busy[t] == 0) begin
                post_busy[t] = 1;
                exp_index[16 + t] = next;
                issued_at[16 + t] = cycle;
                post_valid <= 1'b1;
                post_op <= vop[next];
                post_data <= vx[next];
                post_tag <= t[3:0];
                next++;
            end
        end
    end

    initial begin
        int fd;
        int code;
        if (!$value$plusargs("DIR=%s", dir)) dir = ".";
        if (!$value$plusargs("ENG_RATE=%d", eng_rate)) eng_rate = 4;
        if (!$value$plusargs("POST_RATE=%d", post_rate)) post_rate = 6;
        fd = $fopen({dir, "/vectors.txt"}, "r");
        count = 0;
        while (count < MAXN && $fscanf(fd, "%h %h %h", vop[count], vx[count], vy[count]) == 3) begin
            count++;
        end
        $fclose(fd);
        for (int t = 0; t < 16; t++) begin
            eng_busy[t] = 0;
            post_busy[t] = 0;
        end
        repeat (5) @(posedge clk);
        rst_n <= 1'b1;
        while (done < count) @(posedge clk);
        repeat (20) @(posedge clk);
        if (!idle) fail("not idle at the end");
        $display("PASS geom_sfu ops=%0d latency_avg=%.1f latency_max=%0d cycles=%0d", count,
                 real'(lat_sum) / count, lat_max, cycle);
        $finish;
    end

    initial begin
        #(64'd2000000000);
        $display("FAIL timeout done=%0d", done);
        $finish;
    end
endmodule
