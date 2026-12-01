#!/bin/sh
# Yosys xc7 resource estimate of one CPU v3 module: cpu3_area.sh <top module>.
# The numbers are hints for the budget check; PDS decides (cpu-v3-plan N08).
set -eu
cd "$(dirname "$0")/../.."
PATH=$PATH:$HOME/.local/opt/oss-cad-suite/bin
OUT=build/cpu3_area/$1
mkdir -p build/cpu3_area
yosys -q -p "read_verilog -DSIM_MODE -Irtl/include rtl/cpu3/*.v rtl/cache/edrv32_cache_pma.v \
    rtl/cpu2/edrv32_cpu2_*.v rtl/tech/edrv32_ram_cpu[23]_*.v rtl/common/edrv32_reset_copy.v; \
    synth_xilinx -family xc7 -flatten -noiopad -top $1; \
    tee -q -o $OUT.stat stat; write_json $OUT.json" > "$OUT.log" 2>&1
grep -E "^ +[0-9]+ +(LUT|FD|RAM|MUXF|CARRY|DSP|SRL)" "$OUT.stat"
python3 tools/cpu/cpu3_levels.py "$OUT.json"
