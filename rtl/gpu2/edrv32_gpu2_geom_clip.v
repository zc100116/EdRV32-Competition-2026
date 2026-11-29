// File: edrv32_gpu2_geom_clip.v
// Spec: gpu-v2-spec 2.5, ordered six-plane/user-plane clipping for points/lines/polygons.
// Description: Two field-addressed polygon banks, symmetric edge engine, final W rejection.
// Clock domain: clk_gpu. Metadata field7 is copied for originals and cleared for intersections.
module edrv32_gpu2_geom_clip (
    input wire clk_i,
    input wire rst_n_i,

    input wire host_write_i,
    output wire host_write_done_o,
    input wire [7:0] host_write_addr_i,
    input wire [127:0] host_write_data_i,
    input wire [7:0] host_read_addr_i,
    input wire host_read_valid_i,
    output wire host_read_accept_o,
    output wire host_read_valid_o,
    input wire host_read_ready_i,
    output wire [127:0] host_read_data_o,
    input wire start_valid_i,
    output wire start_ready_o,
    input wire [1:0] start_size_i,
    input wire start_user_i,
    output wire done_valid_o,
    input wire done_ready_i,
    output wire [3:0] done_count_o,
    output wire done_bank_o,
    output wire done_clipped_o,

    output wire math_valid_o,
    input wire math_ready_i,
    output wire [4:0] math_op_o,
    output wire [127:0] math_a_o,
    output wire [127:0] math_b_o,
    input wire math_valid_i,
    input wire [127:0] math_data_i
);
    localparam S_IDLE = 5'd0;
    localparam S_READ_A = 5'd1;
    localparam S_CAPTURE_A = 5'd2;
    localparam S_READ_B = 5'd3;
    localparam S_CAPTURE_B = 5'd4;
    localparam S_DISTANCE = 5'd5;
    localparam S_DISTANCE_WAIT = 5'd6;
    localparam S_CLASSIFY = 5'd7;
    localparam S_COPY_READ = 5'd8;
    localparam S_COPY_WRITE = 5'd9;
    localparam S_I_EDGE = 5'd10;
    localparam S_I_READ_A = 5'd11;
    localparam S_I_CAPTURE_A = 5'd12;
    localparam S_I_READ_B = 5'd13;
    localparam S_I_CAPTURE_B = 5'd14;
    localparam S_I_FIELD = 5'd15;
    localparam S_I_RESULT = 5'd16;
    localparam S_I_META = 5'd17;
    localparam S_ACTION_END = 5'd18;
    localparam S_EDGE_END = 5'd19;
    localparam S_PLANE_END = 5'd20;
    localparam S_W_READ = 5'd21;
    localparam S_W_CHECK = 5'd22;
    localparam S_DONE = 5'd23;
    localparam S_WAIT_A = 5'd24;
    localparam S_WAIT_B = 5'd25;
    localparam S_I_WAIT_A = 5'd26;
    localparam S_I_WAIT_B = 5'd27;
    localparam S_COPY_WAIT = 5'd28;
    localparam S_COPY_CAPTURE = 5'd29;
    localparam S_W_WAIT = 5'd30;
    localparam S_W_CAPTURE = 5'd31;
    localparam A_NONE = 2'd0;
    localparam A_COPY_A = 2'd1;
    localparam A_COPY_B = 2'd2;
    localparam A_INTERSECT = 2'd3;
    reg [4:0] state_r;
    reg [1:0] size_r;
    reg user_r;
    reg [2:0] plane_r;
    reg source_bank_r;
    reg [3:0] count_r;
    reg [3:0] output_count_r;
    reg [3:0] a_index_r;
    reg [3:0] b_index_r;
    reg [2:0] field_r;
    reg [1:0] action_r;
    reg [1:0] next_action_r;
    reg clipped_r;
    reg intersection_active_r;
    reg [127:0] a_r;
    reg [127:0] b_r;
    reg [31:0] da_r;
    reg [31:0] db_r;
    wire inside_a_w;
    wire inside_b_w;
    wire [31:0] distance_a_w;
    wire [31:0] distance_b_w;
    wire cross_w;
    wire host_w;
    reg [7:0] read_addr_w;
    reg [7:0] write_addr_w;
    reg write_enable_w;
    reg [127:0] write_data_w;
    // Retain the four-page mux boundary before the three-component mux.
    (* keep = "true" *) wire [127:0] read_data_w;
    wire [31:0] read_component_w;
    wire write_start_w;
    wire write_done_w;
    reg [1:0] write_phase_r;
    reg [1:0] host_read_phase_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] capture_a_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] capture_b_r;
    reg [31:0] component_a_w;
    reg [31:0] component_b_w;
    wire [31:0] signed_a_w;
    wire [31:0] signed_b_w;
    wire intersection_edge_ready_w;
    wire intersection_field_ready_w;
    wire intersection_valid_w;
    wire [127:0] intersection_data_w;
    wire intersection_math_valid_w;
    wire [4:0] intersection_math_op_w;
    wire [127:0] intersection_math_a_w;
    wire [127:0] intersection_math_b_w;
    assign start_ready_o = state_r == S_IDLE && host_read_phase_r == 0
        && write_phase_r == 0 && !host_write_i && !host_read_valid_i;
    assign done_valid_o = state_r == S_DONE;
    assign done_count_o = count_r;
    assign done_bank_o = source_bank_r;
    assign done_clipped_o = clipped_r;
    assign host_w = state_r == S_IDLE || state_r == S_DONE;
    assign host_read_data_o = b_r;
    assign host_read_accept_o = host_w && host_read_phase_r == 0 && host_read_valid_i;
    assign host_read_valid_o = host_read_phase_r == 3;
    assign host_write_done_o = host_w && write_done_w;
    assign write_start_w = write_enable_w && write_phase_r == 0;
    assign write_done_w = write_phase_r == 2;
    assign distance_a_w = plane_r == 3'd6 ? a_r[31:0] : da_r;
    assign distance_b_w = plane_r == 3'd6 ? b_r[31:0] : db_r;
    assign inside_a_w = !distance_a_w[31] || distance_a_w[30:0] == 0;
    assign inside_b_w = !distance_b_w[31] || distance_b_w[30:0] == 0;
    assign cross_w = inside_a_w != inside_b_w;
    assign signed_a_w = component_a_w ^ {plane_r[0], 31'b0};
    assign signed_b_w = component_b_w ^ {plane_r[0], 31'b0};
    assign math_valid_o = intersection_active_r ? intersection_math_valid_w
        : state_r == S_DISTANCE;
    assign math_op_o = intersection_active_r ? intersection_math_op_w : 5'd2;
    assign math_a_o = intersection_active_r ? intersection_math_a_w
        : {64'b0, b_r[127:96], a_r[127:96]};
    assign math_b_o = intersection_active_r ? intersection_math_b_w
        : {64'b0, signed_b_w, signed_a_w};
    always @(*) begin
        component_a_w = a_r[31:0];
        component_b_w = b_r[31:0];
    end
    always @(*) begin
        read_addr_w = host_read_addr_i;
        write_addr_w = host_write_addr_i;
        write_enable_w = host_w && host_write_i;
        write_data_w = host_write_data_i;
        case (state_r)
            S_READ_A, S_CAPTURE_A: read_addr_w = {
                source_bank_r, a_index_r, plane_r == 3'd6 ? 3'd6 : 3'd0};
            S_READ_B, S_CAPTURE_B: read_addr_w = {
                source_bank_r, b_index_r, plane_r == 3'd6 ? 3'd6 : 3'd0};
            S_COPY_READ, S_COPY_WRITE: begin
                read_addr_w = {source_bank_r,
                    action_r == A_COPY_A ? a_index_r : b_index_r, field_r};
                write_addr_w = {!source_bank_r, output_count_r, field_r};
                write_enable_w = state_r == S_COPY_WRITE;
                write_data_w = b_r;
            end
            S_I_READ_A, S_I_CAPTURE_A: read_addr_w = {source_bank_r, a_index_r, field_r};
            S_I_READ_B, S_I_CAPTURE_B: read_addr_w = {source_bank_r, b_index_r, field_r};
            S_I_RESULT: begin
                write_addr_w = {!source_bank_r, output_count_r, field_r};
                write_enable_w = intersection_valid_w;
                write_data_w = intersection_data_w;
            end
            S_I_META: begin
                write_addr_w = {!source_bank_r, output_count_r, 3'd7};
                write_enable_w = 1'b1;
                write_data_w = 128'b0;
            end
            S_W_READ, S_W_CHECK: read_addr_w = {source_bank_r, b_index_r, 3'd0};
            default: begin
                read_addr_w = host_read_addr_i;
            end
        endcase
    end
    genvar slice;
    genvar page;
    generate
        for (slice = 0; slice < 8; slice = slice + 1) begin : g_polygon
            (* keep = "true", syn_preserve = 1 *) reg [7:0] read_root_r;
            (* keep = "true", syn_preserve = 1 *) reg [7:0] write_root_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] read_page_r;
            (* keep = "true", syn_preserve = 1 *) reg write_root_enable_r;
            wire [63:0] page_data_w;
            reg [15:0] selected_data_w;
            // Free-running address copies avoid a shared 64-FF capture enable.
            always @(posedge clk_i) begin
                read_root_r <= read_addr_w;
                write_root_r <= write_addr_w;
                read_page_r <= read_root_r[7:6];
            end
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) write_root_enable_r <= 1'b0;
                else write_root_enable_r <= write_start_w;
            end
            always @(*) begin
                selected_data_w = page_data_w[15:0];
                case (read_page_r)
                    2'd0: selected_data_w = page_data_w[15:0];
                    2'd1: selected_data_w = page_data_w[31:16];
                    2'd2: selected_data_w = page_data_w[47:32];
                    2'd3: selected_data_w = page_data_w[63:48];
                    default: selected_data_w = page_data_w[15:0];
                endcase
            end
            assign read_data_w[slice*16 +: 16] = selected_data_w;
            for (page = 0; page < 4; page = page + 1) begin : g_page
                localparam [1:0] PAGE = page;
                (* keep = "true", syn_preserve = 1 *) reg [5:0] read_row_r;
                (* keep = "true", syn_preserve = 1 *) reg [5:0] write_row_r;
                (* keep = "true", syn_preserve = 1 *) reg write_enable_r;
                always @(posedge clk_i) begin
                    read_row_r <= read_root_r[5:0];
                    write_row_r <= write_root_r[5:0];
                end
                always @(posedge clk_i or negedge rst_n_i) begin
                    if (!rst_n_i) write_enable_r <= 1'b0;
                    else write_enable_r <= write_root_enable_r && write_root_r[7:6] == PAGE;
                end
                edrv32_ram_gpu2_geom_word16_64 u_word (
                    .clk_i(clk_i),
                    .wr_en_i(write_enable_r),
                    .wr_addr_i(write_row_r),
                    .wr_data_i(write_data_w[slice*16 +: 16]),
                    .rd_addr_i(read_row_r),
                    .rd_data_o(page_data_w[page*16 +: 16])
                );
            end
        end
    endgenerate
    genvar component_half;
    generate
        for (component_half = 0; component_half < 2;
            component_half = component_half + 1) begin : g_component
            (* keep = "true", syn_preserve = 1 *) reg [1:0] component_root_r;
            (* keep = "true", syn_preserve = 1 *) reg [1:0] component_leaf_r;
            reg [15:0] selected_w;
            always @(posedge clk_i) begin
                component_root_r <= state_r == S_READ_A || state_r == S_READ_B
                    ? plane_r[2:1] : 2'd0;
                component_leaf_r <= component_root_r;
            end
            always @(*) begin
                selected_w = read_data_w[component_half*16 +: 16];
                case (component_leaf_r)
                    2'd1: selected_w = read_data_w[32+component_half*16 +: 16];
                    2'd2: selected_w = read_data_w[64+component_half*16 +: 16];
                    default: selected_w = read_data_w[component_half*16 +: 16];
                endcase
            end
            assign read_component_w[component_half*16 +: 16] = selected_w;
        end
    endgenerate
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            host_read_phase_r <= 2'd0;
            write_phase_r <= 2'd0;
            capture_a_r <= 8'b0;
            capture_b_r <= 8'b0;
        end else begin
            if (host_read_accept_o) host_read_phase_r <= 2'd1;
            else if (host_read_phase_r == 1 || host_read_phase_r == 2)
                host_read_phase_r <= host_read_phase_r + 2'd1;
            else if (host_read_valid_o && host_read_ready_i) host_read_phase_r <= 2'd0;
            if (write_start_w) write_phase_r <= 2'd1;
            else if (write_phase_r == 1) write_phase_r <= 2'd2;
            else if (write_done_w) write_phase_r <= 2'd0;
            capture_a_r <= {8{state_r == S_WAIT_A || state_r == S_I_WAIT_A}};
            capture_b_r <= {8{state_r == S_WAIT_B || state_r == S_I_WAIT_B
                || state_r == S_COPY_WAIT || state_r == S_W_WAIT || host_read_phase_r == 1}};
        end
    end
    edrv32_gpu2_geom_intersect u_intersection (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .edge_valid_i(state_r == S_I_EDGE),
        .edge_ready_o(intersection_edge_ready_w),
        .edge_da_i(da_r),
        .edge_db_i(db_r),
        .field_valid_i(state_r == S_I_FIELD),
        .field_ready_o(intersection_field_ready_w),
        .field_a_i(a_r),
        .field_b_i(b_r),
        .field_last_i(field_r == 3'd6),
        .result_valid_o(intersection_valid_w),
        .result_ready_i(state_r == S_I_RESULT && write_done_w),
        .result_data_o(intersection_data_w),
        .math_valid_o(intersection_math_valid_w),
        .math_ready_i(math_ready_i),
        .math_op_o(intersection_math_op_w),
        .math_a_o(intersection_math_a_w),
        .math_b_o(intersection_math_b_w),
        .math_valid_i(math_valid_i && intersection_active_r),
        .math_data_i(math_data_i)
    );
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            state_r <= S_IDLE;
            plane_r <= 3'b0;
            source_bank_r <= 1'b0;
            count_r <= 4'b0;
            output_count_r <= 4'b0;
            a_index_r <= 4'b0;
            b_index_r <= 4'b0;
            field_r <= 3'b0;
            action_r <= A_NONE;
            next_action_r <= A_NONE;
            clipped_r <= 1'b0;
            intersection_active_r <= 1'b0;
        end else begin
            case (state_r)
                S_IDLE: begin
                    if (start_valid_i && start_ready_o) begin
                        plane_r <= 3'b0;
                        source_bank_r <= 1'b0;
                        count_r <= {2'b0, start_size_i};
                        output_count_r <= 4'b0;
                        a_index_r <= start_size_i == 2'd3 ? 4'd2 : 4'd0;
                        b_index_r <= start_size_i == 2'd2 ? 4'd1 : 4'd0;
                        clipped_r <= 1'b0;
                        state_r <= S_READ_A;
                    end
                end
                S_READ_A: state_r <= S_WAIT_A;
                S_WAIT_A: state_r <= S_CAPTURE_A;
                S_CAPTURE_A: state_r <= S_READ_B;
                S_READ_B: state_r <= S_WAIT_B;
                S_WAIT_B: state_r <= S_CAPTURE_B;
                S_CAPTURE_B: state_r <= plane_r == 3'd6 ? S_CLASSIFY : S_DISTANCE;
                S_DISTANCE: if (math_ready_i) state_r <= S_DISTANCE_WAIT;
                S_DISTANCE_WAIT: if (math_valid_i) state_r <= S_CLASSIFY;
                S_CLASSIFY: begin
                    field_r <= 3'b0;
                    next_action_r <= A_NONE;
                    if (!inside_a_w || !inside_b_w) clipped_r <= 1'b1;
                    if (size_r == 2'd1) begin
                        action_r <= A_COPY_B;
                        state_r <= inside_b_w ? S_COPY_READ : S_EDGE_END;
                    end else if (size_r == 2'd2) begin
                        if (!inside_a_w && !inside_b_w) state_r <= S_EDGE_END;
                        else if (inside_a_w) begin
                            action_r <= A_COPY_A;
                            next_action_r <= inside_b_w ? A_COPY_B : A_INTERSECT;
                            state_r <= S_COPY_READ;
                        end else begin
                            action_r <= A_INTERSECT;
                            next_action_r <= A_COPY_B;
                            intersection_active_r <= 1'b1;
                            state_r <= S_I_EDGE;
                        end
                    end else if (cross_w) begin
                        action_r <= A_INTERSECT;
                        next_action_r <= inside_b_w ? A_COPY_B : A_NONE;
                        intersection_active_r <= 1'b1;
                        state_r <= S_I_EDGE;
                    end else if (inside_b_w) begin
                        action_r <= A_COPY_B;
                        state_r <= S_COPY_READ;
                    end else state_r <= S_EDGE_END;
                end
                S_COPY_READ: state_r <= S_COPY_WAIT;
                S_COPY_WAIT: state_r <= S_COPY_CAPTURE;
                S_COPY_CAPTURE: state_r <= S_COPY_WRITE;
                S_COPY_WRITE: if (write_done_w) begin
                    field_r <= field_r + 3'd1;
                    state_r <= field_r == 3'd7 ? S_ACTION_END : S_COPY_READ;
                end
                S_I_EDGE: if (intersection_edge_ready_w) state_r <= S_I_READ_A;
                S_I_READ_A: state_r <= S_I_WAIT_A;
                S_I_WAIT_A: state_r <= S_I_CAPTURE_A;
                S_I_CAPTURE_A: state_r <= S_I_READ_B;
                S_I_READ_B: state_r <= S_I_WAIT_B;
                S_I_WAIT_B: state_r <= S_I_CAPTURE_B;
                S_I_CAPTURE_B: state_r <= S_I_FIELD;
                S_I_FIELD: if (intersection_field_ready_w) state_r <= S_I_RESULT;
                S_I_RESULT: begin
                    if (intersection_valid_w && write_done_w) begin
                        field_r <= field_r + 3'd1;
                        state_r <= field_r == 3'd6 ? S_I_META : S_I_READ_A;
                    end
                end
                S_I_META: if (write_done_w) begin
                    intersection_active_r <= 1'b0;
                    state_r <= S_ACTION_END;
                end
                S_ACTION_END: begin
                    output_count_r <= output_count_r + 4'd1;
                    field_r <= 3'b0;
                    action_r <= next_action_r;
                    next_action_r <= A_NONE;
                    if (next_action_r == A_INTERSECT) begin
                        intersection_active_r <= 1'b1;
                        state_r <= S_I_EDGE;
                    end else if (next_action_r != A_NONE) state_r <= S_COPY_READ;
                    else state_r <= S_EDGE_END;
                end
                S_EDGE_END: begin
                    a_index_r <= b_index_r;
                    b_index_r <= b_index_r + 4'd1;
                    state_r <= size_r != 2'd3 || b_index_r == count_r - 4'd1
                        ? S_PLANE_END : S_READ_A;
                end
                S_PLANE_END: begin
                    count_r <= output_count_r;
                    source_bank_r <= !source_bank_r;
                    output_count_r <= 4'b0;
                    a_index_r <= size_r == 2'd3 ? output_count_r - 4'd1 : 4'd0;
                    b_index_r <= size_r == 2'd2 ? 4'd1 : 4'd0;
                    plane_r <= plane_r + 3'd1;
                    if (output_count_r == 0) state_r <= S_DONE;
                    else if (plane_r == (user_r ? 3'd6 : 3'd5)) begin
                        b_index_r <= 4'd0;
                        state_r <= S_W_READ;
                    end else state_r <= S_READ_A;
                end
                S_W_READ: state_r <= S_W_WAIT;
                S_W_WAIT: state_r <= S_W_CAPTURE;
                S_W_CAPTURE: state_r <= S_W_CHECK;
                S_W_CHECK: begin
                    if (b_r[127] || b_r[126:96] == 0) begin
                        count_r <= 4'b0;
                        state_r <= S_DONE;
                    end else if (b_index_r == count_r - 4'd1) state_r <= S_DONE;
                    else begin
                        b_index_r <= b_index_r + 4'd1;
                        state_r <= S_W_READ;
                    end
                end
                S_DONE: if (done_ready_i) state_r <= S_IDLE;
                default: begin
                    state_r <= S_IDLE;
                end
            endcase
        end
    end
    wire [127:0] captured_data_w;
    assign captured_data_w = {read_data_w[127:32], read_component_w};
    integer capture_slice;
    always @(posedge clk_i) begin
        if (start_valid_i && start_ready_o) begin
            size_r <= start_size_i;
            user_r <= start_user_i;
        end
        for (capture_slice = 0; capture_slice < 8; capture_slice = capture_slice + 1) begin
            if (capture_a_r[capture_slice])
                a_r[capture_slice*16 +: 16] <= captured_data_w[capture_slice*16 +: 16];
            if (capture_b_r[capture_slice])
                b_r[capture_slice*16 +: 16] <= captured_data_w[capture_slice*16 +: 16];
        end
        if (state_r == S_CLASSIFY && plane_r == 3'd6) begin
            da_r <= a_r[31:0];
            db_r <= b_r[31:0];
        end
        if (state_r == S_DISTANCE_WAIT && math_valid_i) begin
            da_r <= math_data_i[31:0];
            db_r <= math_data_i[63:32];
        end
    end
endmodule
