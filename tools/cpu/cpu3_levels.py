#!/usr/bin/env python3
# File: cpu3_levels.py
# Spec: cpu-v3-plan N08; CLAUDE.md 10.3.
# Description: Prints the deepest paths of an xc7 netlist written by cpu3_area.sh. A LUT, a
# LUTRAM read and one carry chain count one level each; MUXF counts zero. Paths start
# at flip-flops, shift registers, block RAMs and inputs. The numbers are hints, not timing.
# Clock domain: host tool.
"""Usage: cpu3_levels.py <netlist.json> [endpoint regex]"""
from collections import defaultdict
import json
import re
import sys

sys.setrecursionlimit(100000)
design = json.load(open(sys.argv[1]))
pattern = re.compile(sys.argv[2] if len(sys.argv) > 2 else '')
module, = [m for m in design['modules'].values() if int(m['attributes'].get('top', '0'), 2)]
names = {}
for name, net in module['netnames'].items():
    for index, bit in enumerate(net['bits']):
        old = names.get(bit)
        rank = (net['hide_name'], not re.search(r'_[rowi]$', name), len(name))
        if old is None or rank < old[0]:
            names[bit] = (rank, f'{name}[{index}]' if len(net['bits']) > 1 else name)

driver = {}
ends = []
for cell, data in module['cells'].items():
    kind, pins = data['type'], data['connections']
    if kind == '$scopeinfo':
        continue
    out = {p for p, d in data['port_directions'].items() if d == 'output'}
    for port, bits in pins.items():
        for index, bit in enumerate(bits):
            if port in out:
                driver[bit] = (cell, kind, port, index)
            elif kind.startswith(('FD', 'RAMB', 'DSP', 'SRL')) and isinstance(bit, int):
                where = pins['Q'][0] if kind.startswith('FD') else None
                ends.append((bit, (names[where][1] if where in names else cell) + '.' + port))
            elif kind.startswith('RAM') and isinstance(bit, int) and (
                    port in ('WE', 'ADDRD') or port.startswith('DI')):
                ends.append((bit, cell + '.' + port))
for name, port in module['ports'].items():
    if port['direction'] == 'output':
        ends += [(bit, name) for bit in port['bits'] if isinstance(bit, int)]

memo = {}


def depth(bit):
    """Return (levels, previous net) of a net."""
    if bit in memo:
        return memo[bit]
    memo[bit] = (0, None)
    if bit not in driver:
        return memo[bit]
    cell, kind, port, _ = driver[bit]
    data = module['cells'][cell]
    if kind.startswith(('FD', 'RAMB', 'DSP', 'SRL')):
        return memo[bit]
    best = (0, None)
    for pin, bits in data['connections'].items():
        if data['port_directions'][pin] == 'output':
            continue
        if kind.startswith('RAM') and pin != 'ADDR' + port[-1]:
            continue
        cost = 0 if kind.startswith('MUXF') or kind in ('BUFG', 'INV') or pin in ('CI',) else 1
        for source in bits:
            if isinstance(source, int):
                best = max(best, (depth(source)[0] + cost, source), key=lambda x: x[0])
    memo[bit] = best
    return best


groups = defaultdict(lambda: (-1, 0))
for bit, end in ends:
    key = re.sub(r'\[\d+\]', '', end)
    if pattern.search(key):
        groups[key] = max(groups[key], (depth(bit)[0], bit))
for end, (levels, bit) in sorted(groups.items(), key=lambda x: -x[1][0])[:8]:
    path = []
    while bit is not None:
        path.append(names[bit][1] if bit in names else str(bit))
        bit = depth(bit)[1]
    shown = [p for p in reversed(path) if not p.startswith('$')]
    print(f'{levels:3d} {end}: ' + ' > '.join(shown[:1] + shown[1:][-5:]))
