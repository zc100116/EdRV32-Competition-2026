module tb;
    reg clk_i=0;
    always #5 clk_i=!clk_i;
    reg rst_n_i=0;
    reg gpu_stop_i=0;
    reg request_valid_i=0;
    wire request_ready_o;
    reg [5:0] request_slot_i=0;
    reg [3:0] request_attribute_i=0;
    reg request_last_i=0;
    reg [59:0] handles0_i=0,handles1_i=0,handles2_i=0;
    reg [19:0] provoking_i=0;
    reg [9:0] back_i=0;
    reg flat_i=0,double_i=0;
    reg [1:0] bank_available_i=0;
    wire [1:0] issue_bank_o;
    wire [3:0] read_valid_o;
    wire [39:0] read_address_o;
    reg [127:0] read_data_i=0;
    wire source_valid_o;
    wire [5:0] source_slot_o;
    wire [3:0] source_attribute_o;
    wire [95:0] source_values_o;
    wire source_last_o;
    edrv32_gpu2_tile_vertex_rows dut (
        .clk_i(clk_i),.rst_n_i(rst_n_i),
        .request_valid_i(request_valid_i),.request_ready_o(request_ready_o),
        .request_slot_i(request_slot_i),.request_attribute_i(request_attribute_i),
        .request_last_i(request_last_i),
        .handles0_i(handles0_i),.handles1_i(handles1_i),.handles2_i(handles2_i),
        .provoking_i(provoking_i),.back_i(back_i),.flat_i(flat_i),.double_i(double_i),
        .bank_available_i(bank_available_i),.issue_bank_o(issue_bank_o),
        .read_valid_o(read_valid_o),.read_address_o(read_address_o),.read_data_i(read_data_i),
        .source_valid_o(source_valid_o),.source_slot_o(source_slot_o),
        .source_attribute_o(source_attribute_o),.source_values_o(source_values_o),
        .source_last_o(source_last_o),.gpu_stop_i(gpu_stop_i)
    );
    reg [31:0] memory [0:2047];
    reg [3:0] issued_valid=0;
    reg [39:0] issued_address=0;
    reg [31:0] random_state=32'h31a8d404;
    reg [5:0] slots [0:159];
    reg [3:0] attributes [0:159];
    reg lasts [0:159];
    reg [95:0] expected [0:159];
    integer cycles=0;
    integer fd,fields,groups,count,group,k,sent,received,total=0;
    always @(posedge clk_i) begin
        issued_valid<=read_valid_o;
        issued_address<=read_address_o;
        for(integer p=0;p<4;p++)
            if(issued_valid[p])
                read_data_i[p*32 +: 32]<=memory[(p/2)*1024+int'(issued_address[p*10 +: 10])];
        if(rst_n_i) begin
            cycles++;
            if(cycles>100000) $fatal(1,"vertex row timeout");
        end
    end
    initial begin
        $readmemh("build/grt/vertex_rows/memory.hex",memory);
        fd=$fopen("build/grt/vertex_rows/vectors.txt","r");
        if(fd==0) $fatal(1,"missing row fixture");
        fields=$fscanf(fd,"%d %d",groups,count);
        if(fields!=2) $fatal(1,"missing row count");
        repeat(3) @(negedge clk_i);
        rst_n_i=1;
        for(group=0;group<groups;group++) begin
            fields=$fscanf(fd,"%h %h %h %h %h %h %h",handles0_i,handles1_i,handles2_i,
                           provoking_i,back_i,flat_i,double_i);
            if(fields!=7) $fatal(1,"missing row state");
            for(k=0;k<count;k++) begin
                fields=$fscanf(fd,"%h %h %h %h",slots[k],attributes[k],lasts[k],expected[k]);
                if(fields!=4) $fatal(1,"missing row %0d:%0d",group,k);
            end
            sent=0;received=0;
            while(received<count) begin
                @(negedge clk_i);
                random_state={random_state[30:0],random_state[31]^random_state[21]^
                              random_state[1]^random_state[0]};
                bank_available_i=group<3?2'b11:random_state[3:2];
                if(source_valid_o) begin
                    if(source_slot_o!==slots[received] || source_attribute_o!==attributes[received]
                       || source_last_o!==lasts[received] || source_values_o!==expected[received])
                        $fatal(1,"row group=%0d index=%0d got=%h expected=%h slot=%0d/%0d",group,
                            received,source_values_o,expected[received],source_slot_o,slots[received]);
                    received++;total++;
                end
                request_valid_i=0;
                if(sent<count && request_ready_o && random_state[1:0]!=0) begin
                    request_valid_i=1;
                    request_slot_i=slots[sent];
                    request_attribute_i=attributes[sent];
                    request_last_i=lasts[sent];
                    sent++;
                end
            end
            request_valid_i=0;
            repeat(3) @(negedge clk_i);
        end
        $fclose(fd);
        $display("PASS vertex_rows rows=%0d flat/double/back=8 bank_stalls duplicate_words",total);
        $finish;
    end
endmodule
