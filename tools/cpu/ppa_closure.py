#!/usr/bin/env python3
# File: ppa_closure.py; CPU2 PPA-1 design analysis; clock: host.
"""Attribute BE1 mapped state/cones and print explicit structural cost estimates."""
from collections import Counter, defaultdict
import csv
import json
from math import ceil
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2]
BASE = ROOT / 'build/be1/results/build/cpu2_backend_ppa'
OUT = ROOT / 'build/cpu2_ppa_closure'


def group(module, name):
    if re.search(r'g_(entry|slot)\[\d+\]\.(ras_|predict_)', name):
        return 'snapshot'
    if module == 'issue' and re.search(r'g_entry\[\d+\]\.src[123]_r$', name):
        return 'operand_data'
    if module == 'issue' and re.search(r'g_entry\[\d+\]\.source[12]_', name):
        return 'operand_tag_wait'
    if module == 'branch' and re.search(
            r'g_entry\[\d+\]\.resolved_|g_entry\[\d+\]\.seen_r', name):
        return 'resolved'
    if module == 'branch' and re.search(r'(mem_src[12]_r|mem_source[12]_tag_r|mem_wait[12]_r)$', name):
        return 'late_operands'
    if module == 'branch' and ('predict_train' in name or 'branch_redirect_ras' in name):
        return 'snapshot_readout'
    if module == 'completion' and re.search(r'g_record\[\d+\]\.mem_', name):
        return 'store_record'
    if module == 'completion' and 'g_record[' in name:
        return 'record_control_trace'
    if module == 'completion' and 'head_data_r' in name:
        return 'head_data'
    if module == 'dcache' and name.startswith('pending_'):
        return 'pending_record'
    if module in ('issue', 'branch', 'ib') and re.search(r'g_(entry|slot)\[', name):
        return 'entry_other'
    return 'other_state'


def mapped(width):
    design = json.loads((BASE / f'w{width}/hierarchy/xc7.json').read_text())
    rows = []
    for kind in ('issue', 'branch', 'completion', 'dcache', 'ib'):
        module = next(m for k, m in design['modules'].items()
                      if k.startswith(f'edrv32_cpu2_{kind}$'))
        cells = module['cells']
        aliases = defaultdict(list)
        for name, net in module['netnames'].items():
            if not name.startswith('$'):
                for bit in net['bits']:
                    aliases[bit].append(name)
        sinks = defaultdict(set)
        ff = Counter()
        drivers = {}
        for name, cell in cells.items():
            typ = cell['type']
            if typ.startswith('FD'):
                names = [n for b in cell['connections']['Q'] for n in aliases[b]]
                groups = [group(kind, n) for n in names]
                category = next((g for g in groups if g not in ('other_state', 'entry_other')),
                                'entry_other' if 'entry_other' in groups else 'other_state')
                ff[category] += len(cell['connections']['Q'])
                for port in ('D', 'CE', 'R', 'S', 'CLR', 'PRE'):
                    sinks[category].update(cell['connections'].get(port, []))
            elif typ.startswith('LUT') or typ in ('MUXF7', 'MUXF8', 'CARRY4', 'INV'):
                for port, bits in cell['connections'].items():
                    if cell['port_directions'][port] == 'output':
                        for bit in bits:
                            drivers[bit] = name
        for port in module['ports'].values():
            if port['direction'] == 'output':
                sinks['outputs'].update(port['bits'])
        membership = defaultdict(set)
        for category, bits in sinks.items():
            pending = list(bits)
            visited = set()
            while pending:
                name = drivers.get(pending.pop())
                if name is None or name in visited:
                    continue
                visited.add(name)
                cell = cells[name]
                if cell['type'].startswith('LUT'):
                    membership[name].add(category)
                for port, inputs in cell['connections'].items():
                    if cell['port_directions'][port] == 'input':
                        pending.extend(inputs)
        unique = Counter()
        inclusive = Counter()
        for name, cell in cells.items():
            if cell['type'].startswith('LUT'):
                categories = membership[name]
                unique[next(iter(categories)) if len(categories) == 1 else
                       'shared' if categories else 'unreached'] += 1
                inclusive.update(categories)
        for category in sorted(ff.keys() | unique.keys() | inclusive.keys()):
            rows.append((width, kind, category, ff[category], unique[category],
                         inclusive[category]))
    return rows


