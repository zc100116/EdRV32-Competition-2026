#!/usr/bin/env python3
"""Measure old/new bin RTL with identical model items and an uncontended DDR writer."""
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2.binner import Binner, entry
from tools.regress import expand_files

OUT = ROOT / 'build/grg/bin_perf'
OUT.mkdir(parents=True, exist_ok=True)
baseline = ROOT / 'build/grg/bin-before-B.v'


class Memory:
    def __init__(self):
        self.writes = []

    def write(self, address, data):
        for offset in (0, 32):
            self.writes.append((address + offset, data[offset:offset + 32]))


memory = Memory()
model = Binner(memory, 0x100000, 128, 128)
events = []
for number in range(320):
    tile = (number // 5) % 4
    pixel = 0x2000 + (number // 17) * 128
    if number % 31 == 0:
        item = entry(4, [0x8000 + number * 32])
        model.append(tile, item)
    else:
        kind = number % 3
        item = entry(kind, [0x40000 + number * 192 + index * 64
                            for index in range(3 - kind)], number % 3 if kind == 0 else 0)
        model.primitive(tile, pixel, item)
    events.append((tile, sum(word << (32 * index) for index, word in enumerate(item)), pixel))
model.seal()
(OUT / 'events.txt').write_text(str(len(events)) + '\n' + ''.join(
    f'{tile:02x} {item:024x} {pixel:08x}\n' for tile, item, pixel in events))
(OUT / 'writes.txt').write_text(str(len(memory.writes)) + '\n' + ''.join(
    f'{address:08x} {int.from_bytes(data, "little"):064x}\n'
    for address, data in memory.writes))
sources = expand_files(ROOT / 'verif/block/gpu2_geom/bin_perf/files.f')
results = []
for label in ('before', 'after'):
    selected = [str(baseline) if label == 'before'
                and source.endswith('/rtl/gpu2/edrv32_gpu2_geom_bin.v') else source
                for source in sources]
    subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                    '--top-module', 'tb_bin_perf', '--Mdir', str(OUT / label), '-o', 'sim',
                    *selected], cwd=ROOT, check=True)
    output = subprocess.check_output([str(OUT / label / 'sim'), '+DATA=' + str(OUT)],
                                     cwd=ROOT, text=True)
    (OUT / f'{label}.log').write_text(output)
    print(label + '\n' + output, flush=True)
    results.append(re.findall(r'BIN_PERF .*', output))
if results[0] != results[1]:
    raise AssertionError(f'bin throughput changed: {results}')
print('PASS bin before/after all measured latency classes equal; model block bytes equal')
