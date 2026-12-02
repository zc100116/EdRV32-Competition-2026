#!/usr/bin/env python3
# File: run_cpu3_core.py; Spec: cpu-v3-testplan CW02, CW16; Clock: host.
"""Build the W3 core simulator and run the program manifest, each program also with
random memory delays; CoreMark prints CoreMark/MHz."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import subprocess

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / 'build/cpu3_core'
PARALLEL = os.cpu_count()


def build_sim():
    out = OUT / 'sim'
    out.mkdir(parents=True, exist_ok=True)
    cmd = ['verilator', '--binary', '--timing', '-Wall', '-DSIM_MODE', '-j', '4',
           '--top-module', 'tb', '-f', 'files.f', '--Mdir', str(out)]
    with (out / 'compile.log').open('w') as log:
        subprocess.run(cmd, cwd=ROOT / 'verif/block/cpu3_core', stdout=log,
                       stderr=subprocess.STDOUT, check=True)
    return out / 'Vtb'


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--no-build', action='store_true')
    parser.add_argument('--program')
    args = parser.parse_args()
    sim = OUT / 'sim/Vtb' if args.no_build else build_sim()
    manifest = 'coremark.json' if args.program == 'coremark' else 'programs.json'
    programs = json.loads((OUT / 'programs' / manifest).read_text())
    if args.program:
        programs = [next(p for p in programs if p['name'] == args.program)]

    def run(program):
        command = [str(sim), '+MEM_HEX=' + str(ROOT / program['image']),
                   '+TOHOST_ADDR=' + program['tohost'], '+MAX_CYCLES=20000000']
        if 'begin' in program:
            command += ['+PERF_BEGIN=' + program['begin'], '+PERF_END=' + program['end']]
        runs = [('', [])]
        if 'iterations' not in program:
            runs.append(('_stall', ['+STALL_MAX=12']))
        failed = []
        for suffix, extra in runs:
            log = OUT / 'logs' / (program['name'] + suffix + '.log')
            log.parent.mkdir(parents=True, exist_ok=True)
            result = subprocess.run(command + extra, cwd=ROOT, stdout=subprocess.PIPE,
                                    stderr=subprocess.STDOUT, text=True)
            log.write_text(result.stdout)
            first = next((line for line in result.stdout.splitlines()
                          if line.startswith(('PASS', 'FAIL', '%Error'))), 'no result')
            print(program['name'] + suffix, first, flush=True)
            if result.returncode or not first.startswith('PASS'):
                failed.append(str(log))
        if 'iterations' in program and not failed:
            cycles = int(re.search(r'PERF cycles=(\d+)', result.stdout)[1])
            print(f'CoreMark/MHz={program["iterations"] * 1000000 / cycles:.6f}', flush=True)
            if re.search(r'ERROR! (list|matrix|state) crc', result.stdout):
                failed.append('CoreMark CRC mismatch: ' + str(log))
        return failed

    with ThreadPoolExecutor(PARALLEL) as pool:
        failed = [f for result in pool.map(run, programs) for f in result]
    if failed:
        raise SystemExit('FAIL ' + ' '.join(failed))
    print(f'PASS {len(programs)} programs')


if __name__ == '__main__':
    main()
