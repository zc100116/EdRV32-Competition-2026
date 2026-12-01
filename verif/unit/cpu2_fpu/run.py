#!/usr/bin/env python3
# File: run.py
# Spec: fpu-testplan FV02-FV08, FV10-FV12, FT01.
# Description: Compare the F FPU with SoftFloat/TestFloat vectors. The smoke vectors of
# all operations are shuffled together, so different latencies overlap. The full vectors
# of each class go straight from the generator to two simulations, without a file.
# Clock: host only.
import argparse
from collections import Counter
from multiprocessing import Pool
import os
from pathlib import Path
import random
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'build/cpu2_fpu'
SIM = OUT / 'obj/sim'
MODES = ('LATENCY', 'STRESS')
PARALLEL = os.cpu_count()
sys.path.insert(0, str(ROOT / 'tools'))
sys.path.insert(0, str(ROOT / 'tools/fpu'))
import generate
from reference import Reference


def run_smoke():
    vectors = OUT / 'smoke'
    subprocess.run([sys.executable, ROOT / 'tools/fpu/generate.py', '--format', 'F',
                    '--output', vectors], check=True, stdout=subprocess.DEVNULL)
    lines = []
    for path in sorted(vectors.glob('*.vec')):
        # The testbench supplies its own FLW and FSW instructions.
        if not path.name.startswith(('load_', 'store_')):
            lines += path.read_text().splitlines()
    random.Random(0).shuffle(lines)
    mixed = OUT / 'mixed.txt'
    mixed.write_text('\n'.join(lines) + '\n')
    for mode in MODES:
        print(mixed.name, mode, flush=True)
        subprocess.run([str(SIM), f'+VECTORS={mixed}', '+' + mode], cwd=ROOT, check=True)


def run_class(case):
    """Send one full class to both simulations and return its summary."""
    op, width, rm = case
    name = f'{op}_rm{rm}'
    logs = [OUT / 'full' / f'{name}_{mode}.log' for mode in MODES]
    sims = []
    for mode, log in zip(MODES, logs):
        with log.open('w') as stream:
            sims.append(subprocess.Popen([str(SIM), '+VECTORS=/dev/stdin', '+' + mode],
                                         stdin=subprocess.PIPE, stdout=stream,
                                         stderr=subprocess.STDOUT, text=True))
    generate.COMMANDS.clear()
    counts = Counter()
    try:
        for line in generate.vectors(Reference(), 'full', op, width, 32, rm, counts):
            for sim in sims:
                sim.stdin.write(line)
        for sim in sims:
            sim.stdin.close()
    except BrokenPipeError:
        # A failed simulation stops reading before the end.
        raise RuntimeError(f'{name}: ' + '\n'.join(log.read_text() for log in logs)) from None
    for sim, log in zip(sims, logs):
        if sim.wait():
            raise RuntimeError(f'{name}: ' + log.read_text())
    (OUT / 'full' / f'{name}.commands.txt').write_text('\n'.join(generate.COMMANDS) + '\n')
    results = [log.read_text().split('PASS FPU: ')[1].split()[0] for log in logs]
    return sum(counts.values()), f'{name} {dict(counts)} {" ".join(results)}'


def run_full():
    (OUT / 'full').mkdir(exist_ok=True)
    # The testbench supplies its own FLW and FSW instructions.
    cases = [case for case in generate.classes(32) if case[0] not in ('load', 'store')]
    total = 0
    with Pool(PARALLEL) as pool:
        for count, text in pool.imap_unordered(run_class, cases):
            total += count
            print(text, flush=True)
    print(f'PASS {len(cases)} classes, {total} vectors in each mode: {" ".join(MODES)}')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('tier', choices=('smoke', 'full'))
    args = parser.parse_args()
    from regress import expand_files
    OUT.mkdir(parents=True, exist_ok=True)
    if not (ROOT / 'build/fpu/reference.so').exists():
        subprocess.run([sys.executable, ROOT / 'tools/fpu/build.py'], check=True)
    subprocess.run(['verilator', '--binary', '--timing', '-Wall',
                    '--top-module', 'tb', '-DSIM_MODE',
                    *expand_files(ROOT / 'verif/unit/cpu2_fpu/files.f'),
                    '--Mdir', str(OUT / 'obj'), '-o', 'sim', '-j', '1'],
                   cwd=ROOT, check=True)
    if args.tier == 'smoke':
        run_smoke()
    else:
        run_full()


if __name__ == '__main__':
    main()
