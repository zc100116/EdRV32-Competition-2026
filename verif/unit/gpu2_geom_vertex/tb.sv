// File: tb.sv
// Spec: gpu-v2-spec 2.4; VT04/05.
// Description: Fourteen independent model contexts; END must wait for all 98 stores.
// Clock domain: clk_gpu.
module tb;
    reg clk = 0;
    always #5 clk = ~clk;
    reg rst_n = 0;
    reg program_write = 0;
    reg [9:0] program_addr;
    reg [175:0] program_data;
    reg constant_write = 0;
    reg [6:0] constant_addr;
    reg [127:0] constant_data;
    reg start_valid = 0;
    wire start_ready;
    reg [9:0] entry;
    wire done;
    wire [3:0] attr_context;
    wire [2:0] attr_index;
    wire attr_request;
    reg [127:0] attribute_read;
    always @(posedge clk) if (attr_request) attribute_read <= attributes[{attr_context, attr_index}];
    wire store_valid;
    wire [3:0] store_context;
    wire [2:0] store_index;
    wire [127:0] store_data;
    wire req_valid;
    wire req_ready;
    wire [4:0] req_op;
    wire [127:0] req_a;
    wire [127:0] req_b;
    wire [127:0] req_c;
    wire [13:0] req_tag;
    wire resp_valid;
    wire [127:0] resp_data;
    wire [13:0] resp_tag;
    wire active;
    wire phase_ready;
    reg [175:0] programs [0:1023];
    reg [127:0] constants [0:127];
    reg [127:0] attributes [0:111];
    reg [127:0] expected [0:111];
    reg [111:0] seen = 0;
    integer stores = 0;
    integer cycles = 0;
    integer global_cycles = 0;
    integer batches = 1;
    integer expected_fields = 7;
    integer phase = 0;
    integer last_field = 4;
    integer completed = 0;
    integer completion [0:447];
    integer math_issues = 0;
    integer math_stalls = 0;
    integer math_empty = 0;
    string path;
    edrv32_gpu2_geom_vertex u_vertex (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .program_write_i(program_write),
        .program_addr_i(program_addr),
        .program_data_i(program_data),
        .program_scan_enable_i(1'b0),
        .program_scan_addr_i(10'b0),
        .program_scan_data_o(),
        .constant_write_i(constant_write),
        .constant_addr_i(constant_addr),
        .constant_data_i(constant_data),
        .start_valid_i(start_valid),
        .start_ready_o(start_ready),
        .start_entry_i(entry),
        .phase_ready_i(phase_ready),
        .done_valid_o(done),
        .done_ready_i(1'b1),
        .attr_context_o(attr_context),
        .attr_index_o(attr_index),
        .attr_request_o(attr_request),
        .attr_hold_o(),
        .attr_valid_i(1'b1),
        .attr_data_i(attribute_read),
        .store_valid_o(store_valid),
        .store_context_o(store_context),
        .store_index_o(store_index),
        .store_data_o(store_data),
        .math_valid_o(req_valid),
        .math_ready_i(req_ready),
        .math_op_o(req_op),
        .math_sfu_o(),
        .math_a_o(req_a),
        .math_b_o(req_b),
        .math_c_o(req_c),
        .math_tag_o(req_tag),
        .math_valid_i(resp_valid),
        .math_data_i(resp_data),
        .math_tag_i(resp_tag),
        .active_o(active)
    );
    edrv32_gpu2_geom_math u_math (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .req_valid_i(req_valid),
        .req_ready_o(req_ready),
        .req_op_i(req_op),
        .native_op_i(req_op),
        .native_valid_i(req_valid && (req_op == 2 || req_op == 3 || req_op == 4
            || req_op == 8 || req_op == 9)),
        .native_a_i(req_a),
        .native_b_i(req_b),
        .native_c_i(req_c),
        .native_tag_i(req_tag),
        .native_owner_i(1'b0),
        .sfu_op_i(req_op[1:0] - 2'd2),
        .sfu_data_i(req_b[31:0]),
        .sfu_valid_i(req_valid && req_op >= 10 && req_op <= 13),
        .sfu_tag_i(req_tag),
        .sfu_owner_i(1'b0),
        .req_a_i(req_a),
        .req_b_i(req_b),
        .req_c_i(req_c),
        .req_owner_i(1'b0),
        .req_tag_i(req_tag),
        .resp_valid_o(resp_valid),
        .resp_data_o(resp_data),
        .resp_tag_o(resp_tag),
        .phase_ready_o(phase_ready),
        .vector_ready_o(),
        .background_vec_valid_o(),
        .background_vec_data_o(),
        .background_vec_tag_o(),
        .background_rcp_valid_o(),
        .background_rcp_data_o(),
        .background_rcp_tag_o()
    );
    always @(posedge clk) begin
        if (rst_n) global_cycles <= global_cycles + 1;
        if (active) cycles <= cycles + 1;
        if (active && req_valid && req_ready) math_issues <= math_issues + 1;
        if (active && req_valid && !req_ready) math_stalls <= math_stalls + 1;
        if (active && !req_valid) math_empty <= math_empty + 1;
        if (rst_n && $countones({u_math.vec_valid_w, u_math.dp_valid_w,
            u_math.short_valid_r[2], u_math.sfu0_valid_w, u_math.sfu1_valid_w}) > 1)
            $fatal(1, "static RF writeback collision");
        if (store_valid) begin
            if (seen[{store_context, store_index}]) $fatal(1, "duplicate store");
            if (store_data !== expected[{store_context, store_index}])
                $fatal(1, "ctx%0d field%0d expected=%h actual=%h", store_context,
                       store_index, expected[{store_context, store_index}], store_data);
            seen[{store_context, store_index}] <= 1;
            stores <= stores + 1;
            if (store_index == 3'(last_field) && batches > 1) begin
                completion[completed] <= global_cycles;
                completed <= completed + 1;
            end
        end
    end
    initial begin
        if (!$value$plusargs("DATA=%s", path)) $fatal(1, "missing DATA");
        if (!$value$plusargs("ENTRY=%d", entry)) $fatal(1, "missing ENTRY");
        if ($value$plusargs("BATCHES=%d", batches)) begin
            if (!$value$plusargs("FIELDS=%d", expected_fields)) $fatal(1, "missing FIELDS");
            if (!$value$plusargs("PHASE=%d", phase)) $fatal(1, "missing PHASE");
            if (!$value$plusargs("LAST=%d", last_field)) $fatal(1, "missing LAST");
        end
        $readmemh({path, "/program.hex"}, programs);
        $readmemh({path, "/constants.hex"}, constants);
        $readmemh({path, "/attributes.hex"}, attributes);
        $readmemh({path, "/expected.hex"}, expected);
        repeat (3) @(negedge clk);
        rst_n = 1;
        for (integer row = 0; row < 1024; row++) begin
            program_write = 1;
            program_addr = row[9:0];
            program_data = programs[row];
            @(negedge clk);
        end
        program_write = 0;
        for (integer row = 0; row < 128; row++) begin
            constant_write = 1;
            constant_addr = row[6:0];
            constant_data = constants[row];
            @(negedge clk);
        end
        constant_write = 0;
        for (integer batch = 0; batch < batches; batch++) begin
            while (!start_ready) @(negedge clk);
            if (batches > 1)
                while (u_math.u_sfu.phase_r != 2'(phase)) @(negedge clk);
            start_valid = 1;
            do @(posedge clk); while (!start_ready);
            @(negedge clk);
            start_valid = 0;
            while (!done) @(negedge clk);
            if (stores != (batch + 1) * 14 * expected_fields)
                $fatal(1, "END before stores complete: %0d", stores);
            seen = 0;
        end
        if (batches > 1) begin
            $display("D1 middle256 cycles=%0d cycles/vertex=%f Mvertex/s@150=%f",
                     completion[320] - completion[64],
                     $itor(completion[320] - completion[64]) / 256.0,
                     150.0 * 256.0 / $itor(completion[320] - completion[64]));
        end
        $display("PASS gpu2_geom_vertex contexts=14 stores=%0d cycles=%0d", stores, cycles);
        $display("ISSUE accepted=%0d stalled=%0d empty=%0d", math_issues, math_stalls, math_empty);
        $finish;
    end
    initial begin
        #10000000;
        $fatal(1, "timeout");
    end
endmodule
