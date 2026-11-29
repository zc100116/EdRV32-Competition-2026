// Independent CV07/CV08 public-interface state model.
module tb #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
);
    localparam TAG_BITS = (ISSUE_WIDTH == 2 || FPU_FORMAT == "FD") ? 4 : 3;
    localparam SID = 6;
    localparam RAS_BITS = 256;
    localparam RAS_PTR_BITS = 3;
    localparam RAS_COUNT_BITS = RAS_PTR_BITS+1;
    reg clk_i;
    reg rst_n_i;
    reg frontend_flush_i;
    reg redirect_valid_i;
    reg [32-1:0] redirect_pc_i;
    reg branch_redirect_valid_i;
    reg [TAG_BITS-1:0] branch_redirect_tag_i;
    reg [32-1:0] branch_redirect_pc_i;
    reg commit_redirect_valid_i;
    reg [32-1:0] commit_redirect_pc_i;
    reg fetch_stop_i;
    reg branch_redirect_ras_pop_i;
    reg branch_redirect_ras_push_i;
    reg [32-1:0] branch_redirect_link_i;
    reg [2-1:0] ib_remove_count_i;
    wire [4-1:0] ib_credit_o;
    reg [31:1] lvt_i;
    reg wb0_valid_i;
    reg [5-1:0] wb0_rd_i;
    reg wb1_valid_i;
    reg [5-1:0] wb1_rd_i;
    wire ib_head0_valid_o;
    wire ib_head1_valid_o;
    wire [32-1:0] ib_head0_pc_o;
    wire [32-1:0] ib_head0_instr_o;
    wire ib_head0_error_o;
    wire [5-1:0] ib_head0_candidates_o;
    wire ib_head0_predict_taken_o;
    wire [32-1:0] ib_head0_predict_target_o;
    wire [32-1:0] ib_head1_pc_o;
    wire [32-1:0] ib_head1_instr_o;
    wire ib_head1_error_o;
    wire [5-1:0] ib_head1_candidates_o;
    wire ib_head1_predict_taken_o;
    wire [32-1:0] ib_head1_predict_target_o;
    wire ic_req_valid_o;
    reg ic_req_ready_i;
    wire [32-1:0] ic_req_addr_o;
    reg ic_resp_valid_i;
    reg lookup_miss_inject;
    wire ic_resp_ready_o;
    wire ic_cancel_o;
    reg [32-1:0] ic_resp_bank0_way0_instr_i;
    reg [32-1:0] ic_resp_bank0_way1_instr_i;
    reg [32-1:0] ic_resp_bank1_way0_instr_i;
    reg [32-1:0] ic_resp_bank1_way1_instr_i;
    reg [2-1:0] ic_resp_bank0_way_hit_i;
    reg ic_resp_bank0_error_i;
    reg [2-1:0] ic_resp_bank1_way_hit_i;
    reg ic_resp_bank1_error_i;
    reg ex_predict_train_valid_i;
    reg [TAG_BITS-1:0] ex_predict_train_tag_i;
    reg [32-1:0] ex_predict_train_pc_i;
    reg ex_predict_train_taken_i;
    reg [32-1:0] ex_predict_train_target_i;
    reg [3-1:0] ex_predict_train_type_i;
    reg ex_predict_train_prediction_i;
    reg mem_predict_train_valid_i;
    reg [TAG_BITS-1:0] mem_predict_train_tag_i;
    reg [32-1:0] mem_predict_train_pc_i;
    reg mem_predict_train_taken_i;
    reg [32-1:0] mem_predict_train_target_i;
    reg [3-1:0] mem_predict_train_type_i;
    reg mem_predict_train_prediction_i;
    reg [TAG_BITS-1:0] age_head_i;
    reg cancel_valid_i;
    reg [TAG_BITS-1:0] cancel_tag_i;
    wire wb0_valid_copy_i = wb0_valid_i;
    wire [4:0] wb0_rd_copy_i = wb0_rd_i;
    wire wb1_valid_copy_i = wb1_valid_i;
    wire [4:0] wb1_rd_copy_i = wb1_rd_i;
    wire f2_redirect_valid_o;
    wire [31:0] oldest_pc_o;
    wire [31:0] f2_redirect_pc_o;
    wire [31:0] f2_redirect_target_o;
    wire [1:0] f2_redirect_cause_o;
    wire unused_snapshot_ex_token_o = dut.snapshot_ex_token_w;
    wire [3-1:0] unused_snapshot_ex_provider_o = dut.snapshot_ex_provider_w;
    wire unused_snapshot_ex_alternate_o = dut.snapshot_ex_alternate_w;
    wire [9-1:0] unused_snapshot_ex_index0_o = dut.snapshot_ex_index0_w;
    wire [9-1:0] unused_snapshot_ex_index1_o = dut.snapshot_ex_index1_w;
    wire [9-1:0] unused_snapshot_ex_index2_o = dut.snapshot_ex_index2_w;
    wire [9-1:0] unused_snapshot_ex_index3_o = dut.snapshot_ex_index3_w;
    wire [10-1:0] unused_snapshot_ex_tag0_o = dut.snapshot_ex_tag0_w;
    wire [10-1:0] unused_snapshot_ex_tag1_o = dut.snapshot_ex_tag1_w;
    wire [10-1:0] unused_snapshot_ex_tag2_o = dut.snapshot_ex_tag2_w;
    wire [10-1:0] unused_snapshot_ex_tag3_o = dut.snapshot_ex_tag3_w;
    wire [12-1:0] unused_snapshot_ex_base_index_o = dut.snapshot_ex_base_index_w;
    wire [12-1:0] unused_snapshot_ex_fast_index_o = dut.snapshot_ex_fast_index_w;
    wire unused_snapshot_mem_token_o = dut.snapshot_mem_token_w;
    wire [3-1:0] unused_snapshot_mem_provider_o = dut.snapshot_mem_provider_w;
    wire unused_snapshot_mem_alternate_o = dut.snapshot_mem_alternate_w;
    wire [9-1:0] unused_snapshot_mem_index0_o = dut.snapshot_mem_index0_w;
    wire [9-1:0] unused_snapshot_mem_index1_o = dut.snapshot_mem_index1_w;
    wire [9-1:0] unused_snapshot_mem_index2_o = dut.snapshot_mem_index2_w;
    wire [9-1:0] unused_snapshot_mem_index3_o = dut.snapshot_mem_index3_w;
    wire [10-1:0] unused_snapshot_mem_tag0_o = dut.snapshot_mem_tag0_w;
    wire [10-1:0] unused_snapshot_mem_tag1_o = dut.snapshot_mem_tag1_w;
    wire [10-1:0] unused_snapshot_mem_tag2_o = dut.snapshot_mem_tag2_w;
    wire [10-1:0] unused_snapshot_mem_tag3_o = dut.snapshot_mem_tag3_w;
    wire [12-1:0] unused_snapshot_mem_base_index_o = dut.snapshot_mem_base_index_w;
    wire [12-1:0] unused_snapshot_mem_fast_index_o = dut.snapshot_mem_fast_index_w;
    wire unused_ib_head0_group_last_o;
    wire unused_ib_head1_group_last_o;
    wire [SID-1:0] ib_head0_sid_o;
    wire [SID-1:0] ib_head1_sid_o;
    wire [127:0] static_instr_w = {ic_resp_bank1_way1_instr_i,
        ic_resp_bank1_way0_instr_i,ic_resp_bank0_way1_instr_i,ic_resp_bank0_way0_instr_i};
    wire [87:0] static_control_w;
    genvar static_word;
    generate
        for (static_word = 0; static_word < 4; static_word = static_word+1) begin : g_static
            wire [4:0] unused_rs1_w;
            wire [4:0] unused_rs2_w;
            wire [4:0] unused_rs3_w;
            wire [4:0] unused_rd_w;
            wire [31:0] unused_imm_w;
            wire [2:0] unused_rm_w;
            wire unused_domain_w;
            wire [2:0] class_w;
            wire [2:0] used_w;
            wire [1:0] domain_w;
            wire [1:0] dest_w;
            wire load_w;
            wire store_w;
            wire double_w;
            wire late_w;
            wire exception_w;
            wire [3:0] cause_w;
            wire [2:0] imm_type_w;
            wire [1:0] fp_control_w;
            wire [2:0] exception_kind_w = !exception_w ? 3'd0 :
                cause_w == 2 ? 3'd1 : cause_w == 3 ? 3'd2 : cause_w == 11 ? 3'd3 :
                cause_w == 0 ? 3'd4 : 3'd5;
            edrv32_cpu2_decode #(.FPU_FORMAT(FPU_FORMAT)) u_decode (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .instr_i(static_instr_w[32*static_word +: 32]),
                .pc_i(2'd0),
                .error_i(1'b0),
                .csr_fs_i(2'd3),
                .csr_frm_i(3'd0),
                .class_o(class_w),
                .fp_control_o(fp_control_w),
                .imm_type_o(imm_type_w),
                .rs1_o(unused_rs1_w),
                .rs2_o(unused_rs2_w),
                .rs3_o(unused_rs3_w),
                .rd_o(unused_rd_w),
                .imm_o(unused_imm_w),
                .rm_o(unused_rm_w),
                .rs1_used_o(used_w[0]),
                .rs2_used_o(used_w[1]),
                .rs3_used_o(used_w[2]),
                .rs1_domain_o(domain_w[0]),
                .rs2_domain_o(domain_w[1]),
                .rs3_domain_o(unused_domain_w),
                .dest_o(dest_w),
                .load_o(load_w),
                .store_o(store_w),
                .double_beat_o(double_w),
                .late_supported_o(late_w),
                .exception_o(exception_w),
                .cause_o(cause_w)
            );
            assign static_control_w[22*static_word +: 22] = {fp_control_w,imm_type_w,exception_kind_w,
                late_w,double_w,store_w,load_w,dest_w,domain_w,used_w,class_w};
        end
    endgenerate
    edrv32_cpu2_frontend #(
        .ISSUE_WIDTH(ISSUE_WIDTH),
        .FPU_FORMAT(FPU_FORMAT)
    ) dut (
        .oldest_pc_o(oldest_pc_o),
        .snapshot_retire_group_count_i(
            (frontend_flush_i || redirect_valid_i || commit_redirect_valid_i) ? 2'd0 :
            ({1'b0, ib_remove_count_i != 0 && unused_ib_head0_group_last_o} +
             {1'b0, ib_remove_count_i == 2 && unused_ib_head1_group_last_o})),
        .snapshot_cancel_valid_i(frontend_flush_i || redirect_valid_i ||
            commit_redirect_valid_i),
        .snapshot_cancel_all_i(1'b1),
        .snapshot_cancel_gid_i('0),
        .snapshot_cancel_keep_group_i('0),
        .branch_redirect_sid_i(restore_test_enable ? restore_test_sid : ib_head0_sid_o),
        .snapshot_ex_sid_i(ib_head0_sid_o),
        .snapshot_mem_sid_i(ib_head1_sid_o),
        .ib_head0_group_last_o(unused_ib_head0_group_last_o),
        .ib_head1_group_last_o(unused_ib_head1_group_last_o),
        .ib_head0_sid_o(ib_head0_sid_o),
        .ib_head1_sid_o(ib_head1_sid_o),
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .frontend_flush_i(frontend_flush_i),
        .redirect_valid_i(redirect_valid_i),
        .redirect_pc_i(redirect_pc_i),
        .branch_redirect_valid_i(branch_redirect_valid_i),
        .branch_redirect_tag_i(branch_redirect_tag_i),
        .branch_redirect_pc_i(branch_redirect_pc_i),
        .commit_redirect_valid_i(commit_redirect_valid_i),
        .commit_redirect_pc_i(commit_redirect_pc_i),
        .fetch_stop_i(fetch_stop_i),
        .branch_redirect_ras_pop_i(branch_redirect_ras_pop_i),
        .branch_redirect_ras_push_i(branch_redirect_ras_push_i),
        .branch_redirect_link_i(branch_redirect_link_i),
        .ib_remove_count_i(ib_remove_count_i),
        .ib_credit_o(ib_credit_o),
        .lvt_i(lvt_i),
        .wb0_valid_i(wb0_valid_i),
        .wb0_rd_i(wb0_rd_i),
        .wb1_valid_i(wb1_valid_i),
        .wb1_rd_i(wb1_rd_i),
        .wb0_valid_copy_i(wb0_valid_copy_i),
        .wb0_rd_copy_i(wb0_rd_copy_i),
        .wb1_valid_copy_i(wb1_valid_copy_i),
        .wb1_rd_copy_i(wb1_rd_copy_i),
        .ib_head0_valid_o(ib_head0_valid_o),
        .ib_head1_valid_o(ib_head1_valid_o),
        .ib_head0_pc_o(ib_head0_pc_o),
        .ib_head0_instr_o(ib_head0_instr_o),
        .ib_head0_control_o(),
        .ib_head0_error_o(ib_head0_error_o),
        .ib_head0_candidates_o(ib_head0_candidates_o),
        .ib_head0_predict_taken_o(ib_head0_predict_taken_o),
        .ib_head0_predict_target_o(ib_head0_predict_target_o),
        .ib_head1_pc_o(ib_head1_pc_o),
        .ib_head1_instr_o(ib_head1_instr_o),
        .ib_head1_control_o(),
        .ib_head1_error_o(ib_head1_error_o),
        .ib_head1_candidates_o(ib_head1_candidates_o),
        .ib_head1_predict_taken_o(ib_head1_predict_taken_o),
        .ib_head1_predict_target_o(ib_head1_predict_target_o),
        .ic_req_valid_o(ic_req_valid_o),
        .ic_req_ready_i(ic_req_ready_i),
        .ic_req_addr_o(ic_req_addr_o),
        .ic_resp_valid_i(ic_resp_valid_i),
        .ic_resp_lookup_valid_i(ic_resp_valid_i || lookup_miss_inject),
        .ic_resp_lookup_miss_i(lookup_miss_inject),
        .ic_resp_ready_o(ic_resp_ready_o),
        .ic_cancel_o(ic_cancel_o),
        .f2_redirect_valid_o(f2_redirect_valid_o),
        .f2_redirect_pc_o(f2_redirect_pc_o),
        .f2_redirect_target_o(f2_redirect_target_o),
        .f2_redirect_cause_o(f2_redirect_cause_o),
        .ic_resp_bank0_way0_instr_i(ic_resp_bank0_way0_instr_i),
        .ic_resp_bank0_way0_control_i(static_control_w[0 +: 22]),
        .ic_resp_bank0_way1_instr_i(ic_resp_bank0_way1_instr_i),
        .ic_resp_bank0_way1_control_i(static_control_w[22 +: 22]),
        .ic_resp_bank1_way0_instr_i(ic_resp_bank1_way0_instr_i),
        .ic_resp_bank1_way0_control_i(static_control_w[44 +: 22]),
        .ic_resp_bank1_way1_instr_i(ic_resp_bank1_way1_instr_i),
        .ic_resp_bank1_way1_control_i(static_control_w[66 +: 22]),
        .ic_resp_bank0_way_hit_i(ic_resp_bank0_way_hit_i),
        .ic_resp_bank0_error_i(ic_resp_bank0_error_i),
        .ic_resp_bank1_way_hit_i(ic_resp_bank1_way_hit_i),
        .ic_resp_bank1_error_i(ic_resp_bank1_error_i),
        .ex_predict_train_valid_i(ex_predict_train_valid_i),
        .ex_predict_train_tag_i(ex_predict_train_tag_i),
        .ex_predict_train_pc_i(ex_predict_train_pc_i),
        .ex_predict_train_taken_i(ex_predict_train_taken_i),
        .ex_predict_train_target_i(ex_predict_train_target_i),
        .ex_predict_train_type_i(ex_predict_train_type_i),
        .ex_predict_train_prediction_i(ex_predict_train_prediction_i),
        .mem_predict_train_valid_i(mem_predict_train_valid_i),
        .mem_predict_train_tag_i(mem_predict_train_tag_i),
        .mem_predict_train_pc_i(mem_predict_train_pc_i),
        .mem_predict_train_taken_i(mem_predict_train_taken_i),
        .mem_predict_train_target_i(mem_predict_train_target_i),
        .mem_predict_train_type_i(mem_predict_train_type_i),
        .mem_predict_train_prediction_i(mem_predict_train_prediction_i),
        .age_head_i(age_head_i),
        .cancel_valid_i(cancel_valid_i),
        .cancel_tag_i(cancel_tag_i),
        // I06 observation-only outputs.
        .ib_count_o(),
        .frontend_active_o()
    );
    always #5 clk_i = ~clk_i;
    task tick; begin @(posedge clk_i); #1; end endtask
    task initialize; begin
        clk_i = '0;
        rst_n_i = '0;
        frontend_flush_i = '0;
        redirect_valid_i = '0;
        redirect_pc_i = '0;
        branch_redirect_valid_i = '0;
        branch_redirect_tag_i = '0;
        branch_redirect_pc_i = '0;
        commit_redirect_valid_i = '0;
        commit_redirect_pc_i = '0;
        fetch_stop_i = '0;



        branch_redirect_ras_pop_i = '0;
        branch_redirect_ras_push_i = '0;
        branch_redirect_link_i = '0;
        ib_remove_count_i = '0;
        lvt_i = '0;
        wb0_valid_i = '0;
        wb0_rd_i = '0;
        wb1_valid_i = '0;
        wb1_rd_i = '0;
        ic_req_ready_i = '0;
        ic_resp_valid_i = '0;
        lookup_miss_inject = 0;
        ic_resp_bank0_way0_instr_i = '0;
        ic_resp_bank0_way1_instr_i = '0;
        ic_resp_bank1_way0_instr_i = '0;
        ic_resp_bank1_way1_instr_i = '0;
        ic_resp_bank0_way_hit_i = '0;
        ic_resp_bank0_error_i = '0;
        ic_resp_bank1_way_hit_i = '0;
        ic_resp_bank1_error_i = '0;
        ex_predict_train_valid_i = '0;
        ex_predict_train_tag_i = '0;
        ex_predict_train_pc_i = '0;
        ex_predict_train_taken_i = '0;
        ex_predict_train_target_i = '0;
        ex_predict_train_type_i = '0;
        ex_predict_train_prediction_i = '0;
        mem_predict_train_valid_i = '0;
        mem_predict_train_tag_i = '0;
        mem_predict_train_pc_i = '0;
        mem_predict_train_taken_i = '0;
        mem_predict_train_target_i = '0;
        mem_predict_train_type_i = '0;
        mem_predict_train_prediction_i = '0;
        age_head_i = '0;
        cancel_valid_i = '0;
        cancel_tag_i = '0;
        tick(); rst_n_i = 1; tick();
    end endtask
    localparam CAPACITY = 12;
    integer seed = 708;
    function automatic integer random_next;
        seed = seed * 1664525 + 1013904223;
        return (seed >> 1) & 'h7fffffff;
    endfunction
    function automatic reg [31:0] instruction(input integer address);
        return (32'((address >> 2)&31) << 15) | 32'h00000013;
    endfunction
    function automatic bit error_value(input integer address);
        return (address & 127) == 28;
    endfunction
    integer resident_pc [0:31];
    integer resident_instr [0:31];
    bit resident_error [0:31];
    integer residents;
    integer pending_pc [0:3];
    integer pending_start [0:3];
    integer pending_delay [0:3];
    integer pending;
    integer next_stream;
    integer sequence_number;
    integer cycles;
    integer cross_lines;
    bit [31:1] owner_model;
    task check_head;
        integer owner_bits;
        integer source_register;
        begin
            if (ib_credit_o !== 4'(CAPACITY - residents - 2*pending))
                $fatal(1,"credit cycle=%0d expected=%0d actual=%0d resident=%0d pending=%0d",
                       cycles,CAPACITY-residents-2*pending,ib_credit_o,residents,pending);
            if (ib_head0_valid_o !== (residents != 0) ||
                ib_head1_valid_o !== (ISSUE_WIDTH == 2 && residents >= 2))
                $fatal(1,"head valid cycle=%0d residents=%0d actual=%b%b",cycles,residents,
                       ib_head1_valid_o,ib_head0_valid_o);
            if (residents > 0) begin
                if (ib_head0_pc_o !== 32'(resident_pc[0]) ||
                    ib_head0_instr_o !== 32'(resident_instr[0]) ||
                    ib_head0_error_o !== resident_error[0])
                    $fatal(1,"head0 cycle=%0d PC expected=%h actual=%h instr=%h/%h error=%b/%b",
                           cycles,resident_pc[0],ib_head0_pc_o,resident_instr[0],ib_head0_instr_o,
                           resident_error[0],ib_head0_error_o);
                if (unused_snapshot_ex_token_o !== 0 || ib_head0_predict_taken_o !== 0 ||
                    unused_snapshot_ex_fast_index_o !== 12'(resident_pc[0] >> 2))
                    $fatal(1,"cold prediction snapshot cycle=%0d",cycles);
                if (dut.u_snapshot.restore_ras_count_o != 0 ||
                    dut.u_snapshot.restore_ras_ptr_o != 0)
                    $fatal(1,"cold RAS group snapshot cycle=%0d", cycles);
                begin
                    if (unused_snapshot_ex_provider_o != 0 || unused_snapshot_ex_alternate_o != 0 ||
                        unused_snapshot_ex_base_index_o != 12'(resident_pc[0] >> 2))
                        $fatal(1,"cold TAGE metadata cycle=%0d",cycles);
                    if (unused_snapshot_ex_index0_o != 9'(resident_pc[0] >> 2) ||
                        unused_snapshot_ex_tag0_o != 10'(resident_pc[0] >> 11))
                        $fatal(1,"IB TAGE table0 snapshot cycle=%0d",cycles);
                    if (unused_snapshot_ex_index1_o != 9'(resident_pc[0] >> 2) ||
                        unused_snapshot_ex_tag1_o != 10'(resident_pc[0] >> 11))
                        $fatal(1,"IB TAGE table1 snapshot cycle=%0d",cycles);
                    if (unused_snapshot_ex_index2_o != 9'(resident_pc[0] >> 2) ||
                        unused_snapshot_ex_tag2_o != 10'(resident_pc[0] >> 11))
                        $fatal(1,"IB TAGE table2 snapshot cycle=%0d",cycles);
                    if (unused_snapshot_ex_index3_o != 9'(resident_pc[0] >> 2) ||
                        unused_snapshot_ex_tag3_o != 10'(resident_pc[0] >> 11))
                        $fatal(1,"IB TAGE table3 snapshot cycle=%0d",cycles);
                end
                if (ISSUE_WIDTH == 2) begin
                    if (ib_head0_candidates_o[4] !== 1'((resident_pc[0]>>2)&1))
                        $fatal(1,"physical bank candidate selection cycle=%0d",cycles);
                    owner_bits = (int'(ib_head0_candidates_o) >>
                                  (ib_head0_candidates_o[4] ? 2 : 0)) & 3;
                    source_register = (resident_instr[0] >> 15)&31;
                    if ((owner_bits&1) != int'(source_register != 0 && owner_model[source_register]))
                        $fatal(1,"head0 owner cycle=%0d register=%0d candidates=%b model=%b",cycles,
                               source_register,ib_head0_candidates_o,owner_model);
                end else if (ib_head0_candidates_o !== 0) $fatal(1,"single candidates");
            end
            if (ISSUE_WIDTH == 2 && residents >= 2) begin
                if (ib_head1_pc_o !== 32'(resident_pc[1]) ||
                    ib_head1_instr_o !== 32'(resident_instr[1]) ||
                    ib_head1_error_o !== resident_error[1])
                    $fatal(1,"head1 cycle=%0d PC=%h/%h",cycles,resident_pc[1],ib_head1_pc_o);
                source_register = (resident_instr[1] >> 15)&31;
                if (ib_head1_candidates_o[4] !== 1'((resident_pc[1]>>2)&1))
                    $fatal(1,"head1 physical bank selection cycle=%0d",cycles);
                owner_bits = (int'(ib_head1_candidates_o) >>
                              (ib_head1_candidates_o[4] ? 2 : 0)) & 3;
                if ((owner_bits&1) != int'(source_register != 0 && owner_model[source_register]))
                    $fatal(1,"head1 owner cycle=%0d register=%0d candidates=%b",cycles,
                           source_register,ib_head1_candidates_o);
            end
        end
    endtask
    task run_cycle(input bit redirect_now, input bit hold_consumer);
        integer remove;
        integer start_pc;
        integer base_pc;
        integer even_pc;
        integer odd_pc;
        bit accepted;
        bit returned;
        begin
            @(negedge clk_i);
            cycles++;
            redirect_valid_i = redirect_now;
            frontend_flush_i = redirect_now;
            redirect_pc_i = 32'((random_next()%512)*4);
            fetch_stop_i = (random_next()%11) == 0;
            ic_req_ready_i = (random_next()%5) != 0;
            remove = hold_consumer ? 0 : random_next()%(ISSUE_WIDTH+1);
            if (remove > residents) remove = residents;
            ib_remove_count_i = 2'(remove);
            wb0_valid_i = (random_next()%3) == 0;
            wb1_valid_i = ISSUE_WIDTH == 2 && (random_next()%3) == 0;
            wb0_rd_i = 5'(random_next()%32);
            wb1_rd_i = 5'(random_next()%32);
            if (cycles%20 == 0) begin
                wb0_valid_i=1;wb1_valid_i=(ISSUE_WIDTH==2);wb1_rd_i=wb0_rd_i;
            end
            lvt_i = owner_model;
            ic_resp_valid_i = pending > 0 && pending_delay[0] == 0;
            base_pc = pending > 0 ? pending_pc[0] : 0;
            even_pc = base_pc[2] ? base_pc+4 : base_pc;
            odd_pc = base_pc[2] ? base_pc : base_pc+4;
            ic_resp_bank0_way_hit_i = even_pc[3] ? 2'b10 : 2'b01;
            ic_resp_bank1_way_hit_i = odd_pc[4] ? 2'b10 : 2'b01;
            ic_resp_bank0_way0_instr_i = even_pc[3] ? 32'hfffaab13 : instruction(even_pc);
            ic_resp_bank0_way1_instr_i = even_pc[3] ? instruction(even_pc) : 32'hfffaab13;
            ic_resp_bank1_way0_instr_i = odd_pc[4] ? 32'hfffaab13 : instruction(odd_pc);
            ic_resp_bank1_way1_instr_i = odd_pc[4] ? instruction(odd_pc) : 32'hfffaab13;
            ic_resp_bank0_error_i = error_value(even_pc);
            ic_resp_bank1_error_i = error_value(odd_pc);
            #1;
            accepted = ic_req_valid_o && ic_req_ready_i;
            returned = ic_resp_valid_i && ic_resp_ready_o;
            if (redirect_now) begin
                residents = 0;
                pending = 0;
                next_stream = int'(redirect_pc_i);
                if (!ic_cancel_o || returned) $fatal(1,"redirect old response priority");
            end else begin
                for (integer j = 0; j < residents-remove; j++) begin
                    resident_pc[j] = resident_pc[j+remove];
                    resident_instr[j] = resident_instr[j+remove];
                    resident_error[j] = resident_error[j+remove];
                end
                residents -= remove;
                if (returned) begin
                    start_pc = pending_start[0];
                    for (integer j = 0; j < 2; j++) begin
                        if (base_pc + 4*j >= start_pc) begin
                            resident_pc[residents] = base_pc+4*j;
                            resident_instr[residents] = int'(instruction(base_pc+4*j));
                            resident_error[residents] = error_value(base_pc+4*j);
                            residents++;
                        end
                    end
                    for (integer j = 0; j < pending-1; j++) begin
                        pending_pc[j] = pending_pc[j+1];
                        pending_start[j] = pending_start[j+1];
                        pending_delay[j] = pending_delay[j+1];
                    end
                    pending--;
                end
            end
            if (accepted) begin
                    base_pc = ISSUE_WIDTH == 2 ? next_stream : next_stream & -8;
                    if (ic_req_addr_o !== 32'(base_pc))
                        $fatal(1,"request cycle=%0d expected=%h actual=%h",cycles,base_pc,ic_req_addr_o);
                    pending_pc[pending] = base_pc;
                    pending_start[pending] = next_stream;
                    pending_delay[pending] = random_next()%8;
                    if ((base_pc & 31) == 28) begin
                        cross_lines++;
                        pending_delay[pending] += random_next()%12;
                    end
                    pending++;
                    next_stream = base_pc + 8;
            end
            if (wb0_valid_i && wb0_rd_i != 0) owner_model[wb0_rd_i] = 0;
            if (wb1_valid_i && wb1_rd_i != 0) owner_model[wb1_rd_i] = 1;
            tick();
            if (redirect_now) begin ic_resp_valid_i=0; #1; end
            for (integer j = 0; j < pending; j++)
                if (pending_delay[j] > 0) pending_delay[j]--;
            check_head();
            if (pending > 0 && oldest_pc_o !== 32'(pending_start[0]))
                $fatal(1,"oldest fetch PC expected=%h actual=%h cycle=%0d",
                    pending_start[0],oldest_pc_o,cycles);
        end
    endtask
    task train(input integer address,input integer kind,input integer target,
               input integer fast_index,input bit token_value);
        begin
            ex_predict_train_valid_i = 1;
            ex_predict_train_pc_i = 32'(address);
            ex_predict_train_type_i = 3'(kind);
            ex_predict_train_target_i = 32'(target);

            ex_predict_train_taken_i = 1;
            // Prime predictor state for isolated F2 correction cases.
            // The functional snapshot/resolve path is checked above and in snapshot tests.
            force dut.snapshot_ex_fast_index_w = 12'(fast_index);
            force dut.snapshot_ex_token_w = token_value;
            force dut.snapshot_ex_provider_w = 0;
            force dut.snapshot_ex_alternate_w = 0;
            force dut.snapshot_ex_index0_w = 0;
            force dut.snapshot_ex_index1_w = 0;
            force dut.snapshot_ex_index2_w = 0;
            force dut.snapshot_ex_index3_w = 0;
            force dut.snapshot_ex_tag0_w = 0;
            force dut.snapshot_ex_tag1_w = 0;
            force dut.snapshot_ex_tag2_w = 0;
            force dut.snapshot_ex_tag3_w = 0;
            force dut.snapshot_ex_base_index_w = 0;
            tick(); ex_predict_train_valid_i = 0;
            release dut.snapshot_ex_fast_index_w;
            release dut.snapshot_ex_token_w;
            release dut.snapshot_ex_provider_w;
            release dut.snapshot_ex_alternate_w;
            release dut.snapshot_ex_index0_w;
            release dut.snapshot_ex_index1_w;
            release dut.snapshot_ex_index2_w;
            release dut.snapshot_ex_index3_w;
            release dut.snapshot_ex_tag0_w;
            release dut.snapshot_ex_tag1_w;
            release dut.snapshot_ex_tag2_w;
            release dut.snapshot_ex_tag3_w;
            release dut.snapshot_ex_base_index_w;
            tick();
        end
    endtask
    task controlled_return(input integer address);
        begin
            ic_resp_bank0_way0_instr_i = address[2] ? 32'h000000ef : 32'h00000063;
            ic_resp_bank1_way0_instr_i = address[2] ? 32'h00000063 : 32'h000000ef;
            ic_resp_bank0_way_hit_i = 1;
            ic_resp_bank1_way_hit_i = 1;
            ic_resp_bank0_error_i = 0;
            ic_resp_bank1_error_i = 0;
            ic_resp_valid_i = 1;
            #1;
            if (!ic_resp_ready_o) $fatal(1,"missing F2 capacity address=%h",address);
            tick();ic_resp_valid_i = 0;
        end
    endtask
    initial begin
        initialize();
        residents = 0; pending = 0; next_stream = 0; cycles = 0; cross_lines = 0;
        owner_model = 0;
        // Full physical queue, then randomized removals, response delays and redirects.
        for (integer n = 0; n < 200; n++) run_cycle(0,1);
        if (residents != CAPACITY || pending != 0 || ib_credit_o != 0)
            $fatal(1,"IB full expected=%0d actual=%0d pending=%0d",CAPACITY,residents,pending);
        for (integer n = 0; n < 1600; n++) run_cycle(n%37 == 0,0);
        if (ISSUE_WIDTH == 2 && cross_lines == 0) $fatal(1,"cross-line coverage");
        // Cancel an F1-pushed younger call when the base predictor takes the older branch.
        if (ISSUE_WIDTH == 2) begin
            fetch_stop_i = 1; redirect_valid_i = 1; frontend_flush_i = 1;
            redirect_pc_i = 0; ic_resp_valid_i = 0; ib_remove_count_i = 0;tick();
            redirect_valid_i = 0; frontend_flush_i = 0;
            wb0_valid_i = 0; wb1_valid_i = 0;
            commit_redirect_valid_i = 1; commit_redirect_pc_i = 0;
            tick();commit_redirect_valid_i = 0;
            train(4,3,512,0,0);
            tick();
            train(0,0,100,0,1);
            tick();
            ic_req_ready_i = 1;fetch_stop_i = 0;#1;
            if (!ic_req_valid_o || ic_req_addr_o != 0) $fatal(1,"directed request0");
            tick();
            controlled_return(0);fetch_stop_i = 1;
            if (!ic_cancel_o || !ib_head0_valid_o || ib_head1_valid_o ||
                !ib_head0_predict_taken_o || !unused_snapshot_ex_token_o)
                $fatal(1,"F2 older taken must cancel younger call");
            tick();
            if (ib_credit_o != CAPACITY-1) $fatal(1,"F2 cancel must return younger reservation");
            fetch_stop_i = 0;#1;
            if (ic_req_addr_o != 100) $fatal(1,"older corrected PC");
            tick();fetch_stop_i = 1;ib_remove_count_i = 1;
            controlled_return(100);ib_remove_count_i = 0;
            // Expose the younger call when fast is taken and TAGE base is not taken.
            rst_n_i = 0;tick();rst_n_i = 1;
            redirect_valid_i = 1; redirect_pc_i = 8192;tick();redirect_valid_i = 0;
            commit_redirect_valid_i = 1; commit_redirect_pc_i = 8192;
            tick();commit_redirect_valid_i = 0;
            train(8196,3,8712,0,0);
            train(8712,4,777,0,0);
            train(8192,0,8712,2049,0);
            tick();fetch_stop_i = 0;#1;
            if (ic_req_addr_o != 8192) $fatal(1,"directed request8192");
            tick();
            controlled_return(8192);fetch_stop_i = 1;
            if (unused_snapshot_ex_provider_o != 0 || unused_snapshot_ex_alternate_o != 0 ||
                unused_snapshot_ex_base_index_o != 2048 || unused_snapshot_ex_fast_index_o != 2049)
                $fatal(1,"live conditional prediction token metadata");
            if (unused_snapshot_ex_index0_o != 0 || unused_snapshot_ex_tag0_o != 4)
                $fatal(1,"live TAGE table0 snapshot");
            if (unused_snapshot_ex_index1_o != 0 || unused_snapshot_ex_tag1_o != 4)
                $fatal(1,"live TAGE table1 snapshot");
            if (unused_snapshot_ex_index2_o != 0 || unused_snapshot_ex_tag2_o != 4)
                $fatal(1,"live TAGE table2 snapshot");
            if (unused_snapshot_ex_index3_o != 0 || unused_snapshot_ex_tag3_o != 4)
                $fatal(1,"live TAGE table3 snapshot");

            if (!ic_cancel_o || !ib_head1_valid_o || ib_head0_predict_taken_o ||
                !ib_head1_predict_taken_o || ib_head1_predict_target_o != 8712)
                $fatal(1,"F2 not-taken must expose younger call");
            if(!dut.u_predictor.ras_restore_valid_i ||
               dut.u_predictor.ras_restore_top_i !== dut.correction_ras_top_r ||
               dut.u_predictor.ras_restore_ptr_i != 0 ||
               dut.u_predictor.ras_restore_count_i != 0 ||
               dut.u_predictor.ras_restore_pop_i || !dut.u_predictor.ras_restore_push_i ||
               dut.u_predictor.ras_restore_link_i != 8200)
                $fatal(1,"F2 exposed-prefix restore must reach predictor with the slot1 call");
            tick();
            if (ib_credit_o != CAPACITY-2) $fatal(1,"F2 expose must return younger reservation");
            fetch_stop_i = 0;#1;
            if (ic_req_addr_o != 8712) $fatal(1,"F2 corrected target expected=8712 actual=%h",ic_req_addr_o);
            tick();fetch_stop_i = 1;ib_remove_count_i = 2;
            controlled_return(8712);ib_remove_count_i = 0;
            if (!ib_head0_valid_o || ib_head0_predict_target_o != 8200 ||
                dut.u_snapshot.restore_ras_count_o != 1)
                $fatal(1,"exposed call RAS restore count=%0d target=%h",
                       dut.u_snapshot.restore_ras_count_o,
                       ib_head0_predict_target_o);
        end
        // A stale call BTB entry now names an ordinary ALU after FENCE.I.
        // F2 removes the false taken prediction, restores the call-free prefix,
        // invalidates BTB and preserves both sequential words.
        fetch_stop_i=1;ic_resp_valid_i=0;ib_remove_count_i=0;
        rst_n_i=0;tick();rst_n_i=1;
        redirect_valid_i=1;redirect_pc_i='h3000;tick();redirect_valid_i=0;
        commit_redirect_valid_i = 1; commit_redirect_pc_i = 'h3000;
            tick();commit_redirect_valid_i = 0;
        train('h3000,3,'h3100,0,0);tick();fetch_stop_i=0;ic_req_ready_i=1;
        tick();
        ic_resp_bank0_way0_instr_i=instruction('h3000);
        ic_resp_bank1_way0_instr_i=instruction('h3004);
        ic_resp_bank0_way_hit_i=1;ic_resp_bank1_way_hit_i=1;
        ic_resp_bank0_error_i=0;ic_resp_bank1_error_i=0;
        ic_resp_valid_i=1;tick();ic_resp_valid_i=0;fetch_stop_i=1;
        if(!f2_redirect_valid_o || f2_redirect_cause_o!=3 ||
           f2_redirect_pc_o!='h3000 || f2_redirect_target_o!='h3008 ||
           !ib_head0_valid_o || ib_head0_predict_taken_o || unused_snapshot_ex_token_o)
            $fatal(1,"noncontrol F2 correction event cause=%0d target=%h",f2_redirect_cause_o,
                   f2_redirect_target_o);
        if(ISSUE_WIDTH==2 && (!ib_head1_valid_o || dut.u_snapshot.restore_ras_count_o!=0))
            $fatal(1,"F2 corrected second-word RAS snapshot");
        tick();
        if(ib_credit_o!=CAPACITY-2) $fatal(1,"noncontrol cancellation credit");
        redirect_valid_i=1;redirect_pc_i='h3000;tick();redirect_valid_i=0;
        fetch_stop_i=0;tick();fetch_stop_i=1;
        ic_resp_valid_i=1;tick();ic_resp_valid_i=0;
        if(ib_head0_predict_taken_o || f2_redirect_valid_o || dut.u_snapshot.restore_ras_count_o!=0)
            $fatal(1,"noncontrol BTB invalidation / RAS restore");
        // Commit recovery wins over a simultaneous younger branch restoration.
        fetch_stop_i=1;commit_redirect_valid_i=1;commit_redirect_pc_i='h7004;
        redirect_valid_i=1;redirect_pc_i='h8000;
        branch_redirect_valid_i=1;branch_redirect_pc_i='h9000;

        tick();commit_redirect_valid_i=0;redirect_valid_i=0;branch_redirect_valid_i=0;
        fetch_stop_i=0;#1;
        if(ic_req_addr_o !== (ISSUE_WIDTH==2 ? 32'h7004 : 32'h7000))
            $fatal(1,"commit redirect priority PC=%h",ic_req_addr_o);
        tick();fetch_stop_i=1;
        ic_resp_bank0_way0_instr_i=instruction(ISSUE_WIDTH==2 ? 'h7008 : 'h7000);
        ic_resp_bank1_way0_instr_i=instruction('h7004);
        ic_resp_valid_i=1;tick();ic_resp_valid_i=0;
        if(ib_head0_pc_o!='h7004 || dut.u_snapshot.restore_ras_count_o!=0 || f2_redirect_valid_o)
            $fatal(1,"commit must not apply younger RAS restore");
        // A cold direct call resolves in F2, and its recovery edge accepts F1.
        fetch_stop_i=1;ic_resp_valid_i=0;ib_remove_count_i=0;
        rst_n_i=0;tick();rst_n_i=1;
        redirect_valid_i=1;redirect_pc_i='ha000;fetch_stop_i=0;
        #1;
        if(!ic_req_valid_o || ic_req_addr_o!='ha000)
            $fatal(1,"registered redirect must start recovery F1");
        tick();redirect_valid_i=0;fetch_stop_i=1;
        ic_resp_bank0_way0_instr_i=32'h008000ef;
        ic_resp_bank1_way0_instr_i=32'h00000013;
        ic_resp_bank0_way_hit_i=1;ic_resp_bank1_way_hit_i=1;
        ic_resp_valid_i=1;#1;
        if(ib_head0_valid_o || ib_head1_valid_o)
            $fatal(1,"cold JAL visible before the IB capture edge");
        tick();ic_resp_valid_i=0;fetch_stop_i=0;#1;
        if(!ib_head0_valid_o || !ib_head0_predict_taken_o ||
           ib_head0_predict_target_o!='ha008)
            $fatal(1,"cold JAL missing from the registered IB head");
        if(!f2_redirect_valid_o || !ic_req_valid_o || ic_req_addr_o!='ha008)
            $fatal(1,"cold JAL recovery F1 must use registered target");
        if (!dut.u_predictor.ras_restore_valid_i ||
            !dut.u_predictor.ras_restore_push_i || dut.u_predictor.ras_restore_pop_i ||
            dut.u_predictor.ras_restore_count_i != 0 ||
            dut.u_predictor.ras_restore_link_i != 'ha004)
            $fatal(1,"F2 cold-call correction must apply the retained call from group entry");
        tick();fetch_stop_i=1;
        // A second call starts with a nonempty RAS. Save its group entry,
        // then recover either sid slot: slot1 must never replay the slot0 call.
        ic_resp_bank0_way0_instr_i=32'h000080e7;
        ic_resp_bank1_way0_instr_i=32'h00000013;
        ic_resp_valid_i=1;#1;
        if(dut.context_count_w!=2 || dut.final_taken_w)
            $fatal(1,"cold JALR group must retain both slots for the redirect test");
        restore_test_sid=dut.snapshot_write0_sid_w;
        tick();ic_resp_valid_i=0;
        tick();
        restore_test_enable=1;
        for(integer slot_number=0;slot_number<2;slot_number++) begin
            restore_test_sid[0]=1'(slot_number);
            for(integer action=0;action<4;action++) begin
                branch_redirect_valid_i=1;
                branch_redirect_pc_i='hd000;
                branch_redirect_ras_pop_i=1'(action>>1);
                branch_redirect_ras_push_i=1'(action);
                branch_redirect_link_i='hd004;
                #1;
                if(!dut.u_predictor.ras_restore_valid_i ||
                   dut.u_predictor.ras_restore_top_i!='ha004 ||
                   dut.u_predictor.ras_restore_ptr_i!=1 ||
                   dut.u_predictor.ras_restore_count_i!=1 ||
                   dut.u_predictor.ras_restore_pop_i!==1'(action>>1) ||
                   dut.u_predictor.ras_restore_push_i!==1'(action) ||
                   dut.u_predictor.ras_restore_link_i!='hd004)
                    $fatal(1,"branch group-entry restore slot=%0d action=%0d",slot_number,action);
                tick();branch_redirect_valid_i=0;
            end
        end
        restore_test_enable=0;
        branch_redirect_ras_pop_i=0;branch_redirect_ras_push_i=0;
        begin
            reg [31:0] held_pc;
            #1;held_pc=ic_req_addr_o;
            frontend_flush_i=1;tick();frontend_flush_i=0;#1;
            if(ic_req_addr_o!=held_pc) $fatal(1,"flush without a target must retain PC");
        end
        if(ISSUE_WIDTH==2) begin
            @(negedge clk_i);
            mem_predict_train_valid_i=1;
            mem_predict_train_type_i=0;
            mem_predict_train_taken_i=1;
            mem_predict_train_tag_i=3;
            #1;
            if(dut.mem_predict_train_valid_r)
                $fatal(1,"MEM event bypassed the frontend register");
            tick();mem_predict_train_valid_i=0;
            tick();
            if(ex_snapshot_checks==0 || mem_snapshot_checks==0)
                $fatal(1,"missing EX/MEM snapshot training coverage");
            $display("snapshot training EX=%0d MEM=%0d",ex_snapshot_checks,mem_snapshot_checks);
        end
        if(ISSUE_WIDTH==1) begin
            // CV08/v0.7: aligned low/even and high/odd words have independent
            // BTB directions. Both taken selects low; low not-taken selects high.
            for(integer low_taken=0;low_taken<2;low_taken++) begin
                fetch_stop_i=1;ic_resp_valid_i=0;ib_remove_count_i=0;
                rst_n_i=0;tick();rst_n_i=1;
                train('hc000,low_taken!=0 ? 2 : 0,'hd000,4095,0);
                train('hc004,2,'he000,4095,0);
                repeat(3) tick();
                redirect_valid_i=1;redirect_pc_i='hc000;fetch_stop_i=0;
                #1;
                if(!ic_req_valid_o || ic_req_addr_o!='hc000)
                    $fatal(1,"W1 aligned two-word request");
                tick();redirect_valid_i=0;fetch_stop_i=1;
                ic_resp_bank0_way0_instr_i=low_taken!=0 ? 32'h00008067 : 32'h00000063;
                ic_resp_bank1_way0_instr_i=32'h00008067;
                ic_resp_bank0_way_hit_i=1;ic_resp_bank1_way_hit_i=1;
                ic_resp_valid_i=1;#1;
                if(dut.context_count_w!=(low_taken!=0 ? 1 : 2) ||
                   dut.final_next_pc_w!=(low_taken!=0 ? 'hd000 : 'he000))
                    $fatal(1,"W1 oldest taken selection low=%0d",low_taken);
                tick();ic_resp_valid_i=0;
                if(!ib_head0_valid_o || ib_head0_pc_o!='hc000 ||
                   ib_head0_predict_taken_o!==1'(low_taken))
                    $fatal(1,"W1 low word prediction");
                if(low_taken==0) begin
                    ib_remove_count_i=1;tick();ib_remove_count_i=0;
                    if(!ib_head0_valid_o || ib_head0_pc_o!='hc004 ||
                       !ib_head0_predict_taken_o || ib_head0_predict_target_o!='he000)
                        $fatal(1,"W1 high word independent BTB prediction");
                end
            end
            if(ex_snapshot_checks==0) $fatal(1,"missing W1 EX snapshot training");
        end
        // A speculative cold lookup neither pops the request context nor
        // allocates a snapshot; its refill uses the same retained SID.
        initialize();fetch_stop_i=0;ic_req_ready_i=1;
        redirect_valid_i=1;redirect_pc_i='h9000;#1;
        if(!ic_req_valid_o || ic_req_addr_o!='h9000)
            $fatal(1,"missing miss-test request");
        tick();redirect_valid_i=0;fetch_stop_i=1;
        ic_resp_bank0_way0_instr_i=32'h00100513;
        ic_resp_bank1_way0_instr_i=32'h00200593;
        ic_resp_bank0_way_hit_i=0;ic_resp_bank1_way_hit_i=0;
        lookup_miss_inject=1;tick();lookup_miss_inject=0;
        if(ib_head0_valid_o || ib_head1_valid_o || f2_redirect_valid_o)
            $fatal(1,"provisional miss issued or corrected F2");
        tick();
        if(ib_credit_o!=CAPACITY-2 || ib_head0_valid_o)
            $fatal(1,"provisional miss changed the request reservation");
        ic_resp_bank0_way_hit_i=1;ic_resp_bank1_way_hit_i=1;
        ic_resp_valid_i=1;tick();ic_resp_valid_i=0;
        if(!ib_head0_valid_o || ib_head0_pc_o!='h9000 || ib_head0_sid_o!=0)
            $fatal(1,"miss refill lost context or allocated an extra snapshot");
        ib_remove_count_i=1;tick();ib_remove_count_i=0;
        if(!ib_head0_valid_o || ib_head0_pc_o!='h9004 || ib_head0_sid_o!=1)
            $fatal(1,"miss refill suffix or snapshot slot changed");
        ib_remove_count_i=1;tick();ib_remove_count_i=0;
        if(ib_head0_valid_o || ib_credit_o!=CAPACITY)
            $fatal(1,"frontend miss/refill leaked IB credit");
        $display("PASS provisional frontend miss/refill retained snapshot");
        $display("PASS CV08 frontend ISSUE_WIDTH=%0d: credits, errors, cross-line delays, owner/WB, redirect and F2 RAS prefix",ISSUE_WIDTH);
        $finish;
    end
    reg restore_test_enable=0;
    reg [SID-1:0] restore_test_sid=0;
    integer ex_snapshot_checks=0;
    integer mem_snapshot_checks=0;
    // CV07: the frontend boundary captures the selected snapshot, then feeds TAGE.
    generate begin : g_train_boundary_check
        reg [92:0] ex_snapshot;
        reg ex_valid;
        always @(posedge clk_i) begin
            ex_valid = rst_n_i && ex_predict_train_valid_i;
            ex_snapshot = {dut.snapshot_ex_token_w, dut.snapshot_ex_provider_w,
                dut.snapshot_ex_alternate_w, dut.snapshot_ex_index0_w, dut.snapshot_ex_index1_w,
                dut.snapshot_ex_index2_w, dut.snapshot_ex_index3_w, dut.snapshot_ex_tag0_w,
                dut.snapshot_ex_tag1_w, dut.snapshot_ex_tag2_w, dut.snapshot_ex_tag3_w,
                dut.snapshot_ex_base_index_w};
            if(ex_valid) ex_snapshot_checks++;
            #0.5;
            if (rst_n_i && dut.g_tage.u_tage.ex_predict_train_valid_i !==
                (ex_valid && dut.ex_predict_train_type_r == 0))
                $fatal(1,"ex training register latency");
            if (ex_valid && ({dut.ex_predict_train_token_r, dut.ex_predict_train_provider_r,
                dut.ex_predict_train_alternate_r, dut.ex_predict_train_index0_r,
                dut.ex_predict_train_index1_r, dut.ex_predict_train_index2_r,
                dut.ex_predict_train_index3_r, dut.ex_predict_train_tag0_r,
                dut.ex_predict_train_tag1_r, dut.ex_predict_train_tag2_r,
                dut.ex_predict_train_tag3_r,
                dut.ex_predict_train_base_index_r} !== ex_snapshot ||
                {dut.g_tage.u_tage.ex_predict_train_token_i,
                dut.g_tage.u_tage.ex_predict_train_provider_i,
                dut.g_tage.u_tage.ex_predict_train_alternate_i,
                dut.g_tage.u_tage.ex_predict_train_index0_i,
                dut.g_tage.u_tage.ex_predict_train_index1_i,
                dut.g_tage.u_tage.ex_predict_train_index2_i,
                dut.g_tage.u_tage.ex_predict_train_index3_i,
                dut.g_tage.u_tage.ex_predict_train_tag0_i,
                dut.g_tage.u_tage.ex_predict_train_tag1_i,
                dut.g_tage.u_tage.ex_predict_train_tag2_i,
                dut.g_tage.u_tage.ex_predict_train_tag3_i,
                dut.g_tage.u_tage.ex_predict_train_base_index_i} !== ex_snapshot))
                $fatal(1,"ex snapshot training fields");
        end
        reg [92:0] mem_snapshot;
        reg mem_valid;
        always @(posedge clk_i) begin
            mem_valid = rst_n_i && mem_predict_train_valid_i;
            mem_snapshot = {dut.snapshot_mem_token_w, dut.snapshot_mem_provider_w,
                dut.snapshot_mem_alternate_w, dut.snapshot_mem_index0_w,
                dut.snapshot_mem_index1_w, dut.snapshot_mem_index2_w, dut.snapshot_mem_index3_w,
                dut.snapshot_mem_tag0_w, dut.snapshot_mem_tag1_w, dut.snapshot_mem_tag2_w,
                dut.snapshot_mem_tag3_w, dut.snapshot_mem_base_index_w};
            if(mem_valid) mem_snapshot_checks++;
            #0.5;
            if (rst_n_i && dut.g_tage.u_tage.mem_predict_train_valid_i !==
                (mem_valid && dut.mem_predict_train_type_r == 0))
                $fatal(1,"mem training register latency");
            if (mem_valid && ({dut.mem_predict_train_token_r, dut.mem_predict_train_provider_r,
                dut.mem_predict_train_alternate_r, dut.mem_predict_train_index0_r,
                dut.mem_predict_train_index1_r, dut.mem_predict_train_index2_r,
                dut.mem_predict_train_index3_r, dut.mem_predict_train_tag0_r,
                dut.mem_predict_train_tag1_r, dut.mem_predict_train_tag2_r,
                dut.mem_predict_train_tag3_r,
                dut.mem_predict_train_base_index_r} !== mem_snapshot ||
                {dut.g_tage.u_tage.mem_predict_train_token_i,
                dut.g_tage.u_tage.mem_predict_train_provider_i,
                dut.g_tage.u_tage.mem_predict_train_alternate_i,
                dut.g_tage.u_tage.mem_predict_train_index0_i,
                dut.g_tage.u_tage.mem_predict_train_index1_i,
                dut.g_tage.u_tage.mem_predict_train_index2_i,
                dut.g_tage.u_tage.mem_predict_train_index3_i,
                dut.g_tage.u_tage.mem_predict_train_tag0_i,
                dut.g_tage.u_tage.mem_predict_train_tag1_i,
                dut.g_tage.u_tage.mem_predict_train_tag2_i,
                dut.g_tage.u_tage.mem_predict_train_tag3_i,
                dut.g_tage.u_tage.mem_predict_train_base_index_i} !== mem_snapshot))
                $fatal(1,"mem snapshot training fields");
        end
    end endgenerate
endmodule
