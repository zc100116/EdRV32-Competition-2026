// File: edrv32_cpu2_ib.v
// Spec: cpu-v2-spec 3.3, 5.2, 5.5.
// Description: Two-bank LUTRAM instruction buffer with cached heads and owner candidates.
// Private interfaces carry frontend context and explicit credit reservation events.
// Clock domain: clk_sys.
module edrv32_cpu2_ib #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    clk_i,
    rst_n_i,
    fetch_push0_predict_token_i,
    fetch_push0_predict_index0_i,
    fetch_push0_predict_index1_i,
    fetch_push0_predict_index2_i,
    fetch_push0_predict_index3_i,
    fetch_push0_predict_base_index_i,
    fetch_push1_predict_token_i,
    fetch_push1_predict_index0_i,
    fetch_push1_predict_index1_i,
    fetch_push1_predict_index2_i,
    fetch_push1_predict_index3_i,
    fetch_push1_predict_base_index_i,
    ib_head0_predict_token_o,
    ib_head0_predict_index0_o,
    ib_head0_predict_index1_o,
    ib_head0_predict_index2_o,
    ib_head0_predict_index3_o,
    ib_head0_predict_base_index_o,
    ib_head1_predict_token_o,
    ib_head1_predict_index0_o,
    ib_head1_predict_index1_o,
    ib_head1_predict_index2_o,
    ib_head1_predict_index3_o,
    ib_head1_predict_base_index_o,
    fetch_push_valid_i,
    fetch_push_ready_o,
    fetch_push_count_i,
    fetch_push0_pc_i,
    fetch_push0_instr_i,
    fetch_push0_error_i,
    fetch_push0_candidates_i,
    fetch_push0_predict_taken_i,
    fetch_push0_predict_target_i,
    fetch_push0_sid_i,
    fetch_push0_group_last_i,
    fetch_push1_pc_i,
    fetch_push1_instr_i,
    fetch_push1_error_i,
    fetch_push1_candidates_i,
    fetch_push1_predict_taken_i,
    fetch_push1_predict_target_i,
    fetch_push1_sid_i,
    fetch_push1_group_last_i,
    ib_remove_count_i,
    ib_credit_o,
    frontend_flush_i,
    reserve_valid_i,
    reserve_cancel_count_i,
    wb0_valid_i,
    wb0_rd_i,
    wb1_valid_i,
    wb1_rd_i,
    wb0_valid_copy_i,
    wb0_rd_copy_i,
    wb1_valid_copy_i,
    wb1_rd_copy_i,
    ib_head0_valid_o,
    ib_head1_valid_o,
    ib_head0_pc_o,
    ib_head0_instr_o,
    ib_head0_control_o,
    ib_head0_error_o,
    ib_head0_candidates_o,
    ib_head0_predict_taken_o,
    ib_head0_predict_target_o,
    ib_head0_sid_o,
    ib_head0_group_last_o,
    ib_head1_pc_o,
    ib_head1_instr_o,
    ib_head1_control_o,
    ib_head1_error_o,
    ib_head1_candidates_o,
    ib_head1_predict_taken_o,
    ib_head1_predict_target_o,
    ib_head1_sid_o,
    ib_head1_group_last_o,
    ib_count_o
);
    localparam SID = (ISSUE_WIDTH == 2 || FPU_FORMAT == "FD") ? 6 : 5;
    localparam PHYSICAL = ISSUE_WIDTH == 2 ? 12 : 8;
    localparam PT = ISSUE_WIDTH == 2 ? 4 : 3;
    localparam ROW = PT-1;
    localparam CONTROL = 22;
    localparam PAYLOAD = 99+CONTROL+SID+(ISSUE_WIDTH == 2 ? 49 : 0);
    localparam CHUNKS = (PAYLOAD+31)/32;
    localparam [PT:0] WRAP = PHYSICAL;
    localparam [3:0] CAPACITY = ISSUE_WIDTH == 2 ? 4'd12 : 4'd8;
    input wire fetch_push0_predict_token_i;
    input wire [9-1:0] fetch_push0_predict_index0_i;
    input wire [9-1:0] fetch_push0_predict_index1_i;
    input wire [9-1:0] fetch_push0_predict_index2_i;
    input wire [9-1:0] fetch_push0_predict_index3_i;
    input wire [12-1:0] fetch_push0_predict_base_index_i;
    input wire fetch_push1_predict_token_i;
    input wire [9-1:0] fetch_push1_predict_index0_i;
    input wire [9-1:0] fetch_push1_predict_index1_i;
    input wire [9-1:0] fetch_push1_predict_index2_i;
    input wire [9-1:0] fetch_push1_predict_index3_i;
    input wire [12-1:0] fetch_push1_predict_base_index_i;
    output wire ib_head0_predict_token_o;
    output wire [9-1:0] ib_head0_predict_index0_o;
    output wire [9-1:0] ib_head0_predict_index1_o;
    output wire [9-1:0] ib_head0_predict_index2_o;
    output wire [9-1:0] ib_head0_predict_index3_o;
    output wire [12-1:0] ib_head0_predict_base_index_o;
    output wire ib_head1_predict_token_o;
    output wire [9-1:0] ib_head1_predict_index0_o;
    output wire [9-1:0] ib_head1_predict_index1_o;
    output wire [9-1:0] ib_head1_predict_index2_o;
    output wire [9-1:0] ib_head1_predict_index3_o;
    output wire [12-1:0] ib_head1_predict_base_index_o;
    input wire clk_i;
    input wire rst_n_i;
    input wire fetch_push_valid_i;
    output wire fetch_push_ready_o;
    input wire [2-1:0] fetch_push_count_i;
    input wire [32-1:0] fetch_push0_pc_i;
    input wire [32-1:0] fetch_push0_instr_i;
    input wire fetch_push0_error_i;
    input wire [5-1:0] fetch_push0_candidates_i;
    input wire fetch_push0_predict_taken_i;
    input wire [32-1:0] fetch_push0_predict_target_i;
    input wire [SID-1:0] fetch_push0_sid_i;
    input wire [1-1:0] fetch_push0_group_last_i;
    input wire [32-1:0] fetch_push1_pc_i;
    input wire [32-1:0] fetch_push1_instr_i;
    input wire fetch_push1_error_i;
    input wire [5-1:0] fetch_push1_candidates_i;
    input wire fetch_push1_predict_taken_i;
    input wire [32-1:0] fetch_push1_predict_target_i;
    input wire [SID-1:0] fetch_push1_sid_i;
    input wire [1-1:0] fetch_push1_group_last_i;
    input wire [2-1:0] ib_remove_count_i;
    output wire [4-1:0] ib_credit_o;
    input wire frontend_flush_i;
    input wire reserve_valid_i;
    input wire [2-1:0] reserve_cancel_count_i;
    input wire wb0_valid_i;
    input wire [5-1:0] wb0_rd_i;
    input wire wb1_valid_i;
    input wire [5-1:0] wb1_rd_i;
    input wire wb0_valid_copy_i;
    input wire [4:0] wb0_rd_copy_i;
    input wire wb1_valid_copy_i;
    input wire [4:0] wb1_rd_copy_i;
    output wire ib_head0_valid_o;
    output wire ib_head1_valid_o;
    output wire [32-1:0] ib_head0_pc_o;
    output wire [32-1:0] ib_head0_instr_o;
    output wire [21:0] ib_head0_control_o;
    output wire ib_head0_error_o;
    output wire [5-1:0] ib_head0_candidates_o;
    output wire ib_head0_predict_taken_o;
    output wire [32-1:0] ib_head0_predict_target_o;
    output wire [SID-1:0] ib_head0_sid_o;
    output wire [1-1:0] ib_head0_group_last_o;
    output wire [32-1:0] ib_head1_pc_o;
    output wire [32-1:0] ib_head1_instr_o;
    output wire [21:0] ib_head1_control_o;
    output wire ib_head1_error_o;
    output wire [5-1:0] ib_head1_candidates_o;
    output wire ib_head1_predict_taken_o;
    output wire [32-1:0] ib_head1_predict_target_o;
    output wire [SID-1:0] ib_head1_sid_o;
    output wire [1-1:0] ib_head1_group_last_o;
    output wire [$clog2((ISSUE_WIDTH == 2 ? 8 : 4)+5)-1:0] ib_count_o;

    reg [PT-1:0] head_r;
    reg [PT-1:0] tail_r;
    reg [3:0] count_r;
    reg [3:0] credit_r;
    wire [1:0] pushed_w = fetch_push_valid_i ? fetch_push_count_i : 2'd0;
    wire [3:0] count_next_w = count_r + {2'b0,pushed_w} - {2'b0,ib_remove_count_i};
    wire empty_w = count_r == 4'd0;
    wire [PT-1:0] tail_next_w;
    wire [PT-1:0] head_next_w;
    wire [PT-1:0] prefetch0_w;
    wire [PT-1:0] prefetch1_w;
    wire [PAYLOAD-1:0] incoming_w [0:1];
    wire [PAYLOAD-1:0] bank_data_w [0:1];
    wire [PAYLOAD-1:0] bank_write_w [0:1];
    wire [PAYLOAD-1:0] cached_w [0:1];
    wire [PAYLOAD-1:0] selected_w [0:1];
    wire [4:0] head_candidates_w [0:1];
    wire [4:0] bank_candidates_w [0:1];
    wire [4:0] corrected_w [0:PHYSICAL-1];
    wire [ROW-1:0] write_row_w [0:1];
    wire [ROW-1:0] read_row_w [0:1];
    wire [1:0] bank_enable_w;
    wire unused_w;

    // Pointer arithmetic is at most five bits; exactly one wrap subtraction.
    function [PT-1:0] advance;
        input [PT-1:0] pointer_i;
        input [1:0] amount_i;
        reg [PT:0] sum;
        begin
            sum = {1'b0,pointer_i} + {{(PT-1){1'b0}},amount_i};
            if (sum >= WRAP)
                sum = sum - WRAP;
            advance = sum[PT-1:0];
        end
    endfunction
    assign tail_next_w = advance(tail_r,pushed_w);
    assign head_next_w = advance(head_r,ib_remove_count_i);
    // RAM addresses start at the registered head, independently of ID removal.
    assign prefetch0_w = advance(head_r,ISSUE_WIDTH == 2 ? 2'd2 : 2'd1);
    assign prefetch1_w = advance(head_r,ISSUE_WIDTH == 2 ? 2'd3 : 2'd2);
    assign fetch_push_ready_o = 1'b1;
    assign ib_credit_o = credit_r;
    assign ib_count_o = count_r;
    assign ib_head0_valid_o = !empty_w || fetch_push_valid_i;
    assign ib_head1_valid_o = ISSUE_WIDTH == 2 &&
        (empty_w ? fetch_push_valid_i && fetch_push_count_i == 2'd2 : count_r >= 4'd2);
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            head_r <= {PT{1'b0}};
            tail_r <= {PT{1'b0}};
            count_r <= 4'd0;
            credit_r <= CAPACITY;
        end else if (frontend_flush_i) begin
            head_r <= {PT{1'b0}};
            tail_r <= {PT{1'b0}};
            count_r <= 4'd0;
            credit_r <= CAPACITY - {2'b0,reserve_valid_i,1'b0};
        end else begin
            head_r <= head_next_w;
            tail_r <= tail_next_w;
            count_r <= count_next_w;
            credit_r <= credit_r + {2'b0,ib_remove_count_i} -
                {2'b0,reserve_valid_i,1'b0} + {1'b0,reserve_cancel_count_i,1'b0} +
                (fetch_push_valid_i ? 4'd2-{2'b0,fetch_push_count_i} : 4'd0);
        end
    end
    generate
        if (ISSUE_WIDTH == 2) begin : g_pack0_wide
            assign incoming_w[0] = {incoming_control_w[0], fetch_push0_pc_i,
                fetch_push0_instr_i, fetch_push0_error_i,
                fetch_push0_predict_taken_i, fetch_push0_predict_target_i,
                fetch_push0_predict_token_i, fetch_push0_predict_index0_i,
                fetch_push0_predict_index1_i, fetch_push0_predict_index2_i,
                fetch_push0_predict_index3_i, fetch_push0_predict_base_index_i, fetch_push0_sid_i,
                fetch_push0_group_last_i};
        end else begin : g_pack0_single
            assign incoming_w[0] = {incoming_control_w[0], fetch_push0_pc_i,
                fetch_push0_instr_i, fetch_push0_error_i,
                fetch_push0_predict_taken_i, fetch_push0_predict_target_i, fetch_push0_sid_i,
                fetch_push0_group_last_i};
        end
    endgenerate
    generate
        if (ISSUE_WIDTH == 2) begin : g_pack1_wide
            assign incoming_w[1] = {incoming_control_w[1], fetch_push1_pc_i,
                fetch_push1_instr_i, fetch_push1_error_i,
                fetch_push1_predict_taken_i, fetch_push1_predict_target_i,
                fetch_push1_predict_token_i, fetch_push1_predict_index0_i,
                fetch_push1_predict_index1_i, fetch_push1_predict_index2_i,
                fetch_push1_predict_index3_i, fetch_push1_predict_base_index_i, fetch_push1_sid_i,
                fetch_push1_group_last_i};
        end else begin : g_pack1_single
            assign incoming_w[1] = {incoming_control_w[1], fetch_push1_pc_i,
                fetch_push1_instr_i, fetch_push1_error_i,
                fetch_push1_predict_taken_i, fetch_push1_predict_target_i, fetch_push1_sid_i,
                fetch_push1_group_last_i};
        end
    endgenerate
    wire [21:0] incoming_control_w [0:1];
    generate
    begin : g_predecode0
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
            .instr_i(fetch_push0_instr_i),
            .pc_i(fetch_push0_pc_i[1:0]),
            .error_i(fetch_push0_error_i),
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
        assign incoming_control_w[0] = {fp_control_w,imm_type_w,exception_kind_w,
            late_w,double_w,store_w,load_w,dest_w,domain_w,used_w,class_w};
    end
    begin : g_predecode1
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
            .instr_i(fetch_push1_instr_i),
            .pc_i(fetch_push1_pc_i[1:0]),
            .error_i(fetch_push1_error_i),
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
        assign incoming_control_w[1] = {fp_control_w,imm_type_w,exception_kind_w,
            late_w,double_w,store_w,load_w,dest_w,domain_w,used_w,class_w};
    end
    endgenerate
    genvar bank;
    genvar chunk;
    genvar row;
    generate
        for (bank = 0; bank < 2; bank = bank+1) begin : g_bank
            wire [PT-1:0] bank_tail_w;
            wire unused_bank_w;
            wire [CHUNKS*32-1:0] write_padded_w;
            wire [CHUNKS*32-1:0] read_padded_w;
            assign unused_bank_w = ^{bank_tail_w[0],read_padded_w[CHUNKS*32-1:PAYLOAD]};
            assign bank_tail_w = advance(tail_r,{1'b0,tail_r[0] != (bank == 1)});
            assign write_row_w[bank] = bank_tail_w[PT-1:1];
            assign read_row_w[bank] = prefetch0_w[0] == (bank == 1) ?
                prefetch0_w[PT-1:1] : prefetch1_w[PT-1:1];
            assign bank_enable_w[bank] = fetch_push_valid_i &&
                (fetch_push_count_i == 2'd2 || tail_r[0] == (bank == 1));
            // Both words belong to the same snapshot group; only slot/last differ.
            assign bank_write_w[bank][PAYLOAD-1:SID+1] = tail_r[0] == (bank == 1) ?
                incoming_w[0][PAYLOAD-1:SID+1] : incoming_w[1][PAYLOAD-1:SID+1];
            assign bank_write_w[bank][SID:2] = fetch_push0_sid_i[SID-1:1];
            assign bank_write_w[bank][1:0] = tail_r[0] == (bank == 1) ?
                incoming_w[0][1:0] : incoming_w[1][1:0];
            assign bank_candidates_w[bank] = tail_r[0] == (bank == 1) ?
                fetch_push0_candidates_i : fetch_push1_candidates_i;
            assign write_padded_w = {{(CHUNKS*32-PAYLOAD){1'b0}},bank_write_w[bank]};
            assign bank_data_w[bank] = read_padded_w[PAYLOAD-1:0];
            for (chunk = 0; chunk < CHUNKS; chunk = chunk+1) begin : g_word
                edrv32_ram_cpu2_rf u_payload (
                    .clk_i(clk_i),
                    .wr_en_i(bank_enable_w[bank]),
                    .wr_addr_i({{(5-ROW){1'b0}},write_row_w[bank]}),
                    .wr_data_i(write_padded_w[32*chunk +: 32]),
                    .rd_addr_i({{(5-ROW){1'b0}},read_row_w[bank]}),
                    .rd_data_o(read_padded_w[32*chunk +: 32])
                );
            end
            if (ISSUE_WIDTH == 2) begin : g_owners
                wire [9:0] sources_w = bank_write_w[bank][PAYLOAD-CONTROL-40 -: 10];
                for (row = 0; row < PHYSICAL/2; row = row+1) begin : g_row
                    localparam POSITION = 2*row+bank;
                    localparam [ROW-1:0] ADDRESS = row;
                    reg [4:0] candidates_r;
                    reg [9:0] source_r;
                    wire wb0_valid_w;
                    wire [4:0] wb0_rd_w;
                    wire wb1_valid_w;
                    wire [4:0] wb1_rd_w;
                    wire [1:0] owner1_w;
                    wire [1:0] owner2_w;
                    if (POSITION < PHYSICAL/2) begin : g_main
                        assign wb0_valid_w = wb0_valid_i;
                        assign wb0_rd_w = wb0_rd_i;
                        assign wb1_valid_w = wb1_valid_i;
                        assign wb1_rd_w = wb1_rd_i;
                    end else begin : g_copy
                        assign wb0_valid_w = wb0_valid_copy_i;
                        assign wb0_rd_w = wb0_rd_copy_i;
                        assign wb1_valid_w = wb1_valid_copy_i;
                        assign wb1_rd_w = wb1_rd_copy_i;
                    end
                    assign owner1_w = source_r[4:0] == 5'd0 ? 2'b00 :
                        wb1_valid_w && wb1_rd_w == source_r[4:0] ? 2'b11 :
                        wb0_valid_w && wb0_rd_w == source_r[4:0] ? 2'b00 :
                        {candidates_r[2],candidates_r[0]};
                    assign owner2_w = source_r[9:5] == 5'd0 ? 2'b00 :
                        wb1_valid_w && wb1_rd_w == source_r[9:5] ? 2'b11 :
                        wb0_valid_w && wb0_rd_w == source_r[9:5] ? 2'b00 :
                        {candidates_r[3],candidates_r[1]};
                    assign corrected_w[POSITION] = {candidates_r[4],owner2_w[1],owner1_w[1],
                        owner2_w[0],owner1_w[0]};
                    always @(posedge clk_i) begin
                        if (bank_enable_w[bank] && write_row_w[bank] == ADDRESS) begin
                            candidates_r <= bank_candidates_w[bank];
                            source_r <= sources_w;
                        end else begin
                            candidates_r <= corrected_w[POSITION];
                        end
                    end
                end
            end else begin : g_no_owners
                assign corrected_w[bank] = 5'd0;
                assign corrected_w[2+bank] = 5'd0;
                assign corrected_w[4+bank] = 5'd0;
                assign corrected_w[6+bank] = 5'd0;
            end
        end
    endgenerate
    generate
        if (ISSUE_WIDTH == 2) begin : g_dual_head
            assign selected_w[0] = empty_w ? incoming_w[0] : cached_w[0];
            assign selected_w[1] = empty_w ? incoming_w[1] : cached_w[1];
            assign ib_head0_candidates_o = empty_w ?
                fetch_push0_candidates_i : head_candidates_w[0];
            assign ib_head1_candidates_o = empty_w ?
                fetch_push1_candidates_i : head_candidates_w[1];
            for (bank = 0; bank < 2; bank = bank+1) begin : g_cache
                localparam [2:0] RANK = bank;
                localparam [1:0] ADVANCE = bank;
                reg [PAYLOAD-1:0] payload_r;
                reg [4:0] candidates_r;
                wire [2:0] offset_w = {1'b0,ib_remove_count_i} + RANK;
                wire present_w = count_next_w > {1'b0,RANK};
                wire from_input_w = {1'b0,offset_w} >= count_r;
                wire [PT-1:0] position_w = advance(head_next_w,ADVANCE);
                reg [PAYLOAD-1:0] next_payload_w;
                wire input_slot_w = offset_w[0] ^ count_r[0];
                wire [1:0] payload_source_w = {from_input_w,
                    from_input_w ? input_slot_w : position_w[0]};
                always @(*) begin
                    if (bank == 0 && !from_input_w && ib_remove_count_i == 1)
                        next_payload_w = cached_w[1];
                    else begin
                        case (payload_source_w)
                            2'd0: next_payload_w = bank_data_w[0];
                            2'd1: next_payload_w = bank_data_w[1];
                            2'd2: next_payload_w = incoming_w[0];
                            default: next_payload_w = incoming_w[1];
                        endcase
                    end
                end
                always @(posedge clk_i) begin
                    if (present_w && (from_input_w || ib_remove_count_i != 0))
                        payload_r <= next_payload_w;
                    if (present_w)
                        candidates_r <= from_input_w ?
                            (input_slot_w ? fetch_push1_candidates_i : fetch_push0_candidates_i) :
                            corrected_w[position_w];
                end
                assign cached_w[bank] = payload_r;
                assign head_candidates_w[bank] = candidates_r;
            end
        end else begin : g_single_head
            reg [PAYLOAD-1:0] payload_r;
            wire from_bank_w = count_r > 4'd1;
            wire [1:0] source_w = {from_bank_w,head_next_w[0]};
            reg [PAYLOAD-1:0] next_payload_w;
            always @(*) begin
                next_payload_w = bank_write_w[0];
                case (source_w)
                    2'd0: next_payload_w = bank_write_w[0];
                    2'd1: next_payload_w = bank_write_w[1];
                    2'd2: next_payload_w = bank_data_w[0];
                    default: next_payload_w = bank_data_w[1];
                endcase
            end
            always @(posedge clk_i) begin
                if (count_next_w != 4'd0 && (empty_w || ib_remove_count_i != 2'd0))
                    payload_r <= next_payload_w;
            end
            assign cached_w[0] = payload_r;
            assign cached_w[1] = {PAYLOAD{1'b0}};
            assign head_candidates_w[0] = 5'd0;
            assign head_candidates_w[1] = 5'd0;
            assign selected_w[0] = empty_w ? incoming_w[0] : cached_w[0];
            assign selected_w[1] = {PAYLOAD{1'b0}};
            assign ib_head0_candidates_o = 5'd0;
            assign ib_head1_candidates_o = 5'd0;
        end
    endgenerate
    generate
        if (ISSUE_WIDTH == 2) begin : g_unpack0_wide
            assign {ib_head0_control_o, ib_head0_pc_o, ib_head0_instr_o,
                ib_head0_error_o, ib_head0_predict_taken_o,
                ib_head0_predict_target_o, ib_head0_predict_token_o, ib_head0_predict_index0_o,
                ib_head0_predict_index1_o, ib_head0_predict_index2_o, ib_head0_predict_index3_o,
                ib_head0_predict_base_index_o, ib_head0_sid_o,
                ib_head0_group_last_o} = selected_w[0];
        end else begin : g_unpack0_single
            assign {ib_head0_control_o, ib_head0_pc_o, ib_head0_instr_o,
                ib_head0_error_o, ib_head0_predict_taken_o,
                ib_head0_predict_target_o, ib_head0_sid_o, ib_head0_group_last_o} = selected_w[0];
            assign {ib_head0_predict_token_o, ib_head0_predict_index0_o,
                ib_head0_predict_index1_o, ib_head0_predict_index2_o, ib_head0_predict_index3_o,
                ib_head0_predict_base_index_o} = 49'd0;
        end
    endgenerate
    generate
        if (ISSUE_WIDTH == 2) begin : g_unpack1_wide
            assign {ib_head1_control_o, ib_head1_pc_o, ib_head1_instr_o,
                ib_head1_error_o, ib_head1_predict_taken_o,
                ib_head1_predict_target_o, ib_head1_predict_token_o, ib_head1_predict_index0_o,
                ib_head1_predict_index1_o, ib_head1_predict_index2_o, ib_head1_predict_index3_o,
                ib_head1_predict_base_index_o, ib_head1_sid_o,
                ib_head1_group_last_o} = selected_w[1];
        end else begin : g_unpack1_single
            assign {ib_head1_control_o, ib_head1_pc_o, ib_head1_instr_o,
                ib_head1_error_o, ib_head1_predict_taken_o,
                ib_head1_predict_target_o, ib_head1_sid_o, ib_head1_group_last_o} = selected_w[1];
            assign {ib_head1_predict_token_o, ib_head1_predict_index0_o,
                ib_head1_predict_index1_o, ib_head1_predict_index2_o, ib_head1_predict_index3_o,
                ib_head1_predict_base_index_o} = 49'd0;
        end
    endgenerate
    assign unused_w = ^{bank_candidates_w[0],bank_candidates_w[1],prefetch1_w[0],cached_w[1],
        head_candidates_w[0],head_candidates_w[1],
        corrected_w[0],wb0_valid_i,wb0_rd_i,wb1_valid_i,wb1_rd_i,
        wb0_valid_copy_i,wb0_rd_copy_i,wb1_valid_copy_i,wb1_rd_copy_i,
        fetch_push0_candidates_i,fetch_push1_candidates_i,
        fetch_push0_predict_token_i,fetch_push0_predict_index0_i,fetch_push0_predict_index1_i,
        fetch_push0_predict_index2_i,fetch_push0_predict_index3_i,fetch_push0_predict_base_index_i,
        fetch_push1_predict_token_i,fetch_push1_predict_index0_i,fetch_push1_predict_index1_i,
        fetch_push1_predict_index2_i,fetch_push1_predict_index3_i,fetch_push1_predict_base_index_i};
endmodule
