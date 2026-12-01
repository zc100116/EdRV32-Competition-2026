#!/usr/bin/env python3
# File: run_cpu2_fp_perf.py; Spec: fpu-testplan FV17; Clock: host.
"""Measure the FP workloads on every CPU2 configuration.

Single precision runs on every format, double precision on NONE and FD. NONE uses software
floating point. Each program prints a checksum of its results, which
must match the same ELF on Spike.
"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import subprocess

from build_cpu2_tests import ENV, ROOT, isa_name, make_image
from run_cpu2_core import CONFIGS, PARALLEL, build_sim
from run_cpu2_spike import COMMIT, MEM

SOURCE = ROOT / 'tools/cpu/eval/workloads/fp'
OUT = ROOT / 'build/cpu2_fp_perf'
WORKLOADS = {'matrix': 0, 'vertex': 1, 'physics': 2, 'whetstone': 3}
CONSOLE = 0x40007000
PERF = re.compile(r'PERF width=\d+ cycles=(\d+) instructions=(\d+) '
                  r'fp_wait=(\d+) fp_conflict=(\d+) fp_int=(\d+) fp_pair=(\d+)')
PRECISIONS = {'S': ('NONE', 'F', 'FD'), 'D': ('NONE', 'FD')}


def build(workload, precision, fmt):
    out = OUT / f'{workload}-{precision}-{fmt}'
    out.mkdir(parents=True, exist_ok=True)
    elf = out / 'workload.elf'
    source = SOURCE / ('whetstone.c' if workload == 'whetstone' else 'kernels.c')
    abi = 'ilp32' if fmt == 'NONE' else 'ilp32f' if precision == 'S' else 'ilp32d'
    subprocess.run(['riscv-none-elf-gcc', '-march=' + isa_name(fmt),
                    '-mabi=' + abi, '-std=c11', '-Wall', '-Wextra', '-Werror', '-O2',
                    '-ffp-contract=fast', '-fno-math-errno', '-ffreestanding',
                    '-ffunction-sections', '-fdata-sections',
                    f'-DWORKLOAD={WORKLOADS[workload]}',
                    *(['-DSINGLE'] if precision == 'S' else []),
                    str(ENV / 'fp_perf.S'), str(source), '-nostdlib',
                    '-Wl,--gc-sections,--no-warn-rwx-segments',
                    '-T' + str(ENV / 'fp_perf.ld'), '-lm', '-lc', '-lgcc', '-o', str(elf)],
                   check=True)
    tohost = make_image(elf, out, '_start')
    names = {}
    for line in subprocess.check_output(['riscv-none-elf-nm', str(elf)], text=True).splitlines():
        fields = line.split()
        if len(fields) == 3:
            names[fields[2]] = fields[0]
    return elf, tohost, names['start_time'], names['stop_time'], reference(elf, fmt, tohost)


def reference(elf, fmt, tohost):
    """Run Spike and return what it prints; its log is read from a pipe, not stored."""
    text = ''
    with subprocess.Popen(
            ['spike', '--isa=' + isa_name(fmt).replace('_zifencei', '_zicntr_zifencei'),
             '--priv=m', '--pmpregions=0', '--triggers=0', '--disable-dtb',
             '-m0x40007000:0x1000,0x80000000:0x10000000', '--pc=0x80000000',
             '--instructions=100000000', '-l', '--log-commits', '--log=/dev/stdout', str(elf)],
            stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True) as spike:
        for line in spike.stdout:
            match = COMMIT.match(line)
            mem = MEM.search(match[3]) if match else None
            if not mem or not mem[2]:
                continue
            if int(mem[1], 16) == CONSOLE:
                text += chr(int(mem[2], 16) & 0xff)
            if int(mem[1], 16) == tohost and int(mem[2], 16):
                spike.kill()
                return text.strip()
    raise RuntimeError(f'{elf}: no Spike tohost store')


def measure(workload, precision, width, fmt, sim, program):
    elf, tohost, begin, end, expected = program
    result = subprocess.run([str(sim), '+MEM_HEX=' + str(elf.parent / 'mem.hex'),
                             f'+TOHOST_ADDR={tohost:x}', '+PERF_BEGIN=' + begin,
                             '+PERF_END=' + end, '+MAX_CYCLES=200000000'],
                            stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    name = f'{workload} precision={precision} width={width} format={fmt}'
    if result.returncode or expected not in result.stdout.split():
        raise RuntimeError(f'{name}: expected checksum {expected}\n' + result.stdout[-400:])
    cycles, instructions, wait, conflict, integer, pair = PERF.search(result.stdout).groups()
    return (f'{name} cycles={cycles} instructions={instructions} fp_wait={wait} '
            f'fp_conflict={conflict} fp_int={integer} fp_pair={pair} checksum={expected}')


def main():
    with ThreadPoolExecutor(PARALLEL) as pool:
        sims = dict(zip(CONFIGS, pool.map(lambda config: build_sim(*config), CONFIGS)))
        keys = [(workload, precision, fmt) for workload in WORKLOADS
                for precision, formats in PRECISIONS.items() for fmt in formats]
        programs = dict(zip(keys, pool.map(lambda key: build(*key), keys)))
        runs = [pool.submit(measure, workload, precision, width, fmt, sims[width, fmt],
                            programs[workload, precision, fmt])
                for workload, precision, fmt in keys for width in (1, 2)]
        for run in runs:
            print(run.result(), flush=True)
    print(f'PASS {len(runs)} FP workload runs')


if __name__ == '__main__':
    main()
