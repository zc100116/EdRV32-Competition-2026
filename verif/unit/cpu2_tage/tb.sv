// File: tb.sv; Spec: cpu-v2-spec 5.4 / CV07.
// Description: independent per-cycle table, history and query model with physical mirror checks.
// Clock: clk_sys; training inputs represent the frontend training register outputs.
module tb #(parameter ISSUE_WIDTH=2, parameter [31:0] FPU_FORMAT="NONE");
    localparam TAG_BITS=ISSUE_WIDTH==2 || FPU_FORMAT=="FD" ? 4 : 3;
    localparam LATENCY=2;
    integer seed=329145;
    integer junk;
    integer cycle;
    integer batch;
    integer n;
    integer p;
    integer i;
    integer shared_index;
    integer trainings;
    integer writes;
    integer dropped;
    integer allocations;
    integer provider_hits;
    integer pressure_only;
    integer q_both;
    integer q_one;
    integer canceled;
    integer arrivals [0:1][1:3];
    integer both_canceled;
    integer tag_current;
    integer tag_previous;
    integer selector;
    integer cold_filtered;
    integer direction_checks;
    integer alternate_checks;
    integer target_pc;
    integer target_length;
    bit [95:0] target_history;
    integer mode;
    bit random_queries;
    bit [15:0] row_check;
    bit [15:0] mirror0;
    bit [15:0] mirror1;
    integer current_base_bypass;
    integer previous_base_bypass;
    bit last_write_valid;
    bit [11:0] last_write_base;
    typedef struct packed {
        bit taken;
        bit [2:0] provider;
        bit prediction;
        bit alternate;
        bit [35:0] indices;
        bit [39:0] tags;
        bit [11:0] base;
    } event_t;
    event_t events [0:5];
    event_t future [0:1];
    bit future_valid [0:1];
    event_t queued;
    bit queued_valid;
    event_t chosen;
    bit chosen_valid;
    bit mv;
    bit ev;
    bit selected_mem;
    event_t current;
    event_t future_write;
    bit [15:0] rows [0:3][0:511];
    bit [1:0] bases [0:4095];
    bit [95:0] history;
    bit [63:0] expected_rows;
    bit [3:0] expected_mask;
    bit [1:0] expected_base;
    bit [1:0] expected_prediction;
    bit [1:0] expected_alternate;
    bit [5:0] expected_provider;
    bit [71:0] expected_indices;
    bit [79:0] expected_tags;
    bit [23:0] expected_base_indices;
    always #5 clk_i=!clk_i;
    logic clk_i;
    logic rst_n_i;
    logic f1_valid_i;
    logic [31:0] f1_pc_i;
    logic f2_valid_o;
    logic [1:0] f2_prediction_o;
    logic [1:0] f2_alternate_o;
    logic [5:0] f2_provider_o;
    logic [71:0] f2_indices_o;
    logic [79:0] f2_tags_o;
    logic [23:0] f2_base_indices_o;
    logic ex_predict_train_valid_i;
    logic [TAG_BITS-1:0] ex_predict_train_tag_i;
    logic ex_predict_train_taken_i;
    logic ex_predict_train_token_i;
    logic [3-1:0] ex_predict_train_provider_i;
    logic ex_predict_train_prediction_i;
    logic ex_predict_train_alternate_i;
    logic [9-1:0] ex_predict_train_index0_i;
    logic [9-1:0] ex_predict_train_index1_i;
    logic [9-1:0] ex_predict_train_index2_i;
    logic [9-1:0] ex_predict_train_index3_i;
    logic [10-1:0] ex_predict_train_tag0_i;
    logic [10-1:0] ex_predict_train_tag1_i;
    logic [10-1:0] ex_predict_train_tag2_i;
    logic [10-1:0] ex_predict_train_tag3_i;
    logic [12-1:0] ex_predict_train_base_index_i;
    logic mem_predict_train_valid_i;
    logic [TAG_BITS-1:0] mem_predict_train_tag_i;
    logic mem_predict_train_taken_i;
    logic mem_predict_train_token_i;
    logic [3-1:0] mem_predict_train_provider_i;
    logic mem_predict_train_prediction_i;
    logic mem_predict_train_alternate_i;
    logic [9-1:0] mem_predict_train_index0_i;
    logic [9-1:0] mem_predict_train_index1_i;
    logic [9-1:0] mem_predict_train_index2_i;
    logic [9-1:0] mem_predict_train_index3_i;
    logic [10-1:0] mem_predict_train_tag0_i;
    logic [10-1:0] mem_predict_train_tag1_i;
    logic [10-1:0] mem_predict_train_tag2_i;
    logic [10-1:0] mem_predict_train_tag3_i;
    logic [12-1:0] mem_predict_train_base_index_i;
    logic [TAG_BITS-1:0] age_head_i;
    logic cancel_valid_i;
    logic [TAG_BITS-1:0] cancel_tag_i;
    edrv32_cpu2_tage #(.ISSUE_WIDTH(ISSUE_WIDTH), .FPU_FORMAT(FPU_FORMAT)) dut(
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .f1_valid_i(f1_valid_i),
        .f1_pc_i(f1_pc_i),
        .f2_valid_o(f2_valid_o),
        .f2_prediction_o(f2_prediction_o),
        .f2_alternate_o(f2_alternate_o),
        .f2_provider_o(f2_provider_o),
        .f2_indices_o(f2_indices_o),
        .f2_tags_o(f2_tags_o),
        .f2_base_indices_o(f2_base_indices_o),
        .ex_predict_train_valid_i(ex_predict_train_valid_i),
        .ex_predict_train_tag_i(ex_predict_train_tag_i),
        .ex_predict_train_taken_i(ex_predict_train_taken_i),
        .ex_predict_train_token_i(ex_predict_train_token_i),
        .ex_predict_train_provider_i(ex_predict_train_provider_i),
        .ex_predict_train_prediction_i(ex_predict_train_prediction_i),
        .ex_predict_train_alternate_i(ex_predict_train_alternate_i),
        .ex_predict_train_index0_i(ex_predict_train_index0_i),
        .ex_predict_train_index1_i(ex_predict_train_index1_i),
        .ex_predict_train_index2_i(ex_predict_train_index2_i),
        .ex_predict_train_index3_i(ex_predict_train_index3_i),
        .ex_predict_train_tag0_i(ex_predict_train_tag0_i),
        .ex_predict_train_tag1_i(ex_predict_train_tag1_i),
        .ex_predict_train_tag2_i(ex_predict_train_tag2_i),
        .ex_predict_train_tag3_i(ex_predict_train_tag3_i),
        .ex_predict_train_base_index_i(ex_predict_train_base_index_i),
        .mem_predict_train_valid_i(mem_predict_train_valid_i),
        .mem_predict_train_tag_i(mem_predict_train_tag_i),
        .mem_predict_train_taken_i(mem_predict_train_taken_i),
        .mem_predict_train_token_i(mem_predict_train_token_i),
        .mem_predict_train_provider_i(mem_predict_train_provider_i),
        .mem_predict_train_prediction_i(mem_predict_train_prediction_i),
        .mem_predict_train_alternate_i(mem_predict_train_alternate_i),
        .mem_predict_train_index0_i(mem_predict_train_index0_i),
        .mem_predict_train_index1_i(mem_predict_train_index1_i),
        .mem_predict_train_index2_i(mem_predict_train_index2_i),
        .mem_predict_train_index3_i(mem_predict_train_index3_i),
        .mem_predict_train_tag0_i(mem_predict_train_tag0_i),
        .mem_predict_train_tag1_i(mem_predict_train_tag1_i),
        .mem_predict_train_tag2_i(mem_predict_train_tag2_i),
        .mem_predict_train_tag3_i(mem_predict_train_tag3_i),
        .mem_predict_train_base_index_i(mem_predict_train_base_index_i),
        .age_head_i(age_head_i),
        .cancel_valid_i(cancel_valid_i),
        .cancel_tag_i(cancel_tag_i));
    function automatic integer saturate(input integer v, input bit up, input integer limit);
        return up ? (v==limit ? limit : v+1) : (v==0 ? 0 : v-1);
    endfunction
    function automatic integer fold(input bit [95:0] h, input integer length,
        input integer width, input integer shift);
        integer result;
        result=0;
        for (integer k=shift;k<length;k=k+1)
            if (h[k]) result=result^(1<<((k-shift)%width));
        return result;
    endfunction
    // Per-event update from the spec: operate on the golden table, not saved RTL rows.
    task automatic update_event(input event_t e);
        integer index;
        integer tag_value;
        integer counter;
        integer usefulness;
        bit found;
        bit [15:0] row;
        found=0; expected_mask=0; expected_rows=0;
        expected_base=2'(saturate(int'(bases[e.base]),e.taken,3));
        for (integer t=0;t<4;t=t+1) begin
            index=int'(e.indices[t*9+:9]); tag_value=int'(e.tags[t*10+:10]);
            row=rows[t][index]; counter=int'(row[4:2]); usefulness=int'(row[1:0]);
            if (int'(e.provider)==t+1 && row[15] && int'(row[14:5])==tag_value) begin
                counter=saturate(counter,e.taken,7);
                if (e.prediction!=e.alternate)
                    usefulness=saturate(usefulness,e.prediction==e.taken,3);
                row={row[15:5],3'(counter),2'(usefulness)};
                expected_mask[t]=1; provider_hits=provider_hits+1;
            end else if (e.prediction!=e.taken && t+1>int'(e.provider) && !found) begin
                if (!row[15] || usefulness==0) begin
                    row={1'b1,10'(tag_value),e.taken ? 3'd4 : 3'd3,2'b00};
                    found=1; allocations=allocations+1;
                end else begin
                    row={row[15:2],2'(usefulness-1)}; pressure_only=pressure_only+1;
                end
                expected_mask[t]=1;
            end
            expected_rows[t*16+:16]=row;
        end
    endtask
    task automatic predict;
        integer pc;
        integer length;
        integer index;
        integer tag_value;
        bit direction;
        bit alternate;
        integer provider;
        bit [15:0] row;
        for (integer word_num=0;word_num<2;word_num=word_num+1) begin
            pc=int'(f1_pc_i)+4*word_num;
            direction=bases[(pc>>2)&4095]>=2; alternate=direction; provider=0;
            expected_base_indices[word_num*12+:12]=12'(pc>>2);
            for (integer t=0;t<4;t=t+1) begin
                case(t)
                    0:length=4;
                    1:length=12;
                    2:length=32;
                    default:length=96;
                endcase
                index=((pc>>2)^fold(history,length,9,0))&511;
                tag_value=((pc>>11)^fold(history,length,10,0)^fold(history,length,9,1))&1023;
                expected_indices[word_num*36+t*9+:9]=9'(index);
                expected_tags[word_num*40+t*10+:10]=10'(tag_value);
                row=rows[t][index];
                if (row[15] && int'(row[14:5])==tag_value) begin
                    alternate=direction; direction=row[4:2]>=4; provider=t+1;
                end
            end
            expected_prediction[word_num]=direction;
            expected_alternate[word_num]=alternate;
            expected_provider[word_num*3+:3]=3'(provider);
        end
    endtask
    task automatic train_ex(input integer id);
        ex_predict_train_valid_i=(id>=0);
        if (id>=0) begin
            ex_predict_train_tag_i=TAG_BITS'(id);
            ex_predict_train_taken_i=events[id].taken;
            ex_predict_train_provider_i=events[id].provider;
            ex_predict_train_prediction_i=events[id].prediction;
            ex_predict_train_alternate_i=events[id].alternate;
            ex_predict_train_index0_i=events[id].indices[0+:9];
            ex_predict_train_tag0_i=events[id].tags[0+:10];
            ex_predict_train_index1_i=events[id].indices[9+:9];
            ex_predict_train_tag1_i=events[id].tags[10+:10];
            ex_predict_train_index2_i=events[id].indices[18+:9];
            ex_predict_train_tag2_i=events[id].tags[20+:10];
            ex_predict_train_index3_i=events[id].indices[27+:9];
            ex_predict_train_tag3_i=events[id].tags[30+:10];
            ex_predict_train_base_index_i=events[id].base;
        end
    endtask
    task automatic train_mem(input integer id);
        mem_predict_train_valid_i=(id>=0);
        if (id>=0) begin
            mem_predict_train_tag_i=TAG_BITS'(id);
            mem_predict_train_taken_i=events[id].taken;
            mem_predict_train_provider_i=events[id].provider;
            mem_predict_train_prediction_i=events[id].prediction;
            mem_predict_train_alternate_i=events[id].alternate;
            mem_predict_train_index0_i=events[id].indices[0+:9];
            mem_predict_train_tag0_i=events[id].tags[0+:10];
            mem_predict_train_index1_i=events[id].indices[9+:9];
            mem_predict_train_tag1_i=events[id].tags[10+:10];
            mem_predict_train_index2_i=events[id].indices[18+:9];
            mem_predict_train_tag2_i=events[id].tags[20+:10];
            mem_predict_train_index3_i=events[id].indices[27+:9];
            mem_predict_train_tag3_i=events[id].tags[30+:10];
            mem_predict_train_base_index_i=events[id].base;
        end
    endtask
    // Schedule only event identities and latency; rows come from the golden tables at write.
    task automatic drive(input integer mem_id, input integer ex_id,
        input bit cancel_ex, input bit cancel_both);
        @(negedge clk_i);
        // v0.7 W1 has only the EX event; keep the same independent row model.
        if (ISSUE_WIDTH == 1) begin
            if (ex_id < 0) ex_id=mem_id;
            mem_id=-1;
        end
        train_mem(mem_id); train_ex(ex_id);
        cancel_valid_i=cancel_ex; cancel_tag_i=cancel_both ? TAG_BITS'(0) : TAG_BITS'(ex_id);
        f1_valid_i=1; f1_pc_i=random_queries && cycle[0] ?
            (32'($urandom)&32'h001ffffc) : 32'(shared_index)*4;
        mv=(mem_id>=0) && mem_predict_train_token_i && !(cancel_ex && (cancel_both || mem_id>=ex_id));
        ev=(ex_id>=0) && ex_predict_train_token_i && !cancel_ex;
        if (cancel_ex && !cancel_both) canceled=canceled+1;
        if (cancel_ex && cancel_both) both_canceled=both_canceled+1;
        selector=int'(mem_id>=0)*2+int'(ex_id>=0);
        if (selector>0) arrivals[int'(queued_valid)][selector]++;
        trainings=trainings+int'(mv)+int'(ev);
        selected_mem=(mem_id>=0) && mem_predict_train_token_i;
        if (queued_valid) begin
            if (mv && ev) q_both=q_both+1;
            if (mv != ev) q_one=q_one+1;
        end
        #1;
        if (dut.write_valid_w !== future_valid[0])
            $fatal(1,"write visibility cycle %0d got=%b expected=%b",cycle,
                dut.write_valid_w,future_valid[0]);
        if (LATENCY==2 && future_valid[1]) begin
            if(dut.g_row_capture[0].match_current_w) tag_current++;
            else if(dut.g_row_capture[0].match_previous_w) tag_previous++;
            if(dut.g_row_capture[1].match_current_w) tag_current++;
            else if(dut.g_row_capture[1].match_previous_w) tag_previous++;
            if(dut.g_row_capture[2].match_current_w) tag_current++;
            else if(dut.g_row_capture[2].match_previous_w) tag_previous++;
            if(dut.g_row_capture[3].match_current_w) tag_current++;
            else if(dut.g_row_capture[3].match_previous_w) tag_previous++;
            if (future_valid[0] && future[0].base==future[1].base)
                current_base_bypass=current_base_bypass+1;
            else if (last_write_valid && last_write_base==future[1].base)
                previous_base_bypass=previous_base_bypass+1;
        end
        future_write=future[0];
        last_write_valid=future_valid[0]; last_write_base=future[0].base;
        if (future_valid[0]) begin
            current=future[0]; update_event(current);
            if (dut.write_indices_w !== current.indices || dut.write_base_index_w !== current.base ||
                dut.write_rows_w !== expected_rows || dut.write_mask_w !== expected_mask ||
                dut.write_base_w !== expected_base)
                $fatal(1,"write event %0d cycle %0d idx=%h/%h rows=%h/%h mask=%h/%h base=%h/%h",
                    writes,cycle,dut.write_indices_w,current.indices,dut.write_rows_w,expected_rows,
                    dut.write_mask_w,expected_mask,dut.write_base_w,expected_base);
            for (integer t=0;t<4;t=t+1)
                if (expected_mask[t])
                    rows[t][current.indices[t*9+:9]]=expected_rows[t*16+:16];
            bases[current.base]=expected_base;
            writes=writes+1;
        end
        // A write is visible to this cycle's query; future events remain invisible.
        predict();
        chosen_valid=0;
        if (queued_valid) begin
            chosen=queued; chosen_valid=1;
            queued_valid=mv || ev;
            if (mv) queued=events[mem_id];
            else if (ev) queued=events[ex_id];
            if (mv && ev) dropped=dropped+1;
        end else begin
            if (selected_mem || ((ex_id>=0) && ex_predict_train_token_i)) begin
                chosen=selected_mem ? events[mem_id] : events[ex_id];
                chosen_valid=selected_mem ? mv : ev;
                queued_valid=selected_mem && ev;
                if (queued_valid) queued=events[ex_id];
            end
        end
        future_valid[0]=future_valid[1]; future[0]=future[1]; future_valid[1]=0;
        future_valid[LATENCY-1]=chosen_valid; future[LATENCY-1]=chosen;
        @(posedge clk_i); #1;
        if (last_write_valid && expected_mask[0]) begin
            row_check=dut.g_table[0].u_train.memory_r[future_write.indices[0+:9]];
            mirror0=dut.g_table[0].g_bank[0].u_predict.memory_r[future_write.indices[1+:8]];
            mirror1=dut.g_table[0].g_bank[1].u_predict.memory_r[future_write.indices[1+:8]];
            if (row_check!==expected_rows[0+:16] ||
                (future_write.indices[0] ? mirror1 : mirror0)!==row_check)
                $fatal(1,"mirror table 0 cycle=%0d",cycle);
        end
        if (last_write_valid && expected_mask[1]) begin
            row_check=dut.g_table[1].u_train.memory_r[future_write.indices[9+:9]];
            mirror0=dut.g_table[1].g_bank[0].u_predict.memory_r[future_write.indices[10+:8]];
            mirror1=dut.g_table[1].g_bank[1].u_predict.memory_r[future_write.indices[10+:8]];
            if (row_check!==expected_rows[16+:16] ||
                (future_write.indices[9] ? mirror1 : mirror0)!==row_check)
                $fatal(1,"mirror table 1 cycle=%0d",cycle);
        end
        if (last_write_valid && expected_mask[2]) begin
            row_check=dut.g_table[2].u_train.memory_r[future_write.indices[18+:9]];
            mirror0=dut.g_table[2].g_bank[0].u_predict.memory_r[future_write.indices[19+:8]];
            mirror1=dut.g_table[2].g_bank[1].u_predict.memory_r[future_write.indices[19+:8]];
            if (row_check!==expected_rows[32+:16] ||
                (future_write.indices[18] ? mirror1 : mirror0)!==row_check)
                $fatal(1,"mirror table 2 cycle=%0d",cycle);
        end
        if (last_write_valid && expected_mask[3]) begin
            row_check=dut.g_table[3].u_train.memory_r[future_write.indices[27+:9]];
            mirror0=dut.g_table[3].g_bank[0].u_predict.memory_r[future_write.indices[28+:8]];
            mirror1=dut.g_table[3].g_bank[1].u_predict.memory_r[future_write.indices[28+:8]];
            if (row_check!==expected_rows[48+:16] ||
                (future_write.indices[27] ? mirror1 : mirror0)!==row_check)
                $fatal(1,"mirror table 3 cycle=%0d",cycle);
        end

        if(last_write_valid) begin
            if(dut.u_base_train.memory_r[future_write.base]!==expected_base ||
                (future_write.base[0] ?
                    dut.g_base_bank[1].u_predict.memory_r[future_write.base[11:1]] :
                    dut.g_base_bank[0].u_predict.memory_r[future_write.base[11:1]])!==expected_base)
                $fatal(1,"base mirror cycle=%0d",cycle);
        end
        if (!f2_valid_o || f2_prediction_o !== expected_prediction ||
            f2_alternate_o !== expected_alternate || f2_provider_o !== expected_provider ||
            f2_indices_o !== expected_indices || f2_tags_o !== expected_tags ||
            f2_base_indices_o !== expected_base_indices)
            $fatal(1,"F1/F2 visible cycle %0d pred=%b/%b provider=%h/%h idx=%h/%h tags=%h/%h",
                cycle,f2_prediction_o,expected_prediction,f2_provider_o,expected_provider,
                f2_indices_o,expected_indices,f2_tags_o,expected_tags);
        if (mv) history={history[94:0],events[mem_id].taken};
        if (ev) history={history[94:0],events[ex_id].taken};
        if (dut.history_r !== history) $fatal(1,"filtered history cycle=%0d",cycle);
        cycle=cycle+1;
    endtask
    initial begin
        clk_i='0;
        rst_n_i='0;
        f1_valid_i='0;
        f1_pc_i='0;
        ex_predict_train_valid_i='0;
        ex_predict_train_tag_i='0;
        ex_predict_train_taken_i='0;
        ex_predict_train_token_i='0;
        ex_predict_train_provider_i='0;
        ex_predict_train_prediction_i='0;
        ex_predict_train_alternate_i='0;
        ex_predict_train_index0_i='0;
        ex_predict_train_index1_i='0;
        ex_predict_train_index2_i='0;
        ex_predict_train_index3_i='0;
        ex_predict_train_tag0_i='0;
        ex_predict_train_tag1_i='0;
        ex_predict_train_tag2_i='0;
        ex_predict_train_tag3_i='0;
        ex_predict_train_base_index_i='0;
        mem_predict_train_valid_i='0;
        mem_predict_train_tag_i='0;
        mem_predict_train_taken_i='0;
        mem_predict_train_token_i='0;
        mem_predict_train_provider_i='0;
        mem_predict_train_prediction_i='0;
        mem_predict_train_alternate_i='0;
        mem_predict_train_index0_i='0;
        mem_predict_train_index1_i='0;
        mem_predict_train_index2_i='0;
        mem_predict_train_index3_i='0;
        mem_predict_train_tag0_i='0;
        mem_predict_train_tag1_i='0;
        mem_predict_train_tag2_i='0;
        mem_predict_train_tag3_i='0;
        mem_predict_train_base_index_i='0;
        age_head_i='0;
        cancel_valid_i='0;
        cancel_tag_i='0;
        junk=$urandom(seed);
        ex_predict_train_token_i=1; mem_predict_train_token_i=1;
        for (i=0;i<4096;i=i+1) bases[i]=1;
        #12; rst_n_i=1;
        events[0]='0; events[1]='0;
        events[0].taken=1; events[1].taken=1;
        ex_predict_train_token_i=0; mem_predict_train_token_i=0;
        drive(0,1,0,0);
        repeat(3) drive(-1,-1,0,0);
        if(history!==0 || writes!=0) $fatal(1,"cold BTB token advanced TAGE state");
        cold_filtered=2;
        ex_predict_train_token_i=1; mem_predict_train_token_i=1;
        shared_index=0;
        for(integer provider=0;provider<4;provider++) begin
            events[0]='0; events[0].provider=3'(provider); events[0].prediction=1;
            drive(-1,0,0,0);
            repeat(2) drive(-1,-1,0,0);
            if(f2_provider_o[2:0]!==3'(provider+1))
                $fatal(1,"directed provider expected=%0d got=%0d",provider+1,f2_provider_o[2:0]);
        end
        if($test$plusargs("ALL_ROWS")) begin
            for(integer row=0;row<512;row++) for(integer provider=0;provider<4;provider++) begin
                shared_index=row;
                events[0]='0; events[0].provider=3'(provider); events[0].prediction=1;
                events[0].base=12'(row);
                for(integer t=0;t<4;t++) events[0].indices[t*9+:9]=9'(row);
                drive(-1,0,0,0);
                repeat(2) drive(-1,-1,0,0);
            end
        end
        events[0]='0; events[0].taken=1;
        events[0].base=4095;
        shared_index=4095;
        drive(-1,0,0,0);
        drive(-1,-1,0,0);
        if(f2_prediction_o[0]!==0) $fatal(1,"T0+1 query saw training early");
        drive(-1,-1,0,0);
        if(f2_prediction_o[0]!==1) $fatal(1,"T0+2 query missed training");
        repeat(3) drive(-1,-1,0,0);
        // Distinguish the next-longest alternate from the base and shorter providers.
        shared_index=0;
        events[0]='0; events[0].provider=1;
        drive(-1,0,0,0);
        events[0].provider=3; events[0].prediction=1; events[0].taken=1;
        repeat(2) drive(-1,0,0,0);
        events[0]='0; events[0].provider=4;
        for(integer t=0;t<4;t++) begin
            events[0].indices[t*9+:9]=511;
            events[0].tags[t*10+:10]=1023;
        end
        repeat(96) drive(-1,0,0,0);
        repeat(3) drive(-1,-1,0,0);
        if(f2_provider_o[2:0]!==4 || f2_prediction_o[0]!==0 || f2_alternate_o[0]!==1)
            $fatal(1,"next-longest alternate must differ from base and shorter providers");
        alternate_checks=1;
        // Each provider must override a not-taken base and retain it as alternate.
        for(integer provider=1;provider<=4;provider++) begin
            target_pc='h180100+provider*256;
            shared_index=target_pc>>2;
            events[0]='0; events[0].provider=4; events[0].base=12'(shared_index);
            drive(0,-1,0,0);
            repeat(2) drive(-1,-1,0,0);
            target_history={history[94:0],1'b1};
            events[0].provider=3'(provider-1); events[0].taken=1;
            for(integer t=0;t<4;t++) begin
                case(t)
                    0:target_length=4;
                    1:target_length=12;
                    2:target_length=32;
                    default:target_length=96;
                endcase
                events[0].indices[t*9+:9]=9'((target_pc>>2)^
                    fold(target_history,target_length,9,0));
                events[0].tags[t*10+:10]=10'((target_pc>>11)^
                    fold(target_history,target_length,10,0)^
                    fold(target_history,target_length,9,1));
            end
            drive(0,-1,0,0);
            repeat(2) drive(-1,-1,0,0);
            if(f2_provider_o[2:0]!==3'(provider) || f2_prediction_o[0]!==1 ||
                f2_alternate_o[0]!==0) $fatal(1,"provider/alternate directions %0d",provider);
            direction_checks++;
        end
        random_queries=1;
        for (batch=0;batch<5000;batch=batch+1) begin
            shared_index=$test$plusargs("ALL_ROWS") ? batch%512 :
                (batch==0 ? 0 : int'($urandom_range(0,3)));
            for (n=0;n<6;n=n+1) begin
                events[n].taken=batch==0 ? 0 : 1'($urandom);
                events[n].provider=batch==0 ? 0 : 3'($urandom_range(0,4));
                events[n].prediction=batch==0 ? 1 : 1'($urandom);
                events[n].alternate=!events[n].prediction;
                events[n].base=12'(shared_index);
                for (p=0;p<4;p=p+1) begin
                    events[n].indices[p*9+:9]=9'(shared_index);
                    events[n].tags[p*10+:10]= batch%7==0 ? 10'(batch%1024) : 10'd0;
                end
            end
            // A,B,A writes exercise the C2 prior-write collision path as well as A,A,A.
            if (batch%2==1) begin
                events[1].base=12'((shared_index+1)%4);
                for (p=0;p<4;p=p+1)
                    events[1].indices[p*9+:9]=9'((shared_index+1)%4);
            end
            // Three successive selected events share rows (A,A,A) or A,B,A.
            drive(0,-1,0,0);
            drive(-1,1,0,0);
            drive(2,-1,0,0);
            drive(-1,-1,0,0);
            drive(-1,-1,0,0);
            drive(0,1,0,0);
            drive(2,3,0,0);
            drive(4,-1,0,0);
            drive(-1,5,0,0);
            drive(-1,-1,0,0);
            drive(0,1,1,0);
            drive(2,3,1,1);
            for (integer k=0;k<12;k++) begin
                mode=int'($urandom_range(0,3));
                drive(mode[1] ? 0 : -1,mode[0] ? 1 : -1,0,0);
            end
            repeat(4) drive(-1,-1,0,0);
        end
        if (trainings<29000 || allocations==0 || provider_hits==0 || pressure_only==0 ||
            (ISSUE_WIDTH==2 && (q_both==0 || q_one==0 || dropped==0)) || canceled==0)
            $fatal(1,"coverage missing training=%0d allocate=%0d provider=%0d pressure=%0d",
                trainings,allocations,provider_hits,pressure_only);
        for (integer q=0;q<2;q++) for(integer a=1;a<4;a++) begin
            $display("arrival Q=%0d MEM/EX=%0d count=%0d",q,a,arrivals[q][a]);
            if((ISSUE_WIDTH==2 || (q==0 && a==1)) && arrivals[q][a]==0) $fatal(1,"missing arrival case");
        end
        if (both_canceled==0 || tag_current==0 || tag_previous==0 ||
            current_base_bypass==0 || previous_base_bypass==0)
            $fatal(1,"C2 source/bypass coverage missing");
        $display("PASS per-event training=%0d writes=%0d EX-drop=%0d alloc=%0d provider=%0d pressure=%0d",
            trainings,writes,dropped,allocations,provider_hits,pressure_only);
        $display("coverage Qboth=%0d Qone=%0d canceled=%0d both_cancel=%0d",
            q_both,q_one,canceled,both_canceled);
        $display("capture base bypass current=%0d previous=%0d",
            current_base_bypass,previous_base_bypass);
        $display("tag bypass current=%0d previous=%0d",tag_current,tag_previous);
        if(cold_filtered!=2 || direction_checks!=4 || alternate_checks!=1)
            $fatal(1,"directed coverage missing");
        $display("cold-token=%0d provider-direction=%0d alternate=%0d latency=2",
            cold_filtered,direction_checks,alternate_checks);
        $finish;
    end
endmodule
