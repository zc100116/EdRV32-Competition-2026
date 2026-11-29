// File: tb.sv; Spec: CPU5.1/CV08; Description: independent empty-IB transfer scoreboard.
// Clock: clk_sys; expectations use only stimulus and public handshakes.
module tb;
    parameter ISSUE_WIDTH = 2;
    parameter [31:0] FPU_FORMAT = "NONE";
    localparam SID = 6;
    localparam [3:0] CAPACITY = 12;
    reg clk_i;
    reg rst_n_i;
    reg fetch_push_valid_i;
    reg fetch_push_miss_i;
    wire fetch_push_ready_o;
    reg [2-1:0] fetch_push_count_i;
    reg [32-1:0] fetch_push0_pc_i;
    reg [32-1:0] fetch_push0_instr_i;
    reg fetch_push0_error_i;
    reg [5-1:0] fetch_push0_candidates_i;
    reg fetch_push0_predict_taken_i;
    reg [32-1:0] fetch_push0_predict_target_i;
    reg [SID-1:0] fetch_push0_sid_i;
    reg [32-1:0] fetch_push1_pc_i;
    reg [32-1:0] fetch_push1_instr_i;
    reg fetch_push1_error_i;
    reg [5-1:0] fetch_push1_candidates_i;
    reg fetch_push1_predict_taken_i;
    reg [32-1:0] fetch_push1_predict_target_i;
    reg [SID-1:0] fetch_push1_sid_i;
    reg [2-1:0] ib_remove_count_i;
    wire [4-1:0] ib_credit_o;
    reg frontend_flush_i;
    reg reserve_valid_i;
    reg [2-1:0] reserve_cancel_count_i;
    reg wb0_valid_i;
    reg [5-1:0] wb0_rd_i;
    reg wb1_valid_i;
    reg [5-1:0] wb1_rd_i;
    reg wb0_valid_copy_i;
    reg [4:0] wb0_rd_copy_i;
    reg wb1_valid_copy_i;
    reg [4:0] wb1_rd_copy_i;
    wire ib_head0_valid_o;
    wire ib_head1_valid_o;
    wire [32-1:0] ib_head0_pc_o;
    wire [32-1:0] ib_head0_instr_o;
    wire [21:0] ib_head0_control_o;
    wire ib_head0_error_o;
    wire [5-1:0] ib_head0_candidates_o;
    wire ib_head0_predict_taken_o;
    wire [32-1:0] ib_head0_predict_target_o;
    wire [SID-1:0] ib_head0_sid_o;
    wire [32-1:0] ib_head1_pc_o;
    wire [32-1:0] ib_head1_instr_o;
    wire [21:0] ib_head1_control_o;
    wire ib_head1_error_o;
    wire [5-1:0] ib_head1_candidates_o;
    wire ib_head1_predict_taken_o;
    wire [32-1:0] ib_head1_predict_target_o;
    wire [SID-1:0] ib_head1_sid_o;
    wire [4-1:0] ib_count_o;
    wire [1-1:0] unused_ib_head0_group_last_o;
    wire [1-1:0] unused_ib_head1_group_last_o;
    edrv32_cpu2_ib #(.ISSUE_WIDTH(ISSUE_WIDTH)) dut (
        .fetch_push0_group_last_i(1'b0),
        .fetch_push1_group_last_i(1'b1),
        .ib_head0_group_last_o(unused_ib_head0_group_last_o),
        .ib_head1_group_last_o(unused_ib_head1_group_last_o),
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .fetch_push_valid_i(fetch_push_valid_i),
        .fetch_push_miss_i(fetch_push_miss_i),
        .fetch_push_ready_o(fetch_push_ready_o),
        .fetch_push_count_i(fetch_push_count_i),
        .fetch_push0_pc_i(fetch_push0_pc_i),
        .fetch_push0_instr_i(fetch_push0_instr_i),
        .fetch_push0_control_i(input_control[0]),
        .fetch_push0_error_i(fetch_push0_error_i),
        .fetch_push0_candidates_i(fetch_push0_candidates_i),
        .fetch_push0_predict_taken_i(fetch_push0_predict_taken_i),
        .fetch_push0_predict_target_i(fetch_push0_predict_target_i),
        .fetch_push0_sid_i(fetch_push0_sid_i),
        .fetch_push1_pc_i(fetch_push1_pc_i),
        .fetch_push1_instr_i(fetch_push1_instr_i),
        .fetch_push1_control_i(input_control[1]),
        .fetch_push1_error_i(fetch_push1_error_i),
        .fetch_push1_candidates_i(fetch_push1_candidates_i),
        .fetch_push1_predict_taken_i(fetch_push1_predict_taken_i),
        .fetch_push1_predict_target_i(fetch_push1_predict_target_i),
        .fetch_push1_sid_i(fetch_push1_sid_i),
        .ib_remove_count_i(ib_remove_count_i),
        .ib_credit_o(ib_credit_o),
        .frontend_flush_i(frontend_flush_i),
        .reserve_valid_i(reserve_valid_i),
        .reserve_cancel_count_i(reserve_cancel_count_i),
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
        .ib_head0_control_o(ib_head0_control_o),
        .ib_head0_error_o(ib_head0_error_o),
        .ib_head0_candidates_o(ib_head0_candidates_o),
        .ib_head0_predict_taken_o(ib_head0_predict_taken_o),
        .ib_head0_predict_target_o(ib_head0_predict_target_o),
        .ib_head0_sid_o(ib_head0_sid_o),
        .ib_head1_pc_o(ib_head1_pc_o),
        .ib_head1_instr_o(ib_head1_instr_o),
        .ib_head1_control_o(ib_head1_control_o),
        .ib_head1_error_o(ib_head1_error_o),
        .ib_head1_candidates_o(ib_head1_candidates_o),
        .ib_head1_predict_taken_o(ib_head1_predict_taken_o),
        .ib_head1_predict_target_o(ib_head1_predict_target_o),
        .ib_head1_sid_o(ib_head1_sid_o),
        .ib_count_o(ib_count_o)
    );
    always #5 clk_i <= ~clk_i;
    task tick; begin @(posedge clk_i); #1; @(negedge clk_i); end endtask
    task reserve; begin reserve_valid_i=1;tick();reserve_valid_i=0;end endtask
    task payload;
        begin
            fetch_push0_pc_i=32'h80000060;fetch_push1_pc_i=32'h80000064;
            fetch_push0_instr_i=32'h00100513;fetch_push1_instr_i=32'h00200593;
            fetch_push0_predict_target_i=32'h80000100;
            fetch_push1_predict_target_i=32'h80000200;
            fetch_push0_predict_taken_i=1;fetch_push1_predict_taken_i=0;
            fetch_push0_sid_i=SID'(32'h12345678);
            fetch_push1_sid_i=SID'(32'h12345679);
            fetch_push_count_i=2;fetch_push_valid_i=1;
        end
    endtask
    wire [21:0] input_control [0:1];
    wire [2:0] c0_class,c0_used,c0_imm;
    wire [1:0] c0_domain,c0_dest,c0_fp;
    wire c0_load,c0_store,c0_double,c0_late,c0_exception;
    wire [3:0] c0_cause;
    wire [2:0] c0_exception_kind = !c0_exception ? 3'd0 :
        c0_cause == 2 ? 3'd1 : c0_cause == 3 ? 3'd2 :
        c0_cause == 11 ? 3'd3 : c0_cause == 0 ? 3'd4 : 3'd5;
    assign input_control[0] = {c0_fp,c0_imm,c0_exception_kind,c0_late,
        c0_double,c0_store,c0_load,c0_dest,c0_domain,c0_used,c0_class};
    edrv32_cpu2_decode #(.FPU_FORMAT(FPU_FORMAT)) u_input0_decode (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .instr_i(fetch_push0_instr_i),
        .pc_i(fetch_push0_pc_i[1:0]), .error_i(fetch_push0_error_i), .csr_fs_i(2'd3), .csr_frm_i(3'd0),
        .class_o(c0_class), .fp_control_o(c0_fp), .imm_type_o(c0_imm),
        .rs1_o(), .rs2_o(), .rs3_o(), .rd_o(), .imm_o(), .rm_o(),
        .rs1_used_o(c0_used[0]), .rs2_used_o(c0_used[1]), .rs3_used_o(c0_used[2]),
        .rs1_domain_o(c0_domain[0]), .rs2_domain_o(c0_domain[1]), .rs3_domain_o(),
        .dest_o(c0_dest), .load_o(c0_load), .store_o(c0_store),
        .double_beat_o(c0_double), .late_supported_o(c0_late),
        .exception_o(c0_exception), .cause_o(c0_cause)
    );
    wire [2:0] c1_class,c1_used,c1_imm;
    wire [1:0] c1_domain,c1_dest,c1_fp;
    wire c1_load,c1_store,c1_double,c1_late,c1_exception;
    wire [3:0] c1_cause;
    wire [2:0] c1_exception_kind = !c1_exception ? 3'd0 :
        c1_cause == 2 ? 3'd1 : c1_cause == 3 ? 3'd2 :
        c1_cause == 11 ? 3'd3 : c1_cause == 0 ? 3'd4 : 3'd5;
    assign input_control[1] = {c1_fp,c1_imm,c1_exception_kind,c1_late,
        c1_double,c1_store,c1_load,c1_dest,c1_domain,c1_used,c1_class};
    edrv32_cpu2_decode #(.FPU_FORMAT(FPU_FORMAT)) u_input1_decode (
        .clk_i(clk_i), .rst_n_i(rst_n_i), .instr_i(fetch_push1_instr_i),
        .pc_i(fetch_push1_pc_i[1:0]), .error_i(fetch_push1_error_i), .csr_fs_i(2'd3), .csr_frm_i(3'd0),
        .class_o(c1_class), .fp_control_o(c1_fp), .imm_type_o(c1_imm),
        .rs1_o(), .rs2_o(), .rs3_o(), .rd_o(), .imm_o(), .rm_o(),
        .rs1_used_o(c1_used[0]), .rs2_used_o(c1_used[1]), .rs3_used_o(c1_used[2]),
        .rs1_domain_o(c1_domain[0]), .rs2_domain_o(c1_domain[1]), .rs3_domain_o(),
        .dest_o(c1_dest), .load_o(c1_load), .store_o(c1_store),
        .double_beat_o(c1_double), .late_supported_o(c1_late),
        .exception_o(c1_exception), .cause_o(c1_cause)
    );
    typedef struct packed {
        logic [31:0] pc, instr;
        logic [21:0] control;
        logic error;
        logic [4:0] candidates;
        logic taken;
        logic [31:0] target;
        logic [SID-1:0] sid;
        logic last;
    } entry_t;
    entry_t queue_words[$];
    entry_t value;
    int expected_credit;
    int next_sequence;
    int removes, pushes;
    int old_count;
    function automatic entry_t incoming(input int slot);
        entry_t item;
        if (slot == 0)
            item = {fetch_push0_pc_i,fetch_push0_instr_i,input_control[0],fetch_push0_error_i,
                ISSUE_WIDTH == 2 ? fetch_push0_candidates_i : 5'd0,
                fetch_push0_predict_taken_i,fetch_push0_predict_target_i,fetch_push0_sid_i,1'b0};
        else
            item = {fetch_push1_pc_i,fetch_push1_instr_i,input_control[1],fetch_push1_error_i,
                ISSUE_WIDTH == 2 ? fetch_push1_candidates_i : 5'd0,
                fetch_push1_predict_taken_i,fetch_push1_predict_target_i,fetch_push1_sid_i,1'b1};
        return item;
    endfunction
    function automatic logic [4:0] repair(input logic [9:0] sources,input logic [4:0] candidates);
        logic [1:0] owner1, owner2;
        owner1 = sources[4:0] == 0 ? 2'b00 :
            wb1_valid_i && wb1_rd_i == sources[4:0] ? 2'b11 :
            wb0_valid_i && wb0_rd_i == sources[4:0] ? 2'b00 :
            {candidates[2],candidates[0]};
        owner2 = sources[9:5] == 0 ? 2'b00 :
            wb1_valid_i && wb1_rd_i == sources[9:5] ? 2'b11 :
            wb0_valid_i && wb0_rd_i == sources[9:5] ? 2'b00 :
            {candidates[3],candidates[1]};
        return ISSUE_WIDTH == 2 ? {candidates[4],owner2[1],owner1[1],owner2[0],owner1[0]} : 5'd0;
    endfunction
    task automatic check_head(input int slot,input entry_t item);
        entry_t got;
        if (slot == 0)
            got = {ib_head0_pc_o,ib_head0_instr_o,ib_head0_control_o,ib_head0_error_o,ib_head0_candidates_o,
                ib_head0_predict_taken_o,ib_head0_predict_target_o,ib_head0_sid_o,
                unused_ib_head0_group_last_o};
        else
            got = {ib_head1_pc_o,ib_head1_instr_o,ib_head1_control_o,ib_head1_error_o,ib_head1_candidates_o,
                ib_head1_predict_taken_o,ib_head1_predict_target_o,ib_head1_sid_o,
                unused_ib_head1_group_last_o};
        if (got !== item) $fatal(1,"FAIL ring head%0d expected=%h got=%h count=%0d at %0t",slot,item,got,queue_words.size(),$time);
    endtask
    task automatic random_ring;
        begin
            frontend_flush_i=1;tick();frontend_flush_i=0;
            expected_credit=int'(CAPACITY);next_sequence=0;
            for (int cycle=0;cycle<2500;cycle++) begin
                old_count=queue_words.size();
                wb0_valid_i=($urandom_range(0,3)!=0);wb1_valid_i=($urandom_range(0,3)!=0);
                wb0_rd_i=5'($urandom_range(0,31));wb1_rd_i=5'($urandom_range(0,31));
                wb0_valid_copy_i=wb0_valid_i;wb1_valid_copy_i=wb1_valid_i;
                wb0_rd_copy_i=wb0_rd_i;wb1_rd_copy_i=wb1_rd_i;
                pushes=expected_credit>=2 && $urandom_range(0,2)!=0 ? int'($urandom_range(1,2)) : 0;
                fetch_push_valid_i=pushes!=0;fetch_push_count_i=2'(pushes);
                reserve_valid_i=pushes!=0;
                fetch_push0_pc_i=32'h80000000+32'(next_sequence*4);
                fetch_push1_pc_i=fetch_push0_pc_i+4;
                fetch_push0_instr_i=$urandom;fetch_push1_instr_i=$urandom;
                fetch_push0_error_i=1'($urandom);fetch_push1_error_i=1'($urandom);
                fetch_push0_candidates_i=5'($urandom);fetch_push1_candidates_i=5'($urandom);
                fetch_push0_predict_taken_i=1'($urandom);fetch_push1_predict_taken_i=1'($urandom);
                fetch_push0_predict_target_i=$urandom;fetch_push1_predict_target_i=$urandom;
                fetch_push0_sid_i=SID'(cycle*2);fetch_push1_sid_i=SID'(cycle*2+1);
                next_sequence+=pushes;
                removes=old_count;
                if(removes>ISSUE_WIDTH) removes=ISSUE_WIDTH;
                removes=int'($urandom_range(0,32'(removes)));
                ib_remove_count_i=2'(removes);
                frontend_flush_i=cycle%71==70;
                #1;
                if(!fetch_push_ready_o) $fatal(1,"FAIL reserved push blocked");
                if(int'(ib_count_o)!=old_count || int'(ib_credit_o)!=expected_credit)
                    $fatal(1,"FAIL ring count/credit");
                if (ib_head0_valid_o !== (old_count!=0)) $fatal(1,"FAIL ring valid0");
                if (ib_head1_valid_o !== (ISSUE_WIDTH==2 && old_count>=2))
                    $fatal(1,"FAIL ring valid1");
                if(ib_head0_valid_o) check_head(0,queue_words[0]);
                if(ib_head1_valid_o) check_head(1,queue_words[1]);
                for(int row=0;row<old_count;row++) begin
                    value=queue_words[row];value.candidates=repair(value.instr[24:15],value.candidates);queue_words[row]=value;
                end
                for(int slot=0;slot<pushes;slot++) queue_words.push_back(incoming(slot));
                for(int slot=0;slot<removes;slot++) value=queue_words.pop_front();
                expected_credit+=removes-pushes;
                if(frontend_flush_i) begin queue_words.delete();expected_credit=int'(CAPACITY)-(reserve_valid_i?2:0);end
                tick();
                // A recovery-edge reservation remains in flight until explicitly canceled.
                if(frontend_flush_i && reserve_valid_i) begin
                    reserve_valid_i=0;fetch_push_valid_i=0;ib_remove_count_i=0;
                    reserve_cancel_count_i=1;frontend_flush_i=0;tick();reserve_cancel_count_i=0;
                    expected_credit+=2;
                end
            end
            frontend_flush_i=0;fetch_push_valid_i=0;reserve_valid_i=0;ib_remove_count_i=0;
        end
    endtask
    initial begin
        clk_i='0;
        rst_n_i='0;
        fetch_push_valid_i='0;
        fetch_push_miss_i=0;
        fetch_push_count_i='0;
        fetch_push0_pc_i='0;
        fetch_push0_instr_i='0;
        fetch_push0_error_i='0;
        fetch_push0_candidates_i='0;
        fetch_push0_predict_taken_i='0;
        fetch_push0_predict_target_i='0;
        fetch_push0_sid_i='0;
        fetch_push1_pc_i='0;
        fetch_push1_instr_i='0;
        fetch_push1_error_i='0;
        fetch_push1_candidates_i='0;
        fetch_push1_predict_taken_i='0;
        fetch_push1_predict_target_i='0;
        fetch_push1_sid_i='0;
        ib_remove_count_i='0;
        frontend_flush_i='0;
        reserve_valid_i='0;
        reserve_cancel_count_i='0;
        wb0_valid_i='0;
        wb0_rd_i='0;
        wb1_valid_i='0;
        wb1_rd_i='0;
        wb0_valid_copy_i='0;
        wb0_rd_copy_i='0;
        wb1_valid_copy_i='0;
        wb1_rd_copy_i='0;
        tick();rst_n_i=1;tick();
        reserve();payload();#1;
        if(ib_head0_valid_o || ib_head1_valid_o)
            $fatal(1,"FAIL enqueue visible before capture edge");
        tick();fetch_push_valid_i=0;#1;
        if(!ib_head0_valid_o || ib_head0_pc_o!==32'h80000060 ||
           ib_head0_instr_o!==32'h00100513 || ib_head0_sid_o!==SID'(32'h12345678))
            $fatal(1,"FAIL incoming head0");
        if(ISSUE_WIDTH==2 && (!ib_head1_valid_o || ib_head1_pc_o!==32'h80000064))
            $fatal(1,"FAIL incoming head1");
        ib_remove_count_i=1;tick();ib_remove_count_i=0;#1;
        if(!ib_head0_valid_o || ib_count_o!=1 || ib_head0_pc_o!==32'h80000064 ||
           ib_head0_instr_o!==32'h00200593 || ib_head0_sid_o!==SID'(32'h12345679))
            $fatal(1,"FAIL unconsumed incoming suffix");
        ib_remove_count_i=1;tick();ib_remove_count_i=0;
        if(ib_head0_valid_o || ib_credit_o!=CAPACITY) $fatal(1,"FAIL suffix drain credit");
        reserve();payload();tick();fetch_push_valid_i=0;
        ib_remove_count_i=2'(ISSUE_WIDTH);tick();
        fetch_push_valid_i=0;ib_remove_count_i=0;#1;
        if(ib_count_o!=4'(2-ISSUE_WIDTH)) $fatal(1,"FAIL consumed group count");
        if(ISSUE_WIDTH==1) begin ib_remove_count_i=1;tick();ib_remove_count_i=0;end
        if(ib_credit_o!=CAPACITY) $fatal(1,"FAIL consumed group credit");
        reserve();payload();tick();fetch_push_valid_i=0;#1;
        if(ib_count_o!=2 || ib_head0_pc_o!==32'h80000060)
            $fatal(1,"FAIL stalled incoming capture");
        frontend_flush_i=1;tick();frontend_flush_i=0;
        if(ib_head0_valid_o || ib_credit_o!=CAPACITY) $fatal(1,"FAIL flush");
        reserve();payload();fetch_push_count_i=1;tick();fetch_push_valid_i=0;
        ib_remove_count_i=1;tick();
        fetch_push_valid_i=0;ib_remove_count_i=0;
        if(ib_count_o!=0 || ib_credit_o!=CAPACITY) $fatal(1,"FAIL one-word group credit");
        frontend_flush_i=1;reserve_valid_i=1;tick();
        frontend_flush_i=0;reserve_valid_i=0;
        if(ib_credit_o!=CAPACITY-2) $fatal(1,"FAIL recovery reservation credit");
        payload();fetch_push_count_i=1;tick();fetch_push_valid_i=0;
        ib_remove_count_i=1;tick();
        fetch_push_valid_i=0;ib_remove_count_i=0;
        if(ib_count_o!=0 || ib_credit_o!=CAPACITY)
            $fatal(1,"FAIL recovery consumed group credit");
        // Reject only the newest provisional group; older payloads and the
        // original F1 reservation survive until the successful refill response.
        for (int resident=0; resident<=10; resident++) begin
            for (int failed=1; failed<=2; failed++) begin
                int removed;
                int retained;
                frontend_flush_i=1;tick();frontend_flush_i=0;
                for (int old=0;old<resident;old++) begin
                    reserve();payload();fetch_push_count_i=1;
                    fetch_push0_pc_i=32'h80000100+32'(4*old);
                    tick();fetch_push_valid_i=0;
                end
                reserve();payload();fetch_push_count_i=2'(failed);
                fetch_push0_pc_i=32'hdead0000;fetch_push1_pc_i=32'hdead0004;
                removed=resident!=0 ? 1 : 0;
                retained=resident-removed;
                ib_remove_count_i=2'(removed);fetch_push_miss_i=1;
                tick();fetch_push_valid_i=0;fetch_push_miss_i=0;ib_remove_count_i=0;
                if(ib_head0_valid_o || ib_head1_valid_o)
                    $fatal(1,"provisional miss reached ID resident=%0d",resident);
                tick();
                if(ib_count_o!=4'(retained) || ib_credit_o!=4'(12-retained-2))
                    $fatal(1,"miss rollback count/credit resident=%0d failed=%0d",resident,failed);
                if(retained!=0 && (!ib_head0_valid_o ||
                    ib_head0_pc_o!=32'h80000100+32'(4*removed)))
                    $fatal(1,"rollback lost an older head");
                payload();fetch_push_count_i=2'(failed);
                fetch_push0_pc_i=32'h80000200;fetch_push1_pc_i=32'h80000204;
                tick();fetch_push_valid_i=0;
                if(ib_count_o!=4'(retained+failed) ||
                    ib_credit_o!=4'(12-retained-failed))
                    $fatal(1,"refill consumed a second reservation");
                for(int n=0;n<retained;n++) begin
                    if(!ib_head0_valid_o || ib_head0_pc_o!=32'h80000100+32'(4*(n+removed)))
                        $fatal(1,"miss rollback reordered an older word");
                    ib_remove_count_i=1;tick();ib_remove_count_i=0;
                end
                for(int n=0;n<failed;n++) begin
                    if(!ib_head0_valid_o || ib_head0_pc_o!=32'h80000200+32'(4*n))
                        $fatal(1,"refill retained provisional payload");
                    ib_remove_count_i=1;tick();ib_remove_count_i=0;
                end
                if(ib_count_o!=0 || ib_credit_o!=CAPACITY)
                    $fatal(1,"miss rollback leaked a reservation");
            end
        end
        $display("PASS provisional miss rollback 22 resident/group cases");
        random_ring();
        $display("PASS CV08 IB incoming capture width=%0d",ISSUE_WIDTH);$finish;
    end
endmodule
