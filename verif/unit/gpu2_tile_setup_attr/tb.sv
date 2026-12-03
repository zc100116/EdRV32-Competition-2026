// Setup attribute pipeline test: context banks alternate per primitive, attributes issued on
// ready with random gaps; the four output streams are compared in order against the model.
// Prints PASS or FAIL.
module tb;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = !clk;

    reg ctx_we = 1'b0;
    reg ctx_bank;
    reg [17:0] dx1;
    reg [17:0] dy1;
    reg [17:0] dx2;
    reg [17:0] dy2;
    reg [32:0] inv_m;
    reg [11:0] inv_e;
    reg ox_sign;
    reg [17:0] ox_mag;
    reg oy_sign;
    reg [17:0] oy_mag;
    reg [12:0] rx_tex;
    reg [12:0] ry_tex;
    reg [12:0] rx_fix;
    reg [12:0] ry_fix;
    reg [4:0] qx0;
    reg [4:0] qy0;
    reg [3:0] slot;
    reg offset_en;
    reg [31:0] factor;
    reg [31:0] units;
    wire [1:0] busy;
    wire attr_ready;
    reg attr_valid = 1'b0;
    reg attr_bank;
    reg [2:0] attr_kind;
    reg [3:0] attr_tag;
    reg [31:0] f0;
    reg [31:0] f1;
    reg [31:0] f2;
    reg [2:0] vertex0;
    reg [2:0] vertex1;
    reg [2:0] vertex2;
    reg flat_color;
    wire grad_valid;
    wire [2:0] grad_kind;
    wire [3:0] grad_tag;
    wire [3:0] grad_slot;
    wire [47:0] grad_x;
    wire [47:0] grad_y;
    wire [9:0] grad_exp;
    wire tex_valid;
    wire [3:0] tex_tag;
    wire [3:0] tex_slot;
    wire [61:0] tex_start;
    wire fg_valid;
    wire [3:0] fg_tag;
    wire [3:0] fg_slot;
    wire [41:0] fg_x;
    wire [41:0] fg_y;
    wire fs_valid;
    wire [3:0] fs_tag;
    wire [3:0] fs_slot;
    wire [41:0] fs_start;

    edrv32_gpu2_tile_setup_attr dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .flush_i(1'b0),
        .ctx_we_i(ctx_we),
        .ctx_bank_i(ctx_bank),
        .ctx_dx1_i(dx1),
        .ctx_dy1_i(dy1),
        .ctx_dx2_i(dx2),
        .ctx_dy2_i(dy2),
        .ctx_inv_m_i(inv_m),
        .ctx_inv_e_i(inv_e),
        .ctx_ox_sign_i(ox_sign),
        .ctx_ox_mag_i(ox_mag),
        .ctx_oy_sign_i(oy_sign),
        .ctx_oy_mag_i(oy_mag),
        .ctx_rx_tex_i(rx_tex),
        .ctx_ry_tex_i(ry_tex),
        .ctx_rx_fix_i(rx_fix),
        .ctx_ry_fix_i(ry_fix),
        .ctx_qx0_i(qx0),
        .ctx_qy0_i(qy0),
        .ctx_slot_i(slot),
        .ctx_offset_en_i(offset_en),
        .ctx_factor_i(factor),
        .ctx_units_i(units),
        .busy_o(busy),
        .attr_ready_o(attr_ready),
        .attr_valid_i(attr_valid),
        .attr_bank_i(attr_bank),
        .attr_kind_i(attr_kind),
        .attr_tag_i(attr_tag),
        .attr_raw0_i(f0),
        .attr_raw1_i(f1),
        .attr_raw2_i(f2),
        .attr_vertex0_i(vertex0),
        .attr_vertex1_i(vertex1),
        .attr_vertex2_i(vertex2),
        .attr_flat_i(flat_color),
        .grad_valid_o(grad_valid),
        .grad_kind_o(grad_kind),
        .grad_tag_o(grad_tag),
        .grad_slot_o(grad_slot),
        .grad_x_o(grad_x),
        .grad_y_o(grad_y),
        .grad_exp_o(grad_exp),
        .tex_start_valid_o(tex_valid),
        .tex_start_tag_o(tex_tag),
        .tex_start_slot_o(tex_slot),
        .tex_start_o(tex_start),
        .fix_grad_valid_o(fg_valid),
        .fix_grad_tag_o(fg_tag),
        .fix_grad_slot_o(fg_slot),
        .fix_grad_x_o(fg_x),
        .fix_grad_y_o(fg_y),
        .fix_start_valid_o(fs_valid),
        .fix_start_tag_o(fs_tag),
        .fix_start_slot_o(fs_slot),
        .fix_start_o(fs_start)
    );

    // Expected streams: {slot, tag, payload}.
    reg [119:0] q_grad [$];
    reg [69:0] q_tex [$];
    reg [91:0] q_fg [$];
    reg [49:0] q_fs [$];
    reg [41:0] mask_fg [$];
    reg [41:0] mask_fs [$];
    integer file;
    integer count;
    integer p;
    integer a;
    integer n;
    integer seed;
    integer checked;
    reg [63:0] c [0:19];
    reg [63:0] t [0:15];
    reg [41:0] wmask;
    string dir;

    function [41:0] width_mask(input [2:0] kind);
        begin
            case (kind)
                3'd1: width_mask = (42'd1 << 26) - 42'd1;
                3'd2: width_mask = (42'd1 << 31) - 42'd1;
                default: width_mask = {42{1'b1}};
            endcase
        end
    endfunction

    initial begin
        if (!$value$plusargs("DIR=%s", dir)) dir = ".";
        if (!$value$plusargs("SEED=%d", seed)) seed = 1;
        file = $fopen({dir, "/vectors.txt"}, "r");
        if ($fscanf(file, "%d", count) != 1) $fatal(1, "FAIL bad vectors");
        n = $urandom(seed);
        checked = 0;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        @(negedge clk);
        for (p = 0; p < count; p = p + 1) begin
            for (a = 0; a < 20; a = a + 1) begin
                if ($fscanf(file, "%h", c[a]) != 1) $fatal(1, "FAIL bad primitive %0d", p);
            end
            while (busy[p % 2]) @(negedge clk);
            ctx_we <= 1'b1;
            ctx_bank <= p % 2;
            dx1 <= c[0][17:0];
            dy1 <= c[1][17:0];
            dx2 <= c[2][17:0];
            dy2 <= c[3][17:0];
            inv_m <= c[4][32:0];
            inv_e <= c[5][11:0];
            ox_sign <= c[6][0];
            ox_mag <= c[7][17:0];
            oy_sign <= c[8][0];
            oy_mag <= c[9][17:0];
            rx_tex <= c[10][12:0];
            ry_tex <= c[11][12:0];
            rx_fix <= c[12][12:0];
            ry_fix <= c[13][12:0];
            qx0 <= c[14][4:0];
            qy0 <= c[15][4:0];
            slot <= p % 16;
            offset_en <= c[16][0];
            factor <= c[17][31:0];
            units <= c[18][31:0];
            @(negedge clk);
            ctx_we <= 1'b0;
            for (a = 0; a < c[19]; a = a + 1) begin
                for (n = 0; n < 16; n = n + 1) begin
                    if ($fscanf(file, "%h", t[n]) != 1) $fatal(1, "FAIL bad attribute %0d", p);
                end
                // Preserve old random gaps; appended F09 RGBA/fog pairs issue at full rate.
                while (!attr_ready || (p < count - 48 && $urandom % 3 == 0)) begin
                    attr_valid <= 1'b0;
                    @(negedge clk);
                end
                attr_valid <= 1'b1;
                attr_bank <= p % 2;
                attr_kind <= t[0][2:0];
                attr_tag <= t[1][3:0];
                f0 <= t[2][31:0];
                f1 <= t[3][31:0];
                f2 <= t[4][31:0];
                vertex0 = t[12][2:0];
                vertex1 = t[13][2:0];
                vertex2 = t[14][2:0];
                flat_color = t[15][0];
                q_grad.push_back({4'(p % 16), t[1][3:0], t[5][47:0], t[6][47:0], 2'b0,
                                  t[7][9:0], t[0][3:0]});
                if (t[0] == 0) begin
                    q_tex.push_back({4'(p % 16), t[1][3:0], t[8][61:0]});
                end else begin
                    wmask = width_mask(t[0][2:0]);
                    q_fg.push_back({4'(p % 16), t[1][3:0], t[9][41:0], t[10][41:0]});
                    mask_fg.push_back(wmask);
                    q_fs.push_back({4'(p % 16), t[1][3:0], t[11][41:0]});
                    mask_fs.push_back(wmask);
                end
                @(negedge clk);
                attr_valid <= 1'b0;
            end
        end
        attr_valid <= 1'b0;
        repeat (60) @(negedge clk);
        if (q_grad.size() != 0 || q_tex.size() != 0 || q_fg.size() != 0 || q_fs.size() != 0)
            $fatal(1, "FAIL missing outputs %0d %0d %0d %0d", q_grad.size(), q_tex.size(),
                   q_fg.size(), q_fs.size());
        $display("PASS setup_attr %0d primitives %0d attributes", count, checked);
        $finish;
    end

    reg [119:0] eg;
    reg [69:0] et;
    reg [91:0] ef;
    reg [49:0] es;
    reg [41:0] m;
    always @(posedge clk) begin
        if (rst_n && grad_valid) begin
            eg = q_grad.pop_front();
            if ({grad_slot, grad_tag, grad_x, grad_y, 2'b0, grad_exp, 1'b0, grad_kind} !== eg)
            begin
                $display("FAIL grad at %0t: got %h %h %h %h/%h exp %h", $time, grad_slot,
                         grad_tag, grad_x, grad_y, grad_exp, eg);
                $fatal(1);
            end
            checked = checked + 1;
        end
        if (rst_n && tex_valid) begin
            et = q_tex.pop_front();
            if ({tex_slot, tex_tag, tex_start} !== et) begin
                $display("FAIL tex start at %0t: got %h %h %h exp %h", $time, tex_slot,
                         tex_tag, tex_start, et);
                $fatal(1);
            end
        end
        if (rst_n && fg_valid) begin
            ef = q_fg.pop_front();
            m = mask_fg.pop_front();
            if ({fg_slot, fg_tag} !== ef[91:84] || (fg_x & m) !== ef[83:42] ||
                (fg_y & m) !== ef[41:0]) begin
                $display("FAIL fixed grad at %0t: got %h %h %h %h exp %h", $time, fg_slot,
                         fg_tag, fg_x & m, fg_y & m, ef);
                $fatal(1);
            end
        end
        if (rst_n && fs_valid) begin
            es = q_fs.pop_front();
            m = mask_fs.pop_front();
            if ({fs_slot, fs_tag} !== es[49:42] || (fs_start & m) !== es[41:0]) begin
                $display("FAIL fixed start at %0t: got %h %h %h exp %h", $time, fs_slot,
                         fs_tag, fs_start & m, es);
                $fatal(1);
            end
        end
    end
endmodule
