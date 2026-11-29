// File: tb.sv
// Spec: gpu-v2-testplan VT09/VT22, list ordering and stop drain.
// Description: Model-written DDR blocks feed the real 256-bit read interface.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg tjob_valid_i = 1'b0;
    wire tjob_ready_o;
    reg tjob_kind_i;
    reg [4:0] tjob_tile_x_i;
    reg [4:0] tjob_tile_y_i;
    reg [31:0] tjob_bin_base_i;
    reg [11:0] tjob_target_w_i;
    wire entry_valid_o;
    reg entry_ready_i = 1'b0;
    wire [2:0] entry_kind_o;
    wire [1:0] entry_provoking_o;
    wire [31:0] entry_addr0_o;
    wire [31:0] entry_addr1_o;
    wire [31:0] entry_addr2_o;
    wire tlist_arvalid_o;
    reg tlist_arready_i = 1'b0;
    wire [31:0] tlist_araddr_o;
    wire [3:0] tlist_arlen_o;
    reg tlist_rvalid_i = 1'b0;
    wire tlist_rready_o;
    wire [255:0] tlist_rdata_i;
    wire [1:0] tlist_rresp_i = 2'b0;
    wire tlist_rlast_i;
    reg gpu_stop_i = 1'b0;
    wire tile_quiet_o;
    edrv32_gpu2_tile_list u_dut (.*);

    reg [255:0] memory_r [0:65535];
    reg bus_pending_r = 1'b0;
    reg bus_beat_r = 1'b0;
    reg [15:0] bus_index_r;
    assign tlist_rdata_i = memory_r[bus_index_r+{15'b0, bus_beat_r}];
    assign tlist_rlast_i = bus_beat_r;
    integer cycle = 0;
    integer reads = 0;
    reg freeze_entry_r = 1'b0;
    always @(negedge clk_i) begin
        tlist_arready_i = cycle % 5 != 2;
        tlist_rvalid_i = bus_pending_r && cycle % 7 != 1 && cycle % 7 != 3;
        entry_ready_i = !freeze_entry_r && cycle % 4 != 1 && cycle % 4 != 2;
    end
    always @(posedge clk_i) begin
        cycle = cycle+1;
        if (cycle > 200000) $fatal(1, "list test timeout");
        if (rst_n_i) begin
            if (tlist_arvalid_o && tlist_arready_i) begin
                if (bus_pending_r) $fatal(1, "more than one outstanding list burst");
                if (tlist_arlen_o != 1 || tlist_araddr_o[5:0] != 0)
                    $fatal(1, "list burst shape addr=%h len=%h", tlist_araddr_o, tlist_arlen_o);
                if (tlist_araddr_o[31:21] != 0) $fatal(1, "fixture address outside DDR image");
                bus_index_r <= tlist_araddr_o[20:5];
                bus_pending_r <= 1'b1;
                bus_beat_r <= 1'b0;
                reads = reads+1;
            end
            if (tlist_rvalid_i && tlist_rready_o) begin
                if (bus_beat_r) bus_pending_r <= 1'b0;
                else bus_beat_r <= 1'b1;
            end
        end
    end

    reg [2:0] expected_kind_r [0:63];
    reg [1:0] expected_provoking_r [0:63];
    reg [31:0] expected_addr0_r [0:63];
    reg [31:0] expected_addr1_r [0:63];
    reg [31:0] expected_addr2_r [0:63];
    integer received = 0;
    integer total_entries = 0;
    reg checking_r = 1'b0;
    reg held_r = 1'b0;
    reg [100:0] held_data_r;
    wire [100:0] entry_data_w = {entry_kind_o, entry_provoking_o,
        entry_addr0_o, entry_addr1_o, entry_addr2_o};
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            if (held_r && !gpu_stop_i && (!entry_valid_o || entry_data_w !== held_data_r))
                $fatal(1, "list changed a backpressured entry t=%0t", $time);
            held_r = entry_valid_o && !entry_ready_i && !gpu_stop_i;
            held_data_r = entry_data_w;
            if (checking_r && !gpu_stop_i && entry_valid_o && entry_ready_i) begin
                if (entry_kind_o !== expected_kind_r[received])
                    $fatal(1, "entry %0d kind got=%h expected=%h t=%0t", received,
                        entry_kind_o, expected_kind_r[received], $time);
                if (entry_kind_o < 5 && {entry_provoking_o, entry_addr0_o,
                        entry_addr1_o, entry_addr2_o} !== {expected_provoking_r[received],
                        expected_addr0_r[received], expected_addr1_r[received],
                        expected_addr2_r[received]})
                    $fatal(1, "entry %0d got=%h expected=%h t=%0t", received,
                        entry_data_w, {expected_kind_r[received], expected_provoking_r[received],
                        expected_addr0_r[received], expected_addr1_r[received],
                        expected_addr2_r[received]}, $time);
                received = received+1;
                total_entries = total_entries+1;
            end
        end
    end
    integer memory_fd;
    integer jobs_fd;
    integer fields;
    integer memory_index;
    reg [255:0] memory_data;
    integer job_count;
    integer expected_count;
    task load_job;
        begin
            fields = $fscanf(jobs_fd, "%h %h %h %h %h %d", tjob_kind_i, tjob_tile_x_i,
                tjob_tile_y_i, tjob_target_w_i, tjob_bin_base_i, expected_count);
            if (fields != 6) $fatal(1, "missing list job");
            for (integer k = 0; k < expected_count; k = k+1) begin
                fields = $fscanf(jobs_fd, "%h %h %h %h %h", expected_kind_r[k],
                    expected_provoking_r[k], expected_addr0_r[k],
                    expected_addr1_r[k], expected_addr2_r[k]);
                if (fields != 5) $fatal(1, "missing list expected item %0d", k);
            end
        end
    endtask
    task issue_job;
        begin
            while (!tjob_ready_o) @(negedge clk_i);
            tjob_valid_i = 1'b1;
            @(negedge clk_i);
            tjob_valid_i = 1'b0;
        end
    endtask
    task compare_job;
        begin
            checking_r = 1'b1;
            received = 0;
            issue_job();
            while (received != expected_count) @(negedge clk_i);
            checking_r = 1'b0;
            if (!tile_quiet_o) $fatal(1, "completed tile has pending list read");
        end
    endtask
    initial begin
        memory_fd = $fopen("build/grt/list/memory.txt", "r");
        if (memory_fd == 0) $fatal(1, "missing list DDR image");
        while (!$feof(memory_fd)) begin
            fields = $fscanf(memory_fd, "%h %h", memory_index, memory_data);
            if (fields == 2) memory_r[memory_index] = memory_data;
            else if (fields != -1) $fatal(1, "malformed list DDR image");
        end
        $fclose(memory_fd);
        jobs_fd = $fopen("build/grt/list/jobs.txt", "r");
        if (jobs_fd == 0) $fatal(1, "missing list jobs");
        fields = $fscanf(jobs_fd, "%d", job_count);
        if (fields != 1) $fatal(1, "missing list job count");
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        for (integer job = 0; job < job_count; job = job+1) begin
            load_job();
            compare_job();
        end
        $fclose(jobs_fd);
        // Abort the first long tile before AR, on accepted AR, in the burst, and at output.
        jobs_fd = $fopen("build/grt/list/jobs.txt", "r");
        fields = $fscanf(jobs_fd, "%d", job_count);
        load_job();
        $fclose(jobs_fd);
        for (integer phase = 0; phase < 4; phase = phase+1) begin
            freeze_entry_r = 1'b1;
            issue_job();
            if (phase == 1) begin
                wait (tlist_arvalid_o && tlist_arready_i);
            end
            if (phase == 2) begin
                wait (tlist_rvalid_i && tlist_rready_o && !tlist_rlast_i);
                @(negedge clk_i);
            end
            if (phase == 3) wait (entry_valid_o);
            gpu_stop_i = 1'b1;
            @(negedge clk_i);
            while (!tile_quiet_o) @(negedge clk_i);
            if (bus_pending_r) $fatal(1, "quiet asserted before accepted burst retired");
            repeat (3) @(negedge clk_i);
            if (entry_valid_o || tlist_arvalid_o || tjob_ready_o)
                $fatal(1, "stopped list frontend continues work");
            gpu_stop_i = 1'b0;
            freeze_entry_r = 1'b0;
            repeat (3) @(negedge clk_i);
        end
        compare_job();
        $display("PASS list jobs=%0d checked_entries=%0d bursts=%0d stop_phases=4",
            job_count+1, total_entries, reads);
        $finish;
    end
endmodule
