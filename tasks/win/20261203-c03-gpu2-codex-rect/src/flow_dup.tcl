# File: flow_probe_gpu2.tcl
# Spec: gpu-v2-spec 7; docs/design/2026-11-29-gpu-v2-unit-interfaces.md 7 (bundle PDS probes).
# Description: Run a GPU v2 probe (optionally with generated IP) through P&R, no bitstream.
# Clock domain: host Tcl; the probe FDC sets its own clock constraint.
#
# Set these Tcl variables in a Windows-local driver, then source this script:
#   set edrv32_probe_top edrv32_fpga_probe_gpu2_pixel_top
#   set edrv32_project_dir {G:/orca/EdRV32-FPGA/gpu2_pixel}
#   set edrv32_ips {ip_ram_gpu2_queue ip_ram_gpu2_tile18 ip_lutram_gpu2_pixel32}
#   source {G:/orca/EdRV32-Competition-2026/fpga/scripts/flow_probe_gpu2.tcl}
# Commands and options are the same as flow_probe_cpu2_core.tcl (card 115),
# which records their manual and pds_shell help sources. edrv32_ips lists the
# IPs of the probe ({} when none); as in a GUI-managed project each one is
# <project>/ipcore/<name>/<name>.idf and ip_generate.exe (PDS bin on PATH)
# writes into that directory.

set edrv32_project_dir [file normalize $edrv32_project_dir]
file mkdir $edrv32_project_dir
cd $edrv32_project_dir
set edrv32_repo [file normalize ../../EdRV32-Competition-2026]
file mkdir reports

proc edrv32_stage {name commands} {
    puts "EDRV32_STAGE BEGIN $name"
    flush stdout
    uplevel 1 $commands
    puts "EDRV32_STAGE END $name"
    flush stdout
}

edrv32_stage project {
    set_arch -family Logos2 -device PG2L200H -speedgrade -6 -package FBB676
}
edrv32_stage ip_generate {
    foreach ip $edrv32_ips {
        set idf [file join $edrv32_project_dir ipcore $ip ${ip}.idf]
        edrv32_stage ip:$ip {
            puts [exec ip_generate.exe -i $idf]
            add_design $idf
        }
    }
}
edrv32_stage compile {
    source [file join $edrv32_repo fpga scripts [string map {edrv32_fpga_ import_} $edrv32_probe_top].tcl]
}
edrv32_stage synthesize {
    # PDS User Guide 5.2 and ADS Synthesis User Guide 4.1-4.2.
    synthesize -ads
}
edrv32_stage dev_map {
    # PDS User Guide 9.9.
    # Windows dev_map help: -detail = Generate Detailed Map Report.
    dev_map -detail
}
edrv32_stage pnr {
    # PDS User Guide 9.12 documents decongestion/slack/pin-cost options;
    # Windows pnr help confirms Boolean syntax and LUT6D strategy (absent from
    # the supplied manual). C03 comparison: same options, design-cell duplication on.
    pnr -plc_decongestion 4 -slack_weight 10 -pin_cost_increasing_speed 600 \
        -logic_optimize_lut6d_combing_strategy 0 -dc_duplication TRUE \
        -dump_router_congestion_plot TRUE -report_timing -generate_bitstream FALSE
}
edrv32_stage report_timing {
    # PDS User Guide 6.7.1: min_max = setup + hold, max_path is per path group;
    # 9.14: -input_pins displays input pins. Native reports stay in the project.
    # Windows report_timing help confirms -force_to_run; no output-file option.
    report_timing -force_to_run -delay_type min_max -max_path 2000 -nworst 1 -input_pins TRUE
    # Keep one min_max report with 2000 paths per group, including details;
    # repeated max/min calls could overwrite it. Windows worker extracts the
    # top-200 setup rows, top-20 setup details and top-20 hold from this report.
    # Card 115 extracted the artifacts from this single native report with the
    # scripts kept in win/20261129-115-cpu2-core-probes artifacts/tools.
}
puts "edrv32: probe $edrv32_probe_top completed through timing; native reports in $edrv32_project_dir"
