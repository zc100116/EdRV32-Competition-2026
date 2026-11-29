module tb;
    reg signed [17:0] ax,ay,dx,dy;
    reg [5:0] x,y;
    reg [36:0] edge0,edge1;
    reg [1:0] expected;
    wire [1:0] actual;
    integer fd,fields,count,index;
    edrv32_gpu2_tile_diamond dut (
        .a_x_i(ax),
        .a_y_i(ay),
        .delta_x_i(dx),
        .delta_y_i(dy),
        .pixel_x_i(x),
        .pixel_y_i(y),
        .edge_i({edge1,edge0}),
        .covered_o(actual)
    );
    initial begin
        fd=$fopen("build/grt/diamond/vectors.txt","r");
        if(fd==0) $fatal(1,"missing diamond fixture");
        fields=$fscanf(fd,"%d",count);
        if(fields!=1) $fatal(1,"missing diamond count");
        for(index=0;index<count;index++) begin
            fields=$fscanf(fd,"%h %h %h %h %h %h %h %h %h",ax,ay,dx,dy,x,y,
                           edge0,edge1,expected);
            if(fields!=9) $fatal(1,"missing diamond vector %0d",index);
            #1;
            if(actual!==expected)
                $fatal(1,"diamond %0d A=%0d,%0d delta=%0d,%0d P=%0d,%0d got=%b expected=%b",
                       index,ax,ay,dx,dy,x,y,actual,expected);
        end
        $display("PASS diamond pairs=%0d lanes=%0d",count,count*2);
        $finish;
    end
endmodule
