module control_tb;
    logic clk_i;
    logic rst_n_i;
    logic soft_reset_i;
    logic doorbell_i;
    logic abort_i;
    logic bus_fault_i;
    logic [31:0] desc_base_i;
    logic [31:0] desc_count_i;
    logic geom_idle_i;
    logic geom_quiet_i;
    logic tile_quiet_i;
    logic memory_quiet_i;
    logic pixel_quiet_i;
    logic geom_slot_ready_valid_i;
    logic geom_slot_ready_slot_i;
    logic cmd_arvalid_o;
    logic cmd_arready_i;
    logic [31:0] cmd_araddr_o;
    logic cmd_rvalid_i;
    logic cmd_rready_o;
    logic [255:0] cmd_rdata_i;
    logic gcmd_valid_o;
    logic gcmd_ready_i;
    logic [255:0] gcmd_data_o;
    logic work_valid_o;
    logic work_ready_i;
    logic work_kind_o;
    logic [31:0] work_desc_o;
    logic [31:0] work_frame_o;
    logic [19:0] work_range_o;
    logic work_done_i;
    logic busy_o;
    logic idle_o;
    logic list_ready_o;
    logic gpu_stop_o;
    logic [3:0] slot_status_o;
    logic done_o;
    logic frame_o;
    logic fence_o;
    logic fault_o;
    logic aborted_o;
    logic [31:0] frame_id_o;
    logic [31:0] fence_sequence_o;
    logic [1:0] fault_code_o;
    always #5 clk_i = ~clk_i;
    edrv32_gpu2_cmd_control dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .soft_reset_i(soft_reset_i),
        .doorbell_i(doorbell_i),
        .abort_i(abort_i),
        .bus_fault_i(bus_fault_i),
        .desc_base_i(desc_base_i),
        .desc_count_i(desc_count_i),
        .geom_idle_i(geom_idle_i),
        .geom_quiet_i(geom_quiet_i),
        .tile_quiet_i(tile_quiet_i),
        .memory_quiet_i(memory_quiet_i),
        .pixel_quiet_i(pixel_quiet_i),
        .geom_slot_ready_valid_i(geom_slot_ready_valid_i),
        .geom_slot_ready_slot_i(geom_slot_ready_slot_i),
        .cmd_arvalid_o(cmd_arvalid_o),
        .cmd_arready_i(cmd_arready_i),
        .cmd_araddr_o(cmd_araddr_o),
        .cmd_rvalid_i(cmd_rvalid_i),
        .cmd_rready_o(cmd_rready_o),
        .cmd_rdata_i(cmd_rdata_i),
        .gcmd_valid_o(gcmd_valid_o),
        .gcmd_ready_i(gcmd_ready_i),
        .gcmd_data_o(gcmd_data_o),
        .work_valid_o(work_valid_o),
        .work_ready_i(work_ready_i),
        .work_kind_o(work_kind_o),
        .work_desc_o(work_desc_o),
        .work_frame_o(work_frame_o),
        .work_range_o(work_range_o),
        .work_done_i(work_done_i),
        .busy_o(busy_o),
        .idle_o(idle_o),
        .list_ready_o(list_ready_o),
        .gpu_stop_o(gpu_stop_o),
        .slot_status_o(slot_status_o),
        .done_o(done_o),
        .frame_o(frame_o),
        .fence_o(fence_o),
        .fault_o(fault_o),
        .aborted_o(aborted_o),
        .frame_id_o(frame_id_o),
        .fence_sequence_o(fence_sequence_o),
        .fault_code_o(fault_code_o)
    );

    logic [255:0] memory [0:255];
    integer dones, frames, fences, faults, aborts, geoms, works;
    integer cycles;
    always @(posedge clk_i) begin
        if (rst_n_i) begin
            cycles <= cycles + 1;
            if (cycles > 5000) $fatal(1, "control timeout");
            if (done_o) dones <= dones + 1;
            if (frame_o) frames <= frames + 1;
            if (fence_o) fences <= fences + 1;
            if (fault_o) faults <= faults + 1;
            if (aborted_o) aborts <= aborts + 1;
            if (gcmd_valid_o && gcmd_ready_i) geoms <= geoms + 1;
            if (work_valid_o && work_ready_i) works <= works + 1;
            if (cmd_rvalid_i && cmd_rready_o) cmd_rvalid_i <= 0;
            if (cmd_arvalid_o && cmd_arready_i) begin
                cmd_rvalid_i <= 1;
                cmd_rdata_i <= memory[cmd_araddr_o[12:5]];
            end
        end else cmd_rvalid_i <= 0;
    end
    task tick(input integer n);
        repeat (n) @(negedge clk_i);
    endtask
    task reset_dut;
        rst_n_i = 0;
        soft_reset_i = 0;
        doorbell_i = 0;
        abort_i = 0;
        bus_fault_i = 0;
        desc_base_i = 0;
        desc_count_i = 0;
        geom_idle_i = 1;
        geom_quiet_i = 1;
        tile_quiet_i = 1;
        memory_quiet_i = 1;
        pixel_quiet_i = 1;
        geom_slot_ready_valid_i = 0;
        geom_slot_ready_slot_i = 0;
        cmd_arready_i = 1;
        gcmd_ready_i = 1;
        work_ready_i = 0;
        work_done_i = 0;
        dones=0; frames=0; fences=0; faults=0; aborts=0;
        geoms=0; works=0; cycles=0;
        tick(3);
        rst_n_i = 1;
        tick(2);
    endtask
    task command(input integer index, input logic [7:0] op,
                 input logic slot, input logic [31:0] seq,
                 input logic [31:0] address, input logic [19:0] range_bits);
        memory[index] = {128'b0, 12'b0, range_bits, address, seq, 23'b0, slot, op};
    endtask
    task submit(input logic [31:0] base, input logic [31:0] count);
        desc_base_i=base; desc_count_i=count; doorbell_i=1;
        tick(1); doorbell_i=0;
        // Shadow writes after submission must not affect the accepted descriptor.
        desc_base_i=32'h1fc0; desc_count_i=32'hff;
    endtask
    task ready_slot(input logic slot);
        geom_slot_ready_slot_i=slot; geom_slot_ready_valid_i=1;
        tick(1); geom_slot_ready_valid_i=0;
    endtask
    task finish_work;
        work_done_i=1; tick(1); work_done_i=0; tick(3);
    endtask
    task do_abort;
        abort_i=1; tick(1); abort_i=0;
        wait(aborted_o); tick(2);
        if (!idle_o || busy_o || slot_status_o != 0 || gpu_stop_o)
            $fatal(1, "ABORT did not free lists and slots");
    endtask
    initial begin
        clk_i=0;
        reset_dut();
        // Earlier pending frame prevents a later empty list from retiring first.
        command(0,8'h10,0,11,32'h1000,0);
        command(1,8'h41,0,11,0,20'h7c21);
        submit(0,2);
        tick(1);
        if (list_ready_o) $fatal(1,"LIST_READY while decoding");
        submit(32'h100,0); // ignored because decoding is active
        wait(list_ready_o); tick(1);
        if (geoms != 2) $fatal(1,"geometry forwarding %0d",geoms);
        submit(32'h200,0);
        tick(5);
        if (list_ready_o || dones != 0 || !busy_o) $fatal(1,"two list ordering");
        ready_slot(0);
        wait(work_valid_o); tick(1);
        if (work_desc_o!=32'h1000 || work_frame_o!=11 || work_range_o!=20'h7c21)
            $fatal(1,"frame ownership payload");
        work_ready_i=1; tick(1); work_ready_i=0;
        tick(2);
        if (slot_status_o[1:0] != 3) $fatal(1,"slot not RENDER");
        finish_work(); tick(4);
        if(dones!=2 || frames!=1 || frame_id_o!=11 || !idle_o)
            $fatal(1,"ordered completion d=%0d f=%0d",dones,frames);

        // Reuse stalls FRAME_BEGIN while queued work continues independently.
        reset_dut();
        command(0,8'h10,0,21,32'h1000,0);
        command(1,8'h41,0,21,0,0);
        command(2,8'h10,0,22,32'h2000,0);
        command(3,8'h41,0,22,0,0);
        submit(0,4); tick(24);
        if(geoms!=2 || list_ready_o) $fatal(1,"slot reuse failed to stall");
        ready_slot(0); wait(work_valid_o); tick(1);
        work_ready_i=1; tick(1); work_ready_i=0;
        finish_work(); tick(20);
        if(geoms!=4 || frames!=1) $fatal(1,"slot reuse restart");
        ready_slot(0); wait(work_valid_o); tick(1);
        work_ready_i=1; tick(1); work_ready_i=0;
        finish_work(); tick(4);
        if(dones!=1 || frames!=2 || frame_id_o!=22) $fatal(1,"second frame");

        // Invalidate stays ordered before FENCE and waits backend completion.
        reset_dut();
        command(0,8'h43,0,0,0,0);
        command(1,8'h42,0,32'habcd1234,0,0);
        submit(0,2); wait(work_valid_o); tick(1);
        if(!work_kind_o) $fatal(1,"invalidate kind");
        work_ready_i=1; tick(1); work_ready_i=0;
        memory_quiet_i=0; pixel_quiet_i=0; geom_idle_i=0;
        tick(12);
        if((fences != 0) || (dones != 0)) $fatal(1,"early fence");
        finish_work(); memory_quiet_i=1; pixel_quiet_i=1;
        tick(4); if((fences != 0)) $fatal(1,"fence ignored geometry");
        geom_idle_i=1; wait(fence_o);
        if(fence_sequence_o!=32'habcd1234) $fatal(1,"fence sequence");
        tick(5); if(dones!=1 || fences!=1) $fatal(1,"fence retirement");

        // Undefined opcode preserves list, no stop, until software ABORT.
        reset_dut();
        command(0,8'hfe,0,0,0,0);
        submit(0,1); wait(fault_o); tick(2);
        if(fault_code_o!=1 || !busy_o || list_ready_o || gpu_stop_o || (dones != 0))
            $fatal(1,"ERR1 ownership");
        do_abort(); if((dones != 0)) $fatal(1,"aborted list completed");

        // ERR2 retains the failed list and raises stop; ABORT waits issued AR/R.
        reset_dut();
        cmd_arready_i=0;
        submit(0,1); tick(2);
        bus_fault_i=1; tick(1); bus_fault_i=0;
        tick(3);
        if(!gpu_stop_o || !busy_o || fault_code_o!=2 || !cmd_arvalid_o)
            $fatal(1,"ERR2 or held AR");
        abort_i=1; geom_quiet_i=0; tick(1); abort_i=0;
        cmd_arready_i=1; tick(6);
        if((aborts != 0) || !gpu_stop_o || cmd_arvalid_o || cmd_rready_o)
            $fatal(1,"abort drain ordering");
        geom_quiet_i=1; wait(aborted_o); tick(3);
        if(!idle_o || (dones != 0) || aborts!=1 || faults!=1) $fatal(1,"ERR2 abort");
        soft_reset_i=1; tick(1); soft_reset_i=0; tick(1);
        if(!idle_o || !list_ready_o || slot_status_o!=0 || gpu_stop_o)
            $fatal(1,"SOFT_RST command state");
        $display("PASS command control: lists, slots, invalidation, fence, ERR1/2, ABORT");
        $finish;
    end
endmodule
