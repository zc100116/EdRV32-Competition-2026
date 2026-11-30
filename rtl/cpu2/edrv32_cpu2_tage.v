// File: edrv32_cpu2_tage.v
// Spec: cpu-v2-spec 3.3, 5.4; interface-freeze implementation supplement.
// Description: C2a training reads, captures rows, then uses one update unit.
// The measured F1 folds and F2 parallel shadow comparisons retain their boundary.
// Clock domain: clk_sys.
module edrv32_cpu2_tage #(
    parameter ISSUE_WIDTH = 2,
    parameter [31:0] FPU_FORMAT = "NONE"
) (
    clk_i,
    rst_n_i,
    f1_valid_i,
    f1_pc_i,
    f2_valid_o,
    f2_prediction_o,
    f2_alternate_o,
    f2_provider_o,
    f2_indices_o,
    f2_tags_o,
    f2_base_indices_o,
    ex_predict_train_valid_i,
    ex_predict_train_tag_i,
    ex_predict_train_taken_i,
    ex_predict_train_token_i,
    ex_predict_train_provider_i,
    ex_predict_train_prediction_i,
    ex_predict_train_alternate_i,
    ex_predict_train_index0_i,
    ex_predict_train_index1_i,
    ex_predict_train_index2_i,
    ex_predict_train_index3_i,
    ex_predict_train_tag0_i,
    ex_predict_train_tag1_i,
    ex_predict_train_tag2_i,
    ex_predict_train_tag3_i,
    ex_predict_train_base_index_i,
    mem_predict_train_valid_i,
    mem_predict_train_tag_i,
    mem_predict_train_taken_i,
    mem_predict_train_token_i,
    mem_predict_train_provider_i,
    mem_predict_train_prediction_i,
    mem_predict_train_alternate_i,
    mem_predict_train_index0_i,
    mem_predict_train_index1_i,
    mem_predict_train_index2_i,
    mem_predict_train_index3_i,
    mem_predict_train_tag0_i,
    mem_predict_train_tag1_i,
    mem_predict_train_tag2_i,
    mem_predict_train_tag3_i,
    mem_predict_train_base_index_i,
    age_head_i,
    cancel_valid_i,
    cancel_tag_i
);
    localparam TAG_BITS = (ISSUE_WIDTH == 2 || FPU_FORMAT == "FD") ? 4 : 3;
    input wire clk_i;
    input wire rst_n_i;
    // Private frontend query interface; both words share resolved history.
    input wire f1_valid_i;
    input wire [31:0] f1_pc_i;
    output wire f2_valid_o;
    output wire [1:0] f2_prediction_o;
    output wire [1:0] f2_alternate_o;
    output wire [5:0] f2_provider_o;
    output wire [71:0] f2_indices_o;
    output wire [79:0] f2_tags_o;
    output wire [23:0] f2_base_indices_o;

    // Clean conditional resolution pulses; full contention drops EX data, not its history bit.
    input wire ex_predict_train_valid_i;
    input wire [TAG_BITS-1:0] ex_predict_train_tag_i;
    input wire ex_predict_train_taken_i;
    input wire ex_predict_train_token_i;
    input wire [3-1:0] ex_predict_train_provider_i;
    input wire ex_predict_train_prediction_i;
    input wire ex_predict_train_alternate_i;
    input wire [9-1:0] ex_predict_train_index0_i;
    input wire [9-1:0] ex_predict_train_index1_i;
    input wire [9-1:0] ex_predict_train_index2_i;
    input wire [9-1:0] ex_predict_train_index3_i;
    input wire [10-1:0] ex_predict_train_tag0_i;
    input wire [10-1:0] ex_predict_train_tag1_i;
    input wire [10-1:0] ex_predict_train_tag2_i;
    input wire [10-1:0] ex_predict_train_tag3_i;
    input wire [12-1:0] ex_predict_train_base_index_i;
    input wire mem_predict_train_valid_i;
    input wire [TAG_BITS-1:0] mem_predict_train_tag_i;
    input wire mem_predict_train_taken_i;
    input wire mem_predict_train_token_i;
    input wire [3-1:0] mem_predict_train_provider_i;
    input wire mem_predict_train_prediction_i;
    input wire mem_predict_train_alternate_i;
    input wire [9-1:0] mem_predict_train_index0_i;
    input wire [9-1:0] mem_predict_train_index1_i;
    input wire [9-1:0] mem_predict_train_index2_i;
    input wire [9-1:0] mem_predict_train_index3_i;
    input wire [10-1:0] mem_predict_train_tag0_i;
    input wire [10-1:0] mem_predict_train_tag1_i;
    input wire [10-1:0] mem_predict_train_tag2_i;
    input wire [10-1:0] mem_predict_train_tag3_i;
    input wire [12-1:0] mem_predict_train_base_index_i;
    input wire [TAG_BITS-1:0] age_head_i;
    input wire cancel_valid_i;
    input wire [TAG_BITS-1:0] cancel_tag_i;

    wire [31:0] query_pc_w [0:1];
    wire [35:0] query_indices_w [0:1];
    wire [11:0] query_base_w [0:1];
    reg [95:0] history_r;
    reg [95:0] history_next_w;
    wire [35:0] fold_index_flat_w;
    wire [39:0] fold_tag_flat_w;
    wire [35:0] fold_shift_flat_w;
    wire read_valid_w;
    wire [35:0] read_indices_w;
    wire [11:0] read_base_index_w;
    wire [63:0] read_rows_w;
    wire [1:0] read_base_w;
    wire [35:0] ex_indices_r;
    wire [39:0] ex_tags_r;
    wire [11:0] ex_base_index_r;
    wire [2:0] ex_provider_r;
    wire [0:0] ex_prediction_r;
    wire [0:0] ex_alternate_r;
    wire ex_taken_i;
    wire ex_update_w;
    wire [TAG_BITS-1:0] ex_age_w;
    wire [35:0] mem_indices_r;
    wire [39:0] mem_tags_r;
    wire [11:0] mem_base_index_r;
    wire [2:0] mem_provider_r;
    wire [0:0] mem_prediction_r;
    wire [0:0] mem_alternate_r;
    wire mem_taken_i;
    wire mem_update_w;
    wire [TAG_BITS-1:0] mem_age_w;
    wire [TAG_BITS-1:0] cancel_age_w;
    wire q_valid_r;
    wire [93:0] q_event_r;
    wire q_next_valid_w;
    wire ex_present_w;
    wire mem_present_w;
    wire [93:0] ex_event_w;
    wire [93:0] mem_event_w;
    wire [93:0] q_source_w;
    wire selected_valid_w;
    wire [93:0] selected_event_w;
    reg event_valid_r;
    reg [93:0] event_r;
    wire [35:0] write_indices_w;
    wire [39:0] event_tags_w;
    wire [11:0] write_base_index_w;
    wire [2:0] event_provider_w;
    wire event_prediction_w;
    wire event_alternate_w;
    wire event_taken_w;
    wire [63:0] event_current_rows_w;
    wire [1:0] event_current_base_w;
    wire write_valid_w;
    wire [63:0] write_rows_w;
    wire [3:0] write_mask_w;
    wire [3:0] write_direction_mask_w;
    wire [1:0] write_base_w;
    wire [63:0] prediction_rows_w [0:1];
    wire [1:0] prediction_base_w [0:1];
    wire [71:0] f2_indices_flat_w;
    wire [79:0] f2_tags_flat_w;
    wire [23:0] f2_base_index_flat_w;
    wire [7:0] f2_shadow_index_flat_w;
    wire [7:0] f2_shadow_tag_flat_w;
    wire [7:0] f2_shadow_direction_flat_w;
    wire [1:0] f2_base_shadow_flat_w;
    wire [1:0] f2_base_direction_flat_w;
    wire [5:0] provider_flat_w;
    wire [1:0] prediction_flat_w;
    wire [1:0] alternate_flat_w;
    reg f2_valid_r;
    genvar table_num;
    genvar query;
    genvar bank;
    wire [3:0] base_physical_w;
    wire [1:0] base_parity_w;
    wire unused_w;
    assign query_pc_w[0] = f1_pc_i;
    assign query_pc_w[1] = f1_pc_i + 32'd4;
    assign ex_indices_r =
        {ex_predict_train_index3_i, ex_predict_train_index2_i,
            ex_predict_train_index1_i, ex_predict_train_index0_i};
    assign ex_tags_r =
        {ex_predict_train_tag3_i, ex_predict_train_tag2_i, ex_predict_train_tag1_i,
            ex_predict_train_tag0_i};
    assign ex_base_index_r = {ex_predict_train_base_index_i};
    assign ex_provider_r = {ex_predict_train_provider_i};
    assign ex_prediction_r = {ex_predict_train_prediction_i};
    assign ex_alternate_r = {ex_predict_train_alternate_i};
    assign ex_taken_i = ex_predict_train_taken_i;
    assign ex_age_w = ex_predict_train_tag_i - age_head_i;
    assign ex_update_w = ex_predict_train_valid_i && ex_predict_train_token_i &&
        !(cancel_valid_i && (ex_age_w >= cancel_age_w));
    assign mem_indices_r =
        {mem_predict_train_index3_i, mem_predict_train_index2_i,
            mem_predict_train_index1_i, mem_predict_train_index0_i};
    assign mem_tags_r =
        {mem_predict_train_tag3_i, mem_predict_train_tag2_i,
            mem_predict_train_tag1_i, mem_predict_train_tag0_i};
    assign mem_base_index_r = {mem_predict_train_base_index_i};
    assign mem_provider_r = {mem_predict_train_provider_i};
    assign mem_prediction_r = {mem_predict_train_prediction_i};
    assign mem_alternate_r = {mem_predict_train_alternate_i};
    // spec 5.4: pending > MEM > EX; a dropped EX still advances filtered history.
    assign mem_taken_i = mem_predict_train_taken_i;
    assign mem_age_w = mem_predict_train_tag_i - age_head_i;
    assign mem_update_w = ISSUE_WIDTH == 2 && mem_predict_train_valid_i &&
        mem_predict_train_token_i &&
        !(cancel_valid_i && (mem_age_w >= cancel_age_w));
    assign cancel_age_w = cancel_tag_i - age_head_i;
    always @(*) begin
        history_next_w = history_r;
        if (mem_update_w)
            history_next_w = {history_next_w[94:0], mem_taken_i};
        if (ex_update_w)
            history_next_w = {history_next_w[94:0], ex_taken_i};
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            history_r <= 96'd0;
        else
            history_r <= history_next_w;
    end
    assign ex_event_w = {ex_taken_i, ex_provider_r, ex_prediction_r, ex_alternate_r,
        ex_indices_r, ex_tags_r, ex_base_index_r};
    assign mem_event_w = {mem_taken_i, mem_provider_r, mem_prediction_r, mem_alternate_r,
        mem_indices_r, mem_tags_r, mem_base_index_r};
    assign q_source_w = q_valid_r && mem_present_w ? mem_event_w : ex_event_w;
    generate
        if (ISSUE_WIDTH == 2) begin : g_pending
            reg valid_r;
            reg [93:0] pending_event_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) valid_r <= 1'b0;
                else valid_r <= q_next_valid_w;
            end
            always @(posedge clk_i) begin
                pending_event_r <= q_source_w;
            end
            assign q_valid_r = valid_r;
            assign q_event_r = pending_event_r;
        end else begin : g_ex_only
            assign q_valid_r = 1'b0;
            assign q_event_r = 94'd0;
            wire unused_pending_w = &{1'b0, q_next_valid_w, q_source_w};
        end
    endgenerate
    reg capture_valid_r;
    reg [93:0] capture_event_r;
    wire [63:0] capture_rows_w;
    reg [1:0] capture_base_r;
    wire [35:0] capture_indices_w;
    wire [11:0] capture_base_index_w;
    reg previous_valid_r;
    reg [35:0] previous_indices_r;
    reg [11:0] previous_base_index_r;
    reg [63:0] previous_rows_r;
    reg [3:0] previous_mask_r;
    reg [1:0] previous_base_r;
    // spec 5.4: cancellation affects validity, never source or RAM address selection.
    assign ex_present_w = ex_predict_train_valid_i && ex_predict_train_token_i;
    assign mem_present_w = ISSUE_WIDTH == 2 && mem_predict_train_valid_i &&
        mem_predict_train_token_i;
    assign read_valid_w = q_valid_r || mem_present_w || ex_present_w;
    assign read_indices_w = q_valid_r ? q_event_r[87:52] :
        mem_present_w ? mem_indices_r : ex_indices_r;
    assign read_base_index_w = q_valid_r ? q_event_r[11:0] :
        mem_present_w ? mem_base_index_r : ex_base_index_r;
    assign selected_valid_w = q_valid_r || (mem_present_w ? mem_update_w : ex_update_w);
    assign selected_event_w = q_valid_r ? q_event_r : mem_present_w ? mem_event_w : ex_event_w;
    assign q_next_valid_w = q_valid_r ? (mem_update_w || ex_update_w) :
        mem_present_w && ex_update_w;
    assign capture_indices_w = event_r[87:52];
    assign capture_base_index_w = event_r[11:0];
    assign event_current_rows_w = capture_rows_w;
    assign event_current_base_w = capture_base_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            event_valid_r <= 1'b0;
            capture_valid_r <= 1'b0;
            previous_valid_r <= 1'b0;
        end else begin
            event_valid_r <= selected_valid_w;
            capture_valid_r <= event_valid_r;
            previous_valid_r <= write_valid_w;
        end
    end
    always @(posedge clk_i) begin
        event_r <= selected_event_w;
        capture_event_r <= event_r;
        capture_base_r <= write_valid_w && write_base_index_w == capture_base_index_w ?
            write_base_w : previous_valid_r && previous_base_index_r == capture_base_index_w ?
            previous_base_r : read_base_w;
        previous_indices_r <= write_indices_w;
        previous_base_index_r <= write_base_index_w;
        previous_rows_r <= write_rows_w;
        previous_mask_r <= write_mask_w;
        previous_base_r <= write_base_w;
    end
    generate
        for (table_num = 0; table_num < 4; table_num = table_num+1) begin : g_row_capture
            reg [15:0] row_r;
            wire match_current_w;
            wire match_previous_w;
            assign match_current_w = write_valid_w && write_mask_w[table_num] &&
                write_indices_w[9*table_num +: 9] == capture_indices_w[9*table_num +: 9];
            assign match_previous_w = previous_valid_r && previous_mask_r[table_num] &&
                previous_indices_r[9*table_num +: 9] == capture_indices_w[9*table_num +: 9];
            always @(posedge clk_i) begin
                row_r <= match_current_w ? write_rows_w[16*table_num +: 16] :
                    match_previous_w ? previous_rows_r[16*table_num +: 16] :
                    read_rows_w[16*table_num +: 16];
            end
            assign capture_rows_w[16*table_num +: 16] = row_r;
        end
    endgenerate
    assign {event_taken_w, event_provider_w, event_prediction_w, event_alternate_w,
        write_indices_w, event_tags_w, write_base_index_w} = capture_event_r;
    assign write_valid_w = capture_valid_r;
    edrv32_cpu2_tage_update u_update (
        .rows_i(event_current_rows_w),
        .tags_i(event_tags_w),
        .provider_i(event_provider_w),
        .prediction_i(event_prediction_w),
        .alternate_i(event_alternate_w),
        .taken_i(event_taken_w),
        .base_i(event_current_base_w),
        .base_o(write_base_w),
        .rows_o(write_rows_w),
        .write_o(write_mask_w),
        .direction_write_o(write_direction_mask_w)
    );
    edrv32_ram_cpu2_base_train u_base_train (
        .clk_i(clk_i),
        .wr_en_i(write_valid_w),
        .wr_addr_i(write_base_index_w),
        .wr_data_i(write_base_w),
        .rd_en_i(read_valid_w),
        .rd_addr_i(read_base_index_w),
        .rd_data_o(read_base_w)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i)
            f2_valid_r <= 1'b0;
        else
            f2_valid_r <= f1_valid_i;
    end
    assign f2_valid_o = f2_valid_r;
    generate
        for (table_num = 0; table_num < 4; table_num = table_num + 1) begin : g_table
            reg [8:0] fold_shift_r;
            assign fold_shift_flat_w[9*table_num +: 9] = fold_shift_r;
            reg [9:0] fold_tag_r;
            assign fold_tag_flat_w[10*table_num +: 10] = fold_tag_r;
            reg [8:0] fold_index_r;
            assign fold_index_flat_w[9*table_num +: 9] = fold_index_r;
            localparam LENGTH = (table_num == 0) ? 4 : (table_num == 1) ? 12 :
                (table_num == 2) ? 32 : 96;
            wire [107:0] history_index_w;
            wire [99:0] history_tag_w;
            wire [107:0] history_shift_w;
            wire [8:0] folded_index_w;
            wire [9:0] folded_tag_w;
            wire [8:0] folded_shift_w;
            assign history_index_w = {{(108-LENGTH){1'b0}}, history_next_w[LENGTH-1:0]};
            assign history_tag_w = {{(100-LENGTH){1'b0}}, history_next_w[LENGTH-1:0]};
            assign history_shift_w = history_index_w >> 1;
            assign folded_index_w =
                history_index_w[0 +: 9] ^
                history_index_w[9 +: 9] ^
                history_index_w[18 +: 9] ^
                history_index_w[27 +: 9] ^
                history_index_w[36 +: 9] ^
                history_index_w[45 +: 9] ^
                history_index_w[54 +: 9] ^
                history_index_w[63 +: 9] ^
                history_index_w[72 +: 9] ^
                history_index_w[81 +: 9] ^
                history_index_w[90 +: 9] ^
                history_index_w[99 +: 9];
            assign folded_tag_w =
                history_tag_w[0 +: 10] ^
                history_tag_w[10 +: 10] ^
                history_tag_w[20 +: 10] ^
                history_tag_w[30 +: 10] ^
                history_tag_w[40 +: 10] ^
                history_tag_w[50 +: 10] ^
                history_tag_w[60 +: 10] ^
                history_tag_w[70 +: 10] ^
                history_tag_w[80 +: 10] ^
                history_tag_w[90 +: 10];
            assign folded_shift_w =
                history_shift_w[0 +: 9] ^
                history_shift_w[9 +: 9] ^
                history_shift_w[18 +: 9] ^
                history_shift_w[27 +: 9] ^
                history_shift_w[36 +: 9] ^
                history_shift_w[45 +: 9] ^
                history_shift_w[54 +: 9] ^
                history_shift_w[63 +: 9] ^
                history_shift_w[72 +: 9] ^
                history_shift_w[81 +: 9] ^
                history_shift_w[90 +: 9] ^
                history_shift_w[99 +: 9];
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) begin
                    fold_index_r <= 9'd0;
                    fold_tag_r <= 10'd0;
                    fold_shift_r <= 9'd0;
                end else begin
                    fold_index_r <= folded_index_w;
                    fold_tag_r <= folded_tag_w;
                    fold_shift_r <= folded_shift_w;
                end
            end
            wire [8:0] write_index_w;
            assign write_index_w = write_indices_w[9*table_num +: 9];
            edrv32_ram_cpu2_tage_train u_train (
                .clk_i(clk_i),
                .wr_en_i(write_valid_w && write_mask_w[table_num]),
                .wr_addr_i(write_index_w),
                .wr_data_i(write_rows_w[16*table_num +: 16]),
                .rd_en_i(read_valid_w),
                .rd_addr_i(read_indices_w[9*table_num +: 9]),
                .rd_data_o(read_rows_w[16*table_num +: 16])
            );
            wire [8:0] index0_w;
            wire [8:0] index1_w;
            wire unused_index_w;
            assign unused_index_w = index1_w[0];
            wire [31:0] physical_rows_w;
            reg parity_r;
            assign index0_w = query_indices_w[0][9*table_num +: 9];
            assign index1_w = query_indices_w[1][9*table_num +: 9];
            always @(posedge clk_i) begin
                parity_r <= index0_w[0];
            end
            for (bank = 0; bank < 2; bank = bank + 1) begin : g_bank
                localparam BANK = (bank != 0);
                wire [7:0] addr_w;
                assign addr_w = (index0_w[0] == BANK) ? index0_w[8:1] : index1_w[8:1];
                edrv32_ram_cpu2_tage u_predict (
                    .clk_i(clk_i),
                    .wr_en_i(write_valid_w && write_mask_w[table_num] &&
                        (write_index_w[0] == BANK)),
                    .wr_addr_i(write_index_w[8:1]),
                    .wr_data_i(write_rows_w[16*table_num +: 16]),
                    .rd_en_i(f1_valid_i),
                    .rd_addr_i(addr_w),
                    .rd_data_o(physical_rows_w[16*bank +: 16])
                );
            end
            wire [15:0] prediction_row0_a_w = physical_rows_w[15:0];
            wire [15:0] prediction_row0_b_w = physical_rows_w[31:16];
            wire [3:0] prediction_row0_select_w;
            assign prediction_row0_select_w[1] = parity_r;
            wire [7:0] prediction_row0_copy1_q_w;
            wire unused_prediction_row0_copy1_w = ^(prediction_row0_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_prediction_row0_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{prediction_row0_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{prediction_row0_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(prediction_row0_copy1_q_w)
            );
            assign prediction_row0_select_w[2 +: 2] = prediction_row0_copy1_q_w[1:0];
            wire [7:0] prediction_row00_q_w;
            wire unused_prediction_row00_w = ^(prediction_row00_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_prediction_row00 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, prediction_row0_a_w[7:0]}),
                .data1_i({{0{1'b0}}, prediction_row0_b_w[7:0]}),
                .select_i(prediction_row0_select_w[2]),
                .data_o(prediction_row00_q_w)
            );
            assign prediction_rows_w[0][16*table_num+0 +: 8] = prediction_row00_q_w[7:0];
            wire [7:0] prediction_row08_q_w;
            wire unused_prediction_row08_w = ^(prediction_row08_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_prediction_row08 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, prediction_row0_a_w[15:8]}),
                .data1_i({{0{1'b0}}, prediction_row0_b_w[15:8]}),
                .select_i(prediction_row0_select_w[2]),
                .data_o(prediction_row08_q_w)
            );
            assign prediction_rows_w[0][16*table_num+8 +: 8] = prediction_row08_q_w[7:0];
            wire unused_prediction_row0_select_w = ^prediction_row0_select_w;
            assign prediction_row0_select_w[0] = 1'b0;

            wire [15:0] prediction_row1_a_w = physical_rows_w[31:16];
            wire [15:0] prediction_row1_b_w = physical_rows_w[15:0];
            wire [3:0] prediction_row1_select_w;
            assign prediction_row1_select_w[1] = parity_r;
            wire [7:0] prediction_row1_copy1_q_w;
            wire unused_prediction_row1_copy1_w = ^(prediction_row1_copy1_q_w >> 2);
            (* keep = "true", keep_hierarchy =
                "yes" *) edrv32_cpu2_late_mux8 u_prediction_row1_copy1 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{6{1'b0}}, {2{prediction_row1_select_w[1]}}}),
                .data1_i({{6{1'b0}}, {2{prediction_row1_select_w[1]}}}),
                .select_i(1'b0),
                .data_o(prediction_row1_copy1_q_w)
            );
            assign prediction_row1_select_w[2 +: 2] = prediction_row1_copy1_q_w[1:0];
            wire [7:0] prediction_row10_q_w;
            wire unused_prediction_row10_w = ^(prediction_row10_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_prediction_row10 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, prediction_row1_a_w[7:0]}),
                .data1_i({{0{1'b0}}, prediction_row1_b_w[7:0]}),
                .select_i(prediction_row1_select_w[2]),
                .data_o(prediction_row10_q_w)
            );
            assign prediction_rows_w[1][16*table_num+0 +: 8] = prediction_row10_q_w[7:0];
            wire [7:0] prediction_row18_q_w;
            wire unused_prediction_row18_w = ^(prediction_row18_q_w >> 8);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_prediction_row18 (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{0{1'b0}}, prediction_row1_a_w[15:8]}),
                .data1_i({{0{1'b0}}, prediction_row1_b_w[15:8]}),
                .select_i(prediction_row1_select_w[2]),
                .data_o(prediction_row18_q_w)
            );
            assign prediction_rows_w[1][16*table_num+8 +: 8] = prediction_row18_q_w[7:0];
            wire unused_prediction_row1_select_w = ^prediction_row1_select_w;
            assign prediction_row1_select_w[0] = 1'b0;

        end
        for (bank = 0; bank < 2; bank = bank + 1) begin : g_base_bank
            localparam BANK = (bank != 0);
            wire [11:0] base0_w;
            wire [11:0] base1_w;
            wire unused_base_w;
            assign unused_base_w = base1_w[0];
            wire [10:0] addr_w;
            wire [1:0] data_w;
            reg parity_r;
            assign base0_w = query_base_w[0];
            assign base1_w = query_base_w[1];
            assign addr_w = (base0_w[0] == BANK) ? base0_w[11:1] : base1_w[11:1];
            always @(posedge clk_i) begin
                parity_r <= base0_w[0];
            end
            edrv32_ram_cpu2_base u_predict (
                .clk_i(clk_i),
                .wr_en_i(write_valid_w && (write_base_index_w[0] == BANK)),
                .wr_addr_i(write_base_index_w[11:1]),
                .wr_data_i(write_base_w),
                .rd_en_i(f1_valid_i),
                .rd_addr_i(addr_w),
                .rd_data_o(data_w)
            );
            // Route bank outputs through flat wires outside this generate scope.
            assign base_physical_w[2*bank +: 2] = data_w;
            assign base_parity_w[bank] = parity_r;
        end
        for (query = 0; query < 2; query = query + 1) begin : g_query
            wire alternate_w;
            assign alternate_flat_w[query] = alternate_w;
            wire prediction_w;
            assign prediction_flat_w[query] = prediction_w;
            wire [2:0] provider_w;
            assign provider_flat_w[3*query +: 3] = provider_w;
            reg f2_base_direction_r;
            assign f2_base_direction_flat_w[query] = f2_base_direction_r;
            reg f2_base_shadow_r;
            assign f2_base_shadow_flat_w[query] = f2_base_shadow_r;
            reg [11:0] f2_base_index_r;
            assign f2_base_index_flat_w[12*query +: 12] = f2_base_index_r;
            reg [39:0] f2_tags_r;
            assign f2_tags_flat_w[40*query +: 40] = f2_tags_r;
            reg [35:0] f2_indices_r;
            assign f2_indices_flat_w[36*query +: 36] = f2_indices_r;
            wire [31:0] pc_w;
            wire [35:0] indices_w;
            wire [39:0] tags_w;
            wire [11:0] base_index_w;
            wire [63:0] rows_w;
            wire [3:0] hits_w;
            wire [3:0] directions_w;
            assign pc_w = query_pc_w[query];
            assign base_index_w = pc_w[13:2];
            assign query_base_w[query] = base_index_w;
            assign query_indices_w[query] = indices_w;
            assign rows_w = prediction_rows_w[query];
            wire unused_pc_w;
            assign unused_pc_w = ^{pc_w[31:21], pc_w[1:0]};
            for (table_num = 0; table_num < 4; table_num = table_num + 1) begin : g_key
                reg f2_shadow_direction_r;
                assign f2_shadow_direction_flat_w[4*query+table_num] = f2_shadow_direction_r;
                reg f2_shadow_tag_r;
                assign f2_shadow_tag_flat_w[4*query+table_num] = f2_shadow_tag_r;
                reg f2_shadow_index_r;
                assign f2_shadow_index_flat_w[4*query+table_num] = f2_shadow_index_r;
                wire [8:0] index_w;
                wire [9:0] tag_w;
                wire [15:0] row_w;
                wire [9:0] saved_tag_w;
                wire match_index_w;
                wire match_tag_w;
                assign index_w = pc_w[10:2] ^ fold_index_flat_w[9*table_num +: 9];
                assign tag_w = pc_w[20:11] ^ fold_tag_flat_w[10*table_num +: 10] ^
                    {1'b0, fold_shift_flat_w[9*table_num +: 9]};
                assign indices_w[9*table_num +: 9] = index_w;
                assign tags_w[10*table_num +: 10] = tag_w;
                assign match_index_w = write_indices_w[9*table_num +: 9] == index_w;
                assign match_tag_w = event_tags_w[10*table_num +: 10] == tag_w;
                always @(posedge clk_i) begin
                    f2_shadow_index_r <= match_index_w && write_valid_w &&
                        write_direction_mask_w[table_num];
                    f2_shadow_tag_r <= match_tag_w;
                    f2_shadow_direction_r <= write_rows_w[16*table_num+4];
                end
                assign row_w = rows_w[16*table_num +: 16];
                assign saved_tag_w = f2_tags_flat_w[40*query+10*table_num +: 10];
                // The existing ten-bit tag equality has four LUT6 leaves;
                // validity is a carry seed, before the registered shadow choice.
                wire [3:0] tag_equal_w;
                genvar tag_part;
                for (tag_part=0; tag_part<4; tag_part=tag_part+1) begin : g_tag_equal
                    localparam BITS = tag_part==3 ? 1 : 3;
                    assign tag_equal_w[tag_part] =
                    row_w[3*tag_part+5 +: BITS] == saved_tag_w[3*tag_part +: BITS];
                end
                wire [5:0] tag_unequal_w = {1'b0,!row_w[15],~tag_equal_w} + 6'h1f;
                wire unused_tag_unequal_w = ^tag_unequal_w[4:0];
                wire [7:0] row_hit_q_w;
                wire unused_row_hit_w = ^(row_hit_q_w >> 1);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_row_hit (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, !tag_unequal_w[5]}),
                    .data1_i({{7{1'b0}}, f2_shadow_tag_flat_w[4*query+table_num]}),
                    .select_i(f2_shadow_index_flat_w[4*query+table_num]),
                    .data_o(row_hit_q_w)
                );
                assign hits_w[table_num] = row_hit_q_w[0:0];

                wire [7:0] row_direction_q_w;
                wire unused_row_direction_w = ^(row_direction_q_w >> 1);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_row_direction (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{7{1'b0}}, row_w[4]}),
                    .data1_i({{7{1'b0}}, f2_shadow_direction_flat_w[4*query+table_num]}),
                    .select_i(f2_shadow_index_flat_w[4*query+table_num]),
                    .data_o(row_direction_q_w)
                );
                assign directions_w[table_num] = row_direction_q_w[0:0];

                wire unused_row_w;
                assign unused_row_w = ^row_w[3:0];
            end
            always @(posedge clk_i) begin
                f2_indices_r <= indices_w;
                f2_tags_r <= tags_w;
                f2_base_index_r <= base_index_w;
                f2_base_shadow_r <= write_valid_w &&
                    write_base_index_w == base_index_w;
                f2_base_direction_r <= write_base_w[1];
            end
            // Four fixed provider choices preserve longest-hit priority and
            // the immediately preceding hit as alternate, with no extra table.
            wire [9:0] decision_w;
            wire [14:0] selected_provider_w;
            wire initial_prediction_w;
            wire [7:0] base_direction_q_w;
            wire unused_base_direction_w = ^(base_direction_q_w >> 1);
            (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_base_direction (
                .clk_i(clk_i),
                .rst_n_i(rst_n_i),
                .data0_i({{7{1'b0}}, prediction_base_w[query][1]}),
                .data1_i({{7{1'b0}}, f2_base_direction_flat_w[query]}),
                .select_i(f2_base_shadow_flat_w[query]),
                .data_o(base_direction_q_w)
            );
            assign initial_prediction_w = base_direction_q_w[0:0];
            assign decision_w[1:0] = {initial_prediction_w,initial_prediction_w};
            assign selected_provider_w[2:0] = 3'd0;
            genvar selection;
            for (selection=0; selection<4; selection=selection+1) begin : g_select_provider
                localparam [2:0] PROVIDER = selection+1;
                wire [7:0] prediction_pair_q_w;
                wire unused_prediction_pair_w = ^(prediction_pair_q_w >> 2);
                (* keep = "true", keep_hierarchy =
                    "yes" *) edrv32_cpu2_late_mux8 u_prediction_pair (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{6{1'b0}}, decision_w[2*selection +: 2]}),
                    .data1_i({{6{1'b0}}, {directions_w[selection],decision_w[2*selection+1]}}),
                    .select_i(hits_w[selection]),
                    .data_o(prediction_pair_q_w)
                );
                assign decision_w[2*(selection+1) +: 2] = prediction_pair_q_w[1:0];
                wire [7:0] provider_q_w;
                wire unused_provider_w = ^(provider_q_w >> 3);
                (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_provider (
                    .clk_i(clk_i),
                    .rst_n_i(rst_n_i),
                    .data0_i({{5{1'b0}}, selected_provider_w[3*selection +: 3]}),
                    .data1_i({{5{1'b0}}, PROVIDER}),
                    .select_i(hits_w[selection]),
                    .data_o(provider_q_w)
                );
                assign selected_provider_w[3*(selection+1) +: 3] = provider_q_w[2:0];
            end
            assign prediction_w = decision_w[9];
            assign alternate_w = decision_w[8];
            assign provider_w = selected_provider_w[14:12];
            assign f2_prediction_o[query] = prediction_flat_w[query];
            assign f2_alternate_o[query] = alternate_flat_w[query];
            assign f2_provider_o[3*query +: 3] = provider_flat_w[3*query +: 3];
            assign f2_indices_o[36*query +: 36] = f2_indices_flat_w[36*query +: 36];
            assign f2_tags_o[40*query +: 40] = f2_tags_flat_w[40*query +: 40];
            assign f2_base_indices_o[12*query +: 12] = f2_base_index_flat_w[12*query +: 12];
        end
    endgenerate
    generate
        wire [7:0] base_row0_q_w;
        wire unused_base_row0_w = ^(base_row0_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_base_row0 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, base_physical_w[1:0]}),
            .data1_i({{6{1'b0}}, base_physical_w[3:2]}),
            .select_i(base_parity_w[0]),
            .data_o(base_row0_q_w)
        );
        assign prediction_base_w[0] = base_row0_q_w[1:0];
    endgenerate

    generate
        wire [7:0] base_row1_q_w;
        wire unused_base_row1_w = ^(base_row1_q_w >> 2);
        (* keep = "true", keep_hierarchy = "yes" *) edrv32_cpu2_late_mux8 u_base_row1 (
            .clk_i(clk_i),
            .rst_n_i(rst_n_i),
            .data0_i({{6{1'b0}}, base_physical_w[3:2]}),
            .data1_i({{6{1'b0}}, base_physical_w[1:0]}),
            .select_i(base_parity_w[0]),
            .data_o(base_row1_q_w)
        );
        assign prediction_base_w[1] = base_row1_q_w[1:0];
    endgenerate

    assign unused_w = ^{f1_pc_i[31:21], f1_pc_i[1:0], base_parity_w[1]};
endmodule
