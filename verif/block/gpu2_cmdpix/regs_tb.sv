module regs_tb;
    logic clk_i;
    logic rst_n_i;
    logic [31:0] s_apb_paddr_i;
    logic [31:0] s_apb_pwdata_i;
    logic s_apb_psel_i;
    logic s_apb_penable_i;
    logic s_apb_pwrite_i;
    logic [31:0] s_apb_prdata_o;
    logic s_apb_pready_o;
    logic s_apb_pslverr_o;
    logic busy_i;
    logic idle_i;
    logic list_ready_i;
    logic [3:0] slot_status_i;
    logic done_i;
    logic frame_i;
    logic [31:0] frame_id_i;
    logic fence_i;
    logic [31:0] fence_sequence_i;
    logic fault_i;
    logic [1:0] fault_code_i;
    logic aborted_i;
    logic [31:0] caps_i;
    logic [59:0] perf_events_i;
    logic enable_o;
    logic abort_o;
    logic soft_reset_o;
    logic doorbell_o;
    logic [31:0] desc_base_o;
    logic [31:0] desc_count_o;
    logic irq_o;
    always #5 clk_i=~clk_i;
    edrv32_gpu2_cmd_regs dut (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .s_apb_paddr_i(s_apb_paddr_i),
        .s_apb_pwdata_i(s_apb_pwdata_i),
        .s_apb_psel_i(s_apb_psel_i),
        .s_apb_penable_i(s_apb_penable_i),
        .s_apb_pwrite_i(s_apb_pwrite_i),
        .s_apb_prdata_o(s_apb_prdata_o),
        .s_apb_pready_o(s_apb_pready_o),
        .s_apb_pslverr_o(s_apb_pslverr_o),
        .busy_i(busy_i),
        .idle_i(idle_i),
        .list_ready_i(list_ready_i),
        .slot_status_i(slot_status_i),
        .done_i(done_i),
        .frame_i(frame_i),
        .frame_id_i(frame_id_i),
        .fence_i(fence_i),
        .fence_sequence_i(fence_sequence_i),
        .fault_i(fault_i),
        .fault_code_i(fault_code_i),
        .aborted_i(aborted_i),
        .caps_i(caps_i),
        .perf_events_i(perf_events_i),
        .enable_o(enable_o),
        .abort_o(abort_o),
        .soft_reset_o(soft_reset_o),
        .doorbell_o(doorbell_o),
        .desc_base_o(desc_base_o),
        .desc_count_o(desc_count_o),
        .irq_o(irq_o)
    );

    task tick(input integer n);
        repeat(n) @(negedge clk_i);
    endtask
    task setup(input logic write_bit, input logic [31:0] addr, input logic [31:0] data);
        s_apb_psel_i=1; s_apb_penable_i=0; s_apb_pwrite_i=write_bit;
        s_apb_paddr_i=addr; s_apb_pwdata_i=data; tick(1);
        s_apb_penable_i=1; #1;
    endtask
    task finish_apb;
        tick(1); s_apb_psel_i=0; s_apb_penable_i=0;
    endtask
    task write_reg(input logic [31:0] addr, input logic [31:0] data);
        setup(1,addr,data); finish_apb();
    endtask
    task read_reg(input logic [31:0] addr, input logic [31:0] expected);
        setup(0,addr,0);
        if(s_apb_prdata_o !== expected || !s_apb_pready_o || s_apb_pslverr_o)
            $fatal(1,"APB addr=%h actual=%h expected=%h",addr,s_apb_prdata_o,expected);
        finish_apb();
    endtask
    initial begin
        clk_i=0; rst_n_i=0;
        s_apb_paddr_i=0; s_apb_pwdata_i=0; s_apb_psel_i=0;
        s_apb_penable_i=0; s_apb_pwrite_i=0;
        busy_i=0; idle_i=1; list_ready_i=1; slot_status_i=0;
        done_i=0; frame_i=0; frame_id_i=0; fence_i=0; fence_sequence_i=0;
        fault_i=0; fault_code_i=0; aborted_i=0; caps_i=32'h23;
        perf_events_i=0;
        tick(3); rst_n_i=1; tick(2);
        read_reg(0,32'h60200); read_reg(4,0); read_reg(8,2);
        read_reg(12,0); read_reg(16,0); read_reg(20,0);
        read_reg(32,0); read_reg(36,0); read_reg(40,0); read_reg(44,0);
        read_reg(32'h100,0); read_reg(32'h104,0); read_reg(32'h108,0);
        read_reg(32'h10c,32'h23); read_reg(32'h110,1);
        for(integer p=0;p<16;p=p+1) read_reg(32'h40+4*p,0);
        // Data/address selection in access uses only the captured setup payload.
        setup(1,32'h20,32'h12340000);
        s_apb_paddr_i=32'h24; s_apb_pwdata_i=32'hbad;
        finish_apb(); read_reg(32'h20,32'h12340000); read_reg(32'h24,0);
        write_reg(32'h24,7); write_reg(4,1);
        if(!enable_o || desc_base_o!=32'h12340000 || desc_count_o!=7)
            $fatal(1,"descriptor/ENABLE");
        setup(1,32'h28,0);
        if(!doorbell_o) $fatal(1,"doorbell missing");
        finish_apb(); list_ready_i=0;
        setup(1,32'h28,0);
        if(doorbell_o) $fatal(1,"doorbell while LIST_READY=0");
        finish_apb();
        write_reg(12,7);
        done_i=1; frame_i=1; frame_id_i=32'h555;
        fence_i=1; fence_sequence_i=32'h87654321;
        fault_i=1; fault_code_i=2;
        tick(1); done_i=0; frame_i=0; fence_i=0; fault_i=0;
        read_reg(8,6); read_reg(16,7); read_reg(20,2);
        read_reg(44,1); read_reg(32'h104,32'h555);
        read_reg(32'h108,32'h87654321);
        if(!irq_o) $fatal(1,"IRQ mask");
        write_reg(16,7); read_reg(16,0); read_reg(20,0); read_reg(8,6);
        if(irq_o) $fatal(1,"IRQ W1C");
        // Hardware set wins W1C; ABORT clears status ERROR, preserving public counters.
        setup(1,16,7); fault_i=1; fault_code_i=1;
        finish_apb(); fault_i=0;
        read_reg(16,2); read_reg(20,1);
        aborted_i=1; tick(1); aborted_i=0;
        read_reg(8,2); read_reg(44,1); read_reg(32'h104,32'h555);
        // All event nibbles are captured then accumulated, including counts >1.
        perf_events_i=60'hfedcba987654321; tick(1); perf_events_i=0;
        tick(1);
        for(integer p=0;p<15;p=p+1) read_reg(32'h40+4*p,32'(p+1));
        read_reg(32'h7c,0);
        setup(1,4,4); if(!abort_o || soft_reset_o) $fatal(1,"ABORT pulse");
        finish_apb();
        setup(1,4,8); if(!soft_reset_o || abort_o) $fatal(1,"SOFT_RST pulse");
        finish_apb(); tick(1);
        read_reg(4,0); read_reg(12,0); read_reg(16,0); read_reg(20,0);
        read_reg(32,0); read_reg(36,0); read_reg(44,0);
        read_reg(32'h104,0); read_reg(32'h108,0);
        for(integer p=0;p<16;p=p+1) read_reg(32'h40+4*p,0);
        if(abort_o || soft_reset_o || doorbell_o) $fatal(1,"control pulse persisted");
        $display("PASS APB registers: full map, setup capture, W1C, PERF, IRQ, pulses");
        $finish;
    end
endmodule
