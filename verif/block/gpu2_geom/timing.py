#!/usr/bin/env python3
"""Enumerate mapped FF/macro endpoints, including combinational async RAM address paths."""
from pathlib import Path
from collections import Counter
import json
import sys

ROOT = Path(__file__).resolve().parents[3]
top = sys.argv[1] if len(sys.argv) > 1 else 'edrv32_gpu2_geom'
base = Path(sys.argv[2]) if len(sys.argv) > 2 else ROOT / 'build/grg/resources' / top
design = json.loads(base.with_suffix('.json').read_text())['modules'][top]
cells = design['cells']
ff_outputs = {bit for cell in cells.values() if cell['type'].startswith('FD')
              for pin, bits in cell['connections'].items()
              if cell['port_directions'][pin] == 'output' for bit in bits}
address_counts = Counter()
labels = {}
for name, net in design['netnames'].items():
    if not name.startswith('$'):
        for index, bit in enumerate(net['bits']):
            label = f'{name}[{index}]'
            if bit not in labels or ('_r' in name and '_r' not in labels[bit]):
                labels[bit] = label

depth, ram_depth, origin, ram_origin, predecessor = {}, {}, {}, {}, {}
ram_predecessor = {}
endpoints, pending = [], []
for name, port in design['ports'].items():
    if port['direction'] == 'input':
        for index, bit in enumerate(port['bits']):
            depth[bit], ram_depth[bit], origin[bit] = 0, -100000, f'PORT:{name}[{index}]'
    else:
        endpoints.extend((f'PORT:{name}[{index}]', bit) for index, bit in enumerate(port['bits']))

for name, cell in cells.items():
    kind = cell['type']
    ins, outs = [], []
    for pin, bits in cell['connections'].items():
        (outs if cell['port_directions'][pin] == 'output' else ins).extend(bits)
    macro = kind.startswith('edrv32_')
    memory = macro and ('ram_' in kind or 'rom_' in kind)
    asynchronous = memory and ('queue' in kind or 'word16' in kind or 'word5' in kind)
    if asynchronous:
        for bit in cell['connections']['rd_addr_i']:
            address_counts['constant' if isinstance(bit, str) else
                           'ff' if bit in ff_outputs else 'non_ff'] += 1
    # synth_xilinx folds fixed-tap FF chains into SRL16E/SRLC32E cells. Their
    # D-to-Q path crosses clock edges; treating them as ordinary combinational
    # cells incorrectly joins several pipeline stages into one timing cone.
    if kind.startswith('FD') or kind.startswith('SRL') or macro:
        for pin, bits in cell['connections'].items():
            if cell['port_directions'][pin] == 'input' and pin not in ('C', 'CLK', 'clk_i', 'CLR', 'PRE'):
                if asynchronous and pin == 'rd_addr_i':
                    continue
                for index, bit in enumerate(bits):
                    q = cell['connections'].get('Q', [])
                    target = labels.get(q[0], name) if q else name
                    endpoints.append((f'{target}:{pin}[{index}]', bit))
        if not asynchronous:
            for bit in outs:
                depth[bit], origin[bit] = 0, labels.get(bit, name)
                ram_depth[bit] = 0 if memory else -100000
                ram_origin[bit] = name if memory else ''
            continue
        ins = cell['connections']['rd_addr_i']
    if kind == 'CARRY4':
        pins = cell['connections']
        for index in range(4):
            common = pins['CI'] + pins['CYINIT'] + pins['S'][:index+1]
            pending.append((name + f'.O[{index}]', kind, common + pins['DI'][:index],
                            pins.get('O', [])[index:index+1], False))
            pending.append((name + f'.CO[{index}]', kind, common + pins['DI'][:index+1],
                            pins.get('CO', [])[index:index+1], False))
        continue
    pending.append((name, kind, ins, outs, asynchronous))

while pending:
    next_pending = []
    for name, kind, ins, outs, asynchronous in pending:
        if not all(isinstance(bit, str) or bit in depth for bit in ins):
            next_pending.append((name, kind, ins, outs, asynchronous))
            continue
        source = max(ins, key=lambda bit: depth.get(bit, 0), default='0')
        ram_source = max(ins, key=lambda bit: ram_depth.get(bit, -100000), default='0')
        weight = int(kind.startswith('LUT'))
        for bit in outs:
            depth[bit] = depth.get(source, 0) + weight
            origin[bit] = origin.get(source, 'CONST')
            predecessor[bit] = (source, name, kind)
            ram_depth[bit] = max(0 if asynchronous else -100000,
                                 ram_depth.get(ram_source, -100000) + weight)
            ram_origin[bit] = (name if asynchronous and ram_depth[bit] == 0
                               else ram_origin.get(ram_source, ''))
            if not asynchronous or ram_depth[bit] != 0:
                ram_predecessor[bit] = (ram_source, name, kind)
    if len(next_pending) == len(pending):
        raise RuntimeError('Unresolved combinational graph')
    pending = next_pending

rows = []
for endpoint, bit in endpoints:
    normal = depth.get(bit, 0)
    memory = max(-1, ram_depth.get(bit, -1))
    if normal > 7 or memory > 2:
        rows.append((endpoint, normal, memory, origin.get(bit, 'CONST'),
                     ram_origin.get(bit, ''), labels.get(bit, str(bit))))
rows.sort(key=lambda row: (-row[1], -row[2], row[0]))
with base.with_suffix('.timing.tsv').open('w') as stream:
    stream.write('endpoint\tlut_levels\tram_lut_levels\tstart\tram_start\tinput_net\n')
    for row in rows:
        stream.write('\t'.join(map(str, row)) + '\n')
summary = dict(top=top, endpoints=len(endpoints), over7=sum(row[1] > 7 for row in rows),
               ram_over2=sum(row[2] > 2 for row in rows),
               max_levels=max((depth.get(bit, 0) for _, bit in endpoints), default=0),
               max_ram_levels=max((ram_depth.get(bit, -1) for _, bit in endpoints), default=-1))
summary.update(async_addr_ff=address_counts['ff'],
               async_addr_constant=address_counts['constant'],
               async_addr_non_ff=address_counts['non_ff'])
base.with_suffix('.timing.json').write_text(json.dumps(summary, indent=2) + '\n')
print(json.dumps(summary))
print('Violations by endpoint owner:')
print(Counter('.'.join(row[0].split('.')[:3]) for row in rows).most_common(40))
for row in rows[:12]:
    print(row)
