// Rectangle front: one-cycle vertex RAM, exact ordered job comparison (RC01-RC05).
module tb;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = !clk;
    reg start = 1'b0;
    reg [1:0] slot;
    reg [4:0] tile_x;
    reg [4:0] tile_y;
    reg [11:0] target_w;
    reg [11:0] target_h;
    reg scissor_en;
    reg [11:0] scissor_x;
    reg [11:0] scissor_y;
    reg [11:0] scissor_w;
    reg [11:0] scissor_h;
    reg depth24;
    reg tex1;
    wire rd_en;
    wire [1:0] rd_slot;
    wire [1:0] rd_beat;
    reg [255:0] rd_data;
    wire job_we;
    wire [319:0] job_data;
    wire done;
    wire busy;
    reg [255:0] record [0:2];
    reg [319:0] expected [0:1];
    integer expected_count;
    integer got;
    integer total_jobs = 0;
    integer count;
    integer n;
    integer j;
    integer file;
    reg [319:0] field [0:17];
    string dir;

    edrv32_gpu2_tile_rect dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .flush_i(1'b0),
        .start_i(start),
        .start_slot_i(slot),
        .tile_x_i(tile_x),
        .tile_y_i(tile_y),
        .target_w_i(target_w),
        .target_h_i(target_h),
        .scissor_en_i(scissor_en),
        .scissor_x_i(scissor_x),
        .scissor_y_i(scissor_y),
        .scissor_w_i(scissor_w),
        .scissor_h_i(scissor_h),
        .depth24_i(depth24),
        .tex1_en_i(tex1),
        .vram_rd_en_o(rd_en),
        .vram_rd_slot_o(rd_slot),
        .vram_rd_beat_o(rd_beat),
        .vram_rd_data_i(rd_data),
        .job_we_o(job_we),
        .job_data_o(job_data),
        .done_o(done),
        .busy_o(busy)
    );

    always @(posedge clk) begin
        if (rd_en) begin
            if (rd_slot != slot) $fatal(1, "FAIL case=%0d slot=%0d expected=%0d t=%0t", n, rd_slot, slot, $time);
            rd_data <= record[rd_beat];
        end
        if (rst_n && job_we) begin
            if (got == expected_count) $fatal(1, "FAIL case=%0d extra job at %0t", n, $time);
            if (job_data !== expected[got])
                $fatal(1, "FAIL case=%0d job=%0d t=%0t got=%h expected=%h", n, got, $time, job_data, expected[got]);
            got = got + 1;
            total_jobs = total_jobs + 1;
        end
    end

    initial begin
        if (!$value$plusargs("DIR=%s", dir)) $fatal(1, "FAIL missing DIR");
        file = $fopen({dir, "/vectors.txt"}, "r");
        if ($fscanf(file, "%d", count) != 1) $fatal(1, "FAIL vector count");
        repeat (3) @(negedge clk);
        rst_n = 1'b1;
        for (n = 0; n < count; n = n + 1) begin
            for (j = 0; j < 18; j = j + 1) begin
                if ($fscanf(file, "%h", field[j]) != 1) $fatal(1, "FAIL vector %0d field %0d", n, j);
            end
            tile_x = field[0][4:0];
            tile_y = field[1][4:0];
            target_w = field[2][11:0];
            target_h = field[3][11:0];
            scissor_en = field[4][0];
            scissor_x = field[5][11:0];
            scissor_y = field[6][11:0];
            scissor_w = field[7][11:0];
            scissor_h = field[8][11:0];
            depth24 = field[9][0];
            tex1 = field[10][0];
            slot = field[11][1:0];
            record[0] = field[12][255:0];
            record[1] = field[13][255:0];
            record[2] = field[14][255:0];
            expected_count = int'(field[15]);
            expected[0] = field[16];
            expected[1] = field[17];
            got = 0;
            start = 1'b1;
            @(negedge clk);
            start = 1'b0;
            while (!done) @(negedge clk);
            if (got != expected_count) $fatal(1, "FAIL case=%0d jobs=%0d expected=%0d t=%0t", n, got, expected_count, $time);
            @(negedge clk);
        end
        $display("PASS rect %0d cases %0d jobs", count, total_jobs);
        $finish;
    end
endmodule
