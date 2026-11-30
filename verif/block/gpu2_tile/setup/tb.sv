module tb;
    parameter ATTRIBUTES = 11;
    reg clk_i = '0;
    reg rst_n_i = '0;
    reg reference_valid_i = '0;
    wire reference_ready_o;
    reg [15:0] reference_attributes_i = '0;
    wire [3:0] reference_context_o;
    reg header_valid_i = '0;
    wire header_ready_o;
    reg [3:0] header_context_i = '0;
    reg [17:0] header_dx1_i = '0;
    reg [17:0] header_dy1_i = '0;
    reg [17:0] header_dx2_i = '0;
    reg [17:0] header_dy2_i = '0;
    reg [17:0] header_offset_x_i = '0;
    reg [17:0] header_offset_y_i = '0;
    reg [6:0] header_tile_x_i = '0;
    reg [6:0] header_tile_y_i = '0;
    reg header_clockwise_i = '0;
    reg offset_valid_i = '0;
    wire offset_ready_o;
    reg [3:0] offset_context_i = '0;
    reg [48:0] offset_a_i = '0;
    reg [32:0] offset_b_i = '0;
    wire offset_result_valid_o;
    wire [81:0] offset_product_o;
    wire request_valid_o;
    reg request_ready_i = '0;
    wire [5:0] request_slot_o;
    wire [3:0] request_attribute_o;
    wire request_last_o;
    reg source_valid_i = '0;
    reg source_last_i = '0;
    reg [5:0] source_slot_i = '0;
    reg [3:0] source_attribute_i = '0;
    reg [95:0] source_values_i = '0;
    wire orientation_valid_o;
    wire [3:0] orientation_context_o;
    wire orientation_back_o;
    wire orientation_degenerate_o;
    wire head_valid_o;
    wire head_ready_o;
    wire head_degenerate_o;
    wire [3:0] head_context_o;
    wire [13:0] head_tile_relative_o;
    reg head_retire_i = '0;
    wire [36:0] edge0_o;
    wire [21:0] step_x0_o;
    wire [21:0] step_y0_o;
    wire [36:0] edge1_o;
    wire [21:0] step_x1_o;
    wire [21:0] step_y1_o;
    wire [36:0] edge2_o;
    wire [21:0] step_x2_o;
    wire [21:0] step_y2_o;
    wire [2:0] top_left_o;
    reg plane_read_valid_i = '0;
    reg [3:0] plane_read_attribute_i = '0;
    wire plane_read_valid_o;
    wire [3:0] plane_read_attribute_o;
    wire [47:0] plane_read_start_o;
    wire [47:0] plane_read_gx_o;
    wire [47:0] plane_read_gy_o;
    wire [9:0] plane_read_exponent_o;
    wire busy_o;
    reg gpu_stop_i = '0;
    always #5 clk_i = !clk_i;
    edrv32_gpu2_tile_setup dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .reference_valid_i(reference_valid_i),
        .reference_ready_o(reference_ready_o),
        .reference_attributes_i(reference_attributes_i),
        .reference_context_o(reference_context_o),
        .header_valid_i(header_valid_i),
        .header_ready_o(header_ready_o),
        .header_context_i(header_context_i),
        .header_dx1_i(header_dx1_i),
        .header_dy1_i(header_dy1_i),
        .header_dx2_i(header_dx2_i),
        .header_dy2_i(header_dy2_i),
        .header_offset_x_i(header_offset_x_i),
        .header_offset_y_i(header_offset_y_i),
        .header_tile_x_i(header_tile_x_i),
        .header_tile_y_i(header_tile_y_i),
        .header_clockwise_i(header_clockwise_i),
        .offset_valid_i(offset_valid_i),
        .offset_ready_o(offset_ready_o),
        .offset_context_i(offset_context_i),
        .offset_a_i(offset_a_i),
        .offset_b_i(offset_b_i),
        .offset_result_valid_o(offset_result_valid_o),
        .offset_product_o(offset_product_o),
        .request_valid_o(request_valid_o),
        .request_ready_i(request_ready_i),
        .request_slot_o(request_slot_o),
        .request_attribute_o(request_attribute_o),
        .request_last_o(request_last_o),
        .source_valid_i(source_valid_i),
        .source_last_i(source_last_i),
        .source_slot_i(source_slot_i),
        .source_attribute_i(source_attribute_i),
        .source_values_i(source_values_i),
        .orientation_valid_o(orientation_valid_o),
        .orientation_context_o(orientation_context_o),
        .orientation_back_o(orientation_back_o),
        .orientation_degenerate_o(orientation_degenerate_o),
        .head_valid_o(head_valid_o),
        .head_ready_o(head_ready_o),
        .head_degenerate_o(head_degenerate_o),
        .head_context_o(head_context_o),
        .head_tile_relative_o(head_tile_relative_o),
        .head_retire_i(head_retire_i),
        .edge0_o(edge0_o),
        .step_x0_o(step_x0_o),
        .step_y0_o(step_y0_o),
        .edge1_o(edge1_o),
        .step_x1_o(step_x1_o),
        .step_y1_o(step_y1_o),
        .edge2_o(edge2_o),
        .step_x2_o(step_x2_o),
        .step_y2_o(step_y2_o),
        .top_left_o(top_left_o),
        .plane_read_valid_i(plane_read_valid_i),
        .plane_read_attribute_i(plane_read_attribute_i),
        .plane_read_valid_o(plane_read_valid_o),
        .plane_read_attribute_o(plane_read_attribute_o),
        .plane_read_start_o(plane_read_start_o),
        .plane_read_gx_o(plane_read_gx_o),
        .plane_read_gy_o(plane_read_gy_o),
        .plane_read_exponent_o(plane_read_exponent_o),
        .busy_o(busy_o),
        .gpu_stop_i(gpu_stop_i)
    );

    reg [95:0] values [0:8191];
    reg [153:0] expected [0:8191];
    reg [17:0] factors [0:511][0:5];
    reg [6:0] relative [0:511][0:1];
    reg [36:0] edges [0:511][0:2];
    reg [21:0] steps [0:511][0:5];
    reg [2:0] top_left [0:511];
    integer jobs [0:9];
    integer requested [0:9];
    integer finish_cycle [0:511];
    integer gaps [0:255];
    integer gap_swap;
    integer gap_index;
    integer excess_cycles=0;
    integer excessive_gaps=0;
    reg [5:0] queued_slot [0:3];
    reg [3:0] queued_attribute [0:3];
    reg [95:0] queued_values [0:3];
    reg queued_last [0:3];
    reg [3:0] header_queue [0:9];
    integer hqhead=0;
    integer hqtail=0;
    integer hqcount=0;
    reg [31:0] random_state = 32'h138f42a7;
    reg [31:0] unused_field;
    integer qhead=0;
    integer qtail=0;
    integer qcount=0;
    integer admitted=0;
    integer retired=0;
    integer count;
    integer fd;
    integer fields;
    integer triangle;
    integer attribute;
    integer k;
    integer ctx;
    integer checked=0;
    integer head_checked=0;
    integer read_next=0;
    integer cycles=0;
    integer first_cycle=0;
    integer maximum_gap=0;
    reg [81:0] expected_offset_product;
    always @(posedge clk_i) if(rst_n_i) begin
        cycles++;
        if(cycles>500000) $fatal(1,"setup timeout admitted=%0d retired=%0d",admitted,retired);
    end
    initial begin
        fd=$fopen("build/grt/setup/vectors.txt","r");
        if(fd==0) $fatal(1,"missing coefficient fixture");
        fields=$fscanf(fd,"%d",count);
        if(fields!=1) $fatal(1,"missing triangle count");
        for(triangle=0;triangle<count;triangle++) begin
            for(k=0;k<9;k++) begin
                fields=$fscanf(fd,"%h",unused_field);
                if(fields!=1) $fatal(1,"missing prepared inverse field");
            end
            for(attribute=0;attribute<16;attribute++) begin
                fields=$fscanf(fd,"%h %h",values[triangle*16+attribute],
                               expected[triangle*16+attribute]);
                if(fields!=2) $fatal(1,"missing coefficient %0d:%0d",triangle,attribute);
            end
        end
        $fclose(fd);
        fd=$fopen("build/grt/setup/geometry.txt","r");
        if(fd==0) $fatal(1,"missing geometry fixture");
        for(triangle=0;triangle<count;triangle++) begin
            for(k=0;k<6;k++) begin
                fields=$fscanf(fd,"%h",factors[triangle][k]);
                if(fields!=1) $fatal(1,"missing source factor");
            end
            for(k=0;k<2;k++) begin
                fields=$fscanf(fd,"%h",relative[triangle][k]);
                if(fields!=1) $fatal(1,"missing tile relative");
            end
            for(k=0;k<3;k++) begin
                fields=$fscanf(fd,"%h",edges[triangle][k]);
                if(fields!=1) $fatal(1,"missing edge");
            end
            for(k=0;k<6;k++) begin
                fields=$fscanf(fd,"%h",steps[triangle][k]);
                if(fields!=1) $fatal(1,"missing step");
            end
            fields=$fscanf(fd,"%h",top_left[triangle]);
            if(fields!=1) $fatal(1,"missing top-left");
        end
        $fclose(fd);
        reference_attributes_i=16'((1<<ATTRIBUTES)-1);
        repeat(3) @(negedge clk_i);
        rst_n_i=1;
        while(retired<count+3) begin
            @(negedge clk_i);
            random_state={random_state[30:0],random_state[31]^random_state[21]^
                          random_state[1]^random_state[0]};
            reference_valid_i=0;
            header_valid_i=0;
            source_valid_i=0;
            source_last_i=0;
            head_retire_i=0;
            plane_read_valid_i=0;
            if(plane_read_valid_o) begin
                triangle=jobs[head_context_o];
                attribute=int'(plane_read_attribute_o);
                if({plane_read_exponent_o,plane_read_gy_o,plane_read_gx_o,plane_read_start_o}
                   !==expected[triangle*16+attribute])
                    $fatal(1,"plane triangle=%0d attr=%0d got=%h expected=%h",triangle,
                        attribute,
                        {plane_read_exponent_o,plane_read_gy_o,plane_read_gx_o,plane_read_start_o},
                        expected[triangle*16+attribute]);
                checked++;
                head_checked++;
                if(first_cycle==0) first_cycle=cycles;
            end
            if(head_valid_o && head_ready_o) begin
                triangle=jobs[head_context_o];
                if(triangle>=count) begin
                    if(!head_degenerate_o || requested[head_context_o]!=0)
                        $fatal(1,"degenerate issued attributes or failed zero-area discard");
                    head_retire_i=1;
                end else begin
                    if(head_degenerate_o) $fatal(1,"false degenerate triangle=%0d",triangle);
                    if({edge2_o,edge1_o,edge0_o} !==
                        {edges[triangle][2],edges[triangle][1],edges[triangle][0]} ||
                       {step_y2_o,step_y1_o,step_y0_o,step_x2_o,step_x1_o,step_x0_o} !==
                        {steps[triangle][5],steps[triangle][4],steps[triangle][3],
                         steps[triangle][2],steps[triangle][1],steps[triangle][0]} ||
                       top_left_o !== top_left[triangle] || head_tile_relative_o !==
                        {relative[triangle][1],relative[triangle][0]})
                        $fatal(1,"geometry triangle=%0d",triangle);
                    if(read_next<ATTRIBUTES) begin
                        plane_read_valid_i=1;
                        plane_read_attribute_i=4'(read_next);
                        read_next++;
                    end
                    if(head_checked==ATTRIBUTES) begin
                        head_retire_i=1;
                        finish_cycle[triangle]=cycles;
                    end
                end
                if(head_retire_i) begin
                    retired++;
                    head_checked=0;
                    read_next=0;
                end
            end
            if(qcount>0) begin
                source_valid_i=1;
                source_slot_i=queued_slot[qhead];
                source_attribute_i=queued_attribute[qhead];
                source_values_i=queued_values[qhead];
                source_last_i=queued_last[qhead];
                qhead=(qhead+1)%4;
                qcount--;
            end
            request_ready_i=qcount<4;
            if(request_valid_o && request_ready_i) begin
                ctx=int'(request_slot_o)/4;
                triangle=jobs[ctx];
                attribute=int'(request_attribute_o);
                if(triangle>=count || attribute!=requested[ctx] ||
                   request_last_o != (attribute==ATTRIBUTES-1))
                    $fatal(1,"request order triangle=%0d attr=%0d expected=%0d last=%b",triangle,
                        attribute,requested[ctx],request_last_o);
                requested[ctx]++;
                queued_slot[qtail]=request_slot_o;
                queued_attribute[qtail]=request_attribute_o;
                queued_values[qtail]=values[triangle*16+attribute];
                queued_last[qtail]=request_last_o;
                qtail=(qtail+1)%4;
                qcount++;
            end
            if(hqcount>0 && header_ready_o) begin
                ctx=int'(header_queue[hqhead]);
                triangle=jobs[ctx];
                header_valid_i=1;
                header_context_i=4'(ctx);
                if(triangle<count) begin
                    header_dx1_i=factors[triangle][0]; header_dy1_i=factors[triangle][1];
                    header_dx2_i=factors[triangle][2]; header_dy2_i=factors[triangle][3];
                    header_offset_x_i=factors[triangle][4]; header_offset_y_i=factors[triangle][5];
                    header_tile_x_i=relative[triangle][0]; header_tile_y_i=relative[triangle][1];
                end else begin
                    header_dx1_i=18'd8; header_dy1_i=18'd8;
                    header_dx2_i=18'd16; header_dy2_i=18'd16;
                    header_offset_x_i=0; header_offset_y_i=0;
                    header_tile_x_i=0; header_tile_y_i=0;
                end
                hqhead=(hqhead+1)%10; hqcount--;
            end
            if(admitted<count+3 && reference_ready_o) begin
                reference_valid_i=1;
                ctx=int'(reference_context_o);
                jobs[ctx]=admitted;
                requested[ctx]=0;
                header_queue[hqtail]=4'(ctx);
                hqtail=(hqtail+1)%10; hqcount++;
                admitted++;
            end
        end
        @(negedge clk_i);
        head_retire_i=0;
        header_valid_i=0;
        reference_valid_i=0;
        request_ready_i=0;
        source_valid_i=0;
        repeat(3) @(negedge clk_i);
        if(head_valid_o || busy_o || qcount!=0) $fatal(1,"setup did not drain");
        // VT22: 512 references, no source/output throttle, middle 256 intervals.
        for(triangle=128;triangle<384;triangle++) begin
            gaps[triangle-128]=finish_cycle[triangle]-finish_cycle[triangle-1];
            if(gaps[triangle-128]>30) begin
                excess_cycles+=gaps[triangle-128]-30;
                excessive_gaps++;
            end
        end
        for(triangle=0;triangle<256;triangle++) begin
            for(gap_index=triangle+1;gap_index<256;gap_index++) begin
                if(gaps[triangle]>gaps[gap_index]) begin
                    gap_swap=gaps[triangle];gaps[triangle]=gaps[gap_index];gaps[gap_index]=gap_swap;
                end
            end
        end
        maximum_gap=gaps[255];
        $display("PASS setup attrs=%0d triangles=%0d zero_area=3 coefficients=%0d first=%0d",
                 ATTRIBUTES,count,checked,first_cycle);
        $display("setup_no_DDR steady=%0d cycles/256 triangles max_gap=%0d p95=%0d p99=%0d excess_over_30=%0d gap_gt_30=%0d",
                 finish_cycle[383]-finish_cycle[127],maximum_gap,gaps[243],gaps[253],
                 excess_cycles,excessive_gaps);
        if(finish_cycle[383]-finish_cycle[127] > 256*(ATTRIBUTES==16?32:30))
            $fatal(1,"B1 service rate exceeds %0d clocks",ATTRIBUTES==16?32:30);
        reference_attributes_i=16'h0004;
        reference_valid_i=1;
        header_valid_i=0;
        ctx=int'(reference_context_o);
        @(negedge clk_i);
        reference_valid_i=0;
        while(!header_ready_o) @(negedge clk_i);
        header_valid_i=1;
        header_context_i=4'(ctx);
        header_dx1_i=factors[0][0];header_dy1_i=factors[0][1];
        header_dx2_i=factors[0][2];header_dy2_i=factors[0][3];
        header_offset_x_i=factors[0][4];header_offset_y_i=factors[0][5];
        header_tile_x_i=0;header_tile_y_i=0;
        request_ready_i=1;
        @(negedge clk_i);
        reference_valid_i=0;header_valid_i=0;
        while(!request_valid_o) @(negedge clk_i);
        source_slot_i=request_slot_o;source_attribute_i=request_attribute_o;
        source_values_i=values[2];source_valid_i=1;source_last_i=1;
        @(negedge clk_i);
        source_valid_i=0;source_last_i=0;
        while(!head_ready_o) @(negedge clk_i);
        offset_context_i=head_context_o;
        offset_a_i={1'b0,expected[2][95:48]};
        if(expected[2][95]) offset_a_i=-$signed({expected[2][95],expected[2][95:48]});
        for(k=0;k<2;k++) begin
            offset_b_i=k==0?33'h000c00000:-33'sh000c00000;
            expected_offset_product=$signed(offset_a_i)*$signed(offset_b_i);
            while(!offset_ready_o) @(negedge clk_i);
            offset_valid_i=1;
            @(negedge clk_i);
            offset_valid_i=0;
            while(!offset_result_valid_o) @(negedge clk_i);
            if(offset_product_o!==expected_offset_product)
                $fatal(1,"shared offset pool product got=%h expected=%h",offset_product_o,
                       expected_offset_product);
            @(negedge clk_i);
        end
        head_retire_i=1;
        @(negedge clk_i);
        head_retire_i=0;
        $display("PASS setup_shared_offset products=2");
        $finish;
    end
endmodule
