// File: tb.sv
// Spec: gpu-v2-testplan VT12, format expansion and filtering datapaths.
// Description: Full-precision model comparison, with II1 and validity bubbles.
// Clock domain: simulated clk_gpu.
module tb;
    reg clk_i = 1'b0;
    always #5 clk_i = !clk_i;
    reg rst_n_i = 1'b0;
    reg valid_i = 1'b0;
    reg [127:0] taps_i;
    reg [7:0] fraction_x_i;
    reg [7:0] fraction_y_i;
    wire valid_o;
    wire [31:0] rgba_o;
    edrv32_gpu2_tile_filter u_filter (.*);
    reg [31:0] texel_i;
    reg [2:0] format_i;
    reg [2:0] base_format_i;
    wire [31:0] decoded_w;
    edrv32_gpu2_tile_decode u_decode (
        .texel_i(texel_i),
        .format_i(format_i),
        .base_format_i(base_format_i),
        .rgba_o(decoded_w)
    );
    reg [31:0] expected_r [0:8191];
    reg [8:0] expected_valid_r = 9'b0;
    integer sent = 0;
    integer received = 0;
    integer fd;
    integer count;
    integer fields;
    reg [31:0] expected_decode_r;
    reg [19:0] lambda_r;
    reg [2:0] minimum_r;
    reg maximum_r;
    reg [3:0] last_r;
    wire mip_valid_w;
    wire linear_w;
    wire blend_w;
    wire [3:0] level0_w;
    wire [3:0] level1_w;
    wire [7:0] fraction_w;
    reg [31:0] samples_r [0:17];
    reg [31:0] actual_mip_r;
    reg [31:0] sample0_r;
    reg [31:0] sample1_r;
    integer channel_value;
    integer sample_index;
    edrv32_gpu2_tile_mip u_mip (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .valid_i(1'b1),
        .lambda_i(lambda_r),
        .min_filter_i(minimum_r),
        .mag_filter_i(maximum_r),
        .last_level_i(last_r),
        .valid_o(mip_valid_w),
        .linear_o(linear_w),
        .blend_o(blend_w),
        .level0_o(level0_w),
        .level1_o(level1_w),
        .fraction_o(fraction_w)
    );
    // All filter pipeline stages advance every sampling edge.
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            expected_valid_r = {expected_valid_r[7:0], valid_i};
            #1;
            if (valid_o !== expected_valid_r[8]) $fatal(1, "filter validity latency");
            if (valid_o) begin
                if (rgba_o !== expected_r[received])
                    $fatal(1, "filter index=%0d got=%h expected=%h t=%0t",
                        received, rgba_o, expected_r[received], $time);
                received = received+1;
            end
        end
    end
    initial begin
        repeat (3) @(negedge clk_i);
        rst_n_i = 1'b1;
        fd = $fopen("build/grt/filter/filter.txt", "r");
        if (fd == 0) $fatal(1, "missing filter vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing filter count");
        for (integer i = 0; i < count; i = i+1) begin
            fields = $fscanf(fd, "%h %h %h %h %h %h %h", taps_i[31:0],
                taps_i[63:32], taps_i[95:64], taps_i[127:96],
                fraction_x_i, fraction_y_i, expected_r[sent]);
            if (fields != 7) $fatal(1, "missing filter input index=%0d", i);
            valid_i = 1'b1;
            sent = sent+1;
            @(negedge clk_i);
            if (i % 31 == 30) begin
                valid_i = 1'b0;
                repeat (3) @(negedge clk_i);
            end
        end
        valid_i = 1'b0;
        repeat (10) @(negedge clk_i);
        if (received != count) $fatal(1, "filter lost results %0d/%0d", received, count);
        $fclose(fd);
        fd = $fopen("build/grt/filter/decode.txt", "r");
        if (fd == 0) $fatal(1, "missing decode vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing decode count");
        for (integer i = 0; i < count; i = i+1) begin
            fields = $fscanf(fd, "%h %h %h %h", format_i, base_format_i,
                texel_i, expected_decode_r);
            if (fields != 4) $fatal(1, "missing decode input index=%0d", i);
            #1;
            if (decoded_w !== expected_decode_r)
                $fatal(1, "decode fmt=%0d base=%0d input=%h got=%h expected=%h",
                    format_i, base_format_i, texel_i, decoded_w, expected_decode_r);
        end
        $fclose(fd);
        $display("decode=%0d", count);
        fd = $fopen("build/grt/filter/mip.txt", "r");
        if (fd == 0) $fatal(1, "missing mip vectors");
        fields = $fscanf(fd, "%d", count);
        if (fields != 1) $fatal(1, "missing mip count");
        for (integer i = 0; i < count; i = i+1) begin
            @(negedge clk_i);
            fields = $fscanf(fd, "%h %h %h %h", lambda_r, minimum_r, maximum_r, last_r);
            if (fields != 4) $fatal(1, "missing mip header index=%0d", i);
            for (integer k = 0; k < 18; k = k+1) begin
                fields = $fscanf(fd, "%h", samples_r[k]);
                if (fields != 1) $fatal(1, "missing mip sample index=%0d", i);
            end
            fields = $fscanf(fd, "%h", expected_decode_r);
            if (fields != 1) $fatal(1, "missing mip expected index=%0d", i);
            @(posedge clk_i);
            #1;
            if (!mip_valid_w) $fatal(1, "mip latency");
            sample_index = linear_w ? 9 : 0;
            sample0_r = samples_r[sample_index + int'(level0_w)];
            sample1_r = samples_r[sample_index + int'(level1_w)];
            actual_mip_r = sample0_r;
            if (blend_w) begin
                for (integer ch = 0; ch < 4; ch = ch+1) begin
                    channel_value = (int'(sample0_r[ch*8 +: 8])*(256-int'(fraction_w)) +
                        int'(sample1_r[ch*8 +: 8])*int'(fraction_w) + 128) / 256;
                    actual_mip_r[ch*8 +: 8] = channel_value[7:0];
                end
            end
            if (actual_mip_r !== expected_decode_r)
                $fatal(1, "mip lambda=%0d min=%0d mag=%0d got=%h expected=%h",
                    $signed(lambda_r), minimum_r, maximum_r, actual_mip_r, expected_decode_r);
        end
        $fclose(fd);
        $display("PASS filter=%0d latency=9 II=1 mip=%0d", received, count);
        $finish;
    end
endmodule
