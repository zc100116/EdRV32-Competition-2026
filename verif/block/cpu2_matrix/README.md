# CPU2 V02/V03 matrix

This independent harness reads CPU spec 3.9 bus ports and 3.11 trace wires only.
RTL is exported at the recorded commit before simulation; no implementation state
supplies an expected value. Use Python >=3.10, GCC 15.2.0, Verilator 5 --timing -Wall,
and Spike 520a5f1. Generated ELF/images/logs remain under `build/cpu2_matrix/`.

Regenerate descriptors with `python3 tools/cpu/generate_regress.py --cpu2`.
Run `python3 tools/regress.py smoke --path verif/block/cpu2_matrix -j 1` on sim-vm.
Use `full` or `perf` with the same path for those tiers. Each width/format has its
own core regression group, binaries, programs and source directory. Reused unit
tests group by unit family so shared unit build directories run serially. A descriptor's
`case.json` is the exact runner input; seed, block count, bus delay and retirement
budget are also recorded in `test.yaml`. Smoke runs one 160-block random stream;
full adds seeds 0..9, each 1024 blocks with >=10000 always-retired body instructions.
Synchronous traps resume at the next four-byte instruction and do not end a seed.
`unit-*` descriptors run the exact existing test.yaml for that configuration;
smoke includes RF, interrupt/commit and APB maintenance checks. Full adds all
integer unit families and the V01 checker, and registers both short and long FP
numerical families for F/FD. Thus the matrix full entry includes those tests,
without requiring a separate manually selected unit regression.

The pinned arch-test 3.10.0 upstream commit is
`fc32e41d49480fd99ba0a192dfff9c3319b44873`. I/M/Zifencei and exactly the three
B/src/sh{1,2,3}add tests run **architectural signature comparison** with Spike,
using the same ELF and initial program/data image. All TEST_CASE_N conditions in
each file are enabled, including trap routines requested by upstream. The only
macro adaptation is a build-local `rvc` -> `norvc`, `c.nop` -> `nop` substitution;
upstream source files are unchanged. DDR holds code, datasets and signatures to
accommodate the large F/D suites; tohost remains in SRAM. Zicsr has no directory
in this upstream version: `zicsr` exercises all six CSR operations against Spike;
the existing CSR unit suite covers counters, WARL, RO and interrupts separately.

Spike reserves 0..0xfff for its debug ROM and cannot load the CPU reset ROM there.
The shared ELF contains the program; the DUT image additionally has three reset
instructions `auipc x5; addi x5,x5; jalr x0,0(x5)` (only x5 changes).
Spike starts at `_start`/`rvtest_entry_point`; V01 begins at the first DUT retirement
at that entry. Each program initializes x5 before reading its value. Reset/boot
verification belongs to the SoC tests. This explicit comparison window was approved
by the coordinator; no synthetic boot trace is appended to Spike.

Random/CSR/illegal-extension programs use Spike + V01's complete retirement/trap
comparison, including CSR and memory fields. Motifs shuffle deterministically and
include a 9x9 integer type-adjacency matrix crossed with RAW/WAW/WAR/x0 (load,
store-data and store-address dependencies are distinct). Pairs that must serialize,
including two controls/LSUs/MULs and CSR, are also generated. Full traverses every
motif before reshuffling. Other motifs cross supported late operations, shifts,
address-producer distances 0..6, cold lines, same-word pending stores, DIV/MUL,
branch/JALR wrong paths, CSR/FENCE and resumable exceptions. Random programs request
microarchitectural situations; architectural agreement does **not** prove every
pairing, early-hit eligibility, timing or predictor-state coverage bin closed.
Those checks remain in the independent unit environments listed below.
V01 cannot recover raw load-to-x0 data from Spike. Random loads use nonzero
destinations; x0 consumers remain in the matrix, and signature/unit tests cover
load-to-x0. No expected field is skipped or fabricated.
The NONE illegal program covers every FP opcode family, F/D loads/stores and
conversions, FP CSR reads/writes, plus representative C/A/Zbb/RV64 encodings.
Device effects compare independent AXI W handshakes to trace_mem_effect; cached
stores compare trace_mem retirement records. External cache writeback is CV11.

F/FD have real build/arch/random/perf commands registered with `tier: pending-F07`,
`planned_tier` and `status: 待 F07`. Normal regression does not select this tier.
Prepare an FP ELF without simulation using, for example:
`python3 tools/cpu/run_cpu2_matrix.py verif/block/cpu2_matrix/w1-f/arch-F-fadd_b1-01/case.json --build-only`.
F includes all F tests; FD includes all F and D tests, recursively including split
FMA datasets; F also registers an FS-enabled D-illegal program. F07/F08 must connect
the fifth F source observation and add the mixed
FP/interrupt/partial-store integration scenarios before claiming six-config closure.

Perf descriptors retain L-W2/W1F's three frozen Zba images at
`build/coord/r1-b-observe/{coremark,vision,render}/mem.hex`, input lineage `1a26a7924`.
Copy those retained images into the sim-vm export; do not rebuild substitute inputs.
The retirement windows are CoreMark 100049c0..10004a4c and vision/render
80000018..8000001c (`start_time` through `stop_time`). T01 tolerance is not invented.

Every testplan family has the following executable test.yaml registration; a unit
registration is not a claim of completed SoC or FP integration coverage.

| IDs | Existing registration (relative to verif/) | Added matrix registration/status |
|---|---|---|
| CV01 | block/cpu2_core/test.yaml | w*-*/arch-*, zicsr, illegal-fp |
| CV02–CV05 | unit/cpu2_{issue,rf,id_agu,alu}/**/test.yaml | w*-*/random-* |
| CV06 | unit/cpu2_{mul,div}/**/test.yaml | random-*, arch-M-* |
| CV07–CV08 | unit/cpu2_{predictor,tage,frontend,ib}/**/test.yaml | random-* |
| CV09 | unit/cpu2_{completion,commit}/test.yaml | random-* |
| CV10 | unit/cpu2_csr/test.yaml | zicsr, random-*; timing CSRs stay in unit test |
| CV11–CV12 | unit/cpu2_{icache,dcache,lsu,cache_ctrl}/**/test.yaml | reuse existing byte-memory/APB checks |
| CV13 | unit/cpu2_decode/**/test.yaml | NONE illegal-fp; F/FD arch-* pending F07 |
| CV14 | unit/cpu2_{branch,commit,lsu}/**/test.yaml | random-full-0..9 |
| CV15–CV16 | block/cpu2_core/perf/test.yaml | w*-*/perf-*, build, lint |
| FV01/FV03/FV10 | unit/cpu2_{decode,issue}/**/test.yaml | illegal-fp; F/FD arch-* pending F07 |
| FV02/FV04–FV09/FV16 | unit/cpu2_fpu_{fma32,fma64,convert,short,divsqrt}/**/test.yaml | reuse numerical/flags and macro tests |
| FV11–FV12/FV15 | unit/cpu2_{completion,commit,lsu}/test.yaml | mixed FP integration pending F07/F08 |
| FV13–FV14 | unit/cpu2_{csr,lsu}/**/test.yaml | mixed FS/beat/IRQ integration pending F07/F08 |
| FV17–FV18 | unit/cpu2_trace_check/**/test.yaml | six configurations registered; FP perf pending F07/F08 |
