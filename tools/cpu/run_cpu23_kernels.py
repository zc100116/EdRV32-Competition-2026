#!/usr/bin/env python3
# File: run_cpu23_kernels.py; Spec: cpu-v3-plan N10; Clock: host.
"""Run the six kernels of tools/cpu/eval/cpu3/k.c (hash table, search tree, sort, LZ,
interpreter, block copy) and CoreMark on the W2 (cpu2 width 2, NONE) and W3 RTL cores,
with ideal memory and with a fixed read latency, and print the cycles of each."""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
import os
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/cpu'))
import build_cpu2_tests as w2build  # noqa: E402
import run_cpu2_core as w2run  # noqa: E402
import run_cpu3_core as w3run  # noqa: E402

EVAL = ROOT / 'tools/cpu/eval/cpu3'
OUT = ROOT / 'build/cpu23_kernels'
KERNELS = ('hash', 'tree', 'qsort', 'lz', 'interp', 'copy')
CORES = {'w2': 'rv32im_zicsr_zifencei_zba_zbb', 'w3': 'rv32imc_zicsr_zifencei_zba_zbb'}


def build_kernels(core):
    programs = []
    for index, name in enumerate(KERNELS):
        out = OUT / core / name
        out.mkdir(parents=True, exist_ok=True)
        elf = out / (name + '.elf')
        subprocess.run(['riscv-none-elf-gcc', '-march=' + CORES[core], '-mabi=ilp32',
                        '-mcmodel=medany', '-O2', f'-DK={index}', '-nostdlib',
                        '-nostartfiles', '-T', str(EVAL / 'k.ld'), str(EVAL / 's.S'),
                        str(EVAL / 'k.c'), '-lgcc', '-o', str(elf)], check=True)
        tohost = w2build.make_image(elf, out, '_start')
        symbols = dict(line.split()[::-2] for line in subprocess.check_output(
            ['riscv-none-elf-nm', str(elf)], text=True).splitlines() if len(line.split()) == 3)
        programs.append({'name': name, 'image': str(out / 'mem.hex'), 'tohost': f'{tohost:08x}',
                         'begin': symbols['start_time'], 'end': symbols['stop_time']})
    return programs


def run(sim, program, latency):
    command = [str(sim), '+MEM_HEX=' + program['image'], '+TOHOST_ADDR=' + program['tohost'],
               '+MAX_CYCLES=60000000', '+PERF_BEGIN=' + program['begin'],
               '+PERF_END=' + program['end'], f'+MEM_LAT={latency}']
    result = subprocess.run(command, cwd=ROOT, stdout=subprocess.PIPE,
                            stderr=subprocess.STDOUT, text=True)
    perf = re.search(r'PERF .*?cycles=(\d+) instructions=(\d+)', result.stdout)
    if result.returncode or not perf:
        raise RuntimeError(f'{sim} {program["name"]} MEM_LAT={latency} failed:\n' +
                           '\n'.join(result.stdout.splitlines()[-20:]))
    return int(perf.group(1)), int(perf.group(2))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--latency', type=int, nargs='+', default=[0, 40])
    args = parser.parse_args()
    sims = {'w2': w2run.build_sim(2, 'NONE'), 'w3': w3run.build_sim()}
    programs = {core: build_kernels(core) for core in CORES}
    # CoreMark images from build_cpu2_tests.py / build_cpu3_tests.py --suite coremark.
    for core, path in (('w2', 'build/cpu2_core/programs/coremark.json'),
                       ('w3', 'build/cpu3_core/programs/coremark.json')):
        mark = json.loads((ROOT / path).read_text())[0]
        programs[core].append({'name': 'coremark', 'image': str(ROOT / mark['image']),
                               'tohost': mark['tohost'], 'begin': mark['begin'],
                               'end': mark['end']})
    jobs = [(core, p, lat) for lat in args.latency for core in CORES for p in programs[core]]
    with ThreadPoolExecutor(os.cpu_count()) as pool:
        results = list(pool.map(lambda job: run(sims[job[0]], job[1], job[2]), jobs))
    table = {(core, p['name'], lat): r for (core, p, lat), r in zip(jobs, results)}
    print('program   MEM_LAT  W2_cycles  W2_instr  W2_IPC  W3_cycles  W3_instr  W3_IPC  W3/W2')
    for lat in args.latency:
        for name in KERNELS + ('coremark',):
            c2, i2 = table[('w2', name, lat)]
            c3, i3 = table[('w3', name, lat)]
            print(f'{name:9} {lat:7} {c2:10} {i2:9} {i2 / c2:7.3f} {c3:10} {i3:9} '
                  f'{i3 / c3:7.3f} {c2 / c3:6.3f}')


if __name__ == '__main__':
    main()
