#!/bin/sh
# Yosys xc7 resource estimate of one CPU v3 module: cpu3_area.sh <top module>.
# The numbers are hints for the budget check; PDS decides (cpu-v3-plan N08).
set -eu
cd "$(dirname "$0")/../.."
PATH=$PATH:$HOME/.local/opt/oss-cad-suite/bin
LOG=build/cpu3_area/$1.log
mkdir -p build/cpu3_area
yosys -q -l "$LOG" -p "read_verilog -DSIM_MODE -Irtl/include rtl/cpu3/*.v rtl/cache/edrv32_cache_pma.v \
    rtl/cpu2/edrv32_cpu2_*.v rtl/tech/edrv32_ram_cpu[23]_*.v rtl/common/edrv32_reset_copy.v; \
    synth_xilinx -family xc7 -flatten -noiopad -top $1; tee -a $LOG stat; tee -a $LOG ltp -noff"
grep -E "^ +[0-9]+ +(LUT|FD|RAM|MUXF|CARRY|DSP|SRL)|Longest" "$LOG"
