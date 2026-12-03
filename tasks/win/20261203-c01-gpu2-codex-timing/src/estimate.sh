#!/bin/bash
# Run from the source checkout root on sim-vm; output stays in build/.
set -eu
task_dir=$(dirname "$0")
out_dir=build/codex173/estimate
mkdir -p "$out_dir"
for top in edrv32_gpu2_tile_fetch edrv32_gpu2_tile_lod; do
    yosys -Q -T -p "read_verilog -Irtl/include $task_dir/estimate_blackbox.v rtl/gpu2/edrv32_gpu2_tile_fetch.v rtl/gpu2/edrv32_gpu2_tile_lod.v rtl/gpu2/edrv32_gpu2_tile_lod_delta.v rtl/gpu2/edrv32_gpu2_tile_log8.v; synth -top $top -flatten -noabc; abc -lut 6; opt_clean; tee -o $out_dir/$top.txt stat" > "$out_dir/$top.log" 2>&1
    cat "$out_dir/$top.txt"
done
