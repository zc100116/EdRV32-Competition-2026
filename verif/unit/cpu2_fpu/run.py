#!/usr/bin/env python3
# File: run.py
# Spec: fpu-testplan FV02-FV12, FT01.
# Description: Compare the F or FD FPU with SoftFloat/TestFloat vectors. The smoke vectors of
# all operations are shuffled together, so different latencies overlap. The full vectors
# of each class go straight from the generator to two simulations, without a file. STRESS
# skips level 2 of the double-precision classes.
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
BUILD = ROOT / 'build/cpu2_fpu'
MODES = ('LATENCY', 'STRESS')
PARALLEL = os.cpu_count()
sys.path.insert(0, str(ROOT / 'tools'))
sys.path.insert(0, str(ROOT / 'tools/fpu'))
import generate
from reference import Reference


def run_smoke(config, out):
    vectors = out / 'smoke'
    subprocess.run([sys.executable, ROOT / 'tools/fpu/generate.py', '--format', config,
                    '--output', vectors], check=True, stdout=subprocess.DEVNULL)
    lines = []
    for path in sorted(vectors.glob('*.vec')):
        # The testbench supplies its own loads and stores.
        if not path.name.startswith(('load_', 'store_')):
            lines += path.read_text().splitlines()
    random.Random(0).shuffle(lines)
    mixed = out / 'mixed.txt'
    mixed.write_text('\n'.join(lines) + '\n')
    for mode in MODES:
        print(config, mixed.name, mode, flush=True)
        subprocess.run([str(out / 'obj/sim'), f'+VECTORS={mixed}', '+' + mode], cwd=ROOT, check=True)


def run_class(case):
    """Send one full class to both simulations and return its summary."""
    out, flen, op, width, rm = case
    name = f'{op}_{width}_rm{rm}'
    logs = [out / 'full' / f'{name}_{mode}.log' for mode in MODES]
    sims = []
    for mode, log in zip(MODES, logs):
        with log.open('w') as stream:
            sims.append(subprocess.Popen([str(out / 'obj/sim'), '+VECTORS=/dev/stdin', '+' + mode],
                                         stdin=subprocess.PIPE, stdout=stream,
                                         stderr=subprocess.STDOUT, text=True))
    generate.COMMANDS.clear()
    counts = Counter()
    latency_only = 'level2' if generate.double(op, width) else None
    try:
        for source, line in generate.vectors(Reference(), 'full', op, width, flen, rm, counts):
            for sim in sims[:1] if source == latency_only else sims:
                sim.stdin.write(line)
        for sim in sims:
            sim.stdin.close()
    except BrokenPipeError:
        # A failed simulation stops reading before the end.
        raise RuntimeError(f'{name}: ' + '\n'.join(log.read_text() for log in logs)) from None
    for sim, log in zip(sims, logs):
        if sim.wait():
            raise RuntimeError(f'{name}: ' + log.read_text())
    (out / 'full' / f'{name}.commands.txt').write_text('\n'.join(generate.COMMANDS) + '\n')
    results = [log.read_text().split('PASS FPU: ')[1].split()[0] for log in logs]
    total = sum(counts.values())
    totals = total, total - counts[latency_only]
    return totals, f'{name} {dict(counts)} {" ".join(results)}'


def run_full(config, out):
    (out / 'full').mkdir(exist_ok=True)
    flen = 32 if config == 'F' else 64
    # The testbench supplies its own loads and stores.
    cases = [(out, flen, *case) for case in generate.classes(flen)
             if case[0] not in ('load', 'store')]
    totals = [0, 0]
    with Pool(PARALLEL) as pool:
        for counts, text in pool.imap_unordered(run_class, cases):
            totals = [total + count for total, count in zip(totals, counts)]
            print(text, flush=True)
    print(f'PASS {len(cases)} classes, vectors: '
          + ', '.join(f'{mode} {total}' for mode, total in zip(MODES, totals)))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('tier', choices=('smoke', 'full'))
    parser.add_argument('format', choices=('F', 'FD'))
    args = parser.parse_args()
    from regress import expand_files
    out = BUILD / args.format
    out.mkdir(parents=True, exist_ok=True)
    if not (ROOT / 'build/fpu/reference.so').exists():
        subprocess.run([sys.executable, ROOT / 'tools/fpu/build.py'], check=True)
    subprocess.run(['verilator', '--binary', '--timing', '-Wall',
                    '--top-module', 'tb', '-DSIM_MODE',
                    f'-GFPU_FORMAT="{args.format}"',
                    *expand_files(ROOT / 'verif/unit/cpu2_fpu/files.f'),
                    '--Mdir', str(out / 'obj'), '-o', 'sim', '-j', '1'],
                   cwd=ROOT, check=True)
    if args.tier == 'smoke':
        run_smoke(args.format, out)
    else:
        run_full(args.format, out)


if __name__ == '__main__':
    main()
