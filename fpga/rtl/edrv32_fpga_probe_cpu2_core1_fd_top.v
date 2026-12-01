// File: edrv32_fpga_probe_cpu2_core1_fd_top.v
// Spec: cpu-v2-spec 2.2, 5.6, 7; fpu-spec 7.
// Description: The single-issue core timing probe with FPU_FORMAT=FD.
// Clock domain: clk_sys.
module edrv32_fpga_probe_cpu2_core1_fd_top (
    // Clock and asynchronous board reset.
    input wire clk_i,
    input wire rst_n_i,

    // Serial stimulus and folded observation.
    input wire stim_i,
    output wire obs_o
);
    edrv32_fpga_probe_cpu2_core1_top #(
        .FPU_FORMAT("FD")
    ) u_probe (
        .clk_i(clk_i),
        .rst_n_i(rst_n_i),
        .stim_i(stim_i),
        .obs_o(obs_o)
    );
endmodule
