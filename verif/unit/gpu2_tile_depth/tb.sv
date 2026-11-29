module tb;
    reg clk_i=0;
    always #5 clk_i=!clk_i;
    reg rst_n_i=0;
    reg valid_i=0;
    reg [61:0] mantissa_i=0;
    reg [9:0] exponent_i=0;
    reg depth24_i=0;
    reg [2:0] packet_mode_i=0;
    reg [111:0] packet_a_i=0;
    reg [23:0] packet_b_i=0;
    wire valid_o;
    wire [23:0] code_o;
    reg gpu_stop_i=0;
    edrv32_gpu2_tile_depth dut (
        .clk_i(clk_i),.rst_n_i(rst_n_i),.valid_i(valid_i),.mantissa_i(mantissa_i),
        .exponent_i(exponent_i),.depth24_i(depth24_i),.packet_mode_i(packet_mode_i),
        .packet_a_i(packet_a_i),.packet_b_i(packet_b_i),.valid_o(valid_o),.code_o(code_o),
        .gpu_stop_i(gpu_stop_i)
    );
    reg [23:0] expected [0:15];
    reg [61:0] values [0:15];
    integer fd,fields,count,group,n,index,received=0,checked=0,cycle=0;
    integer issued [0:15];
    always @(posedge clk_i) if(rst_n_i) cycle++;
    always @(negedge clk_i) if(rst_n_i && valid_o) begin
        if(code_o!==expected[received] || cycle-issued[received]!=6)
            $fatal(1,"depth group=%0d index=%0d e=%0d mode=%0d got=%h expected=%h latency=%0d",
                   group,received,$signed(exponent_i),packet_mode_i,code_o,expected[received],
                   cycle-issued[received]);
        received++;checked++;
    end
    initial begin
        fd=$fopen("build/grt/depth/vectors.txt","r");
        if(fd==0) $fatal(1,"missing depth vectors");
        fields=$fscanf(fd,"%d",count);
        if(fields!=1) $fatal(1,"missing depth count");
        repeat(3) @(negedge clk_i);
        rst_n_i=1;
        for(group=0;group<count;group++) begin
            fields=$fscanf(fd,"%h %h %h %h %h %d",depth24_i,exponent_i,packet_mode_i,
                           packet_a_i,packet_b_i,n);
            if(fields!=6) $fatal(1,"missing depth packet");
            for(index=0;index<n;index++) begin
                fields=$fscanf(fd,"%h %h",values[index],expected[index]);
                if(fields!=2) $fatal(1,"missing depth value");
            end
            received=0;
            for(index=0;index<n;index++) begin
                @(negedge clk_i);
                mantissa_i=values[index];valid_i=1;issued[index]=cycle;
            end
            @(negedge clk_i);
            valid_i=0;
            while(received<n) @(negedge clk_i);
            @(negedge clk_i);
        end
        $fclose(fd);
        $display("PASS depth packets=%0d values=%0d latency=6 II1",count,checked);
        $finish;
    end
endmodule
