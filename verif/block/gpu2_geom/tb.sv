// File: tb.sv
// Spec: gpu-v2-spec 2.2-2.5/5/6; geometry package boundary test.
// Description: Byte-addressed DDR, independent R/AW/W/B delays and Python write-order scoreboard.
// Clock domain: clk_gpu.
module tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0;
    reg command_valid = 0;
    wire command_ready;
    reg [255:0] command_data;
    wire slot_valid;
    wire slot;
    wire idle;
    reg stop = 0;
    wire quiet;
    wire [19:0] perf;
    wire arvalid;
    reg arready = 0;
    wire [31:0] araddr;
    wire [3:0] arlen;
    reg rvalid = 0;
    wire rready;
    reg [255:0] rdata;
    reg rlast;
    wire awvalid;
    reg awready = 0;
    wire [31:0] awaddr;
    wire [3:0] awlen;
    wire wvalid;
    reg wready = 0;
    wire [255:0] wdata;
    wire [31:0] wstrb;
    wire wlast;
    reg bvalid = 0;
    wire bready;
    reg [7:0] memory [0:4194303];
    reg written [0:131071];
    reg read_pending = 0;
    reg [31:0] read_address;
    reg [4:0] read_left;
    integer read_delay = 0;
    reg write_pending = 0;
    reg [31:0] write_address;
    reg [4:0] write_left;
    reg b_pending = 0;
    integer b_delay = 0;
    reg [31:0] random_state = 32'h20261129;
    integer writes = 0;
    integer frames = 0;
    integer reads = 0;
    integer write_stream;
    integer frame_stream;
    integer area_stream;
    integer area_scan;
    integer area_count = 0;
    reg [36:0] expected_area;
    integer scan;
    integer frame_scan;
    integer expected_count;
    reg expected_slot;
    reg [31:0] expected_address;
    reg [255:0] expected_data;
    integer command_stream;
    integer command_scan;
    integer action;
    integer commands = 0;
    integer input_misses = 0;
    integer transformed = 0;
    integer triangles = 0;
    integer references = 0;
    integer vertex_cycles = 0;
    integer cache_lookups = 0;
    integer cache_hits = 0;
    string path;
    edrv32_gpu2_geom u_dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .gcmd_valid_i(command_valid),
        .gcmd_ready_o(command_ready),
        .gcmd_data_i(command_data),
        .geom_slot_ready_valid_o(slot_valid),
        .geom_slot_ready_slot_o(slot),
        .geom_idle_o(idle),
        .grd_arvalid_o(arvalid),
        .grd_arready_i(arready),
        .grd_araddr_o(araddr),
        .grd_arlen_o(arlen),
        .grd_rvalid_i(rvalid),
        .grd_rready_o(rready),
        .grd_rdata_i(rdata),
        .grd_rresp_i(2'b0),
        .grd_rlast_i(rlast),
        .gwr_awvalid_o(awvalid),
        .gwr_awready_i(awready),
        .gwr_awaddr_o(awaddr),
        .gwr_awlen_o(awlen),
        .gwr_wvalid_o(wvalid),
        .gwr_wready_i(wready),
        .gwr_wdata_o(wdata),
        .gwr_wstrb_o(wstrb),
        .gwr_wlast_o(wlast),
        .gwr_bvalid_i(bvalid),
        .gwr_bready_o(bready),
        .gwr_bresp_i(2'b0),
        .gpu_stop_i(stop),
        .geom_quiet_o(quiet),
        .perf_geom_o(perf)
    );
    always @(negedge clk) begin
        random_state = {random_state[30:0], random_state[31] ^ random_state[21]
                        ^ random_state[1] ^ random_state[0]};
        arready = !read_pending && random_state[0];
        awready = !write_pending && !b_pending && random_state[1];
        wready = write_pending && !b_pending && random_state[2];
        rvalid = read_pending && read_delay == 0;
        rlast = read_left == 1;
        for (integer byte_index = 0; byte_index < 32; byte_index++)
            rdata[byte_index*8 +: 8] = memory[read_address + 32'(byte_index)];
        bvalid = b_pending && b_delay == 0;
    end
    always @(posedge clk) begin
        if (rst_n) begin
            if (u_dut.u_draw.area_valid_w && u_dut.u_draw.state_r == 7'd45) begin
                area_scan = $fscanf(area_stream, "%h\n", expected_area);
                if (area_scan != 1 || u_dut.u_draw.area_value_w !== expected_area)
                    $fatal(1, "area%0d expected=%h actual=%h", area_count,
                           expected_area, u_dut.u_draw.area_value_w);
                area_count <= area_count + 1;
            end
            if (u_dut.u_draw.index_result_valid_w && u_dut.u_draw.state_r == 7'd12) begin
                cache_lookups <= cache_lookups + 1;
                if (u_dut.u_draw.index_hit_w) cache_hits <= cache_hits + 1;
            end
            input_misses <= input_misses + {28'b0, perf[19:16]};
            transformed <= transformed + {28'b0, perf[3:0]};
            triangles <= triangles + {28'b0, perf[7:4]};
            references <= references + {28'b0, perf[11:8]};
            vertex_cycles <= vertex_cycles + {28'b0, perf[15:12]};
            if (arvalid && arready) begin
                if (stop) $fatal(1, "new AR during stop");
                if (araddr[4:0] != 0) $fatal(1, "unaligned AR");
                read_pending <= 1;
                read_address <= araddr;
                read_left <= {1'b0, arlen} + 5'd1;
                read_delay <= 5;
                reads <= reads + 1;
            end
            if (read_delay != 0) read_delay <= read_delay - 1;
            if (rvalid && rready) begin
                read_address <= read_address + 32;
                read_left <= read_left - 1;
                read_delay <= random_state[1] ? 2 : 0;
                if (rlast) read_pending <= 0;
            end
            if (awvalid && awready) begin
                if (stop) $fatal(1, "new AW during stop");
                if (awaddr[4:0] != 0) $fatal(1, "unaligned AW");
                write_pending <= 1;
                write_address <= awaddr;
                write_left <= {1'b0, awlen} + 5'd1;
            end
            if (wvalid && wready) begin
                if (wstrb !== 32'hffffffff) $fatal(1, "partial geometry write");
                if (wlast !== (write_left == 1)) $fatal(1, "bad WLAST");
                scan = $fscanf(write_stream, "%h %h\n", expected_address, expected_data);
                if (scan != 2) $fatal(1, "unexpected geometry write %h", write_address);
                if (write_address !== expected_address || wdata !== expected_data)
                    $fatal(1, "write%0d addr expected=%h actual=%h data expected=%h actual=%h",
                           writes, expected_address, write_address, expected_data, wdata);
                if (written[write_address >> 5]) $fatal(1, "record/block rewritten in one frame");
                written[write_address >> 5] <= 1;
                for (integer byte_index = 0; byte_index < 32; byte_index++)
                    memory[write_address + 32'(byte_index)] <= wdata[byte_index*8 +: 8];
                writes <= writes + 1;
                write_address <= write_address + 32;
                write_left <= write_left - 1;
                if (wlast) begin
                    write_pending <= 0;
                    b_pending <= 1;
                    b_delay <= 9;
                end
            end
            if (b_delay != 0) b_delay <= b_delay - 1;
            if (bvalid && bready) b_pending <= 0;
            if (slot_valid) begin
                frame_scan = $fscanf(frame_stream, "%h %h\n", expected_count, expected_slot);
                if (frame_scan != 2 || writes != expected_count || slot !== expected_slot)
                    $fatal(1, "slot publication frame%0d writes=%0d expected=%0d slot=%b/%b",
                           frames, writes, expected_count, slot, expected_slot);
                if (write_pending || b_pending || read_pending)
                    $fatal(1, "slot ready before bus completion");
                for (integer block_index = 0; block_index < 131072; block_index++)
                    written[block_index] = 0;
                frames <= frames + 1;
            end
            if (idle && (read_pending || write_pending || b_pending))
                $fatal(1, "geom_idle before work completion");
        end
    end
    initial begin
        if (!$value$plusargs("DATA=%s", path)) $fatal(1, "missing DATA");
        for (integer byte_index = 0; byte_index < 4194304; byte_index++) memory[byte_index] = 0;
        for (integer block_index = 0; block_index < 131072; block_index++) written[block_index] = 0;
        $readmemh({path, "/input.hex"}, memory);
        write_stream = $fopen({path, "/writes.txt"}, "r");
        frame_stream = $fopen({path, "/frames.txt"}, "r");
        area_stream = $fopen({path, "/areas.txt"}, "r");
        command_stream = $fopen({path, "/commands.txt"}, "r");
        if (write_stream == 0 || frame_stream == 0 || command_stream == 0 || area_stream == 0)
            $fatal(1, "cannot open model fixtures");
        repeat (4) @(negedge clk);
        rst_n = 1;
        while (!$feof(command_stream)) begin
            command_scan = $fscanf(command_stream, "%h %h\n", action, command_data);
            if (command_scan != 2) $fatal(1, "bad command fixture");
            command_valid = 1;
            do @(posedge clk); while (!command_ready);
            @(negedge clk);
            command_valid = 0;
            commands++;
            if (action == 2 || action == 3) begin
                if (action == 2) begin
                    do @(posedge clk); while (!(arvalid && arready));
                end else begin
                    do @(posedge clk); while (!(awvalid && awready));
                end
                @(negedge clk);
                stop = 1;
                repeat (3) @(negedge clk);
                while (!quiet) @(negedge clk);
                if (read_pending || write_pending || b_pending) $fatal(1, "early quiet");
                for (integer block_index = 0; block_index < 131072; block_index++)
                    written[block_index] = 0;
                repeat (3) @(negedge clk);
                stop = 0;
            end
        end
        while (!idle || !command_ready) @(negedge clk);
        repeat (3) @(negedge clk);
        if (!$feof(write_stream) || !$feof(frame_stream)) $fatal(1, "missing expected writes/frames");
        if (!$feof(area_stream)) $fatal(1, "missing expected areas");
        $display("PASS gpu2_geom commands=%0d frames=%0d writes=%0d reads=%0d",
                 commands, frames, writes, reads);
        $display("PERF transformed=%0d input_misses=%0d triangles=%0d references=%0d vertex_cycles=%0d",
                 transformed, input_misses, triangles, references, vertex_cycles);
        $display("CACHE lookups=%0d hits=%0d hit_rate=%f", cache_lookups, cache_hits,
                 100.0 * $itor(cache_hits) / $itor(cache_lookups));
        $display("AREA exact signed37 checks=%0d", area_count);
        $finish;
    end
    initial begin
        #200000000;
        $fatal(1, "package timeout state=%0d draw_state=%0d", u_dut.state_r, u_dut.u_draw.state_r);
    end
endmodule
