// File: edrv32_gpu2_geom_math.v
// Spec: gpu-v2-spec 2.4; G2-07 native arithmetic and unique RF writeback schedule.
// Description: Shared vec4/DP/SFU plus three-edge MOV/MIN/MAX/SELECT path.
// Clock domain: clk_gpu. Static scheduling guarantees at most one completion per edge.
module edrv32_gpu2_geom_math (
    input wire clk_i,
    input wire rst_n_i,

    input wire req_valid_i,
    output wire req_ready_o,
    input wire [4:0] req_op_i,
    input wire [4:0] native_op_i,
    input wire [1:0] sfu_op_i,
    input wire [31:0] sfu_data_i,
    input wire [127:0] req_a_i,
    input wire [127:0] req_b_i,
    input wire [127:0] req_c_i,
    input wire [13:0] req_tag_i,
    input wire req_owner_i,

    output wire resp_valid_o,
    output wire [127:0] resp_data_o,
    output wire [13:0] resp_tag_o,
    output wire phase_ready_o,
    output wire vector_ready_o,
    output wire background_vec_valid_o,
    output wire [127:0] background_vec_data_o,
    output wire [13:0] background_vec_tag_o,
    output wire background_rcp_valid_o,
    output wire [31:0] background_rcp_data_o,
    output wire [13:0] background_rcp_tag_o
);
    wire vector_ready_w;
    wire sfu_ready_w;
    wire is_sfu_w;
    wire is_vector_w;
    wire is_short_w;
    wire accept_w;
    wire [1:0] vector_op_w;
    wire [127:0] vector_a_w;
    wire [127:0] vector_b_w;
    wire [127:0] vector_c_w;
    wire vec_valid_w;
    wire dp_valid_w;
    wire [127:0] vec_data_w;
    wire [31:0] dp_data_w;
    assign is_sfu_w = req_op_i >= 5'd10 && req_op_i <= 5'd13;
    assign is_vector_w = req_op_i == 5'd2 || req_op_i == 5'd3
        || req_op_i == 5'd4 || req_op_i == 5'd8 || req_op_i == 5'd9;
    assign is_short_w = !is_sfu_w && !is_vector_w;
    assign req_ready_o = is_sfu_w ? sfu_ready_w : is_vector_w ? vector_ready_w : 1'b1;
    assign accept_w = req_valid_i && req_ready_o;
    assign phase_ready_o = sfu_ready_w;
    assign vector_ready_o = vector_ready_w;
    assign vector_op_w = native_op_i == 5'd8 ? 2'd2 : native_op_i == 5'd9 ? 2'd3
        : native_op_i == 5'd3 ? 2'd0 : 2'd1;
    assign vector_a_w = native_op_i == 5'd2 ? {4{32'h3f800000}} : req_a_i;
    assign vector_b_w = native_op_i == 5'd2 ? req_a_i : req_b_i;
    assign vector_c_w = native_op_i == 5'd2 ? req_b_i : req_c_i;
    edrv32_gpu2_fp32 u_vector (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .req_valid_i(req_valid_i && is_vector_w),
        .req_ready_o(vector_ready_w),
        .req_op_i(vector_op_w),
        .req_a_i(vector_a_w),
        .req_b_i(vector_b_w),
        .req_c_i(vector_c_w),
        .vec_valid_o(vec_valid_w),
        .vec_ready_i(1'b1),
        .vec_data_o(vec_data_w),
        .dp_valid_o(dp_valid_w),
        .dp_ready_i(1'b1),
        .dp_data_o(dp_data_w)
    );
    reg [14:0] tag_r [0:15];
    integer stage;
    always @(posedge clk_i) begin
        tag_r[0] <= {req_owner_i, req_tag_i};
        for (stage = 1; stage < 16; stage = stage + 1) begin
            tag_r[stage] <= tag_r[stage-1];
        end
    end
    wire sfu0_valid_w;
    wire sfu1_valid_w;
    wire [31:0] sfu0_data_w;
    wire [31:0] sfu1_data_w;
    wire [4:0] sfu0_id_w;
    wire [4:0] sfu1_id_w;
    wire [31:0] unused_seed_w;
    reg [4:0] sfu_allocate_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) sfu_allocate_r <= 5'b0;
        else if (accept_w && is_sfu_w) sfu_allocate_r <= sfu_allocate_r + 5'd1;
    end
    edrv32_gpu2_sfu u_sfu (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .req_valid_i(req_valid_i && is_sfu_w),
        .req_ready_o(sfu_ready_w),
        .req_op_i(sfu_op_i),
        .req_data_i(sfu_data_i),
        .req_tag_i(sfu_allocate_r),
        .resp0_valid_o(sfu0_valid_w),
        .resp0_ready_i(1'b1),
        .resp0_data_o(sfu0_data_w),
        .resp0_tag_o(sfu0_id_w),
        .resp1_valid_o(sfu1_valid_w),
        .resp1_ready_i(1'b1),
        .resp1_data_o(sfu1_data_w),
        .resp1_tag_o(sfu1_id_w),
        .setup_en_i(1'b0),
        .setup_index_i(6'b0),
        .setup_seed_o(unused_seed_w)
    );
    wire [15:0] sfu0_tag_w;
    wire [15:0] sfu1_tag_w;
    wire unused_tag_padding_w;
    assign unused_tag_padding_w = ^{sfu0_tag_w[15], sfu1_tag_w[15]};
    edrv32_ram_gpu2_sfu_word16 u_sfu_tag0 (
        .clk_i(clk_i),
        .wr_en_i(accept_w && is_sfu_w),
        .wr_addr_i(sfu_allocate_r),
        .wr_data_i({1'b0, req_owner_i, req_tag_i}),
        .rd_addr_i(sfu0_id_w),
        .rd_data_o(sfu0_tag_w)
    );
    edrv32_ram_gpu2_sfu_word16 u_sfu_tag1 (
        .clk_i(clk_i),
        .wr_en_i(accept_w && is_sfu_w),
        .wr_addr_i(sfu_allocate_r),
        .wr_data_i({1'b0, req_owner_i, req_tag_i}),
        .rd_addr_i(sfu1_id_w),
        .rd_data_o(sfu1_tag_w)
    );
    reg [2:0] short_valid_r;
    wire [127:0] short_data_w;
    reg [127:0] short_s2_r;
    reg [127:0] short_s3_r;
    reg short_minmax_r;
    (* keep = "true", syn_preserve = 1 *) reg [7:0] short_nan_r;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) short_valid_r <= 3'b0;
        else short_valid_r <= {short_valid_r[1:0], accept_w && is_short_w};
    end
    integer short_lane;
    always @(posedge clk_i) begin
        short_minmax_r <= native_op_i == 5'd5 || native_op_i == 5'd6;
        short_s2_r <= short_data_w;
        for (short_lane = 0; short_lane < 4; short_lane = short_lane + 1) begin
            // Classify after total-order selection, then terminate each flag at 16 bits.
            short_nan_r[short_lane*2 +: 2] <= {2{short_minmax_r
                && short_data_w[short_lane*32 +: 31] > 31'h7f800000}};
            short_s3_r[short_lane*32 +: 16] <= short_nan_r[short_lane*2]
                ? 16'h0000 : short_s2_r[short_lane*32 +: 16];
            short_s3_r[short_lane*32+16 +: 16] <= short_nan_r[short_lane*2+1]
                ? 16'h7fc0 : short_s2_r[short_lane*32+16 +: 16];
        end
    end
    genvar lane;
    generate
        for (lane = 0; lane < 4; lane = lane + 1) begin : g_short
            wire [31:0] a_w;
            wire [31:0] b_w;
            wire [31:0] c_w;
            wire [31:0] key_a_w;
            wire [31:0] key_b_w;
            reg [31:0] s1_data_r;
            assign a_w = req_a_i[lane*32 +: 32];
            assign b_w = req_b_i[lane*32 +: 32];
            assign c_w = req_c_i[lane*32 +: 32];
            assign key_a_w = a_w[31] ? ~a_w : {1'b1, a_w[30:0]};
            assign key_b_w = b_w[31] ? ~b_w : {1'b1, b_w[30:0]};
            always @(posedge clk_i) begin
                case (native_op_i)
                    5'd5: s1_data_r <= key_a_w < key_b_w ? a_w : b_w;
                    5'd6: s1_data_r <= key_a_w > key_b_w ? a_w : b_w;
                    5'd7: s1_data_r <= a_w[31] ? c_w : b_w;
                    default: s1_data_r <= b_w;
                endcase
            end
            assign short_data_w[lane*32 +: 32] = s1_data_r;
        end
    endgenerate
    wire vertex_vec_w;
    wire vertex_dp_w;
    wire vertex_short_w;
    wire vertex_sfu0_w;
    wire vertex_sfu1_w;
    assign vertex_vec_w = vec_valid_w && !tag_r[11][14];
    assign vertex_dp_w = dp_valid_w && !tag_r[15][14];
    assign vertex_short_w = short_valid_r[2] && !tag_r[2][14];
    assign vertex_sfu0_w = sfu0_valid_w && !sfu0_tag_w[14];
    assign vertex_sfu1_w = sfu1_valid_w && !sfu1_tag_w[14];
    assign resp_valid_o = vertex_vec_w || vertex_dp_w || vertex_short_w
        || vertex_sfu0_w || vertex_sfu1_w;
    assign resp_data_o = vertex_vec_w ? vec_data_w : vertex_dp_w ? {96'b0, dp_data_w}
        : vertex_short_w ? short_s3_r : vertex_sfu0_w ? {4{sfu0_data_w}}
        : {4{sfu1_data_w}};
    assign resp_tag_o = vertex_vec_w ? tag_r[11][13:0] : vertex_dp_w ? tag_r[15][13:0]
        : vertex_short_w ? tag_r[2][13:0] : vertex_sfu0_w ? sfu0_tag_w[13:0]
        : sfu1_tag_w[13:0];
    assign background_vec_valid_o = vec_valid_w && tag_r[11][14];
    assign background_vec_data_o = vec_data_w;
    assign background_vec_tag_o = tag_r[11][13:0];
    assign background_rcp_valid_o = (sfu0_valid_w && sfu0_tag_w[14])
        || (sfu1_valid_w && sfu1_tag_w[14]);
    assign background_rcp_data_o = sfu0_valid_w && sfu0_tag_w[14] ? sfu0_data_w : sfu1_data_w;
    assign background_rcp_tag_o = sfu0_valid_w && sfu0_tag_w[14]
        ? sfu0_tag_w[13:0] : sfu1_tag_w[13:0];
endmodule
