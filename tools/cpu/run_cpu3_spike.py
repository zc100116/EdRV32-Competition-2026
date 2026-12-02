#!/usr/bin/env python3
# File: run_cpu3_spike.py; Spec: cpu-v3-testplan CW02, CW15, section 4; Clock: host.
"""Compare every committed instruction of the W3 core with Spike, with and without bus
delays, using the W2 comparison functions. Programs: the core manifest without the ones
that use testbench device windows or interrupts, and the riscv-arch-test I/M/C/B/Zifencei
groups."""
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/cpu'))
import build_cpu3_tests as w3  # noqa: E402
import run_cpu2_spike as cmp  # noqa: E402
import run_cpu3_core as core  # noqa: E402

ARCH = ROOT / 'third_party/riscv-arch-test/riscv-test-suite/rv32i_m'
SKIP = ('maint_device', 'irq', 'wb_irq', 'fetch_err')


def check(program, sim):
    # Spike runs with C; programs built without C run there unchanged.
    w3.w2.ISA = w3.ISA_C
    expected = cmp.reference(program, 'NONE')
    failures = 0
    total = 0
    for stall in (0, 12):
        try:
            total += cmp.compare(program, 'NONE', expected, 3, sim, stall)
        except RuntimeError as error:
            failures += 1
            print('FAIL', error, flush=True)
    return 2, failures, total


def main():
    cmp.OUT = ROOT / 'build/cpu3_spike'
    programs = [p for p in json.loads((w3.OUT / 'programs.json').read_text())
                if p['name'] not in SKIP]
    for group in ('I', 'M', 'C', 'B', 'Zifencei'):
        for source in sorted((ARCH / group / 'src').rglob('*.S')):
            # W3 implements C (Zca) only; the C directory also holds Zcb tests.
            if 'Zcb' in source.read_text():
                continue
            programs.append(w3.build_arch(source, f'arch-{group}-{source.stem}'))
    sim = core.build_sim()
    with ThreadPoolExecutor(core.PARALLEL) as pool:
        runs, failures, total = map(sum, zip(*pool.map(lambda p: check(p, sim), programs)))
    if failures:
        raise SystemExit(f'FAIL {failures} of {runs} runs')
    print(f'PASS {len(programs)} programs, {runs} runs, {total} commits match Spike')


if __name__ == '__main__':
    main()
