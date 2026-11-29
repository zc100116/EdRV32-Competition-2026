#!/usr/bin/env python3
"""G-P05: rerun the M-8 vertex/setup schedulers with the latencies built in the probes.
Run from the repository root: python3 -B tools/gpu/study/p05_latency.py
Field banks are still assumed conflict free, as in M-8.
"""
import m5_setup as m5
import m8_setup as setup
import m8_vertex as vertex

v, sfu = vertex.v, vertex.sfu
STATES = dict(position=v.State(), D1=v.State(lights=1, texture=True),
              D8=v.State(lights=8, texture=True),
              G1=v.State(lights=1, generic=True, texture=True),
              G8=v.State(lights=8, generic=True, texture=True))
old_duration = vertex.duration


def probe_duration(ins, lanes):
    beats, delay = old_duration(ins, lanes)
    return beats, delay+3 if ins.op.startswith('DP') else delay  # DP 13 -> 16


def vertex_table(label):
    for name, state in STATES.items():
        code = vertex.compile_state(state)
        row = {c: round(vertex.schedule(code, 4, c)['cycles'], 3) for c in range(12, 17)}
        print('vertex', label, name, row)


vertex_table('M-8')
vertex.duration = probe_duration
# duration() adds one synchronous fetch cycle to these values.
sfu.LATENCY.update(RCP=55, RSQ=78, LOG2=101, EXP2=90)
vertex_table('probe')

for attrs in (11, 16):
    nodes = [(n, 'narrow' if k == 'norm' and ('input' in n or 'pack' in n) else k, d, g)
             for n, k, d, g in m5.dag(attrs)]
    for label, norm in (('M-8', 3), ('probe', 5)):  # N48 2 -> 4 cycles, plus one fetch
        for contexts in (9, 10, 11, 12):
            r = setup.run(nodes, dict(mul=4, add=3, norm=3, narrow=3, read=1, write=1),
                          dict(mul=7, add=3, norm=norm, narrow=norm, read=2, write=1),
                          contexts)
            print('setup', label, attrs, 'contexts', contexts, 'mean', round(r['mean'], 3),
                  'first', r['first'], 'peak_attributes', r['peak_active_attributes'])
