// File: tb.sv
// Spec: gpu-v2-spec 2.2-2.5/5/6; geometry package boundary test.
// Description: Byte-addressed DDR, independent R/AW/W/B delays and Python generation scoreboard.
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
    integer lookup_stream;
    integer lookup_scan;
    reg [31:0] expected_lookup_index;
    reg expected_lookup_hit;
    reg [5:0] expected_lookup_slot;
    integer epoch [0:63];
    integer completed_epoch [0:63];
    integer front_epoch [0:2];
    integer saved_epoch [0:1];
    integer queue_epoch [0:2][0:31][0:2];
    integer lifetime_checks = 0;
    integer cycles = 0;
    integer early_seals = 0;
    integer batches = 0;
    integer measure_cycles;
    integer measure_vertices;
    integer measure_vertex_cycles;
    integer measure_seals;
    integer measure_batches;
    integer measure_lookups;
    integer measure_hits;
    integer profile_action = 0;
    integer profile_batch = 0;
    integer state_clocks [0:62];
    integer batch_clocks [0:62];
    integer attribute_ar = 0;
    integer attribute_beats = 0;
    integer index_beats = 0;
    integer profile_writes = 0;
    integer front_clocks [0:31];
    integer frontend_active_cycles = 0;
    integer backend_active_cycles = 0;
    integer post_active_cycles = 0;
    integer victim_wait_cycles = 0;
    integer backend_math_issues = 0;
    integer vertex_math_stalls = 0;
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
    reg post_cache_pending = 0;
    reg [9:0] post_cache_descriptor;
    reg bin_measure_pending = 0;
    reg bin_measure_classified = 0;
    integer bin_measure_start;
    integer bin_measure_class;
    integer bin_latency_n [0:11];
    integer bin_latency_sum [0:11];
    integer bin_latency_min [0:11];
    integer bin_latency_max [0:11];
    integer bin_latency;
    always @(posedge clk) begin
        if (!rst_n || stop) bin_measure_pending <= 0;
        else begin
            if (u_dut.u_bin.append_w && profile_action >= 4) begin
                bin_measure_pending <= 1;
                bin_measure_classified <= 0;
                bin_measure_start = cycles;
            end
            if (bin_measure_pending && !bin_measure_classified && u_dut.u_bin.state_r == 3) begin
                bin_measure_class = 2 * int'(u_dut.u_bin.count_r)
                    + int'(u_dut.u_bin.item_r[29:27] < 3
                        && (!u_dut.u_bin.pixel_valid_r
                            || u_dut.u_bin.pixel_r != u_dut.u_bin.request_pixel_r));
                bin_measure_classified <= 1;
            end
            if (bin_measure_pending && u_dut.u_bin.done_o) begin
                bin_latency = cycles - bin_measure_start;
                bin_latency_n[bin_measure_class]++;
                bin_latency_sum[bin_measure_class] += bin_latency;
                if (bin_latency < bin_latency_min[bin_measure_class])
                    bin_latency_min[bin_measure_class] = bin_latency;
                if (bin_latency > bin_latency_max[bin_measure_class])
                    bin_latency_max[bin_measure_class] = bin_latency;
                bin_measure_pending <= 0;
            end
        end
    end
    always @(posedge clk) begin
        if (!rst_n || stop) post_cache_pending <= 0;
        else begin
            if (post_cache_pending) begin
                if (!u_dut.u_draw.u_post.raw_pending_r
                    || u_dut.u_draw.u_post.raw_descriptor_r !== post_cache_descriptor)
                    $fatal(1, "post accepted descriptor changed before its cache return");
                if (u_dut.u_draw.u_post.raw_fire_w)
                    post_cache_pending <= 0;
            end
            if (u_dut.u_draw.cache_read_accept_w && u_dut.u_draw.cache_read_client_w == 1) begin
                post_cache_pending <= 1;
                post_cache_descriptor <= u_dut.u_draw.u_post.raw_request_descriptor_w;
            end
        end
    end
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
                $display("DBG clocks=%0d commands=%0d top=%0d G=%0d F=%0d vertices=%0d q=%0d live=%b sealed=%b complete=%b ptr=%0d/%0d/%0d V=%b B=%0d post=%b cursor=%0d pack=%0d/%0d stream=%0d/%0d writes=%0d",
                         cycles, commands, u_dut.state_r, u_dut.u_draw.state_r,
                         u_dut.u_draw.u_front.state_r, u_dut.u_draw.u_front.vertices_r,
                         u_dut.u_draw.u_front.primitives_r, u_dut.u_draw.batch_live_w,
                         u_dut.u_draw.batch_sealed_w, u_dut.u_draw.batch_complete_w,
                         u_dut.u_draw.front_pointer_r, u_dut.u_draw.vertex_pointer_r,
                         u_dut.u_draw.backend_pointer_r, u_dut.u_draw.vertex_running_r,
                         u_dut.u_draw.backend_state_r, u_dut.u_draw.post_active_w,
                         u_dut.u_draw.u_post.selected_context_r, u_dut.u_draw.u_post.pack_context_r,
                         u_dut.u_draw.u_post.pack_state_r, u_dut.u_draw.u_post.stream_context_r,
                         u_dut.u_draw.u_post.stream_state_r, writes);
                $fflush();
            end
            if (profile_action != 0) begin
                state_clocks[u_dut.u_draw.backend_state_r]++;
                front_clocks[u_dut.u_draw.u_front.state_r]++;
                if (u_dut.u_draw.u_front.state_r != 0 && u_dut.u_draw.u_front.state_r != 1
                    && u_dut.u_draw.u_front.state_r != 24) frontend_active_cycles++;
                if (u_dut.u_draw.backend_running_r) backend_active_cycles++;
                if (u_dut.u_draw.post_active_w) post_active_cycles++;
                if (u_dut.u_draw.u_front.state_r == 8
                    && (u_dut.u_draw.u_front.victim_batches_w != 0
                        || u_dut.u_draw.u_front.partial_victim_w)) victim_wait_cycles++;
                backend_math_issues += int'(u_dut.u_draw.post_math_valid_w
                        && u_dut.u_draw.post_math_ready_w)
                    + int'(u_dut.u_draw.post_rcp_request_valid_w
                        && u_dut.u_draw.post_rcp_request_ready_w)
                    + int'(u_dut.u_draw.clip_math_valid_w && u_dut.u_draw.clip_math_ready_w);
                if (u_dut.u_draw.vertex_math_valid_w && !u_dut.u_draw.vertex_math_ready_w)
                    vertex_math_stalls++;
                if (arvalid && arready && u_dut.u_draw.u_front.state_r == 18) attribute_ar++;
                if (rvalid && rready && u_dut.u_draw.u_front.state_r == 19) attribute_beats++;
                if (rvalid && rready && u_dut.u_draw.u_front.state_r == 5) index_beats++;
                if (wvalid && wready) profile_writes++;
                if (u_dut.u_draw.post_committed_w && !u_dut.u_draw.post_source_clip_w) begin
                    profile_committed++;
                    if (profile_action == 4 && profile_committed == 64) middle_start = cycles;
                    if (profile_action == 4 && profile_committed == 320)
                        $display("D1 full middle256 clocks=%0d clocks_per_vertex=%f",
                                 cycles - middle_start, $itor(cycles - middle_start) / 256.0);
                end
            end
            if (!stop && u_dut.u_draw.front_seal_w) begin
                if (u_dut.u_draw.front_seal_vertices_w != 0) batches <= batches + 1;
                if (u_dut.u_draw.front_early_seal_w) early_seals <= early_seals + 1;
            end
            if (!u_dut.u_draw.u_clip.host_w && u_dut.u_draw.u_clip.write_enable_w
                && u_dut.u_draw.u_clip.write_addr_w[7:3] >= 5'd30)
                $fatal(1, "clipping overwrites a protected partial primitive snapshot");
            if (int'(u_dut.u_draw.u_math.vertex_vec_w) + int'(u_dut.u_draw.u_math.vertex_dp_w)
                + int'(u_dut.u_draw.u_math.vertex_short_w) + int'(u_dut.u_draw.u_math.vertex_sfu0_w)
                + int'(u_dut.u_draw.u_math.vertex_sfu1_w) > 1)
                $fatal(1, "vertex static schedule has coincident RF completions");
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
            if (u_dut.u_draw.front_start_w)
                for (integer entry_index = 0; entry_index < 64; entry_index++) begin
                    epoch[entry_index] = 0;
                    completed_epoch[entry_index] = 0;
                end
            if (u_dut.u_draw.area_valid_w && u_dut.u_draw.backend_state_r == 6'd45) begin
                area_scan = $fscanf(area_stream, "%h\n", expected_area);
                if (area_scan != 1 || u_dut.u_draw.area_value_w !== expected_area)
                    $fatal(1, "area%0d expected=%h actual=%h", area_count,
                           expected_area, u_dut.u_draw.area_value_w);
                area_count <= area_count + 1;
            end
            if (u_dut.u_draw.u_front.index_valid_w && u_dut.u_draw.u_front.state_r == 5'd7) begin
                cache_lookups <= cache_lookups + 1;
                if (u_dut.u_draw.u_front.index_hit_w) cache_hits <= cache_hits + 1;
                lookup_scan = $fscanf(lookup_stream, "%h %h %h\n", expected_lookup_index,
                                      expected_lookup_hit, expected_lookup_slot);
                if (lookup_scan != 3 || expected_lookup_index !== u_dut.u_draw.u_front.input_index_r
                    || expected_lookup_hit !== u_dut.u_draw.u_front.index_hit_w
                    || expected_lookup_slot !== (u_dut.u_draw.u_front.index_hit_w
                        ? u_dut.u_draw.u_front.index_slot_w : u_dut.u_draw.u_front.insert_slot_w))
                    $fatal(1, "FIFO lookup%0d expected index%0d hit%b slot%0d, actual index%0d hit%b slot%0d",
                           cache_lookups, expected_lookup_index, expected_lookup_hit, expected_lookup_slot,
                           u_dut.u_draw.u_front.input_index_r, u_dut.u_draw.u_front.index_hit_w,
                           u_dut.u_draw.u_front.index_hit_w ? u_dut.u_draw.u_front.index_slot_w
                           : u_dut.u_draw.u_front.insert_slot_w);
                if (u_dut.u_draw.u_front.index_hit_w)
                    front_epoch[u_dut.u_draw.u_front.vertex_r] = epoch[u_dut.u_draw.u_front.index_slot_w];
            end
            if (!stop && u_dut.u_draw.u_front.state_r == 5'd11) begin
                if (u_dut.u_draw.u_front.victim_batches_w != 0 || u_dut.u_draw.u_front.partial_victim_w)
                    $fatal(1, "FIFO insert overwrites a live unsaved primitive reference");
                epoch[u_dut.u_draw.u_front.miss_slot_r]++;
                front_epoch[u_dut.u_draw.u_front.vertex_r] = epoch[u_dut.u_draw.u_front.miss_slot_r];
            end
            if (u_dut.u_draw.front_save_read_valid_w && u_dut.u_draw.front_save_read_ready_w
                && u_dut.u_draw.front_save_field_w == 0) begin
                if (epoch[u_dut.u_draw.front_save_slot_w]
                    != completed_epoch[u_dut.u_draw.front_save_slot_w])
                    $fatal(1, "snapshot before vertex output/record metadata completion");
                saved_epoch[u_dut.u_draw.front_save_vertex_w] = epoch[u_dut.u_draw.front_save_slot_w];
            end
            if (!stop && u_dut.u_draw.u_front.state_r == 5'd13
                && u_dut.u_draw.u_front.stage_write_fire_w) begin
                for (integer vertex_index = 0; vertex_index < 3; vertex_index++)
                    queue_epoch[u_dut.u_draw.u_front.batch_r]
                        [u_dut.u_draw.u_front.primitives_r[4:0]][vertex_index] = front_epoch[vertex_index];
            end
            if (!stop && u_dut.u_draw.backend_state_r == 6'd3 && u_dut.u_draw.backend_read_w) begin
                if (!u_dut.u_draw.primitive_saved_w) begin
                    if (epoch[u_dut.u_draw.primitive_slot_w] != queue_epoch[u_dut.u_draw.backend_pointer_r]
                        [u_dut.u_draw.primitive_r[4:0]][u_dut.u_draw.emit_vertex_r])
                        $fatal(1, "cache generation changed before primitive consumption");
                end else if (saved_epoch[u_dut.u_draw.emit_vertex_r[0]]
                    != queue_epoch[u_dut.u_draw.backend_pointer_r]
                        [u_dut.u_draw.primitive_r[4:0]][u_dut.u_draw.emit_vertex_r])
                    $fatal(1, "partial primitive snapshot has the wrong generation");
                lifetime_checks <= lifetime_checks + 1;
            end
            if (u_dut.u_draw.post_committed_w && !u_dut.u_draw.post_source_clip_w)
                completed_epoch[u_dut.u_draw.post_metadata_slot_w] =
                    epoch[u_dut.u_draw.post_metadata_slot_w];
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
                    $fatal(1, "unexpected geometry write %h", write_address);
                expected_data = expected_words[write_address >> 5];
                if (wdata !== expected_data)
                    $fatal(1, "write%0d addr expected=%h actual=%h data expected=%h actual=%h",
                           writes, write_address, write_address, expected_data, wdata);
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
                    b_delay <= profile_action != 0 ? 0 : 9;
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
        for (integer latency_class = 0; latency_class < 12; latency_class++) begin
            bin_latency_n[latency_class] = 0;
            bin_latency_sum[latency_class] = 0;
            bin_latency_min[latency_class] = 2147483647;
            bin_latency_max[latency_class] = 0;
        end
        for (integer byte_index = 0; byte_index < 4194304; byte_index++) memory[byte_index] = 0;
        for (integer block_index = 0; block_index < 131072; block_index++) written[block_index] = 0;
        $readmemh({path, "/input.hex"}, memory);
        frame_stream = $fopen({path, "/frames.txt"}, "r");
        area_stream = $fopen({path, "/areas.txt"}, "r");
        lookup_stream = $fopen({path, "/lookups.txt"}, "r");
        command_stream = $fopen({path, "/commands.txt"}, "r");
        if (lookup_stream == 0 || frame_stream == 0 || command_stream == 0 || area_stream == 0)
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
            if (action >= 4 && action <= 7) begin
                for (integer state_index = 0; state_index < 63; state_index++) begin
                    state_clocks[state_index] = 0;
                    batch_clocks[state_index] = 0;
                end
                for (integer state_index = 0; state_index < 32; state_index++)
                    front_clocks[state_index] = 0;
                frontend_active_cycles = 0;
                backend_active_cycles = 0;
                post_active_cycles = 0;
                victim_wait_cycles = 0;
                backend_math_issues = 0;
                vertex_math_stalls = 0;
                profile_committed = 0;
                profile_batch = 0;
                attribute_ar = 0;
                attribute_beats = 0;
                index_beats = 0;
                profile_writes = 0;
                profile_action = action;
                measure_cycles = cycles;
                measure_vertices = transformed;
                measure_vertex_cycles = vertex_cycles;
                measure_seals = early_seals;
                measure_batches = batches;
                measure_lookups = cache_lookups;
                measure_hits = cache_hits;
                while (!command_ready) @(negedge clk);
                $display("BENCH action=%0d clocks=%0d vertices=%0d clocks_per_vertex=%f vertex_active=%0d early_seals=%0d batches=%0d lookups=%0d hits=%0d",
                         action, cycles - measure_cycles, transformed - measure_vertices,
                         $itor(cycles - measure_cycles) / $itor(transformed - measure_vertices),
                         vertex_cycles - measure_vertex_cycles, early_seals - measure_seals,
                         batches - measure_batches, cache_lookups - measure_lookups,
                         cache_hits - measure_hits);
                $display("STAGES action=%0d front=%0d vertex=%0d backend=%0d post=%0d victim_wait=%0d bg_issues=%0d vertex_math_stalls=%0d",
                         action, frontend_active_cycles, vertex_cycles - measure_vertex_cycles,
                         backend_active_cycles, post_active_cycles, victim_wait_cycles,
                         backend_math_issues, vertex_math_stalls);
                if (action == 7)
                    $display("CLIP_HALF triangles=32 near_crossing=16 clocks=%0d clocks_per_primitive=%f",
                             cycles - measure_cycles, $itor(cycles - measure_cycles) / 32.0);
                $write("PROFILE action=%0d attribute_ar=%0d attribute_beats=%0d index_beats=%0d write_beats=%0d Bstates=",
                       action, attribute_ar, attribute_beats, index_beats, profile_writes);
                for (integer state_index = 0; state_index < 63; state_index++)
                    $write(" %0d:%0d", state_index, state_clocks[state_index]);
                $write(" Fstates=");
                for (integer state_index = 0; state_index < 32; state_index++)
                    $write(" %0d:%0d", state_index, front_clocks[state_index]);
                $write("\n");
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
        if (!$feof(lookup_stream)) $fatal(1, "missing FIFO lookup events");
        if (!$feof(area_stream)) $fatal(1, "missing expected areas");
        $display("PASS gpu2_geom commands=%0d frames=%0d writes=%0d reads=%0d",
                 commands, frames, writes, reads);
        $display("PERF transformed=%0d input_misses=%0d triangles=%0d references=%0d vertex_cycles=%0d",
                 transformed, input_misses, triangles, references, vertex_cycles);
        $display("CACHE lookups=%0d hits=%0d hit_rate=%f", cache_lookups, cache_hits,
                 100.0 * $itor(cache_hits) / $itor(cache_lookups));
        $display("AREA exact signed37 checks=%0d", area_count);
        for (integer latency_class = 0; latency_class < 12; latency_class++)
            if (bin_latency_n[latency_class] != 0)
                $display("BIN_LAT count=%0d state=%0d n=%0d sum=%0d min=%0d max=%0d",
                    latency_class / 2, latency_class % 2, bin_latency_n[latency_class],
                    bin_latency_sum[latency_class], bin_latency_min[latency_class],
                    bin_latency_max[latency_class]);
        $display("LIFETIME consumed references=%0d", lifetime_checks);
        $finish;
    end
    initial begin
        #200000000;
        $fatal(1, "package timeout state=%0d draw_state=%0d", u_dut.state_r, u_dut.u_draw.state_r);
    end
endmodule
