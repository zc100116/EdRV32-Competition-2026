#!/usr/bin/env python3
"""XC7 mapped load reference, including CE/reset and weighted Pango LUTRAM pins."""
from collections import Counter, defaultdict
from pathlib import Path
import json
import sys

ROOT = Path(__file__).resolve().parents[3]
top = sys.argv[1] if len(sys.argv) > 1 else 'edrv32_gpu2_geom'
base = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / 'build/grg/resources' / top
design = json.loads(base.with_suffix('.json').read_text())['modules'][top]
cells = design['cells']
labels = defaultdict(list)
for name, net in design['netnames'].items():
    if not name.startswith('$'):
        for index, bit in enumerate(net['bits']):
            labels[bit].append(f'{name}[{index}]')

drivers, loads = {}, defaultdict(list)
clock_pins = {'C', 'CLK', 'clk_i', 'wr_clk', 'rd_clk'}
ram_loads = {'edrv32_ram_gpu2_queue': 16, 'edrv32_ram_gpu2_sfu_word16': 8,
             'edrv32_ram_gpu2_sfu_word5': 3, 'edrv32_ram_gpu2_geom_word16_64': 16,
             'edrv32_ram_gpu2_geom_word16': 128,
             'edrv32_ram_gpu2_geom_word16_256': 64}
for name, port in design['ports'].items():
    for index, bit in enumerate(port['bits']):
        if isinstance(bit, str):
            continue
        if port['direction'] == 'input':
            drivers[bit] = ('PORT:' + name, 'input')
        else:
            loads[bit].append((f'PORT:{name}[{index}]', 'port', 1))
for name, cell in cells.items():
    kind = cell['type']
    for pin, bits in cell['connections'].items():
        for index, bit in enumerate(bits):
            if isinstance(bit, str):
                continue
            if cell['port_directions'][pin] == 'output':
                drivers[bit] = (name + ':' + pin, kind)
            elif pin not in clock_pins:
                weight = (ram_loads[kind] if kind in ram_loads
                          and pin in ('rd_addr_i', 'wr_addr_i', 'wr_en_i') else 1)
                role = ('reset' if kind.startswith('FD') and pin in ('CLR', 'PRE')
                        else 'ff_d' if kind.startswith('FD') and pin == 'D'
                        else 'enable' if kind.startswith('FD') and pin in ('CE', 'R', 'S')
                        else 'logic')
                loads[bit].append((f'{name}:{pin}[{index}]', role, weight))
rows = []
for bit, sinks in loads.items():
    fanout = sum(item[2] for item in sinks)
    direct_ff = sum(item[2] for item in sinks if item[1] == 'ff_d')
    # Report direct FF-to-FF distribution separately as a reference metric.
    source, kind = drivers[bit]
    root = kind.startswith('FD') and direct_ff > 8
    if fanout > 16 or root:
        names = sorted(labels[bit], key=lambda name: ('_r' not in name, len(name), name))
        rows.append((fanout, direct_ff, names[0] if names else str(bit),
                     source, kind, Counter(item[1] for item in sinks), sinks))
rows.sort(key=lambda row: (-row[0], -row[1], row[2]))
with base.with_suffix('.fanout.tsv').open('w') as stream:
    stream.write('loads\tdirect_ff_d\tnet\tdriver\tkind\troles\tsinks\n')
    for row in rows:
        stream.write('\t'.join(str(value) for value in row[:-1]) + '\t'
                     + ';'.join(item[0] + '*' + str(item[2]) for item in row[-1]) + '\n')
summary = dict(top=top, nets=len(loads), over16=sum(row[0] > 16 for row in rows),
               ff_roots_over8=sum(row[1] > 8 and row[4].startswith('FD') for row in rows),
               max_loads=max((sum(item[2] for item in sinks) for sinks in loads.values()),
                             default=0))
base.with_suffix('.fanout.json').write_text(json.dumps(summary, indent=2) + '\n')
print(json.dumps(summary))
for row in rows[:50]:
    print(row[:-1])
