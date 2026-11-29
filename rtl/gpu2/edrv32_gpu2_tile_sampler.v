// File: edrv32_gpu2_tile_sampler.v
// Spec: gpu-v2-spec 2.2/2.8, two-lane ordered texture sampling and G2-10.
// Description: Separate plan/address/cache credits cover native memory and arithmetic latency.
//              Two address/filter/mip lanes share one banked cache; sixty-four output tokens.
// Clock domain: clk_gpu.
module edrv32_gpu2_tile_sampler #(
    parameter MAX_TEXTURE_SIZE = 256,
    parameter TEXTURE_CACHE_KIB = 64
) (
    input wire clk_i,
    input wire rst_n_i,
    input wire config_valid_i,
    output wire config_ready_o,
    input wire [24:0] config_texture0_i,
    input wire [31:0] config_base0_i,
    input wire [24:0] config_texture1_i,
    input wire [31:0] config_base1_i,
    input wire sample_valid_i,
    output wire sample_ready_o,
    input wire sample_unit_i,
    input wire sample_row_i,
    input wire [15:0] sample_tag_i,
    input wire [57:0] sample_u_i,
    input wire [57:0] sample_v_i,
    input wire [19:0] sample_lambda_i,
    output wire result_valid_o,
    input wire result_ready_i,
    output wire result_unit_o,
    output wire result_row_o,
    output wire [15:0] result_tag_o,
    output wire [63:0] result_rgba_o,
    output wire arvalid_o,
    input wire arready_i,
    output wire [31:0] araddr_o,
    output wire [3:0] arlen_o,
    input wire rvalid_i,
    output wire rready_o,
    input wire [255:0] rdata_i,
    input wire [1:0] rresp_i,
    input wire rlast_i,
    input wire invalidate_valid_i,
    output wire invalidate_ready_o,
    output wire invalidate_done_o,
    input wire gpu_stop_i,
    output wire idle_o,
    output wire miss_o
);
    reg [24:0] config0_r;
    reg [24:0] config1_r;
    wire [25*(1+1)-1:0] config_w;
    wire config_fire_w;
    wire [1:0] base_ready_w;
    wire [1:0] base_done_w;
    reg [1:0] tables_r;
    reg [6:0] resident_r;
    reg [5:0] tail_r;
    reg [5:0] head_r;
    reg ready_r;
    reg result_valid_r;
    wire accept_w;
    wire result_pop_w;
    wire [6:0] next_resident_w;
    wire [5:0] read_head_w;
    wire [63:0] complete_w;
    wire [31:0] result_metadata_w;
    wire [31:0] result_words_w [0:1];
    reg [4:0] plan_reserved_r;
    wire [4:0] next_plan_reserved_w;
    reg plan_push_r;
    reg [5:0] input_token_r;
    reg input_unit_r;
    wire [28:0] input_uv_w [0:3];
    wire [28:0] delayed_uv_w [0:3];
    wire unused_mip_valid_w;
    wire mip_linear_w;
    wire mip_blend_w;
    wire [3:0] mip_level0_w;
    wire [3:0] mip_level1_w;
    wire [7:0] mip_fraction_w;
    wire [24:0] input_config_w;
    wire unused_plan_ready_w;
    wire plan_valid_w;
    wire [255:0] plan_uv_w;
    wire [95:0] plan_metadata_w;
    wire [31:0] plan_control_w;
    wire plan_pop_w;
    reg plan_second_r;
    wire [3:0] selected_level_w;
    wire launch_w;
    reg [4:0] batch_reserved_r;
    wire [4:0] next_batch_reserved_w;
    reg batch_ready_r;
    wire [32*(1+1)-1:0] base_w;
    wire [4*(1+1)-1:0] width_w;
    wire [4*(1+1)-1:0] height_w;
    reg query_valid_r;
    reg query_unit_r;
    reg [31:0] query_control_r;
    wire [28:0] query_uv_w [0:3];
    wire [24:0] query_config_w;
    wire [24:0] plan_config_w;
    wire [31:0] launch_control_w;
    reg [5:0] address_valid_r;
    wire [1:0] unused_address_valid_w;
    wire [127:0] addresses_w [0:1];
    wire [7:0] fraction_s_w [0:1];
    wire [7:0] fraction_t_w [0:1];
    wire [2:0] unused_address_format_w [0:1];
    wire [1:0] unused_address_linear_w;
    reg [3:0] position_r;
    wire [3:0] address_metadata_position_w;
    wire [3:0] filter_metadata_position_w;
    wire [31:0] address_control_w;
    wire unused_batch_ready_w;
    wire batch_valid_w;
    wire [255:0] batch_addresses_w;
    wire [95:0] batch_metadata_w;
    wire [31:0] batch_control_w;
    wire cache_request_ready_w;
    wire cache_accept_w;
    wire cache_response_valid_w;
    wire [255:0] cache_words_w;
    wire [7:0] unused_cache_mask_w;
    wire unused_cache_layout_w;
    wire unused_cache_idle_w;
    wire unused_descriptor_ready_w;
    wire descriptor_valid_w;
    wire [255:0] unused_descriptor_addresses_w;
    wire [95:0] descriptor_metadata_w;
    wire [31:0] descriptor_control_w;
    wire filter_fire_w;
    wire [31:0] decoded_w [0:7];
    wire [31:0] filter_words_w [0:1];
    wire [1:0] unused_filter_valid_w;
    reg [8:0] filter_valid_r;
    wire [31:0] filter_control_w;
    wire [31:0] first_mip_w [0:1];
    wire [31:0] delayed_filter_w [0:1];
    reg [31:0] mix_control_r;
    reg mix_launch_r;
    reg [3:0] mix_valid_r;
    reg [5:0] mix_token_r [0:3];
    wire [31:0] mixed_w [0:1];
    wire [1:0] unused_mix_valid_w;
    wire write_result_w;
    assign config_w[(0)*25 +: 25] = config0_r;
    assign config_w[(1)*25 +: 25] = config1_r;
    assign config_ready_o = &base_ready_w;
    assign config_fire_w = config_valid_i && config_ready_o;
    assign sample_ready_o = ready_r;
    assign accept_w = sample_valid_i && ready_r && !gpu_stop_i;
    assign result_valid_o = result_valid_r;
    assign result_pop_w = result_valid_r && result_ready_i;
    assign next_resident_w = resident_r + {6'b0,accept_w} - {6'b0,result_pop_w};
    assign next_plan_reserved_w = plan_reserved_r + {4'b0,accept_w} - {4'b0,plan_pop_w};
    assign next_batch_reserved_w = batch_reserved_r + {4'b0,launch_w} - {4'b0,cache_accept_w};
    assign read_head_w = head_r + {5'b0,result_pop_w};
    assign idle_o = resident_r == 7'b0;
    assign result_tag_o = result_metadata_w[15:0];
    assign result_row_o = result_metadata_w[16];
    assign result_unit_o = result_metadata_w[17];
    assign result_rgba_o = {result_words_w[1],result_words_w[0]};
    assign input_config_w = config_w[(sample_unit_i)*25 +: 25];
    assign input_uv_w[0] = sample_u_i[28:0];
    assign input_uv_w[1] = sample_v_i[28:0];
    assign input_uv_w[2] = sample_u_i[57:29];
    assign input_uv_w[3] = sample_v_i[57:29];
    assign plan_control_w = plan_metadata_w[31:0];
    assign plan_config_w = config_w[(plan_control_w[6])*25 +: 25];
    assign selected_level_w = plan_second_r ? plan_control_w[16:13] : plan_control_w[12:9];
    assign launch_w = plan_valid_w && batch_ready_r && (&tables_r) && !gpu_stop_i;
    assign plan_pop_w = launch_w && (!plan_control_w[8] || plan_second_r);
    assign query_config_w = config_w[(query_unit_r)*25 +: 25];
    assign launch_control_w = {9'b0,plan_control_w[7],plan_config_w[6:4],
        plan_config_w[3:1],plan_control_w[24:17],plan_control_w[8],
        plan_second_r,plan_control_w[5:0]};
    assign address_metadata_position_w = position_r - 4'd5;
    assign filter_metadata_position_w = position_r - 4'd8;
    assign batch_control_w = batch_metadata_w[63:32];
    assign cache_accept_w = batch_valid_w && cache_request_ready_w;
    assign descriptor_control_w = descriptor_metadata_w[63:32];
    assign filter_fire_w = cache_response_valid_w && descriptor_valid_w && !gpu_stop_i;
    assign write_result_w = mix_valid_r[3] && !gpu_stop_i;
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) begin
            tables_r <= 2'b0; resident_r <= 7'b0; tail_r <= 6'b0; head_r <= 6'b0;
            ready_r <= 1'b0; result_valid_r <= 1'b0; plan_reserved_r <= 5'b0;
            plan_push_r <= 1'b0; plan_second_r <= 1'b0; batch_reserved_r <= 5'b0;
            batch_ready_r <= 1'b0; query_valid_r <= 1'b0; address_valid_r <= 6'b0;
            filter_valid_r <= 9'b0; mix_launch_r <= 1'b0; mix_valid_r <= 4'b0;
        end else if (gpu_stop_i) begin
            tables_r <= 2'b0; resident_r <= 7'b0; tail_r <= 6'b0; head_r <= 6'b0;
            ready_r <= 1'b0; result_valid_r <= 1'b0; plan_reserved_r <= 5'b0;
            plan_push_r <= 1'b0; plan_second_r <= 1'b0; batch_reserved_r <= 5'b0;
            batch_ready_r <= 1'b0; query_valid_r <= 1'b0; address_valid_r <= 6'b0;
            filter_valid_r <= 9'b0; mix_launch_r <= 1'b0; mix_valid_r <= 4'b0;
        end else begin
            if (config_fire_w) tables_r <= 2'b0; else tables_r <= tables_r | base_done_w;
            resident_r <= next_resident_w;
            plan_reserved_r <= next_plan_reserved_w;
            batch_reserved_r <= next_batch_reserved_w;
            ready_r <= next_resident_w < 7'd64 && next_plan_reserved_w < 5'd16 &&
                (&tables_r) && !config_fire_w;
            batch_ready_r <= next_batch_reserved_w < 5'd16;
            if (accept_w) tail_r <= tail_r + 6'd1;
            if (result_pop_w) head_r <= head_r + 6'd1;
            if (!result_valid_r || result_pop_w) result_valid_r <= complete_w[read_head_w];
            plan_push_r <= accept_w;
            if (launch_w) plan_second_r <= plan_control_w[8] && !plan_second_r;
            query_valid_r <= launch_w;
            address_valid_r <= {address_valid_r[4:0],query_valid_r};
            filter_valid_r <= {filter_valid_r[7:0],filter_fire_w};
            mix_launch_r <= filter_valid_r[8] && (!filter_control_w[7] || filter_control_w[6]);
            mix_valid_r <= {mix_valid_r[2:0],mix_launch_r};
        end
    end
    always @(posedge clk_i or negedge rst_n_i) begin
        if (!rst_n_i) position_r <= 4'b0;
        else position_r <= position_r + 4'd1;
    end
    integer stage;
    always @(posedge clk_i) begin
        if (config_fire_w) begin config0_r <= config_texture0_i; config1_r <= config_texture1_i; end
        input_token_r <= tail_r;
        input_unit_r <= sample_unit_i;
        if (launch_w) begin
            query_unit_r <= plan_control_w[6];
            query_control_r <= launch_control_w;
        end
        mix_control_r <= filter_control_w;
        mix_token_r[0] <= mix_control_r[5:0];
        for (stage = 1; stage < 4; stage = stage+1)
            mix_token_r[stage] <= mix_token_r[stage-1];
    end
    edrv32_gpu2_tile_mip u_mip (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(accept_w),
        .lambda_i(sample_lambda_i),
        .min_filter_i(input_config_w[21:19]),
        .mag_filter_i(input_config_w[22]),
        .last_level_i(input_config_w[18:15]),
        .valid_o(unused_mip_valid_w),
        .linear_o(mip_linear_w),
        .blend_o(mip_blend_w),
        .level0_o(mip_level0_w),
        .level1_o(mip_level1_w),
        .fraction_o(mip_fraction_w)
    );
    edrv32_gpu2_tile_sample_batches u_plans (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .push_valid_i(plan_push_r),
        .push_ready_o(unused_plan_ready_w),
        .push_addresses_i({128'b0,3'b0,delayed_uv_w[3],3'b0,delayed_uv_w[2],3'b0,
            delayed_uv_w[1],3'b0,delayed_uv_w[0]}),
        .push_metadata_i({71'b0,mip_fraction_w,mip_level1_w,mip_level0_w,mip_blend_w,
            mip_linear_w,input_unit_r,input_token_r}),
        .pop_valid_o(plan_valid_w),
        .pop_ready_i(plan_pop_w),
        .pop_addresses_o(plan_uv_w),
        .pop_metadata_o(plan_metadata_w),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_ram_gpu2_tile_16x32 u_address_control (
        .clk_i(clk_i),
        .wr_en_i(1'b1),
        .wr_addr_i(position_r),
        .wr_data_i(query_control_r),
        .rd_en_i(1'b1),
        .rd_addr_i(address_metadata_position_w),
        .rd_data_o(address_control_w)
    );
    edrv32_gpu2_tile_sample_batches u_batches (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .push_valid_i(address_valid_r[5]),
        .push_ready_o(unused_batch_ready_w),
        .push_addresses_i({addresses_w[1],addresses_w[0]}),
        .push_metadata_i({32'b0,address_control_w,fraction_t_w[1],fraction_s_w[1],
            fraction_t_w[0],fraction_s_w[0]}),
        .pop_valid_o(batch_valid_w),
        .pop_ready_i(cache_request_ready_w),
        .pop_addresses_o(batch_addresses_w),
        .pop_metadata_o(batch_metadata_w),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_sample_batches u_descriptors (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .push_valid_i(cache_accept_w),
        .push_ready_o(unused_descriptor_ready_w),
        .push_addresses_i(256'b0),
        .push_metadata_i(batch_metadata_w),
        .pop_valid_o(descriptor_valid_w),
        .pop_ready_i(cache_response_valid_w),
        .pop_addresses_o(unused_descriptor_addresses_w),
        .pop_metadata_o(descriptor_metadata_w),
        .gpu_stop_i(gpu_stop_i)
    );
    edrv32_gpu2_tile_cache #(
        .CACHE_KIB(TEXTURE_CACHE_KIB)
    ) u_cache (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .request_valid_i(batch_valid_w),
        .request_ready_o(cache_request_ready_w),
        .request_addresses_i(batch_addresses_w),
        .request_mask_i(batch_control_w[22] ? 8'hff : 8'h11),
        .request_layout_i(batch_control_w[18:16] == 3'd3 || batch_control_w[18:16] == 3'd4),
        .response_valid_o(cache_response_valid_w),
        .response_ready_i(descriptor_valid_w),
        .response_words_o(cache_words_w),
        .response_mask_o(unused_cache_mask_w),
        .response_layout_o(unused_cache_layout_w),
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
        .idle_o(unused_cache_idle_w),
        .miss_o(miss_o)
    );
    edrv32_ram_gpu2_tile_16x32 u_filter_control (
        .clk_i(clk_i),
        .wr_en_i(1'b1),
        .wr_addr_i(position_r),
        .wr_data_i(descriptor_control_w),
        .rd_en_i(1'b1),
        .rd_addr_i(filter_metadata_position_w),
        .rd_data_o(filter_control_w)
    );
    edrv32_ram_gpu2_tile_64x32 u_result_metadata (
        .clk_i(clk_i),
        .wr_en_i(accept_w),
        .wr_addr_i(tail_r),
        .wr_data_i({14'b0,sample_unit_i,sample_row_i,sample_tag_i}),
        .rd_en_i(1'b1),
        .rd_addr_i(read_head_w),
        .rd_data_o(result_metadata_w)
    );
    genvar unit_index;
    genvar component;
    genvar lane;
    genvar tap;
    genvar token;
    generate
        for (unit_index = 0; unit_index < 2; unit_index = unit_index+1) begin : g_bases
            wire [24:0] initial_config_w;
            wire [31:0] initial_base_w;
            assign initial_config_w = unit_index == 0 ? config_texture0_i : config_texture1_i;
            assign initial_base_w = unit_index == 0 ? config_base0_i : config_base1_i;
            wire unused_w;
            assign unused_w = ^initial_config_w[24:19] ^ ^initial_config_w[6:4] ^
                initial_config_w[0];
    edrv32_gpu2_tile_mip_bases u_bases (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .config_valid_i(config_fire_w),
        .config_ready_o(base_ready_w[unit_index]),
        .base_i(initial_base_w),
        .log_width_i(initial_config_w[10:7]),
        .log_height_i(initial_config_w[14:11]),
        .last_level_i(initial_config_w[18:15]),
        .format_i(initial_config_w[3:1]),
        .config_done_o(base_done_w[unit_index]),
        .level_i(selected_level_w),
        .level_base_o(base_w[(unit_index)*32 +: 32]),
        .level_log_width_o(width_w[(unit_index)*4 +: 4]),
        .level_log_height_o(height_w[(unit_index)*4 +: 4]),
        .gpu_stop_i(gpu_stop_i)
    );
        end
        for (component = 0; component < 4; component = component+1) begin : g_uv
            reg [28:0] delayed_r;
            reg [28:0] query_r;
            wire [31:0] plan_word_w;
            assign plan_word_w = plan_uv_w[component*32 +: 32];
            assign delayed_uv_w[component] = delayed_r;
            assign query_uv_w[component] = query_r;
            always @(posedge clk_i) begin
                delayed_r <= input_uv_w[component];
                if (launch_w) query_r <= plan_word_w[28:0];
            end
            wire unused_w;
            assign unused_w = ^plan_word_w[31:29];
        end
        for (lane = 0; lane < 2; lane = lane+1) begin : g_lane
    edrv32_gpu2_tile_texture_address #(
        .MAX_TEXTURE_SIZE(MAX_TEXTURE_SIZE)
    ) u_address (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(1'b1),
        .u_i(query_uv_w[lane*2]),
        .v_i(query_uv_w[lane*2+1]),
        .level_base_i(base_w[(query_unit_r)*32 +: 32]),
        .level_log_width_i(width_w[(query_unit_r)*4 +: 4]),
        .level_log_height_i(height_w[(query_unit_r)*4 +: 4]),
        .format_i(query_config_w[3:1]),
        .clamp_s_i(query_config_w[23]),
        .clamp_t_i(query_config_w[24]),
        .linear_i(query_control_r[22]),
        .valid_o(unused_address_valid_w[lane]),
        .addresses_o(addresses_w[lane]),
        .fraction_s_o(fraction_s_w[lane]),
        .fraction_t_o(fraction_t_w[lane]),
        .format_o(unused_address_format_w[lane]),
        .linear_o(unused_address_linear_w[lane])
    );
    edrv32_gpu2_tile_filter u_filter (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(1'b1),
        .taps_i({decoded_w[lane*4+3],decoded_w[lane*4+2],decoded_w[lane*4+1],decoded_w[lane*4]}),
        .fraction_x_i(lane == 0 ? descriptor_metadata_w[7:0] : descriptor_metadata_w[23:16]),
        .fraction_y_i(lane == 0 ? descriptor_metadata_w[15:8] : descriptor_metadata_w[31:24]),
        .valid_o(unused_filter_valid_w[lane]),
        .rgba_o(filter_words_w[lane])
    );
    edrv32_ram_gpu2_tile_64x32 u_first_mip (
        .clk_i(clk_i),
        .wr_en_i(filter_valid_r[8] && filter_control_w[7] && !filter_control_w[6]),
        .wr_addr_i(filter_control_w[5:0]),
        .wr_data_i(filter_words_w[lane]),
        .rd_en_i(1'b1),
        .rd_addr_i(filter_control_w[5:0]),
        .rd_data_o(first_mip_w[lane])
    );
            reg [31:0] color_r;
            assign delayed_filter_w[lane] = color_r;
            always @(posedge clk_i) color_r <= filter_words_w[lane];
    edrv32_gpu2_tile_mip_mix u_mix (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(1'b1),
        .color0_i(mix_control_r[7] ? first_mip_w[lane] : delayed_filter_w[lane]),
        .color1_i(delayed_filter_w[lane]),
        .fraction_i(mix_control_r[7] ? mix_control_r[15:8] : 8'b0),
        .valid_o(unused_mix_valid_w[lane]),
        .color_o(mixed_w[lane])
    );
    edrv32_ram_gpu2_tile_64x32 u_result (
        .clk_i(clk_i),
        .wr_en_i(write_result_w),
        .wr_addr_i(mix_token_r[3]),
        .wr_data_i(mixed_w[lane]),
        .rd_en_i(1'b1),
        .rd_addr_i(read_head_w),
        .rd_data_o(result_words_w[lane])
    );
        end
        for (tap = 0; tap < 8; tap = tap+1) begin : g_decode
    edrv32_gpu2_tile_decode u_decode (
        .texel_i(cache_words_w[tap*32 +: 32]),
        .format_i(descriptor_control_w[18:16]),
        .base_format_i(descriptor_control_w[21:19]),
        .rgba_o(decoded_w[tap])
    );
        end
        for (token = 0; token < 64; token = token+1) begin : g_token
            reg complete_r;
            assign complete_w[token] = complete_r;
            always @(posedge clk_i or negedge rst_n_i) begin
                if (!rst_n_i) complete_r <= 1'b0;
                else if (gpu_stop_i) complete_r <= 1'b0;
                else if (write_result_w && mix_token_r[3] == token) complete_r <= 1'b1;
                else if (result_pop_w && head_r == token) complete_r <= 1'b0;
            end
        end
    endgenerate
    wire unused_w;
    assign unused_w = unused_mip_valid_w ^ unused_plan_ready_w ^ unused_batch_ready_w ^
        unused_descriptor_ready_w ^ ^unused_descriptor_addresses_w ^ ^unused_cache_mask_w ^
        unused_cache_layout_w ^ unused_cache_idle_w ^ ^unused_address_valid_w ^
        ^unused_filter_valid_w ^ ^unused_mix_valid_w ^ ^unused_address_linear_w ^
        ^unused_address_format_w[0] ^ ^unused_address_format_w[1] ^
        ^plan_uv_w[255:128] ^ ^plan_metadata_w[95:25] ^ ^batch_metadata_w[95:64] ^
        ^descriptor_metadata_w[95:64] ^ ^result_metadata_w[31:18] ^
        ^filter_control_w[31:16] ^ ^mix_control_r[31:16] ^ mix_control_r[6] ^
        ^batch_control_w[31:23] ^ ^batch_control_w[21:19] ^ ^batch_control_w[15:0] ^
        ^input_config_w[24:23] ^ ^input_config_w[14:0] ^ ^plan_control_w[31:25] ^
        ^query_config_w[22:4] ^ query_config_w[0] ^ ^plan_config_w[24:7] ^ plan_config_w[0];
endmodule
