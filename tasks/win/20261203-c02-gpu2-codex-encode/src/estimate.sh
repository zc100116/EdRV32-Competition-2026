#!/bin/bash
# Run from the source checkout root on sim-vm, for C01 and C02 separately.
set -eu
task_dir=$(dirname "$0")
mkdir -p build/gpu2rw/yosys
cp "$task_dir/bb.v" "$task_dir/t_src.f" build/gpu2rw/yosys/
cd build/gpu2rw/yosys
sources=$(sed 's|^|../../../|' t_src.f | tr '\n' ' ')
for top in edrv32_gpu2_tile_persp edrv32_gpu2_tile_setup_attr; do
    yosys -q -p "read_verilog -I../../../rtl/include bb.v $sources; synth -top $top -flatten -noabc; abc -lut 6; opt_clean; tee -o $top.flat2.txt stat" > "$top.flat2.log" 2>&1
    cat "$top.flat2.txt"
done
