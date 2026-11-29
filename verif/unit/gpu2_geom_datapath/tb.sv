// File: tb.sv
// Spec: gpu-v2-spec 2.4/2.5; VT04/07.
// Description: Read independent model vectors and compare all output words.
// Clock domain: clk_gpu.
module tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0;
    integer mode = 0;
    reg direct_valid = 0;
    reg [4:0] direct_op;
    reg [127:0] direct_a;
    reg [127:0] direct_b;
    reg [127:0] direct_c;
    wire math_ready;
    wire math_valid;
    wire [127:0] math_data;
    wire [13:0] math_tag;
    reg parallel_enable = 0;
    reg parallel_native_valid = 0;
    reg parallel_sfu_valid = 0;
    reg [13:0] parallel_native_tag;
    wire parallel_phase_ready;
    wire background_vec_valid;
    wire [127:0] background_vec_data;
    wire [13:0] background_vec_tag;
    wire background_rcp_valid;
    wire [31:0] background_rcp_data;
    wire [13:0] background_rcp_tag;
    wire math_req_valid;
    wire [4:0] math_req_op;
    wire [127:0] math_req_a;
    wire [127:0] math_req_b;
    wire [127:0] math_req_c;
    wire clip_math_valid;
    wire [4:0] clip_math_op;
    wire [127:0] clip_math_a;
    wire [127:0] clip_math_b;
    wire proj_math_valid;
    wire [4:0] proj_math_op;
    wire [127:0] proj_math_a;
    wire [127:0] proj_math_b;
    wire [127:0] proj_math_c;
    wire [13:0] proj_math_tag;
    assign math_req_valid = mode == 0 ? direct_valid
        : mode == 1 ? clip_math_valid : proj_math_valid;
    assign math_req_op = mode == 0 ? direct_op : mode == 1 ? clip_math_op : proj_math_op;
    assign math_req_a = mode == 0 ? direct_a : mode == 1 ? clip_math_a : proj_math_a;
    assign math_req_b = mode == 0 ? direct_b : mode == 1 ? clip_math_b : proj_math_b;
    assign math_req_c = mode == 0 ? direct_c : mode == 1 ? 128'b0 : proj_math_c;
    edrv32_gpu2_geom_math u_math (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .req_valid_i(math_req_valid),
        .req_ready_o(math_ready),
        .req_op_i(math_req_op),
        .native_op_i(parallel_enable ? 5'd3 : math_req_op),
        .native_valid_i(parallel_enable ? parallel_native_valid : math_req_valid
            && (math_req_op == 2 || math_req_op == 3 || math_req_op == 4
                || math_req_op == 8 || math_req_op == 9)),
        .native_a_i(parallel_enable ? 128'h4080000040400000400000003f800000 : math_req_a),
        .native_b_i(parallel_enable ? {4{32'h40000000}} : math_req_b),
        .native_c_i(parallel_enable ? 128'b0 : math_req_c),
        .native_tag_i(parallel_enable ? parallel_native_tag
            : mode == 2 ? proj_math_tag : 14'h2abc),
        .native_owner_i(parallel_enable),
        .sfu_op_i(parallel_enable ? 2'b0 : math_req_op[1:0] - 2'd2),
        .sfu_data_i(parallel_enable ? 32'h40000000 : math_req_b[31:0]),
        .sfu_valid_i(parallel_enable ? parallel_sfu_valid
            : math_req_valid && math_req_op >= 10 && math_req_op <= 13),
        .sfu_tag_i(parallel_enable ? 14'h0555 : mode == 2 ? proj_math_tag : 14'h2abc),
        .sfu_owner_i(parallel_enable),
        .req_a_i(math_req_a),
        .req_b_i(math_req_b),
        .req_c_i(math_req_c),
        .req_owner_i(1'b0),
        .req_tag_i(mode == 2 ? proj_math_tag : 14'h2abc),
        .resp_valid_o(math_valid),
        .resp_data_o(math_data),
        .resp_tag_o(math_tag),
        .phase_ready_o(parallel_phase_ready),
        .vector_ready_o(),
        .background_vec_valid_o(background_vec_valid),
        .background_vec_data_o(background_vec_data),
        .background_vec_tag_o(background_vec_tag),
        .background_rcp_valid_o(background_rcp_valid),
        .background_rcp_data_o(background_rcp_data),
        .background_rcp_tag_o(background_rcp_tag)
    );
    reg edge_valid = 0;
    wire edge_ready;
    reg [31:0] da;
    reg [31:0] db;
    reg field_valid = 0;
    wire field_ready;
    reg [127:0] field_a;
    reg [127:0] field_b;
    wire clip_valid;
    reg clip_ready = 0;
    wire [127:0] clip_data;
    edrv32_gpu2_geom_intersect u_clip (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .edge_valid_i(edge_valid),
        .edge_ready_o(edge_ready),
        .edge_da_i(da),
        .edge_db_i(db),
        .field_valid_i(field_valid),
        .field_ready_o(field_ready),
        .field_a_i(field_a),
        .field_b_i(field_b),
        .field_last_i(1'b1),
        .result_valid_o(clip_valid),
        .result_ready_i(clip_ready),
        .result_data_o(clip_data),
        .math_valid_o(clip_math_valid),
        .math_ready_i(math_ready),
        .math_op_o(clip_math_op),
        .math_a_o(clip_math_a),
        .math_b_o(clip_math_b),
        .math_valid_i(math_valid && mode == 1),
        .math_data_i(math_data)
    );
    reg proj_valid = 0;
    wire proj_ready;
    reg [127:0] position;
    reg [127:0] color;
    reg [127:0] back_color;
    reg [127:0] tex0;
    reg [127:0] tex1;
    reg [31:0] fog;
    reg extended;
    reg [1:0] tex_enable;
    reg [95:0] scale;
    reg [95:0] offset;
    wire proj_out_valid;
    reg proj_out_ready = 0;
    wire [255:0] proj_data;
    wire proj_last;
    wire signed [31:0] proj_x;
    wire signed [31:0] proj_y;
    projection_adapter u_project (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .req_valid_i(proj_valid),
        .req_ready_o(proj_ready),
        .req_position_i(position),
        .req_color_i(color),
        .req_back_color_i(back_color),
        .req_tex0_i(tex0),
        .req_tex1_i(tex1),
        .req_fog_i(fog),
        .req_extended_i(extended),
        .req_tex_enable_i(tex_enable),
        .req_scale_i(scale),
        .req_offset_i(offset),
        .resp_valid_o(proj_out_valid),
        .resp_ready_i(proj_out_ready),
        .resp_data_o(proj_data),
        .resp_last_o(proj_last),
        .resp_x_o(proj_x),
        .resp_y_o(proj_y),
        .math_valid_o(proj_math_valid),
        .math_ready_i(math_ready),
        .math_op_o(proj_math_op),
        .math_a_o(proj_math_a),
        .math_b_o(proj_math_b),
        .math_c_o(proj_math_c),
        .math_tag_o(proj_math_tag),
        .math_tag_i(math_tag),
        .math_valid_i(math_valid && mode == 2),
        .math_data_i(math_data)
    );
    reg bbox_valid = 0;
    wire bbox_ready;
    reg [1:0] size;
    reg point_smooth;
    reg signed [31:0] x0, y0, x1, y1, x2, y2;
    reg [11:0] width, height, sx, sy, sw, sh;
    reg scissor;
    wire bbox_out_valid;
    reg bbox_out_ready = 0;
    wire empty;
    wire [4:0] bx0, by0, bx1, by1;
    edrv32_gpu2_geom_bbox u_bbox (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .req_valid_i(bbox_valid),
        .req_ready_o(bbox_ready),
        .req_size_i(size),
        .req_point_smooth_i(point_smooth),
        .req_x0_i(x0),
        .req_y0_i(y0),
        .req_x1_i(x1),
        .req_y1_i(y1),
        .req_x2_i(x2),
        .req_y2_i(y2),
        .target_width_i(width),
        .target_height_i(height),
        .scissor_enable_i(scissor),
        .scissor_x_i(sx),
        .scissor_y_i(sy),
        .scissor_width_i(sw),
        .scissor_height_i(sh),
        .resp_valid_o(bbox_out_valid),
        .resp_ready_i(bbox_out_ready),
        .resp_empty_o(empty),
        .resp_x0_o(bx0),
        .resp_y0_o(by0),
        .resp_x1_o(bx1),
        .resp_y1_o(by1)
    );
    string path;
    integer stream;
    integer scan;
    integer count;
    reg [127:0] expected;
    reg [255:0] expected_record [0:2];
    reg expected_empty;
    reg [4:0] ex0, ey0, ex1, ey1;
    initial begin
        if (!$value$plusargs("DATA=%s", path)) $fatal(1, "missing DATA");
        repeat (3) @(negedge clk);
        rst_n = 1;
        stream = $fopen({path, "/math.txt"}, "r");
        if (stream == 0) $fatal(1, "cannot open math vectors");
        count = 0;
        while (!$feof(stream)) begin
            scan = $fscanf(stream, "%h %h %h %h %h\n", direct_op, direct_a,
                           direct_b, direct_c, expected);
            if (scan != 5) $fatal(1, "bad math vector %0d", count);
            direct_valid = 1;
            do @(posedge clk); while (!math_ready);
            @(negedge clk);
            direct_valid = 0;
            while (!math_valid) @(negedge clk);
            if (math_data !== expected || math_tag !== 14'h2abc)
                $fatal(1, "math %0d op=%0d expected=%h actual=%h tag=%h",
                       count, direct_op, expected, math_data, math_tag);
            @(negedge clk);
            count++;
        end
        $fclose(stream);
        $display("PASS math %0d", count);
        repeat (4) @(negedge clk);
        parallel_enable = 1;
        direct_op = 5;
        direct_a = 128'h800000003f80000040800000bf800000;
        direct_b = 128'h00000000c00000004000000040000000;
        direct_c = 0;
        while (!parallel_phase_ready) @(negedge clk);
        for (integer tick = 0; tick < 58; tick++) begin
            parallel_native_valid = tick == 0 || tick == 44;
            parallel_native_tag = tick < 44 ? 14'h0111 : 14'h0222;
            parallel_sfu_valid = tick == 0;
            direct_valid = tick == 9 || tick == 53;
            @(posedge clk);
            if (math_valid !== (tick == 12 || tick == 56)
                || background_vec_valid !== (tick == 12 || tick == 56)
                || background_rcp_valid !== (tick == 56))
                $fatal(1, "parallel arithmetic return edges tick%0d V/VEC/SFU=%b%b%b",
                    tick, math_valid, background_vec_valid, background_rcp_valid);
            if (math_valid && (math_tag !== 14'h2abc
                || math_data !== 128'h80000000c000000040000000bf800000))
                $fatal(1, "parallel MIN data/tag");
            if (background_vec_valid && (background_vec_tag !== (tick == 12 ? 14'h0111 : 14'h0222)
                || background_vec_data !== 128'h4100000040c000004080000040000000))
                $fatal(1, "parallel native data/tag");
            if (background_rcp_valid && (background_rcp_tag !== 14'h0555
                || background_rcp_data !== 32'h3f000000))
                $fatal(1, "parallel SFU data/tag");
            @(negedge clk);
        end
        parallel_enable = 0;
        parallel_native_valid = 0;
        parallel_sfu_valid = 0;
        direct_valid = 0;
        $display("PASS independent short/native/SFU requests and three coincident returns");
        mode = 1;
        stream = $fopen({path, "/intersect.txt"}, "r");
        if (stream == 0) $fatal(1, "cannot open intersection vectors");
        count = 0;
        while (!$feof(stream)) begin
            scan = $fscanf(stream, "%h %h %h %h %h\n", da, db, field_a, field_b, expected);
            if (scan != 5) $fatal(1, "bad intersection vector");
            edge_valid = 1;
            do @(posedge clk); while (!edge_ready);
            @(negedge clk);
            edge_valid = 0;
            field_valid = 1;
            do @(posedge clk); while (!field_ready);
            @(negedge clk);
            field_valid = 0;
            while (!clip_valid) @(negedge clk);
            repeat (3) begin
                if (!clip_valid || clip_data !== expected)
                    $fatal(1, "intersection %0d expected=%h actual=%h", count,
                           expected, clip_data);
                @(negedge clk);
            end
            clip_ready = 1;
            @(negedge clk);
            clip_ready = 0;
            count++;
        end
        $fclose(stream);
        $display("PASS intersections %0d", count);
        mode = 2;
        stream = $fopen({path, "/project.txt"}, "r");
        if (stream == 0) $fatal(1, "cannot open projection vectors");
        count = 0;
        while (!$feof(stream)) begin
            scan = $fscanf(stream, "%h %h %h %h %h %h %h %h %h %h %h %h %h\n",
                           position, color, back_color, tex0, tex1, fog, extended, tex_enable,
                           scale, offset, expected_record[0], expected_record[1], expected_record[2]);
            if (scan != 13) $fatal(1, "bad projection vector");
            proj_valid = 1;
            do @(posedge clk); while (!proj_ready);
            @(negedge clk);
            proj_valid = 0;
            for (integer beat = 0; beat < (extended ? 3 : 2); beat++) begin
                while (!proj_out_valid) @(negedge clk);
                repeat (3) begin
                    if (!proj_out_valid || proj_data !== expected_record[beat])
                        $fatal(1, "projection %0d beat%0d expected=%h actual=%h",
                               count, beat, expected_record[beat], proj_data);
                    if (proj_last !== (beat == (extended ? 2 : 1)))
                        $fatal(1, "projection last mismatch");
                    @(negedge clk);
                end
                proj_out_ready = 1;
                @(negedge clk);
                proj_out_ready = 0;
            end
            count++;
        end
        $fclose(stream);
        $display("PASS projection %0d", count);
        stream = $fopen({path, "/bbox.txt"}, "r");
        if (stream == 0) $fatal(1, "cannot open bbox vectors");
        count = 0;
        while (!$feof(stream)) begin
            scan = $fscanf(stream, "%h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h %h\n",
                           size, point_smooth, x0, y0, x1, y1, x2, y2,
                           width, height, scissor, sx, sy, sw, sh,
                           expected_empty, ex0, ey0, ex1, ey1);
            if (scan != 20) $fatal(1, "bad bbox vector");
            bbox_valid = 1;
            do @(posedge clk); while (!bbox_ready);
            @(negedge clk);
            bbox_valid = 0;
            while (!bbox_out_valid) @(negedge clk);
            repeat (3) begin
                if (!bbox_out_valid || empty !== expected_empty
                    || (!empty && {bx0, by0, bx1, by1} !== {ex0, ey0, ex1, ey1}))
                    $fatal(1, "bbox %0d empty%0b/%0b expected=%d,%d..%d,%d actual=%d,%d..%d,%d",
                           count, expected_empty, empty, ex0, ey0, ex1, ey1, bx0, by0, bx1, by1);
                @(negedge clk);
            end
            bbox_out_ready = 1;
            @(negedge clk);
            bbox_out_ready = 0;
            count++;
        end
        $fclose(stream);
        $display("PASS bbox %0d", count);
        $display("PASS gpu2_geom_datapath");
        $finish;
    end
    initial begin
        #10000000;
        $fatal(1, "test timeout");
    end
endmodule
