# Bin before/after throughput

Materialize the fixed pre-B source before copying this repository to sim-vm:

`git show 9700d63e8:rtl/gpu2/edrv32_gpu2_geom_bin.v > build/grg/bin-before-B.v`

Run `python3 -B verif/block/gpu2_geom/bin_perf/run.py` on sim-vm. The benchmark
replays320 model events across4 tiles, all primitive kinds plus CLEAR and state
changes. The read-only Python Binner emits expected list blocks. Both old and
current RTL must match every DDR byte and every measured latency class exactly.
AW/W are continuously ready; B returns after the last beat. No geometry record
writer competes for DDR, so the comparison measures bin rather than arbitration.
The clocks are measured from RTL, without a cycle model. Generated logs stay in
`build/grg/bin_perf/{before,after}.log`.
