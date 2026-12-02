# File: flow_board_min.tcl
# Spec: min-soc-spec 3, 4; CLAUDE.md 8, 10.
# Description: Run one minimal-SoC board config (edrv32_min_cfg w1_none, w1_f, w1_fd, w2_none,
# w2_f or w2_fd) through IP generation, P&R, timing report and bitstream.
# Clock domain: host Tcl; clk_sys 6.667 ns, clk_mem 8.000 ns (edrv32_fpga_board_min_top.fdc).
#
# Set these Tcl variables in a Windows-local driver, then source this script:
#   set edrv32_min_cfg w2_fd
#   set edrv32_project_dir {G:/orca/p155/EdRV32-FPGA/w2d}
#   set edrv32_ip_dir {G:/orca/p155/EdRV32-FPGA/w2d/ipcore}
#   source {G:/orca/p155/EdRV32-Competition-2026/fpga/scripts/flow_board_min.tcl}
# Run as pds_shell.exe -file <driver> -work_dir <project> -project_name <name>, with PDS bin on
# PATH so ip_generate.exe is found (same method as flow_probe_cpu2_core.tcl). The IP directory
# holds <module>/<module>.idf for every IP below (fpga/ip/*.md); ip_ram_sram128.idf selects this
# config's ip_ram_sram128.dat.

set edrv32_project_dir [file normalize $edrv32_project_dir]
set edrv32_ip_dir [file normalize $edrv32_ip_dir]
file mkdir $edrv32_project_dir
cd $edrv32_project_dir
set edrv32_repo [file normalize ../../EdRV32-Competition-2026]
file mkdir reports

# PDS Tcl has no [clock] command (card 115); the wrapper timestamps every output line.
proc edrv32_stage {name commands} {
    puts "EDRV32_STAGE BEGIN $name"
    flush stdout
    uplevel 1 $commands
    puts "EDRV32_STAGE END $name"
    flush stdout
}

edrv32_stage project {
    set_arch -family Logos2 -device PG2L200H -speedgrade -6 -package FBB676
    # Every IP instantiated by rtl/filelists/min_soc_board_<cfg>.f (same set for all six).
    set edrv32_ips {
        ip_pll_cpu150 ip_ddr3 ip_rom_boot ip_ram_sram128
        ip_ram_mem_xbar_r ip_lutram_mem_xbar_w
        ip_lutram_cpu2_rf ip_lutram_cpu2_btb
        ip_ram_cpu2_base ip_ram_cpu2_base_train
        ip_ram_cpu2_tage ip_ram_cpu2_tage_train
        ip_ram_cpu2_cache_tag ip_ram_cpu2_cache_dirty ip_ram_cpu2_cache_lru
        ip_ram_cpu2_cache_data64
    }
}

edrv32_stage ip_generate {
    foreach ip $edrv32_ips {
        set idf [file join $edrv32_ip_dir $ip ${ip}.idf]
        edrv32_stage ip:$ip {
            puts [exec ip_generate.exe -i $idf]
            add_design $idf
        }
    }
}

edrv32_stage compile {
    source [file join $edrv32_repo fpga scripts import_board_min_${edrv32_min_cfg}_top.tcl]
}
edrv32_stage synthesize {
    synthesize -ads
}
edrv32_stage dev_map {
    dev_map -detail
}
edrv32_stage pnr {
    # Same settings as flow_probe_cpu2_core.tcl (card-107 round-13 settings, duplication off).
    pnr -plc_decongestion 4 -slack_weight 10 -pin_cost_increasing_speed 600 \
        -logic_optimize_lut6d_combing_strategy 0 -dc_duplication FALSE \
        -dump_router_congestion_plot TRUE -report_timing -generate_bitstream FALSE
}
edrv32_stage report_timing {
    report_timing -force_to_run -delay_type min_max -max_path 200 -nworst 1 -input_pins TRUE
}
edrv32_stage gen_bit_stream {
    # Same command as the B3 board cards (card 24 step 3).
    gen_bit_stream
}
puts "edrv32: min SoC $edrv32_min_cfg completed through bitstream; reports in $edrv32_project_dir"
