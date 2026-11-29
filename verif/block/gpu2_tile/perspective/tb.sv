// File: tb.sv
// Spec: gpu-v2-testplan VT10/VT22, full perspective/LOD pipeline and backpressure.
// Description: Model values, identities, stalls, credit wrap, abort and dense throughput.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg pair_valid_i = 1'b0;
    wire pair_ready_o;
    reg pair_row_i;
    reg pair_unit_i;
    reg [15:0] pair_tag_i;
    reg [3:0] log_width_i;
    reg [3:0] log_height_i;
    reg [61:0] s0_i;
    reg [9:0] s0_exponent_i;
    reg [61:0] t0_i;
    reg [9:0] t0_exponent_i;
    reg [61:0] q0_i;
    reg [9:0] q0_exponent_i;
    reg [61:0] s1_i;
    reg [9:0] s1_exponent_i;
    reg [61:0] t1_i;
    reg [9:0] t1_exponent_i;
    reg [61:0] q1_i;
    reg [9:0] q1_exponent_i;
    wire sample_valid_o;
    reg sample_ready_i = 1'b1;
    wire sample_row_o;
    wire sample_unit_o;
    wire [15:0] sample_tag_o;
    wire [57:0] sample_u_o;
    wire [57:0] sample_v_o;
    wire [19:0] sample_lambda_o;
    reg gpu_stop_i = 1'b0;
    wire idle_o;
    edrv32_gpu2_tile_perspective u_dut (.*);
    reg [153:0] expected_r [0:8191];
    wire [153:0] actual_w = {sample_row_o, sample_unit_o, sample_tag_o,
        sample_lambda_o, sample_v_o, sample_u_o};
    reg [153:0] held_data_r;
    reg held_r = 1'b0;
    reg checking_r = 1'b1;
    reg stress_r = 1'b0;
    reg freeze_r = 1'b0;
    reg measured_r = 1'b0;
    integer cycle = 0;
    integer sent = 0;
    integer received = 0;
    integer first_in = -1;
    integer first_out = -1;
    integer middle_start = 0;
    integer dense_cycles = 0;
    always @(negedge clk_i) begin
        sample_ready_i = !freeze_r && (!stress_r || cycle % 13 < 5);
    end
    always @(posedge clk_i) begin
        cycle = cycle+1;
        if (cycle > 200000) $fatal(1, "perspective timeout");
        if (rst_n_i) begin
            if (held_r && !gpu_stop_i && (!sample_valid_o || actual_w !== held_data_r))
                $fatal(1, "perspective changed a stalled payload at %0t", $time);
            held_r = sample_valid_o && !sample_ready_i && !gpu_stop_i;
            held_data_r = actual_w;
            if (checking_r && !gpu_stop_i) begin
                if (pair_valid_i && pair_ready_o && first_in == -1) first_in = cycle;
                if (sample_valid_o && sample_ready_i) begin
                    if (actual_w !== expected_r[received])
                        $fatal(1, "perspective index=%0d got=%h expected=%h t=%0t", received,
                            actual_w, expected_r[received], $time);
                    if (first_out == -1) first_out = cycle;
                    if (!measured_r && received == 256) middle_start = cycle;
                    if (!measured_r && received == 768) begin
                        dense_cycles = cycle-middle_start;
                        if (dense_cycles != 512)
                            $fatal(1, "dense perspective cycles=%0d for 512 pairs", dense_cycles);
                        measured_r = 1'b1;
                    end
                    received = received+1;
                end
            end
        end
    end
    integer fd;
    integer fields;
    integer count;
    reg [19:0] expected_lambda_r;
    reg [28:0] expected_u_r [0:3];
    reg [28:0] expected_v_r [0:3];
    reg [61:0] raw_r [0:11];
    reg [9:0] exponent_r [0:11];
    task load_quad;
        begin
            fields = $fscanf(fd, "%h %h %h %h %h", log_width_i, log_height_i,
                pair_unit_i, pair_tag_i, expected_lambda_r);
            if (fields != 5) $fatal(1, "missing perspective quad header");
            for (integer p = 0; p < 4; p = p+1) begin
                fields = $fscanf(fd, "%h %h", expected_u_r[p], expected_v_r[p]);
                if (fields != 2) $fatal(1, "missing perspective UV sample=%0d", p);
            end
            for (integer p = 0; p < 12; p = p+1) begin
                fields = $fscanf(fd, "%h %h", raw_r[p], exponent_r[p]);
                if (fields != 2) $fatal(1, "missing perspective plane sample=%0d", p);
            end
        end
    endtask
    task send_row(input integer row);
        begin
            pair_row_i = row[0];
            s0_i = raw_r[row*6+0];
            s0_exponent_i = exponent_r[row*6+0];
            t0_i = raw_r[row*6+1];
            t0_exponent_i = exponent_r[row*6+1];
            q0_i = raw_r[row*6+2];
            q0_exponent_i = exponent_r[row*6+2];
            s1_i = raw_r[row*6+3];
            s1_exponent_i = exponent_r[row*6+3];
            t1_i = raw_r[row*6+4];
            t1_exponent_i = exponent_r[row*6+4];
            q1_i = raw_r[row*6+5];
            q1_exponent_i = exponent_r[row*6+5];
            if (checking_r) begin
                expected_r[sent] = {row[0], pair_unit_i, pair_tag_i, expected_lambda_r,
                    expected_v_r[row*2+1], expected_v_r[row*2],
                    expected_u_r[row*2+1], expected_u_r[row*2]};
                sent = sent+1;
            end
            pair_valid_i = 1'b1;
            do @(posedge clk_i); while (!pair_ready_o);
            @(negedge clk_i);
            pair_valid_i = 1'b0;
        end
    endtask
    initial begin
        fd = $fopen("build/grt/perspective/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing perspective vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing perspective count");
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        for (integer quad = 0; quad < count; quad = quad+1) begin
            load_quad();
            if (quad == 512) stress_r = 1'b1;
            send_row(0);
            if (stress_r && quad % 7 == 3) repeat (2) @(negedge clk_i);
            send_row(1);
            if (stress_r && quad % 11 == 5) repeat (3) @(negedge clk_i);
        end
        $fclose(fd);
        while (received != sent) @(negedge clk_i);
        if (!idle_o || !measured_r) $fatal(1, "perspective did not finish dense/stress run");
        $display("PASS perspective quads=%0d pairs=%0d dense512=%0d first_pair_cycles=%0d",
            count, received, dense_cycles, first_out-first_in);
        // Reuse the first quad after aborting a half quad, arithmetic, and a held result.
        fd = $fopen("build/grt/perspective/vectors.txt", "r");
        fields = $fscanf(fd, "%d", count);
        load_quad();
        $fclose(fd);
        for (integer phase = 0; phase < 3; phase = phase+1) begin
            checking_r = 1'b0;
            freeze_r = 1'b1;
            send_row(0);
            if (phase != 0) send_row(1);
            if (phase == 2) wait (sample_valid_o);
            else repeat (4) @(negedge clk_i);
            gpu_stop_i = 1'b1;
            repeat (3) @(negedge clk_i);
            if (!idle_o || sample_valid_o || pair_ready_o)
                $fatal(1, "perspective did not discard stopped work");
            gpu_stop_i = 1'b0;
            freeze_r = 1'b0;
            repeat (3) @(negedge clk_i);
            sent = 0;
            received = 0;
            checking_r = 1'b1;
            send_row(0);
            send_row(1);
            while (received != 2) @(negedge clk_i);
            if (!idle_o) $fatal(1, "perspective restart did not drain");
        end
        $display("PASS perspective stop_phases=3 restart=no_stale_output");
        $finish;
    end
endmodule
