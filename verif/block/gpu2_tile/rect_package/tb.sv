// File: tb.sv
// Spec: gpu-v2 v0.44 2.11/7; rect-testplan RC06-RC08.
// Description: Frozen T-port DDR BFM, per-primitive fragment scoreboard and throughput.
// Clock: clk_i, 100 MHz simulation clock.
module tb;
    // Clock and reset.
    reg clk_i = '0;
    reg rst_n_i = '0;

    // Upstream P tile-task stream.
    reg tjob_valid_i = '0;
    wire tjob_ready_o;
    reg tjob_kind_i = '0;
    reg [4:0] tjob_tile_x_i = '0;
    reg [4:0] tjob_tile_y_i = '0;
    reg [31:0] tjob_bin_base_i = '0;
    reg [11:0] tjob_target_w_i = '0;
    reg [11:0] tjob_target_h_i = '0;
    reg tjob_depth24_i = '0;

    // Downstream P fragment stream.
    wire frag_valid_o;
    reg frag_ready_i = '0;
    wire [2:0] frag_kind_o;
    wire [1:0] frag_lane_valid_o;
    wire [11:0] frag_x_o;
    wire [11:0] frag_y_o;
    wire [47:0] frag_depth_o;
    wire [63:0] frag_primary_o;
    wire [63:0] frag_tex0_o;
    wire [63:0] frag_tex1_o;
    wire [25:0] frag_fog_o;
    wire [15:0] frag_coverage_o;

    // Control and status.
    reg gpu_stop_i = '0;
    wire tile_quiet_o;
    wire [19:0] unused_perf;

    // Independent list/record and texture DDR read ports.
    wire tlist_arvalid_o;
    reg tlist_arready_i = '0;
    wire [31:0] tlist_araddr_o;
    wire [3:0] tlist_arlen_o;
    reg tlist_rvalid_i = '0;
    wire tlist_rready_o;
    reg [255:0] tlist_rdata_i = '0;
    reg [1:0] tlist_rresp_i = '0;
    reg tlist_rlast_i = '0;
    wire ttex_arvalid_o;
    reg ttex_arready_i = '0;
    wire [31:0] ttex_araddr_o;
    wire [3:0] ttex_arlen_o;
    reg ttex_rvalid_i = '0;
    wire ttex_rready_o;
    reg [255:0] ttex_rdata_i = '0;
    reg [1:0] ttex_rresp_i = '0;
    reg ttex_rlast_i = '0;
    always #5 clk_i = !clk_i;
    edrv32_gpu2_tile dut (
        // Clock and reset.
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),

        // Upstream tile jobs.
        .tjob_valid_i(tjob_valid_i),
        .tjob_ready_o(tjob_ready_o),
        .tjob_kind_i(tjob_kind_i),
        .tjob_tile_x_i(tjob_tile_x_i),
        .tjob_tile_y_i(tjob_tile_y_i),
        .tjob_bin_base_i(tjob_bin_base_i),
        .tjob_target_w_i(tjob_target_w_i),
        .tjob_target_h_i(tjob_target_h_i),
        .tjob_depth24_i(tjob_depth24_i),

        // Downstream fragments.
        .frag_valid_o(frag_valid_o),
        .frag_ready_i(frag_ready_i),
        .frag_kind_o(frag_kind_o),
        .frag_lane_valid_o(frag_lane_valid_o),
        .frag_x_o(frag_x_o),
        .frag_y_o(frag_y_o),
        .frag_depth_o(frag_depth_o),
        .frag_primary_o(frag_primary_o),
        .frag_tex0_o(frag_tex0_o),
        .frag_tex1_o(frag_tex1_o),
        .frag_fog_o(frag_fog_o),
        .frag_coverage_o(frag_coverage_o),

        // Control and status.
        .gpu_stop_i(gpu_stop_i),
        .tile_quiet_o(tile_quiet_o),
        .perf_tile_o(unused_perf),

        // DDR reads.
        .tlist_arvalid_o(tlist_arvalid_o),
        .tlist_arready_i(tlist_arready_i),
        .tlist_araddr_o(tlist_araddr_o),
        .tlist_arlen_o(tlist_arlen_o),
        .tlist_rvalid_i(tlist_rvalid_i),
        .tlist_rready_o(tlist_rready_o),
        .tlist_rdata_i(tlist_rdata_i),
        .tlist_rresp_i(tlist_rresp_i),
        .tlist_rlast_i(tlist_rlast_i),
        .ttex_arvalid_o(ttex_arvalid_o),
        .ttex_arready_i(ttex_arready_i),
        .ttex_araddr_o(ttex_araddr_o),
        .ttex_arlen_o(ttex_arlen_o),
        .ttex_rvalid_i(ttex_rvalid_i),
        .ttex_rready_o(ttex_rready_o),
        .ttex_rdata_i(ttex_rdata_i),
        .ttex_rresp_i(ttex_rresp_i),
        .ttex_rlast_i(ttex_rlast_i)
    );

    reg [31:0] memory [0:32767];
    reg job_kind [0:15];
    reg [4:0] job_x [0:15];
    reg [4:0] job_y [0:15];
    reg [31:0] job_base [0:15];
    reg [11:0] job_w [0:15];
    reg [11:0] job_h [0:15];
    reg job_depth24 [0:15];
    integer job_period [0:15];
    reg [2:0] kinds [0:63];
    reg [31:0] addresses [0:63];
    integer remaining [0:63];
    reg [13:0] pixel_index [0:63][0:4095];
    reg pending [0:63][0:4095];
    reg [23:0] depths [0:16383];
    reg [31:0] primaries [0:16383];
    reg [31:0] tex0 [0:16383];
    reg [31:0] tex1 [0:16383];
    reg [12:0] fogs [0:16383];
    reg [7:0] coverages [0:16383];
    reg [31:0] random_state = 32'h72656374;
    reg [1:0] bus_busy = 0;
    reg [31:0] bus_address [0:1];
    integer bus_length [0:1];
    integer bus_beat [0:1];
    integer bus_delay [0:1];
    reg [1:0] out_valid = 0;
    reg [1:0] out_last = 0;
    reg [255:0] out_data [0:1];
    wire [1:0] arvalid = {ttex_arvalid_o,tlist_arvalid_o};
    wire [1:0] arready = {ttex_arready_i,tlist_arready_i};
    wire [1:0] rv = {ttex_rvalid_i,tlist_rvalid_i};
    wire [1:0] rr = {ttex_rready_o,tlist_rready_o};
    wire [1:0] rl = {ttex_rlast_i,tlist_rlast_i};
    wire [31:0] aa [0:1];
    wire [3:0] al [0:1];
    integer cycles = 0;
    integer received = 0;
    integer group_index = 0;
    integer tile_ends = 0;
    integer target_ends = 0;
    integer job = 0;
    integer jobs;
    integer groups;
    integer fd;
    integer fields;
    integer index;
    integer item;
    integer total_pixels = 0;
    reg [5:0] load_x;
    reg [5:0] load_y;
    reg [11:0] slot;
    reg [13:0] expected;
    integer pair_count = 0;
    integer dense_start = 0;
    integer accepted_cycle = 0;
    integer first_fragment = 0;
    integer measured = 0;

    assign aa[0] = tlist_araddr_o;
    assign aa[1] = ttex_araddr_o;
    assign al[0] = tlist_arlen_o;
    assign al[1] = ttex_arlen_o;
    always @(*) begin
        tlist_rvalid_i = out_valid[0];
        ttex_rvalid_i = out_valid[1];
        tlist_rlast_i = out_last[0];
        ttex_rlast_i = out_last[1];
        tlist_rdata_i = out_data[0];
        ttex_rdata_i = out_data[1];
    end

    always @(posedge clk_i) if (rst_n_i) begin
        cycles++;
        if (tjob_valid_i && tjob_ready_o) accepted_cycle = cycles;
        if (frag_valid_o && frag_ready_i) begin
            if (group_index >= groups)
                $fatal(1, "extra fragment at cycle=%0d", cycles);
            if (frag_kind_o !== kinds[group_index])
                $fatal(1, "group=%0d kind expected=%0d actual=%0d cycle=%0d",
                       group_index, kinds[group_index], frag_kind_o, cycles);
            if (frag_kind_o == 0) begin
                if (frag_lane_valid_o == 0)
                    $fatal(1, "empty fragment mask cycle=%0d", cycles);
                if (frag_lane_valid_o == 3 && (frag_x_o[11:7] != frag_x_o[5:1] ||
                                             frag_y_o[11:6] != frag_y_o[5:0]))
                    $fatal(1, "lanes outside one aligned pair cycle=%0d", cycles);
                for (integer lane = 0; lane < 2; lane++) if (frag_lane_valid_o[lane]) begin
                    if (frag_x_o[lane*6] != 1'(lane))
                        $fatal(1, "lane parity mismatch cycle=%0d", cycles);
                    slot = {frag_y_o[lane*6+:6],frag_x_o[lane*6+:6]};
                    if (!pending[group_index][slot])
                        $fatal(1, "unexpected/duplicate pixel group=%0d xy=%0d,%0d cycle=%0d",
                               group_index, frag_x_o[lane*6+:6], frag_y_o[lane*6+:6], cycles);
                    expected = pixel_index[group_index][slot];
                    if (frag_depth_o[lane*24+:24] !== depths[expected] ||
                        frag_primary_o[lane*32+:32] !== primaries[expected] ||
                        frag_tex0_o[lane*32+:32] !== tex0[expected] ||
                        frag_tex1_o[lane*32+:32] !== tex1[expected] ||
                        frag_fog_o[lane*13+:13] !== fogs[expected] ||
                        frag_coverage_o[lane*8+:8] !== coverages[expected]) begin
                        $display("group=%0d lane=%0d xy=%0d,%0d cycle=%0d", group_index, lane,
                                 frag_x_o[lane*6+:6], frag_y_o[lane*6+:6], cycles);
                        $display("expected Z/P/T0/T1/F/C=%h/%h/%h/%h/%h/%h", depths[expected],
                                 primaries[expected], tex0[expected], tex1[expected],
                                 fogs[expected], coverages[expected]);
                        $fatal(1, "actual Z/P/T0/T1/F/C=%h/%h/%h/%h/%h/%h",
                               frag_depth_o[lane*24+:24], frag_primary_o[lane*32+:32],
                               frag_tex0_o[lane*32+:32], frag_tex1_o[lane*32+:32],
                               frag_fog_o[lane*13+:13], frag_coverage_o[lane*8+:8]);
                    end
                    pending[group_index][slot] = 0;
                    remaining[group_index]--;
                    received++;
                end
                if (first_fragment == 0) begin
                    first_fragment = cycles;
                    $display("job=%0d first_fragment_latency=%0d", job, cycles - accepted_cycle);
                end
                if (job_period[job] != 0) begin
                    if (frag_lane_valid_o != 3)
                        $fatal(1, "RC08 expected full pair actual=%h cycle=%0d",
                               frag_lane_valid_o, cycles);
                    if (pair_count == 128) dense_start = cycles;
                    if (pair_count == 1920) begin
                        $display("RC08 period=%0d steady_pairs=1792 clocks=%0d",
                                 job_period[job], cycles - dense_start);
                        if (cycles - dense_start != 1792 * job_period[job])
                            $fatal(1, "RC08 expected=%0d actual=%0d cycle=%0d",
                                   1792 * job_period[job], cycles - dense_start, cycles);
                        measured++;
                    end
                    pair_count++;
                end
                if (remaining[group_index] == 0) group_index++;
            end else begin
                if (frag_lane_valid_o !== 1)
                    $fatal(1, "control mask expected=1 actual=%h cycle=%0d",
                           frag_lane_valid_o, cycles);
                if ((frag_kind_o == 1 || frag_kind_o == 2) &&
                    frag_primary_o[31:0] !== addresses[group_index])
                    $fatal(1, "control address expected=%h actual=%h cycle=%0d",
                           addresses[group_index], frag_primary_o[31:0], cycles);
                if (frag_kind_o == 3) tile_ends++;
                group_index++;
            end
        end
        // Existing package BFM: one burst per read port, stable R until accepted.
        for (integer channel = 0; channel < 2; channel++) begin
            if (arvalid[channel] && arready[channel]) begin
                if (aa[channel][4:0] != 0)
                    $fatal(1, "unaligned read addr=%h cycle=%0d", aa[channel], cycles);
                bus_busy[channel] <= 1;
                bus_address[channel] <= aa[channel];
                bus_length[channel] <= int'(al[channel]) + 1;
                bus_beat[channel] <= 0;
                bus_delay[channel] <= 2;
            end
            if (rv[channel] && rr[channel]) begin
                out_valid[channel] <= 0;
                if (rl[channel]) bus_busy[channel] <= 0;
                else begin
                    bus_beat[channel] <= bus_beat[channel] + 1;
                    bus_delay[channel] <= 2;
                end
            end else if (bus_busy[channel] && !rv[channel]) begin
                if (bus_delay[channel] != 0) bus_delay[channel] <= bus_delay[channel] - 1;
                else begin
                    for (integer word_index = 0; word_index < 8; word_index++)
                        out_data[channel][word_index*32+:32] <=
                            memory[(bus_address[channel] >> 2) +
                                   32'(bus_beat[channel] * 8 + word_index)];
                    out_last[channel] <= bus_beat[channel] == bus_length[channel] - 1;
                    out_valid[channel] <= 1;
                end
            end
        end
    end
    always @(negedge clk_i) begin
        random_state = {random_state[30:0],random_state[31]^random_state[21]^
                        random_state[1]^random_state[0]};
        tlist_arready_i = !bus_busy[0] && random_state[1:0] != 0;
        ttex_arready_i = !bus_busy[1] && random_state[3:2] != 0;
        frag_ready_i = job_period[job] != 0 || random_state[5:4] != 0;
    end
    initial begin
        for (index = 0; index < 64; index++)
            for (item = 0; item < 4096; item++) pending[index][item] = 0;
        $readmemh("build/grt/rect_package/memory.hex", memory);
        fd = $fopen("build/grt/rect_package/vectors.txt", "r");
        if (fd == 0) $fatal(1, "missing rect_package fixture");
        fields = $fscanf(fd, "%d %d", jobs, groups);
        if (fields != 2) $fatal(1, "missing rect_package counts");
        for (index = 0; index < jobs; index++) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h %h", job_kind[index], job_x[index],
                             job_y[index], job_base[index], job_w[index], job_h[index],
                             job_depth24[index], job_period[index]);
            if (fields != 8) $fatal(1, "missing job=%0d", index);
        end
        for (index = 0; index < groups; index++) begin
            fields = $fscanf(fd, "%h %h %h", kinds[index], addresses[index], remaining[index]);
            if (fields != 3) $fatal(1, "missing group=%0d", index);
            for (item = 0; item < remaining[index]; item++) begin
                fields = $fscanf(fd, "%h %h %h %h %h %h %h %h", load_x, load_y,
                                 depths[total_pixels], primaries[total_pixels], tex0[total_pixels],
                                 tex1[total_pixels], fogs[total_pixels], coverages[total_pixels]);
                if (fields != 8) $fatal(1, "missing pixel=%0d", total_pixels);
                slot = {load_y,load_x};
                pending[index][slot] = 1;
                pixel_index[index][slot] = total_pixels[13:0];
                total_pixels++;
            end
        end
        $fclose(fd);
        repeat (3) @(negedge clk_i);
        rst_n_i = 1;
        for (job = 0; job < jobs; job++) begin
            pair_count = 0;
            first_fragment = 0;
            while (!tjob_ready_o) @(negedge clk_i);
            if (job_kind[job])
                for (index = 16384; index < 16448; index++) memory[index] ^= 32'h00ff55aa;
            tjob_kind_i = job_kind[job];
            tjob_tile_x_i = job_x[job];
            tjob_tile_y_i = job_y[job];
            tjob_bin_base_i = job_base[job];
            tjob_target_w_i = job_w[job];
            tjob_target_h_i = job_h[job];
            tjob_depth24_i = job_depth24[job];
            tjob_valid_i = 1;
            @(negedge clk_i);
            tjob_valid_i = 0;
            if (!job_kind[job]) begin
                target_ends++;
                while (tile_ends < target_ends) @(negedge clk_i);
                if (job_period[job] != 0 && pair_count != 2048)
                    $fatal(1, "RC08 expected=2048 pairs actual=%0d cycle=%0d", pair_count, cycles);
            end else while (!tjob_ready_o) @(negedge clk_i);
        end
        repeat (5) @(negedge clk_i);
        if (group_index != groups || received != total_pixels ||
            !tile_quiet_o || bus_busy != 0 || measured != 2)
            $fatal(1, "final drain groups=%0d/%0d pixels=%0d/%0d measured=%0d cycle=%0d",
                   group_index, groups, received, total_pixels, measured, cycles);
        $display("PASS rect_package jobs=%0d groups=%0d pixels=%0d cycles=%0d",
                 jobs, groups, received, cycles);
        $finish;
    end
endmodule
