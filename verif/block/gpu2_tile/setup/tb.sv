module tb;
    parameter ATTRIBUTES = 11;
    reg clk_i = '0;
    reg rst_n_i = '0;
    reg reference_valid_i = '0;
    wire reference_ready_o;
    reg [15:0] reference_attributes_i = '0;
    wire [3:0] reference_context_o;
    reg header_valid_i = '0;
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
    // Passive observations of real scoreboards, write calendars and issue decisions.
    wire [39:0] diagnostic_dependency_wait;
    wire [39:0] diagnostic_calendar_wait;
    wire [39:0] diagnostic_ready_wait;
    wire [39:0] diagnostic_raw_mul;
    wire [39:0] diagnostic_mul_eligible;
    wire [39:0] diagnostic_calendar_any;
    wire [39:0] diagnostic_inverse_wait;
    integer activity_cycles=0,active_slots=0,dependency_wait=0,calendar_wait=0,ready_wait=0;
    integer calendar_any=0,packed_wait=0,inverse_wait=0;
    integer active_contexts=0,released_slots=0,lifetime_sum=0,lifetime_max=0;
    integer port_issues [0:12];
    integer geometry_issues [0:2];
    integer pool_hidden [0:3];
    integer activated_cycle [0:39];
    genvar diagnostic_slot;
    generate
        for(diagnostic_slot=0;diagnostic_slot<40;diagnostic_slot++) begin : g_diagnostic
            wire [28:0] dependency_ready;
            assign dependency_ready[0] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[0] && dut.u_setup_math.u_issue.record_port_ready_i[0];
            assign dependency_ready[1] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[1] && (dut.u_setup_math.u_issue.swapped_i[(diagnostic_slot/4)] ?
                    dut.u_setup_math.u_issue.record_port_ready_i[2] : dut.u_setup_math.u_issue.record_port_ready_i[1]);
            assign dependency_ready[2] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[2] && (dut.u_setup_math.u_issue.swapped_i[(diagnostic_slot/4)] ?
                    dut.u_setup_math.u_issue.record_port_ready_i[1] : dut.u_setup_math.u_issue.record_port_ready_i[2]);
            assign dependency_ready[3] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[3] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[0] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[1] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[2];
            assign dependency_ready[4] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[4] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[3] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[1];
            assign dependency_ready[5] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[5] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[3] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[2];
            assign dependency_ready[6] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[6] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[4];
            assign dependency_ready[7] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[7] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[5];
            assign dependency_ready[8] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[8] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[4];
            assign dependency_ready[9] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[9] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[5];
            assign dependency_ready[10] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[10] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[6] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[7];
            assign dependency_ready[11] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[11] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[8] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[9];
            assign dependency_ready[12] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[12] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[10];
            assign dependency_ready[13] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[13] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[11];
            assign dependency_ready[14] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[14] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[12] && dut.u_setup_math.u_issue.inverse_ready_i[(diagnostic_slot/4)];
            assign dependency_ready[15] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[15] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[13] && dut.u_setup_math.u_issue.inverse_ready_i[(diagnostic_slot/4)];
            assign dependency_ready[16] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[16] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[14];
            assign dependency_ready[17] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[17] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[15];
            assign dependency_ready[18] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[18] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[16];
            assign dependency_ready[19] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[19] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[17];
            assign dependency_ready[20] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[20] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[18];
            assign dependency_ready[21] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[21] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[19];
            assign dependency_ready[22] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[22] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[20] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[21];
            assign dependency_ready[23] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[23] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[22];
            assign dependency_ready[24] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[24] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[23] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[3];
            assign dependency_ready[25] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[25] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[24];
            assign dependency_ready[26] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[26] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[25] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[16] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[17];
            assign dependency_ready[27] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[27] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[25] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[16] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[17];
            assign dependency_ready[28] = dut.u_setup_math.u_issue.g_slot[diagnostic_slot].active_r && dut.u_setup_math.u_issue.record_ready_i[(diagnostic_slot/4)] &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[28] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[25] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[16] && dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[17];
            assign diagnostic_dependency_wait[diagnostic_slot] =
                dut.active_w[diagnostic_slot] && !(|dependency_ready);
            assign diagnostic_calendar_any[diagnostic_slot] =
                |(dependency_ready & ~dut.u_setup_math.u_issue.g_slot[diagnostic_slot].ready_w);
            assign diagnostic_inverse_wait[diagnostic_slot] = dut.active_w[diagnostic_slot] &&
                !dut.u_setup_math.u_issue.inverse_ready_i[diagnostic_slot/4] &&
                ((dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[12] &&
                  !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[14]) ||
                 (dut.u_setup_math.u_issue.g_slot[diagnostic_slot].done_r[13] &&
                  !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].issued_r[15]));
            assign diagnostic_calendar_wait[diagnostic_slot] = (|dependency_ready) &&
                !(|dut.u_setup_math.u_issue.g_slot[diagnostic_slot].ready_w);
            assign diagnostic_ready_wait[diagnostic_slot] =
                (|dut.u_setup_math.u_issue.g_slot[diagnostic_slot].ready_w) &&
                !dut.u_setup_math.u_issue.g_slot[diagnostic_slot].selected_w;
            assign diagnostic_raw_mul[diagnostic_slot] =
                |dut.u_setup_math.u_issue.g_slot[diagnostic_slot].mul_w;
            assign diagnostic_mul_eligible[diagnostic_slot] =
                dut.u_setup_math.u_issue.mul_eligible_w[diagnostic_slot];
        end
    endgenerate
    reg [81:0] expected_offset_product;
    always @(posedge clk_i) if(rst_n_i) begin
        cycles++;
        if(dut.u_setup_math.row_valid_i)
            activated_cycle[dut.u_setup_math.row_slot_i]=cycles;
        if(retired>=128 && retired<384) begin
            activity_cycles++;
            active_slots+=$countones(dut.active_w);
            active_contexts+=int'(dut.count_r);
            dependency_wait+=$countones(diagnostic_dependency_wait);
            calendar_wait+=$countones(diagnostic_calendar_wait);
            calendar_any+=$countones(diagnostic_calendar_any);
            packed_wait+=$countones(dut.packed_w);
            inverse_wait+=$countones(diagnostic_inverse_wait);
            ready_wait+=$countones(diagnostic_ready_wait);
            for(integer port=0;port<13;port++)
                port_issues[port]+=int'(dut.u_setup_math.u_issue.selected_valid_w[port]);
            geometry_issues[0]+=int'(dut.geometry_area_valid_w);
            geometry_issues[1]+=int'(dut.geometry_mul_valid_w);
            geometry_issues[2]+=int'(dut.geometry_add_valid_w);
            for(integer pool=0;pool<4;pool++) begin
                if(!dut.u_setup_math.u_issue.selected_valid_w[pool+3]) begin
                    for(integer slot=pool;slot<40;slot+=4)
                        pool_hidden[pool]+=int'(diagnostic_raw_mul[slot] &&
                                               !diagnostic_mul_eligible[slot]);
                end
            end
            if(dut.finish_valid_r) begin
                released_slots++;
                lifetime_sum+=cycles-activated_cycle[dut.finish_slot_r];
                if(cycles-activated_cycle[dut.finish_slot_r]>lifetime_max)
                    lifetime_max=cycles-activated_cycle[dut.finish_slot_r];
            end
        end

        if(cycles>500000) $fatal(1,"setup timeout admitted=%0d retired=%0d",admitted,retired);
    end
    initial begin
        for(integer port=0;port<13;port++) port_issues[port]=0;
        for(integer pool=0;pool<4;pool++) pool_hidden[pool]=0;
        for(integer family=0;family<3;family++) geometry_issues[family]=0;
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
                qtail=(qtail+1)%4;
                qcount++;
            end
            if(admitted<count+3 && reference_ready_o) begin
                reference_valid_i=1;
                ctx=int'(reference_context_o);
                jobs[ctx]=admitted;
                requested[ctx]=0;
                header_valid_i=1;
                header_context_i=4'(ctx);
                if(admitted<count) begin
                    header_dx1_i=factors[admitted][0];
                    header_dy1_i=factors[admitted][1];
                    header_dx2_i=factors[admitted][2];
                    header_dy2_i=factors[admitted][3];
                    header_offset_x_i=factors[admitted][4];
                    header_offset_y_i=factors[admitted][5];
                    header_tile_x_i=relative[admitted][0];
                    header_tile_y_i=relative[admitted][1];
                end else begin
                    header_dx1_i=18'd8;
                    header_dy1_i=18'd8;
                    header_dx2_i=18'd16;
                    header_dy2_i=18'd16;
                    header_offset_x_i=0;
                    header_offset_y_i=0;
                    header_tile_x_i=0;
                    header_tile_y_i=0;
                end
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
        $display("activity clocks=%0d active_slots=%0d contexts=%0d dependency_wait=%0d calendar_wait=%0d ready_wait=%0d released=%0d lifetime_sum=%0d lifetime_max=%0d",
                 activity_cycles,active_slots,active_contexts,dependency_wait,calendar_wait,
                 ready_wait,released_slots,lifetime_sum,lifetime_max);
        $write("issue_ports");
        for(integer port=0;port<13;port++) $write(" %0d",port_issues[port]);
        $write(" geometry");
        for(integer family=0;family<3;family++) $write(" %0d",geometry_issues[family]);
        $write(" mul_priority_hidden_slotclocks");
        for(integer pool=0;pool<4;pool++) $write(" %0d",pool_hidden[pool]);
        $write("\n");
        $display("waiting calendar_any=%0d packed=%0d inverse=%0d",
                 calendar_any,packed_wait,inverse_wait);
        reference_attributes_i=16'h0004;
        reference_valid_i=1;
        header_valid_i=1;
        header_context_i=reference_context_o;
        header_dx1_i=factors[0][0];header_dy1_i=factors[0][1];
        header_dx2_i=factors[0][2];header_dy2_i=factors[0][3];
        header_offset_x_i=factors[0][4];header_offset_y_i=factors[0][5];
        header_tile_x_i=0;header_tile_y_i=0;
        request_ready_i=1;
        @(negedge clk_i);
        reference_valid_i=0;header_valid_i=0;
        while(!request_valid_o) @(negedge clk_i);
        source_slot_i=request_slot_o;source_attribute_i=request_attribute_o;
        source_values_i=values[2];source_valid_i=1;
        @(negedge clk_i);
        source_valid_i=0;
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
