// Internal cache-bank routing check; reference selects unique words per lane in tap order.
module tb;
    reg [7:0] pending;
    reg [255:0] addresses;
    reg [39:0] locations;
    wire [7:0] valid;
    wire [79:0] sets;
    wire [15:0] ways;
    wire [15:0] words;
    wire [63:0] masks;
    wire [7:0] granted;
    edrv32_gpu2_tile_cache_reads dut (
        .pending_i(pending), .addresses_i(addresses), .locations_i(locations),
        .read_valid_o(valid), .read_set_o(sets), .read_way_o(ways),
        .read_word_o(words), .read_masks_o(masks), .granted_o(granted)
    );
    reg [15:0] keys [0:7];
    reg [7:0] expected_mask [0:7];
    integer selected [0:7];
    integer candidate [0:1][0:3];
    integer count [0:1];
    integer bank;
    integer lane;
    integer tap;
    integer previous;
    integer sample;
    integer port;
    integer physical;
    integer duplicate;
    integer source;
    reg [31:0] address;
    reg [4:0] location;
    reg [7:0] expected_granted;
    reg [31:0] seed;
    initial begin
        seed = 32'hcace1234;
        seed = $urandom(seed);
        for (sample = 0; sample < 20000; sample = sample+1) begin
            pending = 8'($urandom);
            for (tap = 0; tap < 8; tap = tap+1) begin
                address = $urandom;
                location = 5'($urandom);
                if (sample%3 == 0) address[13:6] = 8'h19;
                if (sample%7 == 0) address[5:2] = 4'b0;
                if (tap%4 != 0 && sample%2 == 0) begin
                    source = (tap/4)*4 + int'($urandom_range(0, tap%4-1));
                    address = addresses[source*32 +: 32];
                    location = locations[source*5 +: 5];
                end
                addresses[tap*32 +: 32] = address;
                locations[tap*5 +: 5] = location;
                keys[tap] = {location[0] ? address[3:2] : {address[4],address[2]},
                    location[2:1], location[4:3], address[13:6],
                    location[0] ? address[5:4] : {address[5],address[3]}};
            end
            #1;
            expected_granted = 0;
            for (bank = 0; bank < 4; bank = bank+1) begin
                for (lane = 0; lane < 2; lane = lane+1) begin
                    count[lane] = 0;
                    for (tap = lane*4; tap < lane*4+4; tap = tap+1) begin
                        duplicate = 0;
                        for (previous = lane*4; previous < tap; previous = previous+1)
                            if (pending[previous] && keys[previous] == keys[tap]) duplicate = 1;
                        if (pending[tap] && keys[tap][15:14] == 2'(bank) && duplicate == 0) begin
                            candidate[lane][count[lane]] = tap;
                            count[lane]++;
                        end
                    end
                end
                selected[bank*2] = -1;
                selected[bank*2+1] = -1;
                if (count[0] != 0) begin
                    selected[bank*2] = candidate[0][0];
                    if (count[1] != 0) selected[bank*2+1] = candidate[1][0];
                    else if (count[0] > 1) selected[bank*2+1] = candidate[0][1];
                end else if (count[1] != 0) begin
                    selected[bank*2] = candidate[1][0];
                    if (count[1] > 1) selected[bank*2+1] = candidate[1][1];
                end
                for (port = 0; port < 2; port = port+1) begin
                    physical = bank*2+port;
                    expected_mask[physical] = 0;
                    source = selected[physical];
                    if (source >= 0) begin
                        for (tap = 0; tap < 8; tap = tap+1)
                            if (pending[tap] && tap/4 == source/4 && keys[tap] == keys[source])
                                expected_mask[physical][tap] = 1;
                        if ({ways[physical*2 +: 2],sets[physical*10 +: 10],
                             words[physical*2 +: 2]} !== keys[source][13:0])
                            $fatal(1,"address sample=%0d port=%0d", sample,physical);
                    end
                    if (valid[physical] !== (source >= 0) ||
                        masks[physical*8 +: 8] !== expected_mask[physical])
                        $fatal(1,"mask sample=%0d port=%0d got=%x expected=%x",sample,
                            physical,masks[physical*8 +: 8],expected_mask[physical]);
                    expected_granted |= expected_mask[physical];
                end
            end
            if (granted !== expected_granted) begin
                $display("pending=%x granted=%x expected=%x keys=%x %x %x %x %x %x %x %x",
                    pending,granted,expected_granted,keys[0],keys[1],keys[2],keys[3],
                    keys[4],keys[5],keys[6],keys[7]);
                $fatal(1,"grant sample=%0d",sample);
            end
        end
        $display("PASS cache reads: 20000 batches, duplicate words, two layouts, bank conflicts");
        $finish;
    end
endmodule
