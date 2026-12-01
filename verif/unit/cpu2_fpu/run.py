#!/usr/bin/env python3
# File: run.py
# Spec: fpu-testplan FV02-FV08, FV10-FV12, FT01.
# Description: Compare the F FPU with SoftFloat/TestFloat vectors. The smoke vectors of
# all operations are shuffled together, so different latencies overlap.
# Clock: host only.
import argparse
from pathlib import Path
import random
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'build/cpu2_fpu'
sys.path.insert(0, str(ROOT / 'tools'))
sys.path.insert(0, str(ROOT / 'tools/fpu'))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('tier', choices=('smoke', 'full'))
    args = parser.parse_args()
    from regress import expand_files
    OUT.mkdir(parents=True, exist_ok=True)
    if not (ROOT / 'build/fpu/reference.so').exists():
        subprocess.run([sys.executable, ROOT / 'tools/fpu/build.py'], check=True)
    vectors = OUT / args.tier
    subprocess.run([sys.executable, ROOT / 'tools/fpu/generate.py', '--tier', args.tier,
                    '--format', 'F', '--output', vectors], check=True,
                   stdout=subprocess.DEVNULL)
    subprocess.run(['verilator', '--binary', '--timing', '-Wall',
                    '--top-module', 'tb', '-DSIM_MODE',
                    *expand_files(ROOT / 'verif/unit/cpu2_fpu/files.f'),
                    '--Mdir', str(OUT / 'obj'), '-o', 'sim', '-j', '1'],
                   cwd=ROOT, check=True)
    # The testbench supplies its own FLW and FSW instructions.
    paths = [path for path in sorted(vectors.glob('*.vec'))
             if not path.name.startswith(('load_', 'store_'))]
    if args.tier == 'smoke':
        lines = []
        for path in paths:
            lines += path.read_text().splitlines()
        random.Random(0).shuffle(lines)
        mixed = OUT / 'mixed.txt'
        mixed.write_text('\n'.join(lines) + '\n')
        files = [mixed]
    else:
        files = paths
    for path in files:
        for option in (['+LATENCY'], ['+STRESS']):
            print(path.name, *option, flush=True)
            subprocess.run([str(OUT / 'obj/sim'), f'+VECTORS={path}', *option],
                           cwd=ROOT, check=True)


if __name__ == '__main__':
    main()
