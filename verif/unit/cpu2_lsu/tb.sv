// R1 LSU oracle: ID reservations, fixed MEM II1, async holds, store order and device beats.
module tb #(parameter ISSUE_WIDTH=2, parameter FORMAT=2);
    localparam [31:0] FPU_FORMAT=FORMAT==2?"FD":FORMAT==1?"F":"NONE";
    localparam T=ISSUE_WIDTH==2||FORMAT==2?4:3;
    localparam B=FORMAT==2?64:32;
    logic clk_i;
    logic rst_n_i;
    logic lsu_id_valid_i;
    logic [T-1:0] lsu_id_tag_i;
    logic [31:0] lsu_id_instr_i;
    logic lsu_id_early_i;
    wire lsu_id_credit_o;
    logic lsu_ex_valid_i;
    logic [T-1:0] lsu_ex_tag_i;
    logic [31:0] lsu_ex_addr_i;
    logic [B-1:0] lsu_ex_store_data_i;
    logic mem0_valid_i;
    logic [T-1:0] mem0_tag_i;
    wire lsu_mem_valid_o;
    wire [B-1:0] lsu_mem_data_o;
    wire [B-1:0] load0_w, load1_w, store_data_w;
    wire store_w, load_w;
    wire [1:0] select_w;
    assign lsu_mem_data_o = store_w ? store_data_w :
        ((select_w[1] ? dc_resp_way_hit_i[1] : select_w[0]) ? load1_w : load0_w);
    wire unused_load_w = load_w;
    wire lsu_mem_exception_o;
    wire [3:0] lsu_mem_cause_o;
    wire [31:0] lsu_mem_tval_o;
    logic early_req_valid_i;
    logic [31:0] early_req_addr_i;
    logic [T-1:0] early_req_tag_i;
    wire early_resp_valid_o;
    wire [T-1:0] early_resp_tag_o;
    wire early_resp_hit_o;
    wire [31:0] early_resp_data_o;
    wire lsu_async_complete_valid_o;
    logic lsu_async_complete_ready_i;
    wire [T-1:0] lsu_async_complete_tag_o;
    wire [B-1:0] lsu_async_complete_data_o;
    wire lsu_async_complete_exception_o;
    wire [3:0] lsu_async_complete_cause_o;
    wire [31:0] lsu_async_complete_tval_o;
    wire lsu_async_complete_device_o;
    wire lsu_trace_valid_o;
    wire [T-1:0] lsu_trace_tag_o;
    wire [31:0] lsu_trace_addr_o;
    logic [1:0] commit_store_count_i;
    wire lsu_store_drained_o;
    logic commit_lsu_valid_i;
    wire commit_lsu_ready_o;
    logic [T-1:0] commit_lsu_tag_i;
    wire commit_lsu_done_valid_o;
    logic commit_lsu_done_ready_i;
    wire [T-1:0] commit_lsu_done_tag_o;
    wire dc_req_valid_o;
    logic dc_req_ready_i;
    wire [T-1:0] dc_req_tag_o;
    wire dc_req_beat_o;
    wire [31:0] dc_req_addr_o;
    wire dc_req_store_o;
    wire [1:0] dc_req_size_o;
    wire [31:0] dc_req_data_o;
    wire [3:0] dc_req_mask_o;
    wire dc_req_early_o;
    logic dc_resp_valid_i;
    wire dc_resp_ready_o;
    logic [T-1:0] dc_resp_tag_i;
    logic dc_resp_beat_i;
    logic [1:0] dc_resp_way_hit_i;
    logic [31:0] dc_resp_way0_data_i;
    logic [31:0] dc_resp_way1_data_i;
    logic dc_resp_error_i;
    logic dc_resp_device_i;
    wire dc_commit_valid_o;
    logic dc_commit_ready_i;
    wire [T-1:0] dc_commit_tag_o;
    wire dc_commit_beat_o;
    wire [31:0] dc_commit_data_o;
    wire [3:0] dc_commit_mask_o;
    logic dc_done_valid_i;
    wire dc_done_ready_o;
    logic [T-1:0] dc_done_tag_i;
    logic dc_done_beat_i;
    logic dc_done_error_i;
    logic [31:0] dc_done_data_i;
    wire dc_early_valid_o;
    wire [31:0] dc_early_addr_o;
    wire [T-1:0] dc_early_tag_o;
    logic dc_early_resp_valid_i;
    logic [T-1:0] dc_early_resp_tag_i;
    logic [1:0] dc_early_hit_i;
    logic [31:0] dc_early_way0_data_i;
    logic [31:0] dc_early_way1_data_i;
    logic [T-1:0] age_head_i;
    logic cancel_valid_i;
    logic [T-1:0] cancel_tag_i;
    wire dc_cancel_valid_o;
    wire [T-1:0] dc_cancel_tag_o;
    wire [T-1:0] dc_age_head_o;
    logic manual_valid;
    logic auto_valid;
    assign dc_resp_valid_i = fixed_mode ? auto_valid : manual_valid;
    logic [T-1:0] manual_tag;
    logic [T-1:0] auto_tag;
    assign dc_resp_tag_i = fixed_mode ? auto_tag : manual_tag;
    logic manual_beat;
    logic auto_beat;
    assign dc_resp_beat_i = fixed_mode ? auto_beat : manual_beat;
    logic [2-1:0] manual_way_hit;
    logic [2-1:0] auto_way_hit;
    assign dc_resp_way_hit_i = fixed_mode ? auto_way_hit : manual_way_hit;
    logic [32-1:0] manual_way0_data;
    logic [32-1:0] auto_way0_data;
    assign dc_resp_way0_data_i = fixed_mode ? auto_way0_data : manual_way0_data;
    logic [32-1:0] manual_way1_data;
    logic [32-1:0] auto_way1_data;
    assign dc_resp_way1_data_i = fixed_mode ? auto_way1_data : manual_way1_data;
    logic manual_error;
    logic auto_error;
    assign dc_resp_error_i = fixed_mode ? auto_error : manual_error;
    logic manual_device;
    logic auto_device;
    assign dc_resp_device_i = fixed_mode ? auto_device : manual_device;
    logic fixed_mode;
    logic [31:0] id_addr;
    logic [B-1:0] id_store_data;
    initial clk_i=0;
    always #5 clk_i <= ~clk_i;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin lsu_ex_valid_i<=0; mem0_valid_i<=0; auto_valid<=0; end
        else begin
            lsu_ex_valid_i<=lsu_id_valid_i;
            mem0_valid_i<=fixed_mode && lsu_ex_valid_i;
            auto_valid<=fixed_mode && dc_req_valid_o && dc_req_ready_i;
        end
    end
    always @(posedge clk_i) begin
        lsu_ex_tag_i<=lsu_id_tag_i; lsu_ex_addr_i<=id_addr;
        lsu_ex_store_data_i<=id_store_data; mem0_tag_i<=lsu_ex_tag_i;
        auto_tag<=dc_req_tag_o; auto_beat<=dc_req_beat_o; auto_way_hit<=2;
        auto_way0_data<=0; auto_way1_data<=dc_req_addr_o ^ 32'h5a5a0000;
        auto_error<=0; auto_device<=0;
    end
    wire unused_hpm_load0_valid;
    wire [T-1:0] unused_hpm_load0_tag;
    wire unused_hpm_load1_valid;
    wire [T-1:0] unused_hpm_load1_tag;
    wire unused_hpm_load2_valid;
    wire [T-1:0] unused_hpm_load2_tag;
    edrv32_cpu2_lsu #(.ISSUE_WIDTH(ISSUE_WIDTH), .FPU_FORMAT(FPU_FORMAT)) dut (
        .hpm_load0_valid_o(unused_hpm_load0_valid),
        .hpm_load0_tag_o(unused_hpm_load0_tag),
        .hpm_load1_valid_o(unused_hpm_load1_valid),
        .hpm_load1_tag_o(unused_hpm_load1_tag),
        .hpm_load2_valid_o(unused_hpm_load2_valid),
        .hpm_load2_tag_o(unused_hpm_load2_tag),
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .lsu_id_valid_i(lsu_id_valid_i),
        .lsu_id_tag_i(lsu_id_tag_i),
        .lsu_id_instr_i(lsu_id_instr_i),
        .lsu_id_early_i(lsu_id_early_i),
        .lsu_id_credit_o(lsu_id_credit_o),
        .lsu_ex_valid_i(lsu_ex_valid_i),
        .lsu_ex_tag_i(lsu_ex_tag_i),
        .lsu_ex_addr_i(lsu_ex_addr_i),
        .lsu_ex_store_data_i(lsu_ex_store_data_i),
        .mem0_valid_i(mem0_valid_i),
        .mem0_tag_i(mem0_tag_i),
        .lsu_mem_valid_o(lsu_mem_valid_o), .lsu_mem_context_o(),
        .lsu_mem_load0_o(load0_w), .lsu_mem_load1_o(load1_w),
        .lsu_mem_store_data_o(store_data_w), .lsu_mem_store_o(store_w),
        .lsu_mem_load_o(load_w), .lsu_mem_select_o(select_w),
        .lsu_mem_exception_o(lsu_mem_exception_o),
        .lsu_mem_cause_o(lsu_mem_cause_o),
        .lsu_mem_tval_o(lsu_mem_tval_o),
        .early_req_valid_i(early_req_valid_i),
        .early_req_addr_i(early_req_addr_i),
        .early_req_tag_i(early_req_tag_i),
        .early_resp_valid_o(early_resp_valid_o),
        .early_resp_tag_o(early_resp_tag_o),
        .early_resp_hit_o(early_resp_hit_o),
        .early_resp_data_o(early_resp_data_o),
        .lsu_async_complete_valid_o(lsu_async_complete_valid_o),
        .lsu_async_complete_ready_i(lsu_async_complete_ready_i),
        .lsu_async_complete_tag_o(lsu_async_complete_tag_o),
        .lsu_async_complete_data_o(lsu_async_complete_data_o),
        .lsu_async_complete_exception_o(lsu_async_complete_exception_o),
        .lsu_async_complete_cause_o(lsu_async_complete_cause_o),
        .lsu_async_complete_tval_o(lsu_async_complete_tval_o),
        .lsu_async_complete_device_o(lsu_async_complete_device_o),
        .lsu_trace_valid_o(lsu_trace_valid_o),
        .lsu_trace_tag_o(lsu_trace_tag_o),
        .lsu_trace_addr_o(lsu_trace_addr_o),
        .commit_store_count_i(commit_store_count_i),
        .lsu_store_drained_o(lsu_store_drained_o),
        .commit_lsu_valid_i(commit_lsu_valid_i),
        .commit_lsu_ready_o(commit_lsu_ready_o),
        .commit_lsu_tag_i(commit_lsu_tag_i),
        .commit_lsu_done_valid_o(commit_lsu_done_valid_o),
        .commit_lsu_done_ready_i(commit_lsu_done_ready_i),
        .commit_lsu_done_tag_o(commit_lsu_done_tag_o),
        .dc_req_valid_o(dc_req_valid_o),
        .dc_req_ready_i(dc_req_ready_i),
        .dc_req_tag_o(dc_req_tag_o),
        .dc_req_beat_o(dc_req_beat_o),
        .dc_req_addr_o(dc_req_addr_o),
        .dc_req_store_o(dc_req_store_o),
        .dc_req_size_o(dc_req_size_o),
        .dc_req_data_o(dc_req_data_o),
        .dc_req_mask_o(dc_req_mask_o),
        .dc_req_early_o(dc_req_early_o),
        .dc_resp_context_i({!(dc_resp_error_i || dc_resp_device_i),
            dc_resp_valid_i && (dc_resp_error_i || dc_resp_device_i)}),
        .dc_resp_match_i(dc_resp_way_hit_i & {2{dc_resp_valid_i && !(dc_resp_error_i || dc_resp_device_i)}}),
        .dc_resp_known_way1_i(dc_resp_way_hit_i[1]),
        .dc_resp_ready_o(dc_resp_ready_o),
        .dc_resp_tag_i(dc_resp_tag_i),
        .dc_resp_beat_i(dc_resp_beat_i),
        .dc_resp_way_hit_i(dc_resp_way_hit_i),
        .dc_resp_way0_data_i(dc_resp_way0_data_i),
        .dc_resp_way1_data_i(dc_resp_way1_data_i),
        .dc_resp_error_i(dc_resp_error_i),
        .dc_resp_device_i(dc_resp_device_i),
        .dc_commit_valid_o(dc_commit_valid_o),
        .dc_commit_ready_i(dc_commit_ready_i),
        .dc_commit_tag_o(dc_commit_tag_o),
        .dc_commit_beat_o(dc_commit_beat_o),
        .dc_commit_data_o(dc_commit_data_o),
        .dc_commit_mask_o(dc_commit_mask_o),
        .dc_done_valid_i(dc_done_valid_i),
        .dc_done_ready_o(dc_done_ready_o),
        .dc_done_tag_i(dc_done_tag_i),
        .dc_done_beat_i(dc_done_beat_i),
        .dc_done_error_i(dc_done_error_i),
        .dc_done_data_i(dc_done_data_i),
        .dc_early_valid_o(dc_early_valid_o),
        .dc_early_addr_o(dc_early_addr_o),
        .dc_early_tag_o(dc_early_tag_o),
        .dc_early_resp_valid_i(dc_early_resp_valid_i),
        .dc_early_resp_tag_i(dc_early_resp_tag_i),
        .dc_early_known_hit_i(dc_early_hit_i), .dc_early_lookup_i(1'b0),
        .dc_early_match_i(2'b00), .dc_early_data_live_i(1'b0),
        .dc_early_way0_data_i(dc_early_way0_data_i),
        .dc_early_way1_data_i(dc_early_way1_data_i),
        .age_head_i(age_head_i),
        .cancel_valid_i(cancel_valid_i),
        .cancel_tag_i(cancel_tag_i),
        .dc_cancel_valid_o(dc_cancel_valid_o),
        .dc_cancel_tag_o(dc_cancel_tag_o),
        .dc_age_head_o(dc_age_head_o)
    );
    wire unused_outputs = ^{current_instr, lsu_id_credit_o, lsu_mem_valid_o, lsu_mem_data_o, lsu_mem_exception_o, lsu_mem_cause_o, lsu_mem_tval_o, early_resp_valid_o, early_resp_tag_o, early_resp_hit_o, early_resp_data_o, lsu_async_complete_valid_o, lsu_async_complete_tag_o, lsu_async_complete_data_o, lsu_async_complete_exception_o, lsu_async_complete_cause_o, lsu_async_complete_tval_o, lsu_async_complete_device_o, lsu_trace_valid_o, lsu_trace_tag_o, lsu_trace_addr_o, lsu_store_drained_o, commit_lsu_ready_o, commit_lsu_done_valid_o, commit_lsu_done_tag_o, dc_req_valid_o, dc_req_tag_o, dc_req_beat_o, dc_req_addr_o, dc_req_store_o, dc_req_size_o, dc_req_data_o, dc_req_mask_o, dc_req_early_o, dc_resp_ready_o, dc_commit_valid_o, dc_commit_tag_o, dc_commit_beat_o, dc_commit_data_o, dc_commit_mask_o, dc_done_ready_o, dc_early_valid_o, dc_early_addr_o, dc_early_tag_o, dc_cancel_valid_o, dc_cancel_tag_o, dc_age_head_o};
    int requests, served, commits, commit_served, fixed_seen, async_seen, cycle;
    int fixed_first, fixed_last;
    logic [31:0] req_addr [0:255]; logic [T-1:0] req_tag [0:255]; logic req_beat [0:255];
    logic [31:0] commit_data [0:255]; logic [T-1:0] commit_tag [0:255];
    logic commit_beat [0:255];
    logic [31:0] trace_addr [0:(1<<T)-1];
    logic [31:0] current_instr, current_addr;
    logic [B-1:0] current_store;
    logic [T-1:0] current_tag;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            cycle<=0; requests<=0; commits<=0; async_seen<=0; fixed_seen<=0;
            fixed_first<=0; fixed_last<=0;
        end else begin
            cycle<=cycle+1;
            if (dc_req_valid_o && dc_req_ready_i) begin
                req_addr[requests%256]<=dc_req_addr_o; req_tag[requests%256]<=dc_req_tag_o;
                req_beat[requests%256]<=dc_req_beat_o; requests<=requests+1;
            end
            if (dc_commit_valid_o && dc_commit_ready_i) begin
                commit_tag[commits%256]<=dc_commit_tag_o; commit_data[commits%256]<=dc_commit_data_o;
                commit_beat[commits%256]<=dc_commit_beat_o; commits<=commits+1;
            end
            if (lsu_trace_valid_o) trace_addr[lsu_trace_tag_o]<=lsu_trace_addr_o;
            if (lsu_async_complete_valid_o && lsu_async_complete_ready_i) async_seen<=async_seen+1;
            if (lsu_mem_valid_o) begin
                if (!fixed_mode || lsu_mem_exception_o || mem0_tag_i!=T'(fixed_seen) ||
                    lsu_mem_data_o!=B'(32'((32'h10000000+4*32'(fixed_seen))^32'h5a5a0000)))
                    $fatal(1,"fixed MEM packet n=%0d tag=%0d data=%h",fixed_seen,mem0_tag_i,lsu_mem_data_o);
                if (fixed_seen==0) fixed_first<=cycle;
                fixed_last<=cycle; fixed_seen<=fixed_seen+1;
            end
        end
    end
    task tick; @(posedge clk_i); #1; endtask
    task step; @(negedge clk_i); endtask
    task reset;
        step(); rst_n_i=0;
        lsu_id_valid_i='0;
        lsu_id_tag_i='0;
        lsu_id_instr_i='0;
        lsu_id_early_i='0;
        early_req_valid_i='0;
        early_req_addr_i='0;
        early_req_tag_i='0;
        lsu_async_complete_ready_i='0;
        commit_store_count_i='0;
        commit_lsu_valid_i='0;
        commit_lsu_tag_i='0;
        commit_lsu_done_ready_i='0;
        dc_req_ready_i='0;
        dc_commit_ready_i='0;
        dc_done_valid_i='0;
        dc_done_tag_i='0;
        dc_done_beat_i='0;
        dc_done_error_i='0;
        dc_done_data_i='0;
        dc_early_resp_valid_i='0;
        dc_early_resp_tag_i='0;
        dc_early_hit_i='0;
        dc_early_way0_data_i='0;
        dc_early_way1_data_i='0;
        age_head_i='0;
        cancel_valid_i='0;
        cancel_tag_i='0;
        manual_valid='0;
        manual_tag='0;
        manual_beat='0;
        manual_way_hit='0;
        manual_way0_data='0;
        manual_way1_data='0;
        manual_error='0;
        manual_device='0;
        fixed_mode=0; id_addr=0; id_store_data=0;
        served=0; commit_served=0;
        dc_req_ready_i=1; dc_commit_ready_i=1;
        repeat(2) tick(); step(); rst_n_i=1;
    endtask
    task issue(input [31:0] instruction, input [31:0] address,
        input [63:0] data, input [T-1:0] tag, input early=0, input blocked=0);
        step(); if (!lsu_id_credit_o)
            $fatal(1,"missing ID credit");
        current_instr=instruction; current_addr=address; current_store=B'(data); current_tag=tag;
        lsu_id_valid_i=1; lsu_id_tag_i=tag; lsu_id_instr_i=instruction; lsu_id_early_i=early;
        id_addr=address; id_store_data=B'(data);
        early_req_valid_i=early; early_req_tag_i=tag; early_req_addr_i=address;
        #1;
        if (blocked && dc_early_valid_o)
            $fatal(1,"same-word older store allowed an early array query");
        tick(); step(); lsu_id_valid_i=0; early_req_valid_i=0;
    endtask
    task prep(input bit beat, input [31:0] address, input [31:0] data,
        input bit device=0, input bit error=0);
        while (served>=requests) begin tick(); step(); end
        if (req_tag[served%256]!=current_tag || req_addr[served%256]!=address ||
            req_beat[served%256]!=beat) $fatal(1,"Dcache request association");
        served++; manual_valid=1; manual_tag=current_tag; manual_beat=beat;
        manual_way_hit=2; manual_way1_data=data; manual_way0_data=~data;
        manual_device=device; manual_error=error; #1;
        if (!dc_resp_ready_o) $fatal(1,"response blocked");
        if (lsu_async_complete_valid_o) $fatal(1,"unregistered Dcache return reached async port");
        tick();
        if ((error || FORMAT!=2 || current_instr[14:12]!=3 || beat) &&
            !lsu_async_complete_valid_o) $fatal(1,"registered prepare packet missing");
        if (!error && FORMAT==2 && current_instr[14:12]==3 && !beat &&
            lsu_async_complete_valid_o) $fatal(1,"double load completed at low beat");
        step(); manual_valid=0; manual_device=0; manual_error=0;
    endtask
    task complete(input [63:0] data, input bit device=0, input bit error=0,
        input [3:0] cause=0, input [31:0] fault=0);
        while (!lsu_async_complete_valid_o) begin tick(); step(); end
        if (lsu_async_complete_tag_o!=current_tag || lsu_async_complete_device_o!=device ||
            lsu_async_complete_exception_o!=error || trace_addr[current_tag]!=current_addr)
            $fatal(1,"prepare control/address");
        if (!error && !device && lsu_async_complete_data_o!=
            (current_instr[5] ? current_store : B'(data))) $fatal(1,"prepare data");
        if (error && (lsu_async_complete_cause_o!=cause || lsu_async_complete_tval_o!=fault))
            $fatal(1,"prepare fault");
        repeat(3) begin tick(); if (!lsu_async_complete_valid_o) $fatal(1,"async hold lost"); end
        step(); lsu_async_complete_ready_i=1; tick(); step(); lsu_async_complete_ready_i=0;
    endtask
    task authorize(input bit device);
        if (!device) begin
            if (commit_lsu_ready_o) $fatal(1,"cached store requested device authorization");
            commit_store_count_i=1; tick(); step(); commit_store_count_i=0;
        end else begin
            repeat(2) begin tick(); if(dc_commit_valid_o) $fatal(1,"unapproved device side effect"); end
            step(); if(!commit_lsu_ready_o) $fatal(1,"device not ready");
            commit_lsu_valid_i=1; commit_lsu_tag_i=current_tag; tick(); step(); commit_lsu_valid_i=0;
        end
    endtask
    task beat_done(input bit beat, input [31:0] expected_store, input [31:0] data,
        input bit error=0, input bit device=1);
        while(commit_served>=commits) begin tick(); step(); end
        if(commit_tag[commit_served%256]!=current_tag || commit_beat[commit_served%256]!=beat ||
            commit_data[commit_served%256]!=expected_store) $fatal(1,"device/store beat association");
        commit_served++;
        if(device) begin
            dc_done_valid_i=1; dc_done_tag_i=current_tag; dc_done_beat_i=beat;
            dc_done_data_i=data; dc_done_error_i=error;
            #1; if(!dc_done_ready_o || commit_lsu_done_valid_o) $fatal(1,"device done must enter async first");
            tick(); step(); dc_done_valid_i=0; dc_done_error_i=0;
        end
    endtask
    task done(input [63:0] data, input bit error=0, input [31:0] fault=0);
        if(!lsu_async_complete_valid_o || lsu_async_complete_device_o ||
            lsu_async_complete_tag_o!=current_tag || lsu_async_complete_exception_o!=error)
            $fatal(1,"final async packet control");
        if(!error && lsu_async_complete_data_o!=(current_instr[5] ? current_store : B'(data)))
            $fatal(1,"final async packet data expected=%h actual=%h",data,lsu_async_complete_data_o);
        if(error && (lsu_async_complete_cause_o!=(current_instr[5] ? 7 : 5) ||
            lsu_async_complete_tval_o!=fault)) $fatal(1,"final async fault address");
        repeat(3) begin tick(); if(commit_lsu_done_valid_o) $fatal(1,"notification preceded async acceptance"); end
        step(); lsu_async_complete_ready_i=1; tick(); step(); lsu_async_complete_ready_i=0;
        if(!commit_lsu_done_valid_o || commit_lsu_done_tag_o!=current_tag)
            $fatal(1,"device notification missing");
        repeat(2) tick(); step(); commit_lsu_done_ready_i=1;
        tick(); step(); commit_lsu_done_ready_i=0;
    endtask
    initial begin
        rst_n_i=0; reset();
        // Mixed early/non-early stream: old EX and replacement ID overlap every
        // edge, with different addresses and the same fixed-hit data oracle.
        fixed_mode=1;
        for(int n=0;n<32;n++) begin
            step(); if(!lsu_id_credit_o) $fatal(1,"hot ID bubble n=%0d",n);
            lsu_id_valid_i=1; lsu_id_tag_i=T'(n); lsu_id_instr_i=32'h2003;
            lsu_id_early_i=1'(n);
            id_addr=32'h10000000+4*32'(n); id_store_data=0;
            early_req_valid_i=lsu_id_early_i;
            early_req_tag_i=T'(n); early_req_addr_i=id_addr; tick();
        end
        step(); lsu_id_valid_i=0; early_req_valid_i=0; repeat(6) tick();
        if(fixed_seen!=32 || async_seen!=0 || fixed_last-fixed_first!=31 || requests!=32)
            $fatal(1,"fixed stream count/II fixed=%0d async=%0d span=%0d",fixed_seen,async_seen,fixed_last-fixed_first);
        reset();
        // An early ID reservation is canceled on its immediately following EX
        // edge; a later non-early load must use its own EX address.
        begin int before_count; before_count=requests;
            issue(32'h2003,32'h10000004,0,2,1);
            cancel_valid_i=1; cancel_tag_i=2; tick(); step(); cancel_valid_i=0;
            repeat(3) tick();
            if(requests!=before_count || !lsu_id_credit_o || lsu_async_complete_valid_o)
                $fatal(1,"early reservation survived following-edge cancellation");
            issue(32'h2003,32'h10000008,0,3);
            prep(0,32'h10000008,32'h7b); complete(64'h7b);
        end
        reset();
        // An accepted async packet is replaced by an already returned lookahead
        // on the same edge, while the old payload stays stable under backpressure.
        issue(32'h2003,32'h10000000,0,0);
        issue(32'h2003,32'h10000004,0,1);
        while(requests!=2) begin tick(); step(); end
        manual_valid=1; manual_tag=0; manual_way_hit=2; manual_way1_data=11;
        tick(); step(); manual_tag=1; manual_way1_data=22;
        repeat(2) begin
            #1; if(dc_resp_ready_o || !lsu_async_complete_valid_o ||
                lsu_async_complete_tag_o!=0 || lsu_async_complete_data_o!=11)
                $fatal(1,"async replacement overwrote held packet");
            tick(); step();
        end
        lsu_async_complete_ready_i=1; #1;
        if(!dc_resp_ready_o) $fatal(1,"lookahead response did not replace accepted async packet");
        tick(); step(); manual_valid=0;
        if(!lsu_async_complete_valid_o || lsu_async_complete_tag_o!=1 ||
            lsu_async_complete_data_o!=22) $fatal(1,"async replacement bubble/data");
        tick(); step(); lsu_async_complete_ready_i=0;
        if(lsu_async_complete_valid_o || async_seen!=2) $fatal(1,"async replacement drain");
        reset();
        // A miss fills all three entries: active, cache lookahead and EX reservation.
        issue(32'h2003,32'h10000000,0,0);
        issue(32'h2003,32'h10000004,0,1);
        issue(32'h2003,32'h10000008,0,2); tick(); step();
        if(lsu_id_credit_o || requests!=2) $fatal(1,"three-entry capacity/second cache request");
        for(int n=0;n<3;n++) begin
            current_tag=T'(n); current_addr=32'h10000000+4*32'(n);
            prep(0,current_addr,32'(10+n)); complete(64'(32'(10+n)));
        end
        if(!lsu_id_credit_o) $fatal(1,"entries did not drain");
        // Integer sizes, sign extension, faults and pre-request alignment.
        for(int f=0;f<6;f++) if(f!=3) begin
            logic [63:0] expected;
            case(f) 0:expected=64'hffffff81; 1:expected=64'hffff8081;
                4:expected=64'h81; 5:expected=64'h8081; default:expected=64'h12348081; endcase
            issue(32'h03|(32'(f)<<12),32'h10000000,0,T'(f));
            prep(0,32'h10000000,32'h12348081); complete(expected);
        end
        for(int st=0;st<2;st++) begin
            int old_count; old_count=requests;
            issue(st!=0 ? 32'h2023 : 32'h2003,32'h10000002,0,1);
            complete(0,0,1,4'(st!=0 ? 6 : 4),32'h10000002);
            if(requests!=old_count) $fatal(1,"alignment request/reservation");
        end
        issue(32'h2003,32'h10000000,0,1); prep(0,32'h10000000,0,0,1);
        complete(0,0,1,5,32'h10000000);
        // A cached store retains only a store-queue record after preparation.
        issue(32'h2023,32'h10000000,64'h55667788,2);
        prep(0,32'h10000000,0); complete(0); authorize(0);
        beat_done(0,32'h55667788,0,0,0);
        if(commit_lsu_done_valid_o) $fatal(1,"cached store generated notification");
        // Device final delivery must pass the async port before notification.
        issue(32'h0003,32'h20000001,0,3); prep(0,32'h20000001,0,1);
        complete(0,1); authorize(1); beat_done(0,0,32'h80); done(64'hffffff80);
        if(FORMAT!=0) begin
            issue(32'h2007,32'h10000000,0,1); prep(0,32'h10000000,32'h3f800000);
            complete(FORMAT==2 ? 64'hffffffff3f800000 : 64'h3f800000);
        end
        if(FORMAT==2) begin
            issue(32'h3007,32'h10000018,0,4);
            prep(0,32'h10000018,32'h89abcdef); prep(1,32'h1000001c,32'h01234567);
            complete(64'h0123456789abcdef);
            issue(32'h3007,32'h10000018,0,4);
            prep(0,32'h10000018,0); prep(1,32'h1000001c,0,0,1);
            complete(0,0,1,5,32'h1000001c);
            issue(32'h3027,32'h20000018,64'h1122334455667788,5);
            prep(0,32'h20000018,0,1); prep(1,32'h2000001c,0,1);
            complete(0,1); authorize(1);
            beat_done(0,32'h55667788,0); beat_done(1,32'h11223344,0,1);
            done(0,1,32'h2000001c);
            issue(32'h3007,32'h20000018,0,6);
            prep(0,32'h20000018,0,1); prep(1,32'h2000001c,0,1);
            complete(0,1); authorize(1);
            beat_done(0,0,32'h76543210); beat_done(1,0,32'hfedcba98);
            done(64'hfedcba9876543210);
            issue(32'h3027,32'h20000018,64'h1122334455667788,7);
            prep(0,32'h20000018,0,1); prep(1,32'h2000001c,0,1);
            complete(0,1); authorize(1); beat_done(0,32'h55667788,0,1);
            done(0,1,32'h20000018);
            if(dc_commit_valid_o) $fatal(1,"high beat escaped low-beat error");
            issue(32'h3007,32'h1000001c,0,T'(8)); complete(0,0,1,4,32'h1000001c);
        end
        // Early LB data is captured after EX association; a delayed normal request fails it.
        issue(32'h0003,32'h10000001,0,2,1);
        dc_early_resp_valid_i=1; dc_early_resp_tag_i=2; dc_early_hit_i=1;
        dc_early_way0_data_i=32'h80; tick();
        if(!early_resp_valid_o || !early_resp_hit_o || early_resp_data_o!=32'hffffff80)
            $fatal(1,"registered early LB association/data");
        step(); dc_early_resp_valid_i=0; prep(0,32'h10000001,32'h80); complete(64'hffffff80);
        dc_req_ready_i=0; issue(32'h2003,32'h10000004,0,2,1);
        dc_early_resp_valid_i=1; dc_early_resp_tag_i=2; dc_early_hit_i=1; tick();
        if(!early_resp_valid_o || early_resp_hit_o) $fatal(1,"delayed normal request used old early data");
        repeat(3) begin tick(); if(!dc_req_valid_o || dc_req_addr_o!=32'h10000004)
            $fatal(1,"backpressured request changed"); end
        step(); dc_req_ready_i=1; tick();
        if(early_resp_hit_o) $fatal(1,"held query forwarded for a load that already left EX");
        step(); dc_early_resp_valid_i=0;
        prep(0,32'h10000004,32'h1234); complete(64'h1234);
        // Store-word conflicts wait locally and release when the committed beat drains.
        issue(32'h2023,32'h10000000,64'h01020304,0);
        prep(0,32'h10000000,0); complete(0);
        begin int before_count; before_count=requests;
            issue(32'h2003,32'h10000000,0,1,1,1); tick();
            if(requests!=before_count || dc_req_valid_o) $fatal(1,"store-word load escaped");
            step(); commit_store_count_i=1; tick(); step(); commit_store_count_i=0;
            prep(0,32'h10000000,32'h01020304); complete(64'h01020304);
        end
        // Four cached beats exhaust store credit while a load can still reserve an entry.
        reset();
        for(int n=0;n<4;n++) begin
            issue(32'h2023,32'h10000100+4*32'(n),64'(32'(n+1)),T'(n));
            prep(0,current_addr,0); complete(0);
        end
        if(!lsu_id_credit_o || dc_commit_valid_o)
            $fatal(1,"uncommitted four-beat capacity");
        begin int before_count; before_count=requests;
            issue(32'h2023,32'h10000200,64'h55,4);
            repeat(3) begin tick(); if (requests!=before_count || lsu_id_credit_o)
                $fatal(1,"full SQ must hold fifth store in the existing entry"); end
        end
        step(); cancel_valid_i=1; cancel_tag_i=0; tick(); step(); cancel_valid_i=0;
        if(!lsu_id_credit_o || dc_commit_valid_o) $fatal(1,"store cancellation credit");
        // A committed cached beat remains irrevocable under cancellation/backpressure.
        reset(); dc_commit_ready_i=0;
        issue(32'h2023,32'h10000000,64'h11223344,0);
        prep(0,current_addr,0); complete(0); authorize(0);
        if(!dc_commit_valid_o) $fatal(1,"committed store missing");
        cancel_valid_i=1; cancel_tag_i=0; tick(); step(); cancel_valid_i=0;
        if(!dc_commit_valid_o || dc_commit_data_o!=32'h11223344)
            $fatal(1,"cancellation revoked committed store");
        dc_commit_ready_i=1; tick(); step();
        if(!lsu_store_drained_o || !lsu_id_credit_o) $fatal(1,"committed store drain");
        // Cancellation owns active, lookahead, third entry and uncommitted stores.
        reset(); issue(32'h2003,32'h10000000,0,0);
        issue(32'h2003,32'h10000004,0,1); issue(32'h2003,32'h10000008,0,2);
        tick(); step(); cancel_valid_i=1; cancel_tag_i=1; tick(); step(); cancel_valid_i=0;
        current_tag=0; current_addr=32'h10000000;
        prep(0,current_addr,33); complete(64'd33); repeat(3) tick();
        if(!lsu_id_credit_o || lsu_async_complete_valid_o) $fatal(1,"canceled younger entries survived");
        $display("PASS R1 LSU width=%0d format=%0d fixed-II1=32",ISSUE_WIDTH,FORMAT);
        $finish;
    end
    initial begin #100000; $fatal(1,"LSU test timeout"); end
endmodule