def estimates(width):
    n, t, p, s = (8, 3, 3, 2) if width == 1 else (16, 4, 6, 4)
    ras = 128 * width + width + 1 + width + 2
    snap = ras + 1 + 32 + 12 + (1 + 3 + 1 + 4*9 + 4*10 + 12 if width == 2 else 0)
    issue_snap = ras + 1 + 32 + 1 + 3 + 1 + 4*9 + 4*10 + 12 + 12
    # LUT6 planning units: variable equality(T=3/4)+valid = 2, mux/bit = 1;
    # OR-of-P gated terms costs ceil(P/3)+ceil(ceil(P/3)/6) LUT/bit.
    def capture(entries, sources, producers):
        return 2*entries*sources*producers + entries*sources*32*(ceil(producers/3)+1)
    return [
        (width, 'issue_capture', capture(n, 2, p), n*2*32,
         f'2*{n}*2*{p} compare LUT + {n}*2*32*({ceil(p/3)}+1)'),
        (width, 'issue_tag_wait', 2*n*2*p, n*2*(t+1),
         f'{n}*2*({t}+1) FF; comparator LUT already in capture'),
        (width, 'issue_snapshot_write', n*issue_snap*(width-1), n*issue_snap,
         f'{n}*{issue_snap} bits; {width}-input write mux'),
        (width, 'branch_snapshot_write', n*snap*(width-1), n*snap,
         f'{n}*{snap} bits; excludes read/through mux'),
        (width, 'branch_snapshot_read', 2*snap*(n-1+width), 0,
         f'2 reads*{snap}*({n}-1+{width}) 2:1 mux units'),
        (width, 'branch_resolved', n*96, n*98, f'{n}*(3*32+exception+seen) FF; two write sources'),
        (width, 'branch_late_capture', capture(width, 4, 10) if width == 2 else 0,
         width*2*(32+t+1) if width == 2 else 0,
         f'{width} lanes*2 sources*2(EX/MEM)*10 producers; W1 late pruned'),
        (width, 'completion_source_bank_mux', s*32, 0,
         f'{s} ports*32 mux; RAM 2*({s}+1)*32 bits per bank depth {n//2}'),
        (width, 'completion_store_record', 0, n*104,
         f'{n}*(32 address+64 data+8 mask); one write source, read LUT shared'),
        (width, 'dcache_pending', 2*n*37, 2*n*39,
         f'2*{n}*(32+1+1+2+1) payload + valid/stale; write mux estimate'),
        (width, 'dcache_store_compare', 2*n*13, 0,
         f'2*{n}*(ceil(30/3)+ceil(10/6)+1) LUT; variable address equality+valid'),
        (width, 'lsu_sq_compare', 4*2*13, 0,
         '4 entries*2 addresses*(ceil(30/3)+ceil(10/6)+1)'),
        (width, 'ib_payload', (8 if width == 1 else 12)*(64+1+5+snap),
         (8 if width == 1 else 12)*(64+1+5+snap),
         'physical entries*(PC32+instr32+error+candidates5+snapshot); shift mux/bit'),
    ]


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    with (OUT / 'mapped.csv').open('w', newline='') as stream:
        writer = csv.writer(stream)
        writer.writerow(('width', 'module', 'structure', 'FF', 'exclusive_LUT', 'inclusive_LUT'))
        for width in (1, 2):
            writer.writerows(mapped(width))
    with (OUT / 'estimates.csv').open('w', newline='') as stream:
        writer = csv.writer(stream)
        writer.writerow(('width', 'structure', 'LUT6_estimate', 'FF_geometry', 'formula'))
        for width in (1, 2):
            writer.writerows(estimates(width))
    paths = list(csv.DictReader((ROOT / 'build/be1/results/tables/worst20-both.csv').open()))
    groups = defaultdict(list)
    for row in paths:
        groups[row['width'], row['levels'], row['start'], row['known_modules']].append(row['rank'])
    (OUT / 'path-groups.json').write_text(
        json.dumps(list((list(k), v) for k, v in groups.items()), indent=2)+'\n')
    print(OUT)


if __name__ == '__main__':
    main()
