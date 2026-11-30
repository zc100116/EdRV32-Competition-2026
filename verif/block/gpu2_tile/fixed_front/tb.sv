// File: tb.sv
// Spec: VT09 and VT10; fixed common geometry, Q31 area inverse and offset product.
// Description: Mixed 30/32 frames, old model corpus, four stops and independent late requests.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg header_valid_i = 1'b0;
    reg [3:0] header_context_i;
    reg [5:0] header_frame_i;
    reg offset_valid_i = 1'b0;
    reg [48:0] offset_a_i;
    reg [32:0] offset_b_i;
    reg gpu_stop_i = 1'b0;
    reg [122:0] payload_r;
    wire header_ready_o;
    wire [17:0] header_dx1_i;
    wire [17:0] header_dy1_i;
    wire [17:0] header_dx2_i;
    wire [17:0] header_dy2_i;
    wire [17:0] header_offset_x_i;
    wire [17:0] header_offset_y_i;
    wire [6:0] header_tile_x_i;
    wire [6:0] header_tile_y_i;
    wire header_clockwise_i;
    wire orientation_valid_o;
    wire [3:0] orientation_context_o;
    wire orientation_back_o;
    wire orientation_degenerate_o;
    wire orientation_swapped_o;
    wire geometry_valid_o;
    wire [3:0] geometry_context_o;
    wire geometry_degenerate_o;
    wire inverse_valid_o;
    wire [3:0] inverse_context_o;
    wire [17:0] dx1_o;
    wire [17:0] dy1_o;
    wire [17:0] dx2_o;
    wire [17:0] dy2_o;
    wire [17:0] offset_x_o;
    wire [17:0] offset_y_o;
    wire [13:0] tile_relative_o;
    wire [31:0] inverse_o;
    wire [9:0] inverse_exponent_o;
    wire [36:0] edge0_o;
    wire [36:0] edge1_o;
    wire [36:0] edge2_o;
    wire [21:0] step_x0_o;
    wire [21:0] step_y0_o;
    wire [21:0] step_x1_o;
    wire [21:0] step_y1_o;
    wire [21:0] step_x2_o;
    wire [21:0] step_y2_o;
    wire [2:0] top_left_o;
    wire offset_ready_o;
    wire offset_result_valid_o;
    wire [81:0] offset_product_o;
    wire busy_o;
    assign {header_clockwise_i,header_tile_y_i,header_tile_x_i,header_offset_y_i,
        header_offset_x_i,header_dy2_i,header_dx2_i,header_dy1_i,header_dx1_i} = payload_r;
    edrv32_gpu2_tile_fixed_front u_dut (.*);
    reg [3:0] contexts [0:513];
    reg [5:0] frames [0:513];
    reg [122:0] payloads [0:513];
    reg [2:0] flags [0:513];
    reg [41:0] inverses [0:513];
    reg [121:0] geometry [0:513];
    reg [110:0] edges [0:513];
    reg [131:0] steps [0:513];
    reg [2:0] top_left [0:513];
    reg [48:0] factors_a [0:1023];
    reg [32:0] factors_b [0:1023];
    reg [81:0] products [0:1023];
    integer header_cycles [0:513];
    integer product_cycles [0:1023];
    integer cycle_r = 0;
    integer hi_r = 0;
    integer hr_r = 0;
    integer ir_r = 0;
    integer ori_r = 0;
    integer pi_r = 0;
    integer pr_r = 0;
    integer stops_r = 0;
    integer stop_left_r = 0;
    integer header_flushed_r = 0;
    integer product_flushed_r = 0;
    integer prior_header_r = -32;
    integer prior_frame_r = 30;
    integer fd, fields, count, k;
    always @(posedge clk_i) begin
        cycle_r = cycle_r+1;
        if (rst_n_i) begin
            if (gpu_stop_i) begin
                if (ir_r < hr_r) hr_r = ir_r;
                else ir_r = hr_r;
                header_flushed_r = header_flushed_r+hi_r-hr_r;
                product_flushed_r = product_flushed_r+pi_r-pr_r;
                hi_r = hr_r; ori_r = hr_r; pi_r = pr_r;
                prior_header_r = -32;
            end else begin
                if (header_valid_i && header_ready_o) begin
                    if (cycle_r-prior_header_r < prior_frame_r) $fatal(1,"Header cadence");
                    header_cycles[hi_r] = cycle_r;
                    prior_header_r = cycle_r; prior_frame_r = int'(header_frame_i);
                    hi_r = hi_r+1;
                end
                if (offset_valid_i && offset_ready_o) begin
                    product_cycles[pi_r] = cycle_r; pi_r = pi_r+1;
                end
                if (orientation_valid_o) begin
                    if (ori_r >= hi_r || orientation_context_o !== contexts[ori_r] ||
                        {orientation_swapped_o,orientation_back_o,orientation_degenerate_o}
                        !== flags[ori_r])
                        $fatal(1,"Orientation index=%0d got=%h expected=%h",ori_r,
                            {orientation_swapped_o,orientation_back_o,orientation_degenerate_o},
                            flags[ori_r]);
                    if (cycle_r-header_cycles[ori_r] != 9) $fatal(1,"Orientation latency");
                    ori_r = ori_r+1;
                end
                if (geometry_valid_o) begin
                    if (hr_r >= hi_r || geometry_context_o !== contexts[hr_r] ||
                        geometry_degenerate_o !== flags[hr_r][0])
                        $fatal(1,"Geometry tag/degenerate index=%0d",hr_r);
                    if ({tile_relative_o,offset_y_o,offset_x_o,dy2_o,dx2_o,dy1_o,dx1_o}
                        !== geometry[hr_r]) $fatal(1,"Geometry fields index=%0d",hr_r);
                    if ({edge2_o,edge1_o,edge0_o} !== edges[hr_r])
                        $fatal(1,"Edges index=%0d got=%h expected=%h",hr_r,
                            {edge2_o,edge1_o,edge0_o},edges[hr_r]);
                    if ({step_y2_o,step_x2_o,step_y1_o,step_x1_o,step_y0_o,step_x0_o}
                        !== steps[hr_r] || top_left_o !== top_left[hr_r])
                        $fatal(1,"Step/top-left index=%0d",hr_r);
                    if (cycle_r-header_cycles[hr_r] != 38) $fatal(1,"Geometry latency");
                    hr_r = hr_r+1;
                end
                if (inverse_valid_o) begin
                    if (ir_r >= hi_r || inverse_context_o !== contexts[ir_r])
                        $fatal(1,"Inverse tag index=%0d",ir_r);
                    if (!flags[ir_r][0] && {inverse_exponent_o,inverse_o} !== inverses[ir_r])
                        $fatal(1,"Inverse index=%0d got=%h expected=%h",ir_r,
                            {inverse_exponent_o,inverse_o},inverses[ir_r]);
                    if (cycle_r-header_cycles[ir_r] != 42) $fatal(1,"Inverse latency");
                    ir_r = ir_r+1;
                end
                if (offset_result_valid_o) begin
                    if (pr_r >= pi_r || offset_product_o !== products[pr_r])
                        $fatal(1,"Product index=%0d got=%h expected=%h",pr_r,
                            offset_product_o,products[pr_r]);
                    if (cycle_r-product_cycles[pr_r] > 39) $fatal(1,"Offset service bound");
                    pr_r = pr_r+1;
                end
            end
            if (cycle_r > 120000) $fatal(1,"Timeout hi/hr=%0d/%0d pi/pr=%0d/%0d",
                hi_r,hr_r,pi_r,pr_r);
        end
    end
    initial begin
        fd = $fopen("build/grt/fixed_front/headers.txt","r");
        if (fd == 0) $fatal(1,"No headers");
        fields = $fscanf(fd,"%d\n",count);
        if (fields != 1 || count != 514) $fatal(1,"Bad header count");
        for (k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd,"%h %h %h %h %h %h %h %h %h\n",contexts[k],frames[k],
                payloads[k],flags[k],inverses[k],geometry[k],edges[k],steps[k],top_left[k]);
            if (fields != 9) $fatal(1,"Bad header index=%0d",k);
        end
        $fclose(fd);
        fd = $fopen("build/grt/fixed_front/products.txt","r");
        if (fd == 0) $fatal(1,"No products");
        fields = $fscanf(fd,"%d\n",count);
        if (fields != 1 || count != 1024) $fatal(1,"Bad product count");
        for (k = 0; k < count; k = k+1) begin
            fields = $fscanf(fd,"%h %h %h\n",factors_a[k],factors_b[k],products[k]);
            if (fields != 3) $fatal(1,"Bad product index=%0d",k);
        end
        $fclose(fd);
        repeat (4) @(negedge clk_i);
        rst_n_i = 1'b1;
        while (hr_r < 514 || ir_r < 514 || pr_r < 1024) begin
            @(negedge clk_i);
            if ((hi_r == 11 && stops_r == 0) || (hi_r == 55 && stops_r == 1) ||
                (hi_r == 127 && stops_r == 2) || (hi_r == 333 && stops_r == 3)) begin
                stops_r = stops_r+1; stop_left_r = 2;
            end
            gpu_stop_i = stop_left_r > 0;
            if (stop_left_r > 0) stop_left_r = stop_left_r-1;
            header_valid_i = hi_r < 514 && !gpu_stop_i;
            offset_valid_i = pi_r < 1024 && !gpu_stop_i && cycle_r%7 != 4;
            if (hi_r < 514) begin
                header_context_i = contexts[hi_r]; header_frame_i = frames[hi_r];
                payload_r = payloads[hi_r];
            end
            if (pi_r < 1024) begin offset_a_i = factors_a[pi_r]; offset_b_i = factors_b[pi_r]; end
        end
        repeat (4) @(negedge clk_i);
        if (busy_o || stops_r != 4 || header_flushed_r == 0) $fatal(1,"Final state");
        $display("PASS fixed_front headers=%0d products=%0d stops=%0d canceled=%0d/%0d latency=42",
            hr_r,pr_r,stops_r,header_flushed_r,product_flushed_r);
        $finish;
    end
endmodule
