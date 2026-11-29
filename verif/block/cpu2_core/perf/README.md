# A00 hot structural microbenchmarks

`kernels.S` selects 38 fixed streams through `CASE`; each stream repeats its payload 64 times.
One call warms the same kernel and data before the measured call. Separate jumps warm the
marker and tail lines, including speculative instruction fetches. `start_time` and `stop_time`
measure retirement of the call through its return. Both markers are outside the repeated body.
The original CoreMark runner in this directory remains unchanged.

Run from a frozen repository snapshot on the simulation host with GCC 15.2, Spike 1.1.1-dev
and Verilator 5.051:

```sh
/usr/bin/python3 tools/cpu/run_model_conformance.py build
/usr/bin/python3 tools/cpu/run_model_conformance.py run
/usr/bin/python3 tools/cpu/run_model_conformance.py lint
```

`--names load_stream load_use` selects individual streams. Generated files stay under
`build/cpu2-conformance/`: each case has the ELF, Spike log, numeric disassembly, model JSON,
three RTL logs/traces, and two cycle CSV probes. `cycles.json` contains the measured table.
CSV `cycle` is decimal; every other field is hexadecimal. `probe_tb.sv` only observes signals.
Expected register results and instruction order come from Spike, never DUT internal signals.
The run fails immediately on any cycle-run or architectural trace mismatch.

All three RTL runs consume the same ELF-derived memory image. The RTL image adds a reset
trampoline at address zero; Spike starts at the ELF entry in DDR, since the installed Spike's
debug module occupies address zero. Architectural comparisons begin at the identical ELF entry.
The timed region and complete warm-up kernel are identical. The reference checks PC, encoding,
rd and integer result through the tohost store. The three store kernels also check final
cached store values in software after stop_time.

Model W1 uses `BASES['small']`; W2 uses `BASES['full']` plus `EXPERIMENTS['combo4-zba']`,
including the fresh RAM TAGE predictor. Both preserve `IcacheProbe(1)`, the registered frontend
margin and C07's operand-dependent DIV schedule. R1 sets `dcache_read_port='single_tag'`
for W1 (M06 includes store preparation on its shared tag port) and `'banked4'` for W2.
The original R1 results used IB bypass; CPU v2 spec v0.8 and TC1 now require registered
IB heads, with no bypass option. Bank failure cannot combinationally change ID
qualification or pairing; D$ arbitrates the older ordinary read and reports early
failure, and a paired late consumer waits locally for the real result. Primary R1 columns used original defaults
`completion_entries=0`, as confirmed by the coordinator; extra N4 columns diagnose the frozen
four-entry completion window. Existing model files and defaults are never edited by this runner.
N4 is a diagnostic approximation and is not expected to match every RTL retirement edge.

The old RTL is the unchanged `verif/block/cpu/b1` competition core with its normal zero-miss
cache interface models. CPU v2 uses its real caches plus the existing shared AXI64 BFM. Thus
warm steady-state comparisons isolate structure, while short entry/return differences remain
visible. Both v2 widths must report zero timed I$/D$ miss-state cycles for a hot-cache result.
No frequency, FPGA resource or PDS timing result is inferred from these simulations.

The build/lint commands waive only Verilator 5.051's new `PROCASSINIT` warning for declaration
initializers in the existing verification harnesses; `-Wall` remains fatal for all other warnings.

FE1 adds `audit_branches.py`: after running `branch_alternating`, run
`python3 verif/block/cpu2_core/perf/audit_branches.py` to compare all 64 architectural
branches, including issue-time source readiness, resolution stage, and recovery latency.
The model is observed with Python tracing; its files and scheduling rules are unchanged.
`fe1-branch-alternating-c720.csv` uses the frozen c72091981 backend with the frontend
changes and its original tag interface; `fe1-branch-alternating-joint.csv` records the
concurrent N16/tag4 backend snapshot. `stage_difference=1` selects its 32 differing rows.
`rtl_id_waits` lists cycles relative to allocation, registered credit, and pending sources;
`rtl_to_ib`/`rtl_to_issue` count from the registered recovery pulse.

In both audits the model retires 32 late branches, all correctly predicted; the other
32 conditional branches redirect in EX. The c720 backend also selects those 32 as
early branches, but its ID trace shows an intervening zero-credit cycle. The joint
snapshot issues them with credit available while x22 is still pending from the
preceding XORI, selecting MEM instead. For example, PC 0x80000070 uses model
`x22:0/prior_ready_in=0`; c720 waits at credit 0 before EX issue; the joint snapshot
waits on tag 7 produced at 0x8000006c and selects MEM. Both RTL configurations expose
and allocate the recovery target one cycle after the registered recovery pulse.
These are observed differences in source readiness/capacity, without assigning a
root cause to a frontend or backend scheduling rule.


R1 resource and timing measurements run locally with the EDRV32 environment sourced:

```sh
python3 verif/block/cpu2_core/perf/measure_backend.py 1 --hierarchy
python3 verif/block/cpu2_core/perf/measure_backend.py 2 --hierarchy
python3 verif/block/cpu2_core/perf/measure_backend.py 1 --r1-scope
python3 verif/block/cpu2_core/perf/measure_backend.py 2 --r1-scope
python3 verif/block/cpu2_core/perf/measure_backend.py 1
python3 verif/block/cpu2_core/perf/measure_backend.py 2
```

Hierarchy reports count each module including LUTRAM. `--r1-scope` groups and blackboxes retained frontend logic while preserving its
rewritten snapshot child, then cuts retained cache/RF/CSR/MUL/DIV blocks before flattening; its register paths start and
end in the rewritten backend, with LSU restricted to the ID/EX entry registers.
Full flattening retains whole-core paths for R2. Each flattened directory contains
`paths-by-lut.json` and separate `register-worst20.csv`, `ram_output-worst20.csv`,
and `icache_output-worst20.csv`; ordinary LUT, carry, MUX and inverter levels are
reported separately. No IB bypass exception is applied. `--hierarchy` also flattens
the mapped hierarchy for `paths-by-lut.json` and `*-endpoints.csv`: the worst path
per endpoint class and input port, retaining all violations of the 7-LUT register
and 2-LUT RAM-output budgets. Hierarchy mapping and flat mapping remain distinct
measurements; the hierarchy resource table uses the same mapping as its path table.

R1 adds `python3 verif/block/cpu2_core/perf/audit_early_bank.py` after building
the conformance cores. CASE=38 repeats a pending-base ordinary load, an RF-base
load and its dependent ALU, with the second load on the same or a different word
bank. Both images check Spike traces and zero timed cache misses; cycle differences
are reported without an admission threshold (TC1 decision msg_755ca859bca6).
`build/cpu2-early-bank/results.json` records cycles and EX/MEM operand waits.
The standard 38 conformance streams and model defaults are unchanged.
