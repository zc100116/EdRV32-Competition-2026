// File: tb.sv
// Spec: gpu-v2-spec 2.2-2.5/5/6; geometry package boundary test.
// Description: Byte-addressed DDR, R/AW/W/B delays, Python generation scoreboard (every
//              expected 32 B block written once per frame generation), stop drain checks
//              and D1/grid/clip throughput reports.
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
    reg expected_written [0:131071];
    reg [255:0] expected_words [0:131071];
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
    integer generation = 0;
    integer generation_stream;
    integer generation_count;
    integer generation_remaining = 0;
    reg generation_active = 0;
    integer frame_stream;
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
    integer cycles = 0;
    integer measure_cycles;
    integer measure_vertices;
    integer measure_vertex_cycles;
    integer profile_action = 0;
    integer attribute_ar = 0;
    integer attribute_beats = 0;
    integer index_beats = 0;
    integer profile_writes = 0;
    integer profile_committed = 0;
    integer middle_start;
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
        arready = !read_pending && (profile_action != 0 || random_state[0]);
        awready = !write_pending && !b_pending && (profile_action != 0 || random_state[1]);
        wready = write_pending && !b_pending && (profile_action != 0 || random_state[2]);
        rvalid = read_pending && read_delay == 0;
        rlast = read_left == 1;
        for (integer byte_index = 0; byte_index < 32; byte_index++)
            rdata[byte_index*8 +: 8] = memory[read_address + 32'(byte_index)];
        bvalid = b_pending && b_delay == 0;
    end
    always @(posedge clk) begin
        if (rst_n) begin
            cycles <= cycles + 1;
            if ($test$plusargs("PROGRESS") && cycles % 10000 == 0) begin
                $display("DBG clocks=%0d commands=%0d top=%0d draw=%0d writes=%0d lk=%b fe=%b en=%b sfu=%b post=%b va=%0d vb=%0d p=%0d vq=%0d vac=%0d vbc=%0d rec=%b",
                         cycles, commands, u_dut.state_r, u_dut.u_draw.g_state_r, writes,
                         u_dut.u_draw.lookup_busy_w, u_dut.u_draw.fetch_idle_w,
                         u_dut.u_draw.engine_idle_w, u_dut.u_draw.sfu_idle_w,
                         u_dut.u_draw.post_idle_w, u_dut.u_draw.u_post.va_state_r,
                         u_dut.u_draw.u_post.vb_state_r, u_dut.u_draw.u_post.p_state_r,
                         u_dut.u_draw.u_post.vq_count_r, u_dut.u_draw.u_post.va_count_r,
                         u_dut.u_draw.u_post.vb_count_r, u_dut.u_draw.rec_idle_w);
                $display("LK run=%b idx=%b ls=%0d q=%0d set=%b miss=%b mc=%0d head=%0d pv=%b pos=%0d cnt=%0d avail=%0d bc=%0d own=%0d", u_dut.u_draw.u_lookup.run_r, u_dut.u_draw.u_lookup.idx_valid_r, u_dut.u_draw.u_lookup.lstate_r, u_dut.u_draw.u_lookup.q_count_r, u_dut.u_draw.u_lookup.q_settle_r, u_dut.u_draw.u_lookup.miss_valid_r, u_dut.u_draw.u_lookup.miss_count_r, u_dut.u_draw.u_lookup.head_miss_w, u_dut.u_draw.prim_valid_w, u_dut.u_draw.u_lookup.pos_r, u_dut.u_draw.u_lookup.count_r, u_dut.u_draw.u_lookup.buf_avail_r, u_dut.u_draw.u_lookup.buf_count_r, u_dut.u_draw.owner_count_r);
                $fflush();
            end
            if (profile_action != 0) begin
                if (wvalid && wready) profile_writes++;
                if (rvalid && rready && u_dut.u_draw.owner_head_w) attribute_beats++;
                if (rvalid && rready && !u_dut.u_draw.owner_head_w) index_beats++;
                if (arvalid && arready && u_dut.u_draw.ar_fetch_w) attribute_ar++;
                if (u_dut.u_draw.rec_commit_w) begin
                    profile_committed++;
                    if (profile_action == 4 && profile_committed == 64) middle_start = cycles;
                    if (profile_action == 4 && profile_committed == 320)
                        $display("D1 full middle256 clocks=%0d clocks_per_vertex=%f",
                                 cycles - middle_start, $itor(cycles - middle_start) / 256.0);
                end
            end
            // Slot publication and the following FRAME_BEGIN may share this edge.
            if (slot_valid && generation_remaining != 0)
                $fatal(1, "slot ready with expected bytes remaining: %0d", generation_remaining);
            if (command_valid && command_ready && command_data[7:0] == 8'h10) begin
                if (generation_active && generation_remaining != 0)
                    $fatal(1, "FRAME_BEGIN with unwritten prior generation: %0d", generation_remaining);
                for (integer word_index = 0; word_index < 131072; word_index++) begin
                    written[word_index] = 0;
                    expected_written[word_index] = 0;
                end
                generation_stream = $fopen($sformatf("%s/generation%0d.txt", path, generation), "r");
                if (generation_stream == 0) $fatal(1, "missing generation %0d", generation);
                scan = $fscanf(generation_stream, "%h\n", generation_count);
                if (scan != 1) $fatal(1, "bad generation count");
                generation_remaining = generation_count;
                for (integer word_index = 0; word_index < generation_count; word_index++) begin
                    scan = $fscanf(generation_stream, "%h %h\n", expected_address, expected_data);
                    if (scan != 2) $fatal(1, "bad generation word");
                    expected_written[expected_address >> 5] = 1;
                    expected_words[expected_address >> 5] = expected_data;
                end
                $fclose(generation_stream);
                generation++;
                generation_active = 1;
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
                read_delay <= profile_action != 0 ? 20 : 5;
                reads <= reads + 1;
            end
            if (read_delay != 0) read_delay <= read_delay - 1;
            if (rvalid && rready) begin
                read_address <= read_address + 32;
                read_left <= read_left - 1;
                read_delay <= profile_action != 0 ? 0 : random_state[1] ? 2 : 0;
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
                if (!generation_active || !expected_written[write_address >> 5])
                    $fatal(1, "unexpected geometry write %h data %h", write_address, wdata);
                expected_data = expected_words[write_address >> 5];
                if (wdata !== expected_data)
                    $fatal(1, "write%0d addr=%h data expected=%h actual=%h",
                           writes, write_address, expected_data, wdata);
                if (written[write_address >> 5]) $fatal(1, "record/block rewritten in one frame");
                written[write_address >> 5] <= 1;
                for (integer byte_index = 0; byte_index < 32; byte_index++)
                    memory[write_address + 32'(byte_index)] <= wdata[byte_index*8 +: 8];
                writes <= writes + 1;
                generation_remaining--;
                write_address <= write_address + 32;
                write_left <= write_left - 1;
                if (wlast) begin
                    write_pending <= 0;
                    b_pending <= 1;
                    b_delay <= profile_action != 0 ? 20 : 9;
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
        frame_stream = $fopen({path, "/frames.txt"}, "r");
        command_stream = $fopen({path, "/commands.txt"}, "r");
        if (frame_stream == 0 || command_stream == 0) $fatal(1, "cannot open model fixtures");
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
            if (action >= 4 && action <= 7) begin
                attribute_ar = 0;
                attribute_beats = 0;
                index_beats = 0;
                profile_writes = 0;
                profile_committed = 0;
                profile_action = action;
                measure_cycles = cycles;
                measure_vertices = transformed;
                measure_vertex_cycles = vertex_cycles;
                while (!command_ready) @(negedge clk);
                $display("BENCH action=%0d clocks=%0d vertices=%0d clocks_per_vertex=%f vertex_active=%0d records=%0d",
                         action, cycles - measure_cycles, transformed - measure_vertices,
                         $itor(cycles - measure_cycles) / $itor(transformed - measure_vertices),
                         vertex_cycles - measure_vertex_cycles, profile_committed);
                if (action == 7)
                    $display("CLIP_HALF triangles=32 near_crossing=16 clocks=%0d clocks_per_primitive=%f",
                             cycles - measure_cycles, $itor(cycles - measure_cycles) / 32.0);
                $display("PROFILE action=%0d attribute_ar=%0d attribute_beats=%0d index_beats=%0d write_beats=%0d",
                         action, attribute_ar, attribute_beats, index_beats, profile_writes);
                profile_action = 0;
            end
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
                repeat (3) @(negedge clk);
                stop = 0;
            end
        end
        while (!idle || !command_ready) @(negedge clk);
        repeat (3) @(negedge clk);
        if (generation_remaining != 0 || !$feof(frame_stream))
            $fatal(1, "missing expected writes/frames");
        $display("PASS gpu2_geom commands=%0d frames=%0d writes=%0d reads=%0d",
                 commands, frames, writes, reads);
        $display("PERF transformed=%0d input_misses=%0d triangles=%0d references=%0d vertex_cycles=%0d",
                 transformed, input_misses, triangles, references, vertex_cycles);
        $finish;
    end
endmodule
