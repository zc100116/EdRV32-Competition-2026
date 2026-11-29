module tb;
    reg clk_i = '0;
    reg rst_n_i = '0;
    reg config_valid_i = '0;
    wire config_ready_o;
    reg [24:0] config_texture0_i = '0;
    reg [31:0] config_base0_i = '0;
    reg [24:0] config_texture1_i = '0;
    reg [31:0] config_base1_i = '0;
    reg sample_valid_i = '0;
    wire sample_ready_o;
    reg sample_unit_i = '0;
    reg sample_row_i = '0;
    reg [15:0] sample_tag_i = '0;
    reg [57:0] sample_u_i = '0;
    reg [57:0] sample_v_i = '0;
    reg [19:0] sample_lambda_i = '0;
    wire result_valid_o;
    reg result_ready_i = '0;
    wire result_unit_o;
    wire result_row_o;
    wire [15:0] result_tag_o;
    wire [63:0] result_rgba_o;
    wire arvalid_o;
    reg arready_i = '0;
    wire [31:0] araddr_o;
    wire [3:0] arlen_o;
    reg rvalid_i = '0;
    wire rready_o;
    reg [255:0] rdata_i = '0;
    reg [1:0] rresp_i = '0;
    reg rlast_i = '0;
    reg invalidate_valid_i = '0;
    wire invalidate_ready_o;
    wire invalidate_done_o;
    reg gpu_stop_i = '0;
    wire idle_o;
    wire miss_o;
    always #5 clk_i = !clk_i;
    edrv32_gpu2_tile_sampler dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .config_valid_i(config_valid_i),
        .config_ready_o(config_ready_o),
        .config_texture0_i(config_texture0_i),
        .config_base0_i(config_base0_i),
        .config_texture1_i(config_texture1_i),
        .config_base1_i(config_base1_i),
        .sample_valid_i(sample_valid_i),
        .sample_ready_o(sample_ready_o),
        .sample_unit_i(sample_unit_i),
        .sample_row_i(sample_row_i),
        .sample_tag_i(sample_tag_i),
        .sample_u_i(sample_u_i),
        .sample_v_i(sample_v_i),
        .sample_lambda_i(sample_lambda_i),
        .result_valid_o(result_valid_o),
        .result_ready_i(result_ready_i),
        .result_unit_o(result_unit_o),
        .result_row_o(result_row_o),
        .result_tag_o(result_tag_o),
        .result_rgba_o(result_rgba_o),
        .arvalid_o(arvalid_o),
        .arready_i(arready_i),
        .araddr_o(araddr_o),
        .arlen_o(arlen_o),
        .rvalid_i(rvalid_i),
        .rready_o(rready_o),
        .rdata_i(rdata_i),
        .rresp_i(rresp_i),
        .rlast_i(rlast_i),
        .invalidate_valid_i(invalidate_valid_i),
        .invalidate_ready_o(invalidate_ready_o),
        .invalidate_done_o(invalidate_done_o),
        .gpu_stop_i(gpu_stop_i),
        .idle_o(idle_o),
        .miss_o(miss_o)
    );

    reg [31:0] memory [0:65535];
    reg units [0:511];
    reg rows [0:511];
    reg [15:0] tags [0:511];
    reg [57:0] us [0:511];
    reg [57:0] vs [0:511];
    reg [19:0] lods [0:511];
    reg [63:0] expected [0:511];
    reg [31:0] random_state=32'had185640;
    reg bus_busy=0;
    reg [31:0] bus_address=0;
    reg bus_beat=0;
    integer bus_delay=0;
    integer cycles=0;
    integer sent=0,received=0,checked=0,bursts=0,misses=0;
    integer fd,fields,states,state,count,dense,invalidate,index;
    integer first=0,last=0;
    reg held=0;
    reg [81:0] held_result=0;
    reg force_response_stall=0;
    integer stop_case;
    reg reached;
    always @(posedge clk_i) if(rst_n_i) begin
        cycles++;
        if(cycles>3000000) $fatal(1,"sampler timeout state=%0d sent=%0d received=%0d",state,sent,received);
        if(sample_valid_i && sample_ready_o) sent++;
        if(miss_o) misses++;
        if(held && !gpu_stop_i && (!result_valid_o ||
           {result_unit_o,result_row_o,result_tag_o,result_rgba_o}!==held_result))
            $fatal(1,"sampler stalled output changed");
        held=result_valid_o && !result_ready_i && !gpu_stop_i;
        held_result={result_unit_o,result_row_o,result_tag_o,result_rgba_o};
        if(result_valid_o && result_ready_i) begin
            if(received>=sent || result_unit_o!==units[received] || result_row_o!==rows[received]
               || result_tag_o!==tags[received] || result_rgba_o!==expected[received])
                $fatal(1,"sample state=%0d index=%0d got=%h expected=%h unit=%b/%b tag=%h/%h",state,
                    received,result_rgba_o,expected[received],result_unit_o,units[received],
                    result_tag_o,tags[received]);
            if(received==128) first=cycles;
            if(received==383) last=cycles;
            received++;checked++;
        end
        if(arvalid_o && arready_i) begin
            if(bus_busy || araddr_o[5:0]!=0 || arlen_o!=1) $fatal(1,"bad sampler DDR burst");
            bus_busy<=1;bus_address<=araddr_o;bus_beat<=0;bus_delay<=2;bursts++;
        end
        if(rvalid_i && rready_o) begin
            rvalid_i<=0;
            if(rlast_i) bus_busy<=0;
            else begin bus_beat<=1;bus_delay<=dense!=0?0:3;end
        end else if(bus_busy && !rvalid_i) begin
            if(bus_delay!=0) bus_delay<=bus_delay-1;
            else begin
                for(integer word_index=0;word_index<8;word_index++)
                    rdata_i[word_index*32 +: 32]<=memory[(bus_address>>2)+
                                                       (bus_beat?8:0)+32'(word_index)];
                rvalid_i<=1;rlast_i<=bus_beat;
            end
        end
    end
    always @(negedge clk_i) begin
        random_state={random_state[30:0],random_state[31]^random_state[21]^
                      random_state[1]^random_state[0]};
        arready_i=dense!=0 || random_state[1:0]!=0;
        result_ready_i=!force_response_stall && (dense!=0 || random_state[3:2]!=0);
    end
    initial begin
        $readmemh("build/grt/sampler/memory.hex",memory);
        fd=$fopen("build/grt/sampler/vectors.txt","r");
        if(fd==0) $fatal(1,"missing sampler vectors");
        fields=$fscanf(fd,"%d",states);
        if(fields!=1) $fatal(1,"missing sampler states");
        repeat(3) @(negedge clk_i);
        rst_n_i=1;
        for(state=0;state<states;state++) begin
            fields=$fscanf(fd,"%h %h %h %h %d %d %d",config_texture0_i,config_base0_i,
                           config_texture1_i,config_base1_i,count,dense,invalidate);
            if(fields!=7) $fatal(1,"missing sampler state");
            for(index=0;index<count;index++) begin
                fields=$fscanf(fd,"%h %h %h %h %h %h %h",units[index],rows[index],tags[index],
                               us[index],vs[index],lods[index],expected[index]);
                if(fields!=7) $fatal(1,"missing sample %0d:%0d",state,index);
            end
            while(!config_ready_o) @(negedge clk_i);
            config_valid_i=1;
            @(negedge clk_i);
            config_valid_i=0;
            sent=0;received=0;first=0;last=0;
            while(received<count) begin
                @(negedge clk_i);
                sample_valid_i=0;
                if(sent<count && (dense!=0 || random_state[5:4]!=0)) begin
                    sample_valid_i=1;
                    sample_unit_i=units[sent];sample_row_i=rows[sent];sample_tag_i=tags[sent];
                    sample_u_i=us[sent];sample_v_i=vs[sent];sample_lambda_i=lods[sent];
                end
            end
            sample_valid_i=0;
            @(negedge clk_i);
            if(!idle_o) $fatal(1,"sampler did not retire all output tokens");
            if(dense!=0) $display("sampler_dense mode=%0d 256_pairs_interval=%0d",dense,last-first+1);
            if(invalidate!=0) begin
                while(!invalidate_ready_o) @(negedge clk_i);
                invalidate_valid_i=1;
                @(negedge clk_i);
                invalidate_valid_i=0;
                while(!invalidate_done_o) @(negedge clk_i);
            end
        end
        dense=0;
        for(stop_case=0;stop_case<4;stop_case++) begin
            while(!config_ready_o) @(negedge clk_i);
            config_valid_i=1;
            @(negedge clk_i);
            config_valid_i=0;
            sent=0;received=0;reached=0;
            force_response_stall=1;
            while(!reached) begin
                @(negedge clk_i);
                sample_valid_i=sent<count;
                if(sent<count) begin
                    sample_unit_i=units[sent];sample_row_i=rows[sent];sample_tag_i=tags[sent];
                    sample_u_i=us[sent];sample_v_i=vs[sent];sample_lambda_i=lods[sent];
                end
                case(stop_case)
                    0: reached=dut.plan_valid_w;
                    1: reached=dut.filter_valid_r[0];
                    2: reached=dut.mix_launch_r;
                    3: reached=result_valid_o;
                    default: reached=0;
                endcase
            end
            sample_valid_i=0;
            gpu_stop_i=1;
            repeat(3) @(negedge clk_i);
            while(bus_busy || rvalid_i || arvalid_o) @(negedge clk_i);
            if(result_valid_o || !idle_o) $fatal(1,"sampler stop did not flush tokens");
            gpu_stop_i=0;
            force_response_stall=0;
            while(!config_ready_o) @(negedge clk_i);
            config_valid_i=1;
            @(negedge clk_i);
            config_valid_i=0;
            sent=0;received=0;
            while(received<count) begin
                @(negedge clk_i);
                sample_valid_i=sent<count;
                if(sent<count) begin
                    sample_unit_i=units[sent];sample_row_i=rows[sent];sample_tag_i=tags[sent];
                    sample_u_i=us[sent];sample_v_i=vs[sent];sample_lambda_i=lods[sent];
                end
            end
            sample_valid_i=0;
            @(negedge clk_i);
        end
        $fclose(fd);
        $display("PASS sampler states=%0d pairs=%0d AR=%0d misses=%0d stop_restart=4",
                 states,checked,bursts,misses);
        $finish;
    end
endmodule
