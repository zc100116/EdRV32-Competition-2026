// Perspective unit test: one input per clock with random gaps; outputs compared in order
// against tools/gpu/model/v2/persp.coordinates. Prints PASS or FAIL.
module tb;
    reg clk = 1'b0;
    reg rst_n = 1'b0;
    always #5 clk = !clk;

    reg valid;
    reg [61:0] s;
    reg [9:0] s_exp;
    reg [61:0] t;
    reg [9:0] t_exp;
    reg [61:0] q;
    reg [9:0] q_exp;
    wire out_valid;
    wire u_sign;
    wire [17:0] u_mag;
    wire [11:0] u_exp;
    wire v_sign;
    wire [17:0] v_mag;
    wire [11:0] v_exp;

    edrv32_gpu2_tile_persp dut (
        .clk_i(clk),
        .rst_n_i(rst_n),
        .flush_i(1'b0),
        .valid_i(valid),
        .s_i(s),
        .s_exp_i(s_exp),
        .t_i(t),
        .t_exp_i(t_exp),
        .q_i(q),
        .q_exp_i(q_exp),
        .valid_o(out_valid),
        .u_sign_o(u_sign),
        .u_mag_o(u_mag),
        .u_exp_o(u_exp),
        .v_sign_o(v_sign),
        .v_mag_o(v_mag),
        .v_exp_o(v_exp)
    );

    localparam MAX = 200000;
    reg [61:0] in_s [0:MAX-1];
    reg [61:0] in_t [0:MAX-1];
    reg [61:0] in_q [0:MAX-1];
    reg [9:0] in_se [0:MAX-1];
    reg [9:0] in_te [0:MAX-1];
    reg [9:0] in_qe [0:MAX-1];
    reg [30:0] exp_u [0:MAX-1];
    reg [30:0] exp_v [0:MAX-1];
    integer count;
    integer sent;
    integer got;
    integer file;
    integer i;
    integer seed;
    reg [61:0] a0;
    reg [61:0] a1;
    reg [61:0] a2;
    reg [9:0] e0;
    reg [9:0] e1;
    reg [9:0] e2;
    reg [31:0] us;
    reg [31:0] um;
    reg [31:0] ue;
    reg [31:0] vs;
    reg [31:0] vm;
    reg [31:0] ve;
    string dir;

    initial begin
        if (!$value$plusargs("DIR=%s", dir)) dir = ".";
        if (!$value$plusargs("SEED=%d", seed)) seed = 1;
        file = $fopen({dir, "/vectors.txt"}, "r");
        if ($fscanf(file, "%d", count) != 1) $fatal(1, "FAIL bad vectors");
        for (i = 0; i < count; i = i + 1) begin
            if ($fscanf(file, "%h %h %h %h %h %h %h %h %h %h %h %h", a0, e0, a1, e1, a2, e2,
                        us, um, ue, vs, vm, ve) != 12) $fatal(1, "FAIL bad vector %0d", i);
            in_s[i] = a0;
            in_se[i] = e0;
            in_t[i] = a1;
            in_te[i] = e1;
            in_q[i] = a2;
            in_qe[i] = e2;
            exp_u[i] = {us[0], um[17:0], ue[11:0]};
            exp_v[i] = {vs[0], vm[17:0], ve[11:0]};
        end
        i = $urandom(seed);
        valid = 1'b0;
        sent = 0;
        got = 0;
        repeat (3) @(posedge clk);
        rst_n = 1'b1;
        @(negedge clk);
        while (sent < count) begin
            if ($urandom % 4 != 0) begin
                valid <= 1'b1;
                s <= in_s[sent];
                s_exp <= in_se[sent];
                t <= in_t[sent];
                t_exp <= in_te[sent];
                q <= in_q[sent];
                q_exp <= in_qe[sent];
                sent = sent + 1;
            end else begin
                valid <= 1'b0;
            end
            @(negedge clk);
        end
        valid <= 1'b0;
        repeat (40) @(negedge clk);
        if (got != count) $fatal(1, "FAIL got %0d of %0d", got, count);
        $display("PASS persp %0d vectors", count);
        $finish;
    end

    always @(posedge clk) begin
        if (rst_n && out_valid) begin
            if ({u_sign, u_mag, u_exp} !== exp_u[got] || {v_sign, v_mag, v_exp} !== exp_v[got]) begin
                $display("FAIL vector %0d at %0t: u %h/%h/%h exp %h v %h/%h/%h exp %h", got,
                         $time, u_sign, u_mag, u_exp, exp_u[got], v_sign, v_mag, v_exp,
                         exp_v[got]);
                $fatal(1);
            end
            got = got + 1;
        end
    end
endmodule
