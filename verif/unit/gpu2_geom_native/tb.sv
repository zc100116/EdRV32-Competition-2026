// Native arithmetic boundary scoreboard: independent fixed latencies, no backpressure.
module tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0;
    reg request = 0;
    wire ready;
    reg [1:0] op;
    reg [127:0] a, b, c;
    wire vec_valid, dp_valid;
    wire [127:0] vec_data;
    wire [31:0] dp_data;
    edrv32_gpu2_geom_native u_dut (
        .clk_i(clk), .rst_n_i(rst_n), .req_valid_i(request), .req_ready_o(ready),
        .req_op_i(op), .req_a_i(a), .req_b_i(b), .req_c_i(c),
        .vec_valid_o(vec_valid), .vec_data_o(vec_data),
        .dp_valid_o(dp_valid), .dp_data_o(dp_data)
    );
    reg [127:0] vec_expected[$];
    reg [31:0] dp_expected[$];
    integer vec_due[$], dp_due[$];
    reg [127:0] next_vec, expected_vec;
    reg [31:0] next_dp, expected_dp;
    reg [31:0] random_state = 32'h14389a21;
    integer stream, scan, count, sent = 0, received = 0, cycle = 0, due;
    integer simultaneous = 0;
    string path;
    initial begin
        if (!$value$plusargs("VECTORS=%s", path)) $fatal(1, "missing VECTORS");
        stream = $fopen(path, "r");
        if (stream == 0) $fatal(1, "cannot read vectors");
        scan = $fscanf(stream, "%d\n", count);
        repeat (3) @(negedge clk);
        rst_n = 1;
        while (received < count) begin
            @(negedge clk);
            cycle++;
            random_state = {random_state[30:0], random_state[31] ^ random_state[21]
                            ^ random_state[1] ^ random_state[0]};
            request = sent < count && (sent < 1024 || random_state[0]);
            if (request) begin
                scan = $fscanf(stream, "%h %h %h %h %h %h\n",
                               op, a, b, c, next_vec, next_dp);
                if (scan != 6) $fatal(1, "bad vector %0d", sent);
            end
            @(posedge clk);
            if (!ready) $fatal(1, "fixed-ready native gap at %0d", cycle);
            if (request) begin
                if (op[1]) begin
                    dp_expected.push_back(next_dp);
                    dp_due.push_back(cycle + 16);
                end else begin
                    vec_expected.push_back(next_vec);
                    vec_due.push_back(cycle + 12);
                end
                sent++;
            end
            if (vec_valid) begin
                if (vec_expected.size() == 0) $fatal(1, "unexpected vec at %0d", cycle);
                expected_vec = vec_expected.pop_front();
                due = vec_due.pop_front();
                if (cycle != due || vec_data !== expected_vec)
                    $fatal(1, "vec cycle %0d due %0d expected %h got %h",
                           cycle, due, expected_vec, vec_data);
                received++;
            end else if (vec_due.size() != 0 && vec_due[0] == cycle)
                $fatal(1, "missing vec at %0d", cycle);
            if (dp_valid) begin
                if (dp_expected.size() == 0) $fatal(1, "unexpected DP at %0d", cycle);
                expected_dp = dp_expected.pop_front();
                due = dp_due.pop_front();
                if (cycle != due || dp_data !== expected_dp)
                    $fatal(1, "DP cycle %0d due %0d expected %h got %h",
                           cycle, due, expected_dp, dp_data);
                received++;
            end else if (dp_due.size() != 0 && dp_due[0] == cycle)
                $fatal(1, "missing DP at %0d", cycle);
            if (vec_valid && dp_valid) simultaneous++;
        end
        if (simultaneous == 0) $fatal(1, "no simultaneous independent returns");
        $display("PASS G native %0d requests, first1024 II1, latency12/16, simultaneous=%0d",
                 received, simultaneous);
        $finish;
    end
endmodule
