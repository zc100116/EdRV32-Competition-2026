module tb;
    parameter ATTRIBUTES = 11;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = '0;
    reg row_valid_i = '0;
    reg [5:0] row_slot_i = '0;
    reg [3:0] row_attribute_i = '0;
    reg [95:0] row_values_i = '0;
    reg release_valid_i = '0;
    reg [5:0] release_slot_i = '0;
    reg [9:0] cancel_context_i = '0;
    wire [9:0] record_ready_i;
    wire [9:0] inverse_ready_i;
    wire [9:0] swapped_i;
    reg [3:0] head_context_i = '0;
    wire [39:0] active_o;
    wire [39:0] packed_o;
    wire [159:0] attribute_o;
    wire reserve_wide_i;
    wire reserve_mul_i;
    wire reserve_add_i;
    wire [319:0] inverse_i;
    wire [99:0] inverse_exponent_i;
    wire [179:0] dx1_i;
    wire [179:0] dy1_i;
    wire [179:0] dx2_i;
    wire [179:0] dy2_i;
    wire [179:0] offset_x_i;
    wire [179:0] offset_y_i;
    wire geometry_mul_valid_i;
    wire [3:0] geometry_mul_context_i;
    wire [4:0] geometry_mul_operation_i;
    wire [48:0] geometry_mul_a_i;
    wire [32:0] geometry_mul_b_i;
    wire geometry_mul_valid_o;
    wire [3:0] geometry_mul_context_o;
    wire [4:0] geometry_mul_operation_o;
    wire geometry_add_valid_i;
    wire [3:0] geometry_add_context_i;
    wire [4:0] geometry_add_operation_i;
    wire [81:0] geometry_add_a_i;
    wire [81:0] geometry_add_b_i;
    wire geometry_add_subtract_i;
    wire geometry_add_valid_o;
    wire [3:0] geometry_add_context_o;
    wire [4:0] geometry_add_operation_o;
    wire geometry_area_valid_i;
    wire [3:0] geometry_area_context_i;
    wire [4:0] geometry_area_operation_i;
    wire [36:0] geometry_area_value_i;
    wire geometry_area_valid_o;
    wire [3:0] geometry_area_context_o;
    wire [4:0] geometry_area_operation_o;
    wire [81:0] geometry_mul_product_o;
    wire [32:0] geometry_mul_q31_o;
    wire [81:0] geometry_add_sum_o;
    wire [31:0] geometry_area_mantissa_o;
    wire [31:0] geometry_area_seed_o;
    wire [9:0] geometry_area_exponent_o;
    reg read_valid_i = '0;
    reg [5:0] read_slot_i = '0;
    reg read_gx_i = '0;
    reg [5:0] capture_slot_i = '0;
    wire [91:0] capture_even_o;
    wire [91:0] capture_odd_o;
    reg gpu_stop_i = '0;
    edrv32_gpu2_tile_setup_math dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .row_valid_i(row_valid_i),
        .row_slot_i(row_slot_i),
        .row_attribute_i(row_attribute_i),
        .row_values_i(row_values_i),
        .release_valid_i(release_valid_i),
        .release_slot_i(release_slot_i),
        .cancel_context_i(cancel_context_i),
        .record_ready_i(record_ready_i),
        .inverse_ready_i(inverse_ready_i),
        .swapped_i(swapped_i),
        .head_context_i(head_context_i),
        .active_o(active_o),
        .packed_o(packed_o),
        .attribute_o(attribute_o),
        .reserve_wide_i(reserve_wide_i),
        .reserve_mul_i(reserve_mul_i),
        .reserve_add_i(reserve_add_i),
        .inverse_i(inverse_i),
        .inverse_exponent_i(inverse_exponent_i),
        .dx1_i(dx1_i),
        .dy1_i(dy1_i),
        .dx2_i(dx2_i),
        .dy2_i(dy2_i),
        .offset_x_i(offset_x_i),
        .offset_y_i(offset_y_i),
        .geometry_mul_valid_i(geometry_mul_valid_i),
        .geometry_mul_context_i(geometry_mul_context_i),
        .geometry_mul_operation_i(geometry_mul_operation_i),
        .geometry_mul_a_i(geometry_mul_a_i),
        .geometry_mul_b_i(geometry_mul_b_i),
        .geometry_mul_valid_o(geometry_mul_valid_o),
        .geometry_mul_context_o(geometry_mul_context_o),
        .geometry_mul_operation_o(geometry_mul_operation_o),
        .geometry_add_valid_i(geometry_add_valid_i),
        .geometry_add_context_i(geometry_add_context_i),
        .geometry_add_operation_i(geometry_add_operation_i),
        .geometry_add_a_i(geometry_add_a_i),
        .geometry_add_b_i(geometry_add_b_i),
        .geometry_add_subtract_i(geometry_add_subtract_i),
        .geometry_add_valid_o(geometry_add_valid_o),
        .geometry_add_context_o(geometry_add_context_o),
        .geometry_add_operation_o(geometry_add_operation_o),
        .geometry_area_valid_i(geometry_area_valid_i),
        .geometry_area_context_i(geometry_area_context_i),
        .geometry_area_operation_i(geometry_area_operation_i),
        .geometry_area_value_i(geometry_area_value_i),
        .geometry_area_valid_o(geometry_area_valid_o),
        .geometry_area_context_o(geometry_area_context_o),
        .geometry_area_operation_o(geometry_area_operation_o),
        .geometry_mul_product_o(geometry_mul_product_o),
        .geometry_mul_q31_o(geometry_mul_q31_o),
        .geometry_add_sum_o(geometry_add_sum_o),
        .geometry_area_mantissa_o(geometry_area_mantissa_o),
        .geometry_area_seed_o(geometry_area_seed_o),
        .geometry_area_exponent_o(geometry_area_exponent_o),
        .read_valid_i(read_valid_i),
        .read_slot_i(read_slot_i),
        .read_gx_i(read_gx_i),
        .capture_slot_i(capture_slot_i),
        .capture_even_o(capture_even_o),
        .capture_odd_o(capture_odd_o),
        .gpu_stop_i(gpu_stop_i)
    );
    reg geo_header_valid_i = '0;
    reg [3:0] geo_header_context_i = '0;
    reg [17:0] geo_header_dx1_i = '0;
    reg [17:0] geo_header_dy1_i = '0;
    reg [17:0] geo_header_dx2_i = '0;
    reg [17:0] geo_header_dy2_i = '0;
    reg [17:0] geo_header_offset_x_i = '0;
    reg [17:0] geo_header_offset_y_i = '0;
    reg [6:0] geo_header_tile_x_i = '0;
    reg [6:0] geo_header_tile_y_i = '0;
    reg geo_header_clockwise_i = '0;
    reg context_release = '0;
    reg [3:0] context_release_id = '0;
    reg geo_offset_valid_i = '0;
    wire geo_offset_ready_o;
    reg [3:0] geo_offset_context_i = '0;
    reg [48:0] geo_offset_a_i = '0;
    reg [32:0] geo_offset_b_i = '0;
    wire geo_offset_result_valid_o;
    wire [81:0] geo_offset_product_o;
    wire [9:0] geo_raster_ready_o;
    wire [9:0] geo_degenerate_o;
    wire [139:0] geo_tile_relative_o;
    wire geo_orientation_valid_o;
    wire [3:0] geo_orientation_context_o;
    wire geo_orientation_back_o;
    wire geo_orientation_degenerate_o;
    reg [3:0] geo_raster_context_i = '0;
    wire [36:0] geo_edge0_o;
    wire [21:0] geo_step_x0_o;
    wire [21:0] geo_step_y0_o;
    wire [36:0] geo_edge1_o;
    wire [21:0] geo_step_x1_o;
    wire [21:0] geo_step_y1_o;
    wire [36:0] geo_edge2_o;
    wire [21:0] geo_step_x2_o;
    wire [21:0] geo_step_y2_o;
    wire [2:0] geo_top_left_o;
    edrv32_gpu2_tile_geometry geometry (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .header_valid_i(geo_header_valid_i),
        .header_context_i(geo_header_context_i),
        .header_dx1_i(geo_header_dx1_i),
        .header_dy1_i(geo_header_dy1_i),
        .header_dx2_i(geo_header_dx2_i),
        .header_dy2_i(geo_header_dy2_i),
        .header_offset_x_i(geo_header_offset_x_i),
        .header_offset_y_i(geo_header_offset_y_i),
        .header_tile_x_i(geo_header_tile_x_i),
        .header_tile_y_i(geo_header_tile_y_i),
        .header_clockwise_i(geo_header_clockwise_i),
        .release_valid_i(context_release),
        .release_context_i(context_release_id),
        .head_context_i(head_context_i),
        .offset_valid_i(geo_offset_valid_i),
        .offset_ready_o(geo_offset_ready_o),
        .offset_context_i(geo_offset_context_i),
        .offset_a_i(geo_offset_a_i),
        .offset_b_i(geo_offset_b_i),
        .offset_result_valid_o(geo_offset_result_valid_o),
        .offset_product_o(geo_offset_product_o),
        .reserve_mul_o(reserve_mul_i),
        .geometry_mul_valid_o(geometry_mul_valid_i),
        .geometry_mul_context_o(geometry_mul_context_i),
        .geometry_mul_operation_o(geometry_mul_operation_i),
        .reserve_add_o(reserve_add_i),
        .geometry_add_valid_o(geometry_add_valid_i),
        .geometry_add_context_o(geometry_add_context_i),
        .geometry_add_operation_o(geometry_add_operation_i),
        .reserve_area_o(reserve_wide_i),
        .geometry_area_valid_o(geometry_area_valid_i),
        .geometry_area_context_o(geometry_area_context_i),
        .geometry_area_operation_o(geometry_area_operation_i),
        .geometry_mul_a_o(geometry_mul_a_i),
        .geometry_mul_b_o(geometry_mul_b_i),
        .geometry_add_a_o(geometry_add_a_i),
        .geometry_add_b_o(geometry_add_b_i),
        .geometry_add_subtract_o(geometry_add_subtract_i),
        .geometry_area_value_o(geometry_area_value_i),
        .result_mul_valid_i(geometry_mul_valid_o),
        .result_mul_context_i(geometry_mul_context_o),
        .result_mul_operation_i(geometry_mul_operation_o),
        .result_add_valid_i(geometry_add_valid_o),
        .result_add_context_i(geometry_add_context_o),
        .result_add_operation_i(geometry_add_operation_o),
        .result_area_valid_i(geometry_area_valid_o),
        .result_area_context_i(geometry_area_context_o),
        .result_area_operation_i(geometry_area_operation_o),
        .result_mul_product_i(geometry_mul_product_o),
        .result_mul_q31_i(geometry_mul_q31_o),
        .result_add_sum_i(geometry_add_sum_o),
        .result_area_mantissa_i(geometry_area_mantissa_o),
        .result_area_seed_i(geometry_area_seed_o),
        .result_area_exponent_i(geometry_area_exponent_o),
        .inverse_ready_o(inverse_ready_i),
        .raster_ready_o(geo_raster_ready_o),
        .swapped_o(swapped_i),
        .degenerate_o(geo_degenerate_o),
        .inverse_o(inverse_i),
        .inverse_exponent_o(inverse_exponent_i),
        .tile_relative_o(geo_tile_relative_o),
        .dx1_o(dx1_i),
        .dy1_o(dy1_i),
        .dx2_o(dx2_i),
        .dy2_o(dy2_i),
        .offset_x_o(offset_x_i),
        .offset_y_o(offset_y_i),
        .orientation_valid_o(geo_orientation_valid_o),
        .orientation_context_o(geo_orientation_context_o),
        .orientation_back_o(geo_orientation_back_o),
        .orientation_degenerate_o(geo_orientation_degenerate_o),
        .raster_context_i(geo_raster_context_i),
        .edge0_o(geo_edge0_o),
        .step_x0_o(geo_step_x0_o),
        .step_y0_o(geo_step_y0_o),
        .edge1_o(geo_edge1_o),
        .step_x1_o(geo_step_x1_o),
        .step_y1_o(geo_step_y1_o),
        .edge2_o(geo_edge2_o),
        .step_x2_o(geo_step_x2_o),
        .step_y2_o(geo_step_y2_o),
        .top_left_o(geo_top_left_o),
        .gpu_stop_i(gpu_stop_i)
    );
    reg [9:0] pending_headers = 0;
    reg [9:0] orientation_ready = 0;
    reg [17:0] original_factors [0:127][0:5];
    reg [6:0] tile_relative [0:127][0:1];
    reg [36:0] expected_edges [0:127][0:2];
    reg [21:0] expected_steps [0:127][0:5];
    reg [2:0] expected_top_left [0:127];
    integer geo_fd;
    integer header_pick;
    assign record_ready_i = orientation_ready;
    reg [31:0] inverse [0:127];
    reg [9:0] inverse_e [0:127];
    reg [17:0] factor [0:127][0:5];
    reg swap [0:127];
    reg [95:0] values [0:2047];
    reg [153:0] expected [0:2047];
    integer job [0:9];
    integer next_attribute [0:39];
    integer produced [0:9];
    integer finish_cycle [0:127];
    reg [9:0] finished = 0;
    reg [39:0] reserved = 0;
    integer count;
    integer admitted;
    integer head;
    integer checked;
    integer cycles = 0;
    integer first_cycle = 0;
    integer collect_phase = 0;
    integer collect_slot;
    integer collect_job;
    integer collect_attribute;
    reg [47:0] saved_start;
    reg [47:0] saved_gy;
    reg [9:0] saved_e;
    integer fd;
    integer fields;
    integer triangle;
    integer attr;
    integer ctx;
    integer s;
    integer k;
    integer pick;
    integer issue;
    integer delta;
    integer maximum_gap;
    task load_context(input integer c,input integer number);
        begin
            job[c] = number;
            produced[c] = 0;
            finished[c] = 0;
            for (integer p=0;p<4;p++) next_attribute[c*4+p] = p;
            pending_headers[c] = 1;
            orientation_ready[c] = 0;
        end
    endtask
    always @(posedge clk_i) if(rst_n_i) begin
        cycles++;
        if(cycles>500000) $fatal(1,"timeout checked=%0d active=%x packed=%x",checked,active_o,packed_o);
    end
    initial begin
        fd=$fopen("build/grt/setup_geometry/vectors.txt","r");
        if(fd==0) $fatal(1,"missing setup_math fixture");
        fields=$fscanf(fd,"%d",count);
        if(fields!=1) $fatal(1,"missing count");
        for(triangle=0;triangle<count;triangle++) begin
            fields=$fscanf(fd,"%h %h %h %h %h %h %h %h %h",inverse[triangle],inverse_e[triangle],
                factor[triangle][0],factor[triangle][1],factor[triangle][2],factor[triangle][3],factor[triangle][4],
                factor[triangle][5],swap[triangle]);
            if(fields!=9) $fatal(1,"missing geometry %0d",triangle);
            for(attr=0;attr<16;attr++) begin
                fields=$fscanf(fd,"%h %h",values[triangle*16+attr],expected[triangle*16+attr]);
                if(fields!=2) $fatal(1,"missing attribute %0d:%0d",triangle,attr);
            end
        end
        $fclose(fd);
        geo_fd=$fopen("build/grt/setup_geometry/geometry.txt","r");
        if(geo_fd==0) $fatal(1,"missing geometry fixture");
        for(triangle=0;triangle<count;triangle++) begin
            for(k=0;k<6;k++) begin
                fields=$fscanf(geo_fd,"%h",original_factors[triangle][k]);
                if(fields!=1) $fatal(1,"missing source geometry");
            end
            for(k=0;k<2;k++) begin
                fields=$fscanf(geo_fd,"%h",tile_relative[triangle][k]);
                if(fields!=1) $fatal(1,"missing relative tile");
            end
            for(k=0;k<3;k++) begin
                fields=$fscanf(geo_fd,"%h",expected_edges[triangle][k]);
                if(fields!=1) $fatal(1,"missing edge");
            end
            for(k=0;k<6;k++) begin
                fields=$fscanf(geo_fd,"%h",expected_steps[triangle][k]);
                if(fields!=1) $fatal(1,"missing step");
            end
            fields=$fscanf(geo_fd,"%h",expected_top_left[triangle]);
            if(fields!=1) $fatal(1,"missing top-left");
        end
        $fclose(geo_fd);
        repeat(3) @(negedge clk_i);
        for(ctx=0;ctx<10;ctx++) load_context(ctx,ctx);
        admitted=10;head=0;checked=0;
        rst_n_i=1;
        while(head<count) begin
            @(negedge clk_i);
            geo_header_valid_i=0;
            context_release=0;
            if(geo_orientation_valid_o) begin
                orientation_ready[geo_orientation_context_o]=1;
                if(geo_orientation_back_o != !swap[job[geo_orientation_context_o]] ||
                   geo_orientation_degenerate_o)
                    $fatal(1,"orientation context %0d",geo_orientation_context_o);
            end
            if(release_valid_i) reserved[release_slot_i]=0;
            release_valid_i=0;
            row_valid_i=0;
            if(collect_phase==1) begin
                saved_start=capture_even_o[47:0];
                saved_gy=capture_odd_o[47:0];
                saved_e=capture_even_o[91:82];
                read_gx_i=1;
                collect_phase=2;
            end else begin
                if(collect_phase==2) begin
                    if({saved_e,saved_gy,capture_even_o[47:0],saved_start} !==
                        expected[collect_job*16+collect_attribute])
                        $fatal(1,"plane triangle=%0d attr=%0d got=%h expected=%h t=%0t",
                            collect_job,collect_attribute,
                            {saved_e,saved_gy,capture_even_o[47:0],saved_start},
                            expected[collect_job*16+collect_attribute],$time);
                    if(first_cycle==0) first_cycle=cycles;
                    checked++;
                    ctx=collect_slot/4;
                    produced[ctx]++;
                    if(produced[ctx]==ATTRIBUTES) finished[ctx]=1;
                    release_valid_i=1;
                    release_slot_i=6'(collect_slot);
                end
                collect_phase=0;
                read_valid_i=0;
                pick=-1;
                for(k=0;k<40;k++) begin
                    s=((head%10)*4+k)%40;
                    if(pick<0 && packed_o[s] && !reserved[s]) pick=s;
                end
                if(pick>=0) begin
                    collect_slot=pick;
                    collect_job=job[pick/4];
                    collect_attribute=int'(attribute_o[pick*4 +: 4]);
                    reserved[pick]=1;
                    read_valid_i=1;
                    read_slot_i=6'(pick);
                    capture_slot_i=6'(pick);
                    read_gx_i=0;
                    collect_phase=1;
                end
            end
            ctx=head%10;
            if(finished[ctx] && geo_raster_ready_o[ctx]) begin
                geo_raster_context_i=4'(ctx);
                #1;
                if(inverse_i[ctx*32 +: 32] !== inverse[head] ||
                   inverse_exponent_i[ctx*10 +: 10] !== inverse_e[head])
                    $fatal(1,"inverse triangle=%0d got=%h/%h expected=%h/%h",head,
                        inverse_i[ctx*32 +: 32],inverse_exponent_i[ctx*10 +: 10],
                        inverse[head],inverse_e[head]);
                if({geo_edge2_o,geo_edge1_o,geo_edge0_o} !==
                   {expected_edges[head][2],expected_edges[head][1],expected_edges[head][0]})
                    $fatal(1,"edges triangle=%0d got=%h/%h/%h expected=%h/%h/%h",head,
                        geo_edge0_o,geo_edge1_o,geo_edge2_o,expected_edges[head][0],
                        expected_edges[head][1],expected_edges[head][2]);
                if({geo_step_y2_o,geo_step_y1_o,geo_step_y0_o,
                    geo_step_x2_o,geo_step_x1_o,geo_step_x0_o} !==
                   {expected_steps[head][5],expected_steps[head][4],expected_steps[head][3],
                    expected_steps[head][2],expected_steps[head][1],expected_steps[head][0]} ||
                   geo_top_left_o !== expected_top_left[head])
                    $fatal(1,"steps/top-left triangle=%0d",head);
                context_release=1;
                context_release_id=4'(ctx);
                finish_cycle[head]=cycles+1;
                finished[ctx]=0;
                if(admitted<count) begin
                    load_context(ctx,admitted);
                    admitted++;
                end else job[ctx]=-1;
                head++;
            end
            head_context_i=4'(head%10);
            header_pick=-1;
            for(k=0;k<10;k++) if(header_pick<0 && pending_headers[k]) header_pick=k;
            if(header_pick>=0) begin
                ctx=header_pick;
                triangle=job[ctx];
                geo_header_valid_i=1;
                geo_header_context_i=4'(ctx);
                geo_header_dx1_i=original_factors[triangle][0];
                geo_header_dy1_i=original_factors[triangle][1];
                geo_header_dx2_i=original_factors[triangle][2];
                geo_header_dy2_i=original_factors[triangle][3];
                geo_header_offset_x_i=original_factors[triangle][4];
                geo_header_offset_y_i=original_factors[triangle][5];
                geo_header_tile_x_i=tile_relative[triangle][0];
                geo_header_tile_y_i=tile_relative[triangle][1];
                pending_headers[ctx]=0;
            end
            issue=-1;
            for(k=0;k<40;k++) begin
                s=((head%10)*4+k)%40;
                if(issue<0 && job[s/4]>=0 && !active_o[s] && next_attribute[s]<ATTRIBUTES)
                    issue=s;
            end
            if(issue>=0) begin
                ctx=issue/4;
                attr=next_attribute[issue];
                row_slot_i=6'(issue);
                row_attribute_i=4'(attr);
                row_values_i=values[job[ctx]*16+attr];
                row_valid_i=1;
                next_attribute[issue]+=4;
            end
        end
        row_valid_i=0;
        @(negedge clk_i);
        release_valid_i=0;
        repeat(3) @(negedge clk_i);
        delta=finish_cycle[count-11]-finish_cycle[9];
        maximum_gap=0;
        for(triangle=10;triangle<count-10;triangle++)
            if(finish_cycle[triangle]-finish_cycle[triangle-1]>maximum_gap)
                maximum_gap=finish_cycle[triangle]-finish_cycle[triangle-1];
        $display("PASS setup_geometry attrs=%0d triangles=%0d coefficients=%0d first=%0d",
            ATTRIBUTES,count,checked,first_cycle);
        $display("shared_geometry_and_math: steady=%0d cycles/%0d triangles max_gap=%0d",
            delta,count-20,maximum_gap);
        $finish;
    end
endmodule
