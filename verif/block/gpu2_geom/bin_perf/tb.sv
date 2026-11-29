// File: tb.sv
// Spec: gpu-v2-spec2.3; approved G2-05 B bin throughput comparison.
// Description: Identical model items and block bytes, fixed uncontended DDR handshake.
// Clock domain: clk_gpu.
module tb_bin_perf;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0;
    reg begin_valid = 0;
    wire begin_ready;
    reg append_valid = 0;
    wire append_ready;
    reg [7:0] tile;
    reg [95:0] item;
    reg [31:0] pixel;
    reg seal_valid = 0;
    wire seal_ready;
    wire done;
    wire awvalid;
    wire [31:0] awaddr;
    wire [3:0] awlen;
    wire wvalid;
    wire [255:0] wdata;
    wire [31:0] wstrb;
    wire wlast;
    reg bvalid = 0;
    wire bready;
    wire quiet;
    wire idle;
    edrv32_gpu2_geom_bin u_bin (
        .clk_i(clk), .rst_n_i(rst_n),
        .begin_valid_i(begin_valid), .begin_ready_o(begin_ready),
        .begin_base_i(32'h100000), .begin_tiles_i(8'd4),
        .append_valid_i(append_valid), .append_ready_o(append_ready),
        .append_tile_i(tile), .append_item_i(item), .append_pixel_i(pixel),
        .seal_valid_i(seal_valid), .seal_ready_o(seal_ready), .done_o(done),
        .gwr_awvalid_o(awvalid), .gwr_awready_i(1'b1),
        .gwr_awaddr_o(awaddr), .gwr_awlen_o(awlen),
        .gwr_wvalid_o(wvalid), .gwr_wready_i(1'b1),
        .gwr_wdata_o(wdata), .gwr_wstrb_o(wstrb), .gwr_wlast_o(wlast),
        .gwr_bvalid_i(bvalid), .gwr_bready_o(bready), .gwr_bresp_i(2'b0),
        .gpu_stop_i(1'b0), .quiet_o(quiet), .idle_o(idle)
    );
    integer cycle = 0;
    integer writes = 0;
    integer write_stream;
    integer scan;
    integer expected_writes;
    reg [31:0] write_address;
    reg [2:0] write_left;
    reg [31:0] expected_address;
    reg [255:0] expected_data;
    always @(negedge clk) cycle++;
    always @(posedge clk) begin
        if (rst_n) begin
            if (bvalid && bready) bvalid <= 0;
            if (awvalid) begin
                if (awlen != 1) $fatal(1, "bin burst length");
                write_address <= awaddr;
                write_left <= 2;
            end
            if (wvalid) begin
                scan = $fscanf(write_stream, "%h %h\n", expected_address, expected_data);
                if (scan != 2 || write_address !== expected_address || wdata !== expected_data)
                    $fatal(1, "bin write%0d addr%h/%h data%h/%h", writes,
                        write_address, expected_address, wdata, expected_data);
                if (wstrb != 32'hffffffff || wlast != (write_left == 1))
                    $fatal(1, "bin write qualifiers");
                write_address <= write_address + 32;
                write_left <= write_left - 1;
                writes++;
                if (wlast) bvalid <= 1;
            end
        end
    end
    integer event_stream;
    integer events;
    integer accepted;
    integer initial_class;
    integer latency;
    integer hist_n [0:11];
    integer hist_sum [0:11];
    integer hist_min [0:11];
    integer hist_max [0:11];
    string path;
    initial begin
        if (!$value$plusargs("DATA=%s", path)) $fatal(1, "missing DATA");
        event_stream = $fopen({path, "/events.txt"}, "r");
        write_stream = $fopen({path, "/writes.txt"}, "r");
        scan = $fscanf(event_stream, "%d\n", events);
        scan = $fscanf(write_stream, "%d\n", expected_writes);
        for (integer c = 0; c < 12; c++) begin
            hist_n[c] = 0;
            hist_sum[c] = 0;
            hist_min[c] = 2147483647;
            hist_max[c] = 0;
        end
        repeat (3) @(negedge clk);
        rst_n = 1;
        begin_valid = 1;
        do @(posedge clk); while (!begin_ready);
        @(negedge clk);
        begin_valid = 0;
        do @(posedge clk); while (!done);
        for (integer number = 0; number < events; number++) begin
            @(negedge clk);
            scan = $fscanf(event_stream, "%h %h %h\n", tile, item, pixel);
            if (scan != 3) $fatal(1, "bad bin event%0d", number);
            append_valid = 1;
            do @(posedge clk); while (!append_ready);
            accepted = cycle;
            @(negedge clk);
            append_valid = 0;
            while (u_bin.state_r != 3) @(negedge clk);
            initial_class = 2 * int'(u_bin.count_r)
                + int'(item[29:27] < 3 && (!u_bin.pixel_valid_r || u_bin.pixel_r != pixel));
            do @(posedge clk); while (!done);
            if (!append_ready) $fatal(1, "bin completed without recovering append capacity");
            latency = cycle - accepted;
            hist_n[initial_class]++;
            hist_sum[initial_class] += latency;
            if (latency < hist_min[initial_class]) hist_min[initial_class] = latency;
            if (latency > hist_max[initial_class]) hist_max[initial_class] = latency;
        end
        @(negedge clk);
        seal_valid = 1;
        do @(posedge clk); while (!seal_ready);
        @(negedge clk);
        seal_valid = 0;
        do @(posedge clk); while (!done);
        if (writes != expected_writes || !quiet || !idle || bvalid)
            $fatal(1, "bin seal incomplete writes%0d/%0d", writes, expected_writes);
        for (integer c = 0; c < 12; c++)
            if (hist_n[c] != 0)
                $display("BIN_PERF count=%0d state=%0d n=%0d sum=%0d min=%0d max=%0d",
                    c / 2, c % 2, hist_n[c], hist_sum[c], hist_min[c], hist_max[c]);
        $display("PASS bin %0d requests %0d model DDR beats", events, writes);
        $finish;
    end
    initial begin
        #1000000;
        $fatal(1, "bin benchmark timeout");
    end
endmodule
