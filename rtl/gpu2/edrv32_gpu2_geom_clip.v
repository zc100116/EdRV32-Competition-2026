// File: edrv32_gpu2_geom_clip.v
// Spec: gpu-v2-spec 2.5, ordered six-plane/user-plane clipping for points/lines/polygons.
// Description: Two field-addressed polygon banks, symmetric edge engine, final W rejection.
// Clock domain: clk_gpu. Metadata field7 is copied for originals and cleared for intersections.
module edrv32_gpu2_geom_clip (
    input wire clk_i,
    input wire rst_n_i,

    input wire host_write_i,
    input wire [7:0] host_write_addr_i,
    input wire [127:0] host_write_data_i,
    input wire [7:0] host_read_addr_i,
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
    wire cross_w;
    wire host_w;
    reg [7:0] read_addr_w;
    reg [7:0] write_addr_w;
    reg write_enable_w;
    reg [127:0] write_data_w;
    wire [127:0] read_data_w;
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
    assign start_ready_o = state_r == S_IDLE;
    assign done_valid_o = state_r == S_DONE;
    assign done_count_o = count_r;
    assign done_bank_o = source_bank_r;
    assign done_clipped_o = clipped_r;
    assign host_w = state_r == S_IDLE || state_r == S_DONE;
    assign host_read_data_o = read_data_w;
    assign inside_a_w = !da_r[31] || da_r[30:0] == 0;
    assign inside_b_w = !db_r[31] || db_r[30:0] == 0;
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
        case (plane_r[2:1])
            2'd0: begin
                component_a_w = a_r[31:0];
                component_b_w = b_r[31:0];
            end
            2'd1: begin
                component_a_w = a_r[63:32];
                component_b_w = b_r[63:32];
            end
            2'd2: begin
                component_a_w = a_r[95:64];
                component_b_w = b_r[95:64];
            end
            default: begin
                component_a_w = a_r[31:0];
                component_b_w = b_r[31:0];
            end
        endcase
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
    generate
        for (slice = 0; slice < 8; slice = slice + 1) begin : g_polygon
            edrv32_ram_gpu2_geom_word16_256 u_word (
                .clk_i(clk_i),
                .wr_en_i(write_enable_w),
                .wr_addr_i(write_addr_w),
                .wr_data_i(write_data_w[slice*16 +: 16]),
                .rd_addr_i(read_addr_w),
                .rd_data_o(read_data_w[slice*16 +: 16])
            );
        end
    endgenerate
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
        .result_ready_i(state_r == S_I_RESULT),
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
                    if (start_valid_i) begin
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
                S_READ_A: state_r <= S_CAPTURE_A;
                S_CAPTURE_A: state_r <= S_READ_B;
                S_READ_B: state_r <= S_CAPTURE_B;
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
                S_COPY_READ: state_r <= S_COPY_WRITE;
                S_COPY_WRITE: begin
                    field_r <= field_r + 3'd1;
                    state_r <= field_r == 3'd7 ? S_ACTION_END : S_COPY_READ;
                end
                S_I_EDGE: if (intersection_edge_ready_w) state_r <= S_I_READ_A;
                S_I_READ_A: state_r <= S_I_CAPTURE_A;
                S_I_CAPTURE_A: state_r <= S_I_READ_B;
                S_I_READ_B: state_r <= S_I_CAPTURE_B;
                S_I_CAPTURE_B: state_r <= S_I_FIELD;
                S_I_FIELD: if (intersection_field_ready_w) state_r <= S_I_RESULT;
                S_I_RESULT: begin
                    if (intersection_valid_w) begin
                        field_r <= field_r + 3'd1;
                        state_r <= field_r == 3'd6 ? S_I_META : S_I_READ_A;
                    end
                end
                S_I_META: begin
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
                S_W_READ: state_r <= S_W_CHECK;
                S_W_CHECK: begin
                    if (read_data_w[127] || read_data_w[126:96] == 0) begin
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
    always @(posedge clk_i) begin
        if (start_valid_i && start_ready_o) begin
            size_r <= start_size_i;
            user_r <= start_user_i;
        end
        if (state_r == S_CAPTURE_A || state_r == S_I_CAPTURE_A) a_r <= read_data_w;
        if (state_r == S_CAPTURE_B || state_r == S_I_CAPTURE_B || state_r == S_COPY_READ)
            b_r <= read_data_w;
        if (state_r == S_CAPTURE_A && plane_r == 3'd6) da_r <= read_data_w[31:0];
        if (state_r == S_CAPTURE_B && plane_r == 3'd6) db_r <= read_data_w[31:0];
        if (state_r == S_DISTANCE_WAIT && math_valid_i) begin
            da_r <= math_data_i[31:0];
            db_r <= math_data_i[63:32];
        end
    end
endmodule
