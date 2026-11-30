module tb;
    reg clk_i = '0;
    reg rst_n_i = '0;
    reg tile_begin_i = '0;
    reg [4:0] tile_x_i = '0;
    reg [4:0] tile_y_i = '0;
    reg reference_valid_i = '0;
    wire reference_ready_o;
    reg [3:0] reference_context_i = '0;
    reg [1:0] reference_provoking_i = '0;
    reg [31:0] reference_addr0_i = '0;
    reg [31:0] reference_addr1_i = '0;
    reg [31:0] reference_addr2_i = '0;
    reg flat_i = '0;
    reg double_i = '0;
    reg clockwise_i = '0;
    reg orientation_valid_i = '0;
    reg [3:0] orientation_context_i = '0;
    reg orientation_back_i = '0;
    reg orientation_degenerate_i = '0;
    wire header_valid_o;
    reg header_ready_i = 1'b1;
    wire [3:0] header_context_o;
    wire [17:0] header_dx1_o;
    wire [17:0] header_dy1_o;
    wire [17:0] header_dx2_o;
    wire [17:0] header_dy2_o;
    wire [17:0] header_offset_x_o;
    wire [17:0] header_offset_y_o;
    wire [6:0] header_tile_x_o;
    wire [6:0] header_tile_y_o;
    wire header_clockwise_o;
    reg request_valid_i = '0;
    wire request_ready_o;
    reg [5:0] request_slot_i = '0;
    reg [3:0] request_attribute_i = '0;
    reg request_last_i = '0;
    wire source_valid_o;
    wire unused_source_last_o;
    wire [5:0] source_slot_o;
    wire [3:0] source_attribute_o;
    wire [95:0] source_values_o;
    wire arvalid_o;
    reg arready_i = '0;
    wire [31:0] araddr_o;
    wire [3:0] arlen_o;
    reg rvalid_i = '0;
    wire rready_o;
    reg [255:0] rdata_i = '0;
    reg [1:0] rresp_i = '0;
    reg rlast_i = '0;
    wire miss_o;
    reg gpu_stop_i = '0;
    wire quiet_o;
    always #5 clk_i = !clk_i;
    edrv32_gpu2_tile_vertices dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .tile_begin_i(tile_begin_i),
        .tile_x_i(tile_x_i),
        .tile_y_i(tile_y_i),
        .reference_valid_i(reference_valid_i),
        .reference_ready_o(reference_ready_o),
        .reference_context_i(reference_context_i),
        .reference_provoking_i(reference_provoking_i),
        .reference_addr0_i(reference_addr0_i),
        .reference_addr1_i(reference_addr1_i),
        .reference_addr2_i(reference_addr2_i),
        .flat_i(flat_i),
        .double_i(double_i),
        .clockwise_i(clockwise_i),
        .orientation_valid_i(orientation_valid_i),
        .orientation_context_i(orientation_context_i),
        .orientation_back_i(orientation_back_i),
        .orientation_degenerate_i(orientation_degenerate_i),
        .header_valid_o(header_valid_o),
        .header_ready_i(header_ready_i),
        .header_context_o(header_context_o),
        .header_dx1_o(header_dx1_o),
        .header_dy1_o(header_dy1_o),
        .header_dx2_o(header_dx2_o),
        .header_dy2_o(header_dy2_o),
        .header_offset_x_o(header_offset_x_o),
        .header_offset_y_o(header_offset_y_o),
        .header_tile_x_o(header_tile_x_o),
        .header_tile_y_o(header_tile_y_o),
        .header_clockwise_o(header_clockwise_o),
        .request_valid_i(request_valid_i),
        .request_ready_o(request_ready_o),
        .request_slot_i(request_slot_i),
        .request_attribute_i(request_attribute_i),
        .request_last_i(request_last_i),
        .source_valid_o(source_valid_o),
        .source_last_o(unused_source_last_o),
        .source_slot_o(source_slot_o),
        .source_attribute_o(source_attribute_o),
        .source_values_o(source_values_o),
        .arvalid_o(arvalid_o),
        .arready_i(arready_i),
        .araddr_o(araddr_o),
        .arlen_o(arlen_o),
        .rvalid_i(rvalid_i),
        .rready_o(rready_o),
        .rdata_i(rdata_i),
        .rresp_i(rresp_i),
        .rlast_i(rlast_i),
        .miss_o(miss_o),
        .gpu_stop_i(gpu_stop_i),
        .quiet_o(quiet_o)
    );

    reg [31:0] memory [0:16383];
    reg [31:0] addresses [0:63][0:2];
    reg [1:0] provoking [0:63];
    reg back [0:63];
    reg degenerate [0:63];
    reg [17:0] factors [0:63][0:5];
    reg [6:0] relative [0:63][0:1];
    reg [3:0] attributes [0:10];
    reg [95:0] expected [0:63][0:10];
    reg [9:0] busy=0;
    reg [9:0] oriented=0;
    integer jobs [0:9];
    integer next_attribute [0:9];
    integer received_attribute [0:9];
    reg [31:0] random_state=32'h463064ac;
    reg bus_active=0;
    reg [31:0] bus_address=0;
    integer bus_length=0;
    integer bus_beat=0;
    integer next_beat;
    integer bursts=0;
    integer beats=0;
    integer cycles=0;
    integer fd,fields,groups,count,group,k,v,number,ctx,free_ctx,request_ctx;
    integer admitted,finished,checked=0,headers=0;
    integer before_bursts,before_beats;
    always @(posedge clk_i) begin
        if(arvalid_o && arready_i) begin
            if(bus_active) $fatal(1,"second vertex DDR burst");
            if(araddr_o[5:0]!=0 || arlen_o!=(double_i?2:1))
                $fatal(1,"vertex DDR alignment/length");
            bus_active<=1;
            bus_address<=araddr_o;
            bus_length<=int'(arlen_o)+1;
            bus_beat<=0;
            bursts++;
        end
        if(rvalid_i && rready_o) begin bus_beat<=bus_beat+1; beats++; end
        if(rvalid_i && rready_o && rlast_i) begin
            rvalid_i<=0;
            bus_active<=0;
        end else if(bus_active && (!rvalid_i || rready_o)) begin
            rvalid_i<=0;
            if(random_state[6:5]!=0) begin
                next_beat=bus_beat+int'(rvalid_i && rready_o);
                for(integer word_index=0;word_index<8;word_index++)
                    rdata_i[word_index*32 +: 32]<=memory[(bus_address>>2)+
                                                       32'(next_beat*8+word_index)];
                rlast_i<=next_beat==bus_length-1;
                rvalid_i<=1;
            end
        end
        if(rst_n_i) begin
            cycles++;
            if(cycles>200000) $fatal(1,"vertices timeout group=%0d admitted=%0d finished=%0d",
                                    group,admitted,finished);
        end
    end
    initial begin
        $readmemh("build/grt/vertices/memory.hex",memory);
        fd=$fopen("build/grt/vertices/vectors.txt","r");
        if(fd==0) $fatal(1,"missing vertex fixture");
        fields=$fscanf(fd,"%d %d",groups,count);
        if(fields!=2) $fatal(1,"missing vertex counts");
        repeat(3) @(negedge clk_i);
        rst_n_i=1;
        for(group=0;group<groups;group++) begin
            flat_i=1'(group&1);
            double_i=1'((group>>1)&1);
            clockwise_i=1'((group>>2)&1);
            tile_begin_i=(group==0 || group==4);
            for(number=0;number<count;number++) begin
                fields=$fscanf(fd,"%h %h %h %h %h %h",addresses[number][0],addresses[number][1],
                               addresses[number][2],provoking[number],back[number],degenerate[number]);
                if(fields!=6) $fatal(1,"missing vertex reference");
                for(k=0;k<6;k++) begin
                    fields=$fscanf(fd,"%h",factors[number][k]);
                    if(fields!=1) $fatal(1,"missing coordinate factor");
                end
                for(k=0;k<2;k++) begin
                    fields=$fscanf(fd,"%h",relative[number][k]);
                    if(fields!=1) $fatal(1,"missing tile relative");
                end
                for(k=0;k<11;k++) begin
                    fields=$fscanf(fd,"%h %h",attributes[k],expected[number][k]);
                    if(fields!=2) $fatal(1,"missing FP32 row");
                end
            end
            @(negedge clk_i);
            tile_begin_i=0;
            if(group==4) begin
                arready_i=1;
                before_bursts=bursts;
                before_beats=beats;
                reference_valid_i=1;
                reference_context_i=0;
                reference_provoking_i=provoking[0];
                reference_addr0_i=addresses[0][0];
                reference_addr1_i=addresses[0][1];
                reference_addr2_i=addresses[0][2];
                @(negedge clk_i);
                reference_valid_i=0;
                while(bursts==before_bursts || beats==before_beats) @(negedge clk_i);
                gpu_stop_i=1;
                while(!quiet_o) begin
                    @(negedge clk_i);
                    if(header_valid_o || source_valid_o) $fatal(1,"vertex stop emitted work");
                end
                @(negedge clk_i);
                gpu_stop_i=0;
                tile_begin_i=1;
                repeat(3) @(negedge clk_i);
                tile_begin_i=0;
            end
            busy=0;oriented=0;
            admitted=0;finished=0;
            while(finished<count) begin
                @(negedge clk_i);
                random_state={random_state[30:0],random_state[31]^random_state[21]^
                              random_state[1]^random_state[0]};
                arready_i=random_state[1:0]!=0;
                reference_valid_i=0;
                request_valid_i=0;
                if(orientation_valid_i) begin
                    if(orientation_degenerate_i) begin
                        busy[orientation_context_i]=0;
                        finished++;
                    end else oriented[orientation_context_i]=1;
                end
                orientation_valid_i=0;
                if(header_valid_o) begin
                    ctx=int'(header_context_o);
                    number=jobs[ctx];
                    if({header_offset_y_o,header_offset_x_o,header_dy2_o,header_dx2_o,
                        header_dy1_o,header_dx1_o} !==
                       {factors[number][5],factors[number][4],factors[number][3],
                        factors[number][2],factors[number][1],factors[number][0]} ||
                       {header_tile_y_o,header_tile_x_o} !==
                       {relative[number][1],relative[number][0]} || header_clockwise_o!==clockwise_i)
                        $fatal(1,"vertex header group=%0d reference=%0d",group,number);
                    headers++;
                    orientation_valid_i=1;
                    orientation_context_i=4'(ctx);
                    orientation_back_i=back[number];
                    orientation_degenerate_i=degenerate[number];
                end
                if(source_valid_o) begin
                    ctx=int'(source_slot_o)/4;
                    number=jobs[ctx];
                    k=received_attribute[ctx];
                    if(source_attribute_o!==attributes[k] || source_values_o!==expected[number][k])
                        $fatal(1,"vertex row group=%0d reference=%0d attr=%0d got=%h expected=%h",
                               group,number,source_attribute_o,source_values_o,expected[number][k]);
                    received_attribute[ctx]++;
                    checked++;
                    if(k==10) begin busy[ctx]=0;oriented[ctx]=0;finished++; end
                end
                request_ctx=-1;
                for(ctx=0;ctx<10;ctx++)
                    if(request_ctx<0 && busy[ctx] && oriented[ctx] && next_attribute[ctx]<11)
                        request_ctx=ctx;
                if(request_ctx>=0 && request_ready_o && random_state[3:2]!=0) begin
                    ctx=request_ctx;
                    k=next_attribute[ctx];
                    request_valid_i=1;
                    request_slot_i=6'(ctx*4+k%4);
                    request_attribute_i=attributes[k];
                    request_last_i=k==10;
                    next_attribute[ctx]++;
                end
                free_ctx=-1;
                for(ctx=0;ctx<10;ctx++) if(free_ctx<0 && !busy[ctx]) free_ctx=ctx;
                if(free_ctx>=0 && admitted<count && reference_ready_o) begin
                    ctx=free_ctx;
                    jobs[ctx]=admitted;
                    next_attribute[ctx]=0;
                    received_attribute[ctx]=0;
                    busy[ctx]=1;
                    oriented[ctx]=0;
                    reference_valid_i=1;
                    reference_context_i=4'(ctx);
                    reference_provoking_i=provoking[admitted];
                    reference_addr0_i=addresses[admitted][0];
                    reference_addr1_i=addresses[admitted][1];
                    reference_addr2_i=addresses[admitted][2];
                    admitted++;
                end
            end
            reference_valid_i=0;
            request_valid_i=0;
            orientation_valid_i=0;
            repeat(4) @(negedge clk_i);
            if(!quiet_o || bus_active || busy!=0) $fatal(1,"vertex cache did not drain");
        end
        $fclose(fd);
        $display("PASS vertices stop_drain=1 references=%0d headers=%0d rows=%0d AR=%0d R=%0d",
                 groups*count,headers,checked,bursts,beats);
        $finish;
    end
endmodule
