#!/bin/bash
# Run at the measured source checkout root on sim-vm.
set -eu
task_dir=$(dirname "$0")
mkdir -p build/codex/c03-estimate
sources=$(tr '\n' ' ' < "$task_dir/t_src.f")
for top in edrv32_gpu2_tile_rect_walk edrv32_gpu2_tile_fetch edrv32_gpu2_tile_front edrv32_gpu2_tile_output edrv32_gpu2_tile_shade; do
    yosys -Q -q -p "read_verilog -Irtl/include $task_dir/bb.v $sources; synth -top $top -flatten -noabc; abc -lut 6; opt_clean; tee -o build/codex/c03-estimate/$top.txt stat" > "build/codex/c03-estimate/$top.log" 2>&1
done
