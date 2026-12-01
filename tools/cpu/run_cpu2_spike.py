#!/usr/bin/env python3
# File: run_cpu2_spike.py; Spec: cpu-v2-testplan CV01-CV10/CV14, section 4; Clock: host.
"""Compare every retirement of both CPU2 widths with Spike, with and without bus delays.

Programs: the core suite, the riscv-arch-test I/M/Zba/Zifencei groups and random streams.
"""
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import subprocess
import sys

from build_cpu2_tests import ISA, build
from randgen import cpu2_program
from run_cpu2_core import PARALLEL, build_sim

ROOT = Path(__file__).resolve().parents[2]
ARCH = ROOT / 'third_party/riscv-arch-test/riscv-test-suite/rv32i_m'
OUT = ROOT / 'build/cpu2_spike'
# maint_device uses testbench device windows; irq raises asynchronous interrupts.
SKIP = ('maint_device', 'irq')
COUNTERS = (0xb00, 0xb02, 0xb80, 0xb82, 0xc00, 0xc01, 0xc02, 0xc80, 0xc81, 0xc82)
COMMIT = re.compile(r'^core\s+0:\s+3\s+0x([\da-f]+)\s+\(0x([\da-f]+)\)(.*)$')
REG = re.compile(r'\bx(\d+)\s+0x([\da-f]+)')
MEM = re.compile(r'\bmem\s+0x([\da-f]+)(?:\s+0x([\da-f]+))?')


def record(pc, instr, rd, value, addr, data):
    """Counter reads depend on timing; store data is compared at the access size."""
    if instr & 0x7f == 0x73 and instr >> 20 in COUNTERS:
        value = 0
    if instr & 0x7f == 0x23:
        data &= (1 << (8 << (instr >> 12 & 3))) - 1
    else:
        data = 0
    return pc, instr, rd, value if rd else 0, addr, data


def reference(program):
    """Run Spike once; return its records from the entry to the tohost store."""
    out = OUT / program['name']
    out.mkdir(parents=True, exist_ok=True)
    names = {}
    for line in subprocess.check_output(['riscv-none-elf-nm', str(ROOT / program['elf'])],
                                        text=True).splitlines():
        fields = line.split()
        if len(fields) == 3:
            names[fields[2]] = int(fields[0], 16)
    entry = names.get('rvtest_entry_point', names.get('_start'))
    log = out / 'spike.log'
    with (out / 'spike.out').open('w') as console:
        subprocess.run(['spike', '--isa=' + ISA.replace('_zifencei', '_zicntr_zifencei'),
                        '--priv=m', '--pmpregions=0', '--triggers=0', '--disable-dtb', '--no-dm',
                        '-m0x0:0x4000,0x10000000:0x100000,0x40007000:0x1000,'
                        '0x80000000:0x10000000', f'--pc={entry:#x}', '--instructions=1000000',
                        '-l', '--log-commits', '--log=' + str(log), str(ROOT / program['elf'])],
                       stdout=console, stderr=subprocess.STDOUT, timeout=120)
    records = []
    for line in log.read_text().splitlines():
        match = COMMIT.match(line)
        if not match:
            continue
        pc, instr = int(match[1], 16), int(match[2], 16)
        if not records and pc != entry:
            continue
        reg = REG.search(match[3])
        mem = MEM.search(match[3])
        records.append(record(pc, instr, int(reg[1]) if reg else 0,
                              int(reg[2], 16) if reg else 0, int(mem[1], 16) if mem else 0,
                              int(mem[2], 16) if mem and mem[2] else 0))
        if mem and mem[2] and int(mem[1], 16) == names['tohost'] and int(mem[2], 16):
            return entry, records
    raise RuntimeError(f'{program["name"]}: no Spike tohost store in {log}')


def compare(program, entry, expected, width, sim, stall):
    name = f'{program["name"]} width={width} stall={stall}'
    trace = OUT / program['name'] / f'w{width}_{stall}.trace'
    command = [str(sim), '+MEM_HEX=' + str(ROOT / program['image']),
               '+TOHOST_ADDR=' + program['tohost'], '+MAX_CYCLES=20000000',
               '+TRACE=' + str(trace)]
    if stall:
        command.append(f'+STALL_MAX={stall}')
    result = subprocess.run(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    actual = []
    for line in trace.read_text().splitlines():
        # {cycle, pc, instr, rd, value} and {address, data} for a load or store.
        fields = line.split()[1:] + ['0', '0']
        pc, instr = int(fields[0], 16), int(fields[1], 16)
        if actual or pc == entry:
            actual.append(record(pc, instr, int(fields[2]), int(fields[3], 16),
                                 int(fields[4], 16), int(fields[5], 16)))
    for index, (got, want) in enumerate(zip(actual, expected)):
        if got != want:
            raise RuntimeError(f'{name}: record {index}\n'
                               f'  Spike {[hex(v) for v in want]}\n  RTL   {[hex(v) for v in got]}')
    if result.returncode or len(actual) != len(expected):
        raise RuntimeError(f'{name}: RTL {len(actual)} records, Spike {len(expected)}\n'
                           + result.stdout[-400:])
    return len(actual)


def programs():
    subprocess.run([sys.executable, str(ROOT / 'tools/cpu/build_cpu2_tests.py')], check=True)
    core = json.loads((ROOT / 'build/cpu2_core/programs/programs.json').read_text())
    jobs = []
    for group in ('I', 'M', 'B', 'Zifencei'):
        for source in sorted((ARCH / group / 'src').glob('*.S')):
            jobs.append((source, f'arch-{group}-{source.stem}', True))
    OUT.mkdir(parents=True, exist_ok=True)
    # cpu-v2-testplan 6: ten streams of at least 10000 retirements for each configuration.
    for seed in range(10):
        source = OUT / f'random-{seed}.S'
        source.write_text(cpu2_program(seed, 1024))
        jobs.append((source, f'random-{seed}', False))
    with ThreadPoolExecutor(PARALLEL) as pool:
        built = pool.map(lambda job: build(job[0], job[1], arch=job[2], output=OUT / 'programs',
                                           program_only=True), jobs)
        return [p for p in core if p['name'] not in SKIP] + list(built)


def main():
    tests = programs()
    with ThreadPoolExecutor(PARALLEL) as pool:
        sims = dict(zip((1, 2), pool.map(build_sim, (1, 2))))
        references = list(pool.map(reference, tests))
        runs = [pool.submit(compare, test, *ref, width, sims[width], stall)
                for test, ref in zip(tests, references) for width in (1, 2) for stall in (0, 12)]
        failures = 0
        total = 0
        for run in runs:
            try:
                total += run.result()
            except RuntimeError as error:
                failures += 1
                print('FAIL', error, flush=True)
    for test, (_, expected) in zip(tests, references):
        if test['name'].startswith('random-') and len(expected) < 10000:
            raise RuntimeError(f'{test["name"]}: only {len(expected)} retirements')
    if failures:
        raise SystemExit(f'FAIL {failures} of {len(runs)} runs')
    print(f'PASS {len(tests)} programs, {len(runs)} runs, {total} retirements match Spike')


if __name__ == '__main__':
    main()
