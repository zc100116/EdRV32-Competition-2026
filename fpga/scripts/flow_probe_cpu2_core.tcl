# File: flow_probe_cpu2_core.tcl
# Spec: cpu-v2-spec 3.10, 7; P-CORE2 whole-core timing probe preparation.
# Description: Run the fixed W1/W2 NONE probe through P&R, without bitstream.
# Clock domain: host Tcl; probe clk_i is constrained to 6.061 ns.
#
# Set these Tcl variables in a Windows-local driver, then source this script:
#   set edrv32_probe 1
#   set edrv32_project_dir {C:/codex_project/EdRV32-FPGA/cpu2_core1}
#   set edrv32_ip_dir {C:/codex_project/EdRV32-FPGA/cpu2_core1/ipcore}
#   source {C:/codex_project/EdRV32-Competition-2026/fpga/scripts/flow_probe_cpu2_core.tcl}
# PDS User Guide 5.3: -file driver.tcl -work_dir <project> -project_name <name>
# creates the project. Pass the same project directory here and to -work_dir.
# The installed pds_shell.exe help confirms these options (2022.2-SP6.1,
# build 138931; Windows help captured in build/coord/pds-cli-help.txt).
# Run with PDS bin on PATH so ip_generate.exe is available. As in a GUI-managed
# project, the IP directory is <project>/ipcore and holds <module>/<module>.idf
# for every IP below (fpga/ip/*.md); ip_generate writes into each instance dir.
# PDS 4.4 only refers to IP_Compiler_User_Guide; TODO-WIN: consult that PDF for
# first-instance CLI creation/-f syntax. This flow regenerates existing IDFs.

set edrv32_project_dir [file normalize $edrv32_project_dir]
set edrv32_ip_dir [file normalize $edrv32_ip_dir]
file mkdir $edrv32_project_dir
cd $edrv32_project_dir
set edrv32_repo [file normalize ../../EdRV32-Competition-2026]
file mkdir reports
set edrv32_stage_log [open reports/stages.tsv w]
puts $edrv32_stage_log "stage\tstart_utc\telapsed_seconds"

proc edrv32_stage {name commands} {
    global edrv32_stage_log
    set start [clock milliseconds]
    set stamp [clock format [clock seconds] -gmt 1 -format {%Y-%m-%dT%H:%M:%SZ}]
    puts "EDRV32_STAGE BEGIN $name $stamp"
    flush stdout
    uplevel 1 $commands
    set seconds [expr {([clock milliseconds] - $start) / 1000.0}]
    puts $edrv32_stage_log "$name\t$stamp\t$seconds"
    flush $edrv32_stage_log
    puts "EDRV32_STAGE END $name [clock format [clock seconds] -gmt 1 -format {%Y-%m-%dT%H:%M:%SZ}] elapsed_s=$seconds"
    flush stdout
}

edrv32_stage project {
    # PDS User Guide 9.7, set_arch; values identify the task's target device.
    set_arch -family Logos2 -device PG2L200H -speedgrade -6 -package FBB676

    set edrv32_ips {
        ip_lutram_cpu2_rf ip_lutram_cpu2_btb ip_lutram_cpu2_fast
        ip_ram_cpu2_base ip_ram_cpu2_base_train
        ip_ram_cpu2_tage ip_ram_cpu2_tage_train
        ip_ram_cpu2_cache_tag ip_ram_cpu2_cache_dtag ip_ram_cpu2_cache_lru
    }
    if {$edrv32_probe == 1} {
        lappend edrv32_ips ip_ram_cpu2_cache_data64
    } else {
        lappend edrv32_ips ip_ram_cpu2_cache_data ip_ram_cpu2_cache_word_bank
    }
}

edrv32_stage ip_generate {
    # Windows ip_generate.exe help: -i <IP instance data file(.idf)>.
    # PDS User Guide 5.4 explicitly imports IP via add_design <ipcore/name/name.idf>;
    # 9.2 documents add_design. Generate and import IP before Compile.
    foreach ip $edrv32_ips {
        set idf [file join $edrv32_ip_dir $ip ${ip}.idf]
        edrv32_stage ip:$ip {
            puts [exec ip_generate.exe -i $idf]
            add_design $idf
        }
    }
}

edrv32_stage compile {
    # The existing import script adds RTL/FDC and runs compile (PDS 9.8;
    # ADS Synthesis User Guide 4.2: -compiler_directives FPGA_MODE).
    source [file join $edrv32_repo fpga scripts import_probe_cpu2_core${edrv32_probe}_top.tcl]
    # Windows pds_shell help: save_project (no arguments).
    save_project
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
    # the supplied manual). Fixed card-107 round-13 settings, duplication off.
    pnr -plc_decongestion 4 -slack_weight 10 -pin_cost_increasing_speed 600 \
        -logic_optimize_lut6d_combing_strategy 0 -dc_duplication FALSE \
        -dump_router_congestion_plot TRUE -report_timing -generate_bitstream FALSE
}
edrv32_stage report_timing {
    # PDS User Guide 6.7.1: min_max = setup + hold, max_path is per path group;
    # 9.14: -input_pins displays input pins. Native reports stay in the project.
    # Windows report_timing help confirms -force_to_run; no output-file option.
    report_timing -force_to_run -delay_type min_max -max_path 200 -nworst 1 -input_pins TRUE
    # Keep one min_max report with 200 paths per group, including details;
    # repeated max/min calls could overwrite it. Windows worker extracts the
    # top-200 setup rows, top-20 setup details and top-20 hold from this report.
    # TODO-WIN: confirm actual native report paths/format before extracting timing_summary.txt
    # (WNS/TNS/WHS/THS/Fmax), setup_top200.txt (one row/path),
    # setup_top20_detail.txt, hold_top20.txt, resource_summary.txt,
    # resource_hier.txt, CLM occupancy and control-set counts from the native
    # timing, detailed map and P&R reports. Neither a resource-export command
    # nor an unverified parser is substituted; missing fields stay "未取得".
}
save_project
close $edrv32_stage_log
puts "edrv32: probe $edrv32_probe completed through timing; native reports in $edrv32_project_dir"
