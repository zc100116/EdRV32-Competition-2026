// File: tb.sv
// Spec: VT09 source48 exact coefficients; G2-08 B1 two-clock attribute initiation.
// Description: Existing Python corpus, dense rows, bubbles, ring wrap, stop and restart.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg row_valid_i = 1'b0;
    wire row_ready_o;
    reg [7:0] row_tag_i;
    wire row_last_i;
    assign row_last_i = row_tag_i[3:0] == 4'd15;
    reg [95:0] row_values_i;
    wire geometry_valid_i;
    wire [3:0] geometry_context_i;
    wire inverse_valid_i;
    wire [3:0] inverse_context_i;
    assign geometry_valid_i = row_valid_i && row_ready_o;
    assign geometry_context_i = row_tag_i[7:4];
    assign inverse_valid_i = geometry_valid_i;
    assign inverse_context_i = geometry_context_i;
    reg [17:0] dx1_i, dy1_i, dx2_i, dy2_i;
    reg [17:0] offset_x_i, offset_y_i;
    reg [31:0] inverse_i;
    reg [9:0] inverse_exponent_i;
    wire plane_valid_o;
    wire [7:0] plane_tag_o;
    wire plane_last_o;
    wire [47:0] plane_start_o, plane_gx_o, plane_gy_o;
    wire [9:0] plane_exponent_o;
    wire busy_o;
    reg gpu_stop_i = 1'b0;
    edrv32_gpu2_tile_fixed_plane u_dut (.*);
    reg [7:0] tags [0:8191];
    reg [95:0] values [0:8191];
    reg [71:0] geometry [0:8191];
    reg [35:0] offsets [0:8191];
    reg [41:0] inverse [0:8191];
    reg [153:0] expected [0:8191];
    integer issue_cycle [0:8191];
    integer fd, count, fields, index;
    integer cycle_r = 0;
    integer issued_r = 0;
    integer retired_r = 0;
    integer checked_r = 0;
    integer flushed_r = 0;
    integer accepted_r = 0;
    integer stop_count_r = 0;
    integer stop_left_r = 0;
    integer previous_issue_r = -2;
    always @(posedge clk_i) begin
        cycle_r = cycle_r+1;
        if (rst_n_i) begin
            if (gpu_stop_i) begin
                flushed_r = flushed_r+issued_r-retired_r;
                issued_r = retired_r;
                previous_issue_r = -2;
            end else begin
                if (row_valid_i && row_ready_o) begin
                    if (cycle_r-previous_issue_r < 2) $fatal(1,"II shorter than two");
                    issue_cycle[issued_r] = cycle_r;
                    previous_issue_r = cycle_r;
                    issued_r = issued_r+1;
                    accepted_r = accepted_r+1;
                end
                if (plane_valid_o) begin
                    if (retired_r >= issued_r) $fatal(1,"Unexpected output");
                    if ({plane_exponent_o,plane_gy_o,plane_gx_o,plane_start_o} !== expected[retired_r])
                        $fatal(1,"plane index=%0d got=%h expected=%h age=%0d", retired_r,
                            {plane_exponent_o,plane_gy_o,plane_gx_o,plane_start_o},
                            expected[retired_r],cycle_r-issue_cycle[retired_r]);
                    if (plane_tag_o !== tags[retired_r]) $fatal(1,"tag index=%0d",retired_r);
                    if (plane_last_o !== (tags[retired_r][3:0] == 4'd15))
                        $fatal(1,"last index=%0d",retired_r);
                    if (cycle_r-issue_cycle[retired_r] != 65)
                        $fatal(1,"plane latency index=%0d age=%0d",retired_r,
                            cycle_r-issue_cycle[retired_r]);
                    retired_r = retired_r+1;
                    checked_r = checked_r+1;
                end
            end
            if (cycle_r > 50000) $fatal(1,"timeout issued=%0d retired=%0d",issued_r,retired_r);
        end
    end
    initial begin
        fd = $fopen("build/grt/fixed_plane/rows.txt","r");
        if (fd == 0) $fatal(1,"No vectors");
        fields = $fscanf(fd,"%d\n",count);
        if (fields != 1 || count != 8192) $fatal(1,"Bad count");
        for (index = 0; index < count; index = index+1) begin
            fields = $fscanf(fd,"%h %h %h %h %h %h\n",tags[index],values[index],geometry[index],
                offsets[index],inverse[index],expected[index]);
            if (fields != 6) $fatal(1,"Bad row index=%0d",index);
        end
        $fclose(fd);
        repeat (4) @(negedge clk_i);
        rst_n_i = 1'b1;
        while (retired_r < count) begin
            @(negedge clk_i);
            if ((issued_r == 129 && stop_count_r == 0) ||
                (issued_r == 519 && stop_count_r == 1) ||
                (issued_r == 1595 && stop_count_r == 2) ||
                (issued_r == 4096 && stop_count_r == 3)) begin
                stop_left_r = 2;
                stop_count_r = stop_count_r+1;
            end
            gpu_stop_i = stop_left_r > 0;
            if (stop_left_r > 0) stop_left_r = stop_left_r-1;
            row_valid_i = issued_r < count && !gpu_stop_i && cycle_r%19 != 7;
            if (issued_r < count) begin
                row_tag_i = tags[issued_r]; row_values_i = values[issued_r];
                {dy2_i,dx2_i,dy1_i,dx1_i} = geometry[issued_r];
                {offset_y_i,offset_x_i} = offsets[issued_r];
                {inverse_exponent_i,inverse_i} = inverse[issued_r];
            end
        end
        repeat (3) @(negedge clk_i);
        if (busy_o || plane_valid_o || stop_count_r != 4 || checked_r != count ||
            checked_r+flushed_r != accepted_r)
            $fatal(1,"Final counts/busy");
        $display("PASS fixed_plane rows=%0d checked=%0d flushed=%0d stops=%0d latency=65 II=2",
            issued_r,checked_r,flushed_r,stop_count_r);
        $finish;
    end
endmodule
