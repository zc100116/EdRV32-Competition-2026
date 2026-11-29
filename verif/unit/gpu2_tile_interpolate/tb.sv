module tb;
    reg clk_i = '0;
    reg load_valid_i = '0;
    reg [3:0] load_attribute_i = '0;
    reg [61:0] load_start_i = '0;
    reg [47:0] load_gx_i = '0;
    reg [47:0] load_gy_i = '0;
    reg [9:0] load_exponent_i = '0;
    reg advance_i = '0;
    reg [5:0] pair_x_i = '0;
    reg [5:0] pair_y_i = '0;
    wire [123:0] depth_value_o;
    wire [9:0] depth_exponent_o;
    wire [123:0] texture0_s_value_o;
    wire [9:0] texture0_s_exponent_o;
    wire [123:0] texture0_t_value_o;
    wire [9:0] texture0_t_exponent_o;
    wire [123:0] texture0_q_value_o;
    wire [9:0] texture0_q_exponent_o;
    wire [123:0] texture1_s_value_o;
    wire [9:0] texture1_s_exponent_o;
    wire [123:0] texture1_t_value_o;
    wire [9:0] texture1_t_exponent_o;
    wire [123:0] texture1_q_value_o;
    wire [9:0] texture1_q_exponent_o;
    wire [123:0] red_value_o;
    wire [9:0] red_exponent_o;
    wire [123:0] green_value_o;
    wire [9:0] green_exponent_o;
    wire [123:0] blue_value_o;
    wire [9:0] blue_exponent_o;
    wire [123:0] alpha_value_o;
    wire [9:0] alpha_exponent_o;
    wire [123:0] fog_value_o;
    wire [9:0] fog_exponent_o;
    always #5 clk_i = !clk_i;
    edrv32_gpu2_tile_interpolate dut (
        .clk_i(clk_i),
        .load_valid_i(load_valid_i),
        .load_attribute_i(load_attribute_i),
        .load_start_i(load_start_i),
        .load_gx_i(load_gx_i),
        .load_gy_i(load_gy_i),
        .load_exponent_i(load_exponent_i),
        .advance_i(advance_i),
        .pair_x_i(pair_x_i),
        .pair_y_i(pair_y_i),
        .depth_value_o(depth_value_o),
        .depth_exponent_o(depth_exponent_o),
        .texture0_s_value_o(texture0_s_value_o),
        .texture0_s_exponent_o(texture0_s_exponent_o),
        .texture0_t_value_o(texture0_t_value_o),
        .texture0_t_exponent_o(texture0_t_exponent_o),
        .texture0_q_value_o(texture0_q_value_o),
        .texture0_q_exponent_o(texture0_q_exponent_o),
        .texture1_s_value_o(texture1_s_value_o),
        .texture1_s_exponent_o(texture1_s_exponent_o),
        .texture1_t_value_o(texture1_t_value_o),
        .texture1_t_exponent_o(texture1_t_exponent_o),
        .texture1_q_value_o(texture1_q_value_o),
        .texture1_q_exponent_o(texture1_q_exponent_o),
        .red_value_o(red_value_o),
        .red_exponent_o(red_exponent_o),
        .green_value_o(green_value_o),
        .green_exponent_o(green_exponent_o),
        .blue_value_o(blue_value_o),
        .blue_exponent_o(blue_exponent_o),
        .alpha_value_o(alpha_value_o),
        .alpha_exponent_o(alpha_exponent_o),
        .fog_value_o(fog_value_o),
        .fog_exponent_o(fog_exponent_o)
    );
    wire [123:0] values [0:11];
    wire [9:0] exponents [0:11];
    assign values[0] = depth_value_o;
    assign exponents[0] = depth_exponent_o;
    assign values[1] = texture0_s_value_o;
    assign exponents[1] = texture0_s_exponent_o;
    assign values[2] = texture0_t_value_o;
    assign exponents[2] = texture0_t_exponent_o;
    assign values[3] = texture0_q_value_o;
    assign exponents[3] = texture0_q_exponent_o;
    assign values[4] = texture1_s_value_o;
    assign exponents[4] = texture1_s_exponent_o;
    assign values[5] = texture1_t_value_o;
    assign exponents[5] = texture1_t_exponent_o;
    assign values[6] = texture1_q_value_o;
    assign exponents[6] = texture1_q_exponent_o;
    assign values[7] = red_value_o;
    assign exponents[7] = red_exponent_o;
    assign values[8] = green_value_o;
    assign exponents[8] = green_exponent_o;
    assign values[9] = blue_value_o;
    assign exponents[9] = blue_exponent_o;
    assign values[10] = alpha_value_o;
    assign exponents[10] = alpha_exponent_o;
    assign values[11] = fog_value_o;
    assign exponents[11] = fog_exponent_o;

    reg [9:0] expected_e [0:11];
    reg [123:0] expected;
    reg [31:0] random_state=32'h405162ab;
    integer fd,fields,count,triangle,attr,x,y,bottom,checks=0,stalls=0;
    initial begin
        fd=$fopen("build/grt/interpolate/vectors.txt","r");
        if(fd==0) $fatal(1,"missing interpolate fixture");
        fields=$fscanf(fd,"%d",count);
        if(fields!=1) $fatal(1,"missing interpolation count");
        for(triangle=0;triangle<count;triangle++) begin
            for(attr=0;attr<12;attr++) begin
                @(negedge clk_i);
                fields=$fscanf(fd,"%h %h %h %h %h",load_attribute_i,load_start_i,
                               load_gx_i,load_gy_i,load_exponent_i);
                if(fields!=5) $fatal(1,"missing plane");
                expected_e[attr]=load_exponent_i;
                load_valid_i=1;
            end
            @(negedge clk_i);
            load_valid_i=0;
            for(y=0;y<64;y+=2) for(x=0;x<64;x+=2) for(bottom=0;bottom<2;bottom++) begin
                pair_x_i=6'(x);
                pair_y_i=6'(y+bottom);
                for(attr=0;attr<12;attr++) begin
                    fields=$fscanf(fd,"%h",expected);
                    if(fields!=1) $fatal(1,"missing expected pair");
                    #1;
                    if(values[attr]!==expected || exponents[attr]!==expected_e[attr])
                        $fatal(1,"interpolate triangle=%0d x=%0d y=%0d attr=%0d got=%h expected=%h",
                               triangle,x,y+bottom,attr,values[attr],expected);
                    checks++;
                end
                random_state={random_state[30:0],random_state[31]^random_state[21]^
                              random_state[1]^random_state[0]};
                if(random_state[1:0]==0) begin
                    advance_i=0;
                    @(negedge clk_i);
                    stalls++;
                end
                advance_i=1;
                @(negedge clk_i);
                advance_i=0;
            end
        end
        $fclose(fd);
        $display("PASS interpolate pairs=%0d stalls=%0d",checks,stalls);
        $finish;
    end
endmodule
