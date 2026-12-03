#!/bin/bash
set -eu
task_dir=$(dirname "$0")
mkdir -p build/codex/c04-estimate
sources=$(tr '\n' ' ' < "$task_dir/t_src.f")
yosys -Q -q -p "read_verilog -Irtl/include $task_dir/bb.v $sources; synth -top edrv32_gpu2_tile_setup_attr -flatten -noabc; abc -lut 6; opt_clean; tee -o build/codex/c04-estimate/setup.txt stat" > build/codex/c04-estimate/setup.log 2>&1
