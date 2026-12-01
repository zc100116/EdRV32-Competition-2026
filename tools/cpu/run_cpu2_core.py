#!/usr/bin/env python3
# File: run_cpu2_core.py; Spec: cpu-v2-testplan CV01/CV06/CV15; Clock: host.
"""Build one fixed CPU2 configuration and run its software smoke manifest."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
PARALLEL = os.cpu_count()
# Issue width and FPU format of each integrated core.
CONFIGS = ((1, 'NONE'), (2, 'NONE'), (1, 'F'), (2, 'F'), (1, 'FD'), (2, 'FD'))


def build_sim(width, fmt):
    out = ROOT / 'build/cpu2_core' / f'w{width}-{fmt}'
    out.mkdir(parents=True, exist_ok=True)
    cmd = ['verilator', '--binary', '--timing', '-Wall', '-DSIM_MODE', '-j', '4',
           '--top-module', 'tb', f'-GISSUE_WIDTH={width}', f'-GFPU_FORMAT="{fmt}"',
           '-f', 'files.f', '--Mdir', str(out)]
    with (out / 'compile.log').open('w') as log:
        subprocess.run(cmd, cwd=ROOT / 'verif/block/cpu2_core', stdout=log,
                       stderr=subprocess.STDOUT, check=True)
    return out / 'Vtb'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--width', type=int, choices=[1, 2], required=True)
    parser.add_argument('--format', choices=['NONE', 'F', 'FD'], default='NONE')
    parser.add_argument('--no-build', action='store_true')
    parser.add_argument('--program')
    args = parser.parse_args()
    out = ROOT / 'build/cpu2_core' / f'w{args.width}-{args.format}'
    sim = out / 'Vtb' if args.no_build else build_sim(args.width, args.format)
    manifest = 'coremark.json' if args.program == 'coremark' else 'programs.json'
    programs = json.loads((ROOT / 'build/cpu2_core/programs' / manifest).read_text())
    selected = [p for p in programs if p['format'] in ('NONE', args.format)]
    if args.program:
        selected = [next(p for p in selected if p['name'] == args.program)]

    def run(program):
        command = [str(sim), '+MEM_HEX=' + str(ROOT / program['image']),
                   '+TOHOST_ADDR=' + program['tohost'], '+MAX_CYCLES=20000000']
        if 'begin' in program:
            command += ['+PERF_BEGIN=' + program['begin'], '+PERF_END=' + program['end']]
        # Programs also run with random memory delays; CoreMark only measures cycles.
        runs = [('', [])]
        if 'iterations' not in program:
            runs.append(('_stall', ['+STALL_MAX=12']))
        for suffix, extra in runs:
            log = out / (program['name'] + suffix + '.log')
            result = subprocess.run(command + extra, cwd=ROOT, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True)
            log.write_text(result.stdout)
            print(program['name'] + suffix, result.stdout.splitlines()[0], flush=True)
            if result.returncode:
                raise RuntimeError(f'{program["name"]}{suffix} failed: {log}')
        if 'iterations' in program:
            cycles = int(re.search(r'PERF width=\d+ cycles=(\d+)', result.stdout)[1])
            print(f'CoreMark/MHz={program["iterations"] * 1000000 / cycles:.6f}', flush=True)
            if re.search(r'ERROR! (list|matrix|state) crc', result.stdout):
                raise RuntimeError('CoreMark CRC mismatch: ' + str(log))

    with ThreadPoolExecutor(PARALLEL) as pool:
        list(pool.map(run, selected))
    print(f'PASS width={args.width} format={args.format}: {len(selected)} programs')


if __name__ == '__main__':
    main()
