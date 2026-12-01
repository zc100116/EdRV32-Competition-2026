# Run with ModelSim: vsim -c -do "do <absolute path to this file>"
# Generated IP and vendor files remain outside the repository.
transcript on
onerror {quit -code 1 -f}
set repo_root G:/orca/p136/EdRV32-Competition-2026
set task_src $repo_root/tasks/win/20261201-136-cpu2-ip-equivalence/src
set ip_root G:/orca/p135/EdRV32-FPGA/w1d/ipcore
set vendor_root G:/Program/pango/PDS_2022.2-SP6.1/arch/vendor/pango/verilog/simulation
set build_dir G:/orca/p136/equiv
file mkdir $build_dir
cd $build_dir
vlib equiv_work
vmap work equiv_work

set rams {ram_cpu2_base ram_cpu2_base_train ram_cpu2_tage ram_cpu2_tage_train \
    ram_cpu2_cache_tag ram_cpu2_cache_dtag ram_cpu2_cache_lru ram_cpu2_cache_data64}
set luts {ram_cpu2_rf ram_cpu2_btb}
set apms {apm_cpu2_head apm_cpu2_shift16 apm_cpu2_u24xu24 apm_cpu2_u53xu14}

# Behavioral copies: the same wrappers with the module prefix ref_.
set references {}
foreach name [concat $rams $luts $apms] {
    set input [open $repo_root/rtl/tech/edrv32_$name.v r]
    set text [read $input]
    close $input
    set text [string map {edrv32_ram_cpu2_ ref_ram_cpu2_ edrv32_apm_cpu2_ ref_apm_cpu2_} $text]
    set output [open ref_$name.v w]
    puts -nonewline $output $text
    close $output
    lappend references ref_$name.v
}
vlog -timescale 1ns/1ps +define+SIM_MODE +incdir+$repo_root/rtl/include {*}$references

# Wrappers with the generated IP and the vendor primitives.
set includes [list +incdir+$repo_root/rtl/include]
set sources {}
foreach name [concat $rams $luts $apms] {
    lappend sources $repo_root/rtl/tech/edrv32_$name.v
}
foreach name [concat $rams $luts] {
    set ip ip_$name
    if {$name in $luts} {
        set ip ip_lut$name
    }
    lappend includes +incdir+$ip_root/$ip/rtl
    lappend sources $ip_root/$ip/$ip.v
    foreach source [glob $ip_root/$ip/rtl/*.v] {
        if {![string match *_init_param.v $source] && ![string match *_Reset_Value.v $source]} {
            lappend sources $source
        }
    }
}
foreach name {GTP_DRM18K_E1 GTP_DRM36K_E1 GTP_APM_E2 GTP_GRS} {
    lappend sources $vendor_root/$name.v
}
vlog -timescale 1ns/1ps +define+FPGA_MODE {*}$includes {*}$sources
vlog -sv -timescale 1ns/1ps $task_src/equiv_check.sv
vsim -voptargs=+acc -onfinish stop work.equiv_check
run -all
quit -f
