module tb;
    reg clk_i = '0;
    reg rst_n_i = '0;
    reg load_valid_i = '0;
    wire load_ready_o;
    reg [3:0] load_context_i = '0;
    reg [47:0] load_gx_i = '0;
    reg [47:0] load_gy_i = '0;
    reg [9:0] load_exponent_i = '0;
    reg load_enable_i = '0;
    reg load_depth24_i = '0;
    reg [31:0] load_factor_i = '0;
    reg [31:0] load_units_i = '0;
    wire multiply_valid_o;
    reg multiply_ready_i = '0;
    wire [3:0] multiply_context_o;
    wire [48:0] multiply_a_o;
    wire [32:0] multiply_b_o;
    wire product_valid_i;
    wire [81:0] product_i;
    wire packet_valid_o;
    wire [2:0] packet_mode_o;
    wire [111:0] packet_a_o;
    wire [23:0] packet_b_o;
    reg gpu_stop_i = '0;
    always #5 clk_i = !clk_i;
    edrv32_gpu2_tile_offset dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .load_valid_i(load_valid_i),
        .load_ready_o(load_ready_o),
        .load_context_i(load_context_i),
        .load_gx_i(load_gx_i),
        .load_gy_i(load_gy_i),
        .load_exponent_i(load_exponent_i),
        .load_enable_i(load_enable_i),
        .load_depth24_i(load_depth24_i),
        .load_factor_i(load_factor_i),
        .load_units_i(load_units_i),
        .multiply_valid_o(multiply_valid_o),
        .multiply_ready_i(multiply_ready_i),
        .multiply_context_o(multiply_context_o),
        .multiply_a_o(multiply_a_o),
        .multiply_b_o(multiply_b_o),
        .product_valid_i(product_valid_i),
        .product_i(product_i),
        .packet_valid_o(packet_valid_o),
        .packet_mode_o(packet_mode_o),
        .packet_a_o(packet_a_o),
        .packet_b_o(packet_b_o),
        .gpu_stop_i(gpu_stop_i)
    );

    wire unused_multiply_valid;
    wire [9:0] unused_exponent;
    wire [32:0] unused_q31;
    reg [4:0] product_valid=0;
    assign product_valid_i=product_valid[4];
    always @(posedge clk_i) begin
        if(!rst_n_i || gpu_stop_i) product_valid<=0;
        else product_valid<={product_valid[3:0],multiply_valid_o && multiply_ready_i};
    end
    edrv32_gpu2_tile_multiply multiplier (
        .clk_i(clk_i),.rst_n_i(rst_n_i),.valid_i(1'b1),.a_i(multiply_a_o),.b_i(multiply_b_o),
        .exponent_a_i(10'b0),.exponent_b_i(10'b0),.write_valid_o(unused_multiply_valid),
        .write_product_o(product_i),.write_exponent_o(unused_exponent),.write_q31_o(unused_q31)
    );
    reg depth_valid=0;
    reg [61:0] depth_mantissa=0;
    wire depth_result_valid;
    wire [23:0] depth_code;
    edrv32_gpu2_tile_depth depth (
        .clk_i(clk_i),.rst_n_i(rst_n_i),.valid_i(depth_valid),.mantissa_i(depth_mantissa),
        .exponent_i(load_exponent_i),.depth24_i(load_depth24_i),.packet_mode_i(packet_mode_o),
        .packet_a_i(packet_a_o),.packet_b_i(packet_b_o),.valid_o(depth_result_valid),
        .code_o(depth_code),.gpu_stop_i(gpu_stop_i)
    );
    reg [2:0] expected_mode;
    reg [111:0] expected_a;
    reg [23:0] expected_b;
    reg [61:0] values [0:15];
    reg [23:0] expected_codes [0:15];
    integer fd,fields,count,group,n,index,received=0,checked=0,cycles=0,multiplications=0;
    always @(posedge clk_i) if(rst_n_i) begin
        cycles++;
        if(cycles>1000000) $fatal(1,"offset timeout group=%0d",group);
        if(multiply_valid_o && multiply_ready_i) multiplications++;
    end
    always @(negedge clk_i) if(rst_n_i) begin
        multiply_ready_i=cycles%7!=0;
        if(depth_result_valid) begin
            if(depth_code!==expected_codes[received])
                $fatal(1,"offset depth group=%0d index=%0d got=%h expected=%h",
                       group,received,depth_code,expected_codes[received]);
            received++;checked++;
        end
    end
    initial begin
        fd=$fopen("build/grt/offset/vectors.txt","r");
        if(fd==0) $fatal(1,"missing offset fixture");
        fields=$fscanf(fd,"%d",count);
        if(fields!=1) $fatal(1,"missing offset count");
        repeat(3) @(negedge clk_i);
        rst_n_i=1;
        for(group=0;group<count;group++) begin
            fields=$fscanf(fd,"%h %h %h %h %h %h %h %h %h %h %d",load_depth24_i,
                           load_exponent_i,load_gx_i,load_gy_i,load_factor_i,load_units_i,
                           load_enable_i,expected_mode,expected_a,expected_b,n);
            if(fields!=11) $fatal(1,"missing offset input");
            for(index=0;index<n;index++) begin
                fields=$fscanf(fd,"%h %h",values[index],expected_codes[index]);
                if(fields!=2) $fatal(1,"missing offset depth sample");
            end
            load_context_i=4'(group%10);
            while(!load_ready_o) @(negedge clk_i);
            load_valid_i=1;
            @(negedge clk_i);
            load_valid_i=0;
            while(!packet_valid_o) @(negedge clk_i);
            if(packet_mode_o!==expected_mode || packet_a_o!==expected_a || packet_b_o!==expected_b)
                $fatal(1,"offset packet group=%0d e=%0d got=%h/%h/%h expected=%h/%h/%h",group,
                       $signed(load_exponent_i),packet_mode_o,packet_a_o,packet_b_o,
                       expected_mode,expected_a,expected_b);
            received=0;
            for(index=0;index<n;index++) begin
                @(negedge clk_i);
                depth_valid=1;depth_mantissa=values[index];
            end
            @(negedge clk_i);
            depth_valid=0;
            while(received<n) @(negedge clk_i);
            @(negedge clk_i);
        end
        $fclose(fd);
        $display("PASS offset packets=%0d depths=%0d native_products=%0d",count,checked,multiplications);
        $finish;
    end
endmodule
