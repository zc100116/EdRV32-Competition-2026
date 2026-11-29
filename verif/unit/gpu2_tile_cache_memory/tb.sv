// File: tb.sv
// Spec: gpu-v2-testplan VT13, cache RAM images and independent banks/ways.
// Description: Full-capacity writes, overwrite, dual lookup, both layouts and tag-only clear.
// Clock domain: simulated clk_gpu.
module tb #(
    parameter CACHE_KIB = 64
);
    localparam SETS = CACHE_KIB*1024/(64*4);
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg query_valid_r = 1'b0;
    reg [79:0] data_read_set_r;
    reg [15:0] data_read_way_r;
    reg [15:0] data_read_word_r;
    wire [7:0] read_valid_o;
    wire [255:0] read_data_o;
    reg fill_valid_i = 1'b0;
    reg [9:0] fill_set_i;
    reg [1:0] fill_way_i;
    reg fill_layout_i;
    reg fill_beat_i;
    reg [255:0] fill_data_i;
    edrv32_gpu2_tile_cache_data #(
        .CACHE_KIB(CACHE_KIB)
    ) u_data (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .read_valid_i(query_valid_r ? 8'hff : 8'b0),
        .read_set_i(data_read_set_r),
        .read_way_i(data_read_way_r),
        .read_word_i(data_read_word_r),
        .read_valid_o(read_valid_o),
        .read_data_o(read_data_o),
        .fill_valid_i(fill_valid_i),
        .fill_set_i(fill_set_i),
        .fill_way_i(fill_way_i),
        .fill_layout_i(fill_layout_i),
        .fill_beat_i(fill_beat_i),
        .fill_data_i(fill_data_i)
    );
    reg [9:0] write_set_i;
    reg [3:0] write_way_i = 4'b0;
    reg [19:0] write_data_i;
    reg fifo_write_i = 1'b0;
    reg [1:0] fifo_data_i;
    reg [19:0] tag_read_set_r;
    wire [159:0] read_tags_o;
    reg [9:0] fifo_set_i;
    wire [1:0] fifo_data_o;
    edrv32_gpu2_tile_cache_tags #(
        .CACHE_KIB(CACHE_KIB)
    ) u_tags (
        .clk_i(clk_i),
        .write_set_i(write_set_i),
        .write_way_i(write_way_i),
        .write_data_i(write_data_i),
        .fifo_write_i(fifo_write_i),
        .fifo_data_i(fifo_data_i),
        .read_set_i(tag_read_set_r),
        .read_tags_o(read_tags_o),
        .fifo_set_i(fifo_set_i),
        .fifo_data_o(fifo_data_o)
    );
    reg [255:0] expected_data_r;
    reg [159:0] expected_tags_r;
    reg [1:0] expected_fifo_r;
    integer cycle = 0;
    integer checked = 0;
    always @(posedge clk_i) begin
        cycle = cycle+1;
        if (cycle > 200000) $fatal(1, "cache memory timeout");
        if (rst_n_i) begin
            #1;
            if (read_valid_o !== (query_valid_r ? 8'hff : 8'b0))
                $fatal(1, "cache data read validity");
            if (query_valid_r) begin
                if (read_data_o !== expected_data_r)
                    $fatal(1, "cache data kib=%0d index=%0d got=%h expected=%h t=%0t",
                        CACHE_KIB, checked, read_data_o, expected_data_r, $time);
                if (read_tags_o !== expected_tags_r || fifo_data_o !== expected_fifo_r)
                    $fatal(1, "cache tags kib=%0d index=%0d got=%h/%h expected=%h/%h t=%0t",
                        CACHE_KIB, checked, read_tags_o, fifo_data_o,
                        expected_tags_r, expected_fifo_r, $time);
                checked = checked+1;
            end
        end
    end
    integer fd;
    integer fields;
    integer fills;
    integer reads_before;
    integer reads_after;
    reg [255:0] beat0_r;
    reg [255:0] beat1_r;
    task run_reads(input integer count);
        begin
            for (integer index = 0; index < count; index = index+1) begin
                fields = $fscanf(fd, "%h %h %h %h %h %h %h %h", data_read_set_r,
                    data_read_way_r, data_read_word_r, expected_data_r, tag_read_set_r,
                    expected_tags_r, fifo_set_i, expected_fifo_r);
                if (fields != 8) $fatal(1, "missing cache memory read %0d", index);
                query_valid_r = 1'b1;
                @(negedge clk_i);
                if (index % 23 == 22) begin
                    query_valid_r = 1'b0;
                    @(negedge clk_i);
                end
            end
            query_valid_r = 1'b0;
        end
    endtask
    initial begin
        fd = $fopen($sformatf("build/grt/cache_memory/vectors%0d.txt", CACHE_KIB), "r");
        if (fd == 0) $fatal(1, "missing cache memory vectors");
        fields = $fscanf(fd, "%d %d %d", fills, reads_before, reads_after);
        if (fields != 3) $fatal(1, "missing cache memory counts");
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        for (integer line = 0; line < fills; line = line+1) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h", fill_set_i, fill_way_i,
                fill_layout_i, beat0_r, beat1_r, write_data_i);
            if (fields != 6) $fatal(1, "missing cache fill %0d", line);
            fill_beat_i = 1'b0;
            fill_data_i = beat0_r;
            fill_valid_i = 1'b1;
            @(negedge clk_i);
            if (line % 11 == 10) begin
                fill_valid_i = 1'b0;
                @(negedge clk_i);
            end
            fill_valid_i = 1'b1;
            fill_beat_i = 1'b1;
            fill_data_i = beat1_r;
            write_set_i = fill_set_i;
            write_way_i = 4'b1 << fill_way_i;
            fifo_write_i = 1'b1;
            fifo_data_i = fill_way_i+2'd1;
            @(negedge clk_i);
            fill_valid_i = 1'b0;
            write_way_i = 4'b0;
            fifo_write_i = 1'b0;
        end
        run_reads(reads_before);
        // Invalidation touches control tables, not the texture data array.
        for (integer index = 0; index < SETS; index = index+1) begin
            write_set_i = index[9:0];
            write_way_i = 4'hf;
            write_data_i = 20'b0;
            fifo_write_i = 1'b1;
            fifo_data_i = 2'b0;
            @(negedge clk_i);
        end
        write_way_i = 4'b0;
        fifo_write_i = 1'b0;
        run_reads(reads_after);
        if (checked != reads_before+reads_after) $fatal(1, "cache memory lost reads");
        $display("PASS cache_memory=%0dKiB fills=%0d lookups=%0d dual_tags/FIFO/data_clear=ok II=1",
            CACHE_KIB, fills, checked*8);
        $finish;
    end
endmodule
