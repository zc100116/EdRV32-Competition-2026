#!/usr/bin/env python3
"""G-P05: rerun the M-8 schedulers and the M-9 frame model with the probe latencies.
Run from the repository root: python3 -B tools/gpu/study/p05_latency.py
Field banks are still assumed conflict free, as in M-8.
"""
import m5_setup as m5
import m8_setup as setup
import m8_vertex as vertex
import m9_model as m9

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

results = {}
for attrs in (11, 16):
    nodes = [(n, 'narrow' if k == 'norm' and ('input' in n or 'pack' in n) else k, d, g)
             for n, k, d, g in m5.dag(attrs)]
    for label, norm in (('M-8', 3), ('probe', 5)):  # N48 2 -> 4 cycles, plus one fetch
        for contexts in (9, 10, 11, 12):
            r = setup.run(nodes, dict(mul=4, add=3, norm=3, narrow=3, read=1, write=1),
                          dict(mul=7, add=3, norm=norm, narrow=norm, read=2, write=1),
                          contexts)
            results[label, attrs, contexts] = r
            print('setup', label, attrs, 'contexts', contexts, 'mean', round(r['mean'], 3),
                  'first', r['first'], 'peak_attributes', r['peak_active_attributes'])

selected = results['probe', 11, 10]
d1 = vertex.schedule(vertex.compile_state(STATES['D1']), 4, 14)['cycles']
# M-9 charges 8 B per tile reference. Inline bins store five 12 B entries per 64 B
# block, written once and read once: 2*64/5 = 25.6 B per reference. State entries
# and unfilled blocks are not included.
for label, cv, cs, first, bin_bytes in (
        ('M-9', m9.CV, m9.CS, 199, 8),
        ('probe 14/10', d1, selected['mean'], selected['first'], 8),
        ('probe 14/10 inline bins', d1, selected['mean'], selected['first'], 25.6)):
    m9.CV, m9.CS = cv, cs
    for v_per_t in (1, 3):
        w = dict(m9.work('tile', v_per_t), first=first)
        w['bytes'] += (bin_bytes-8)*m9.F
        print('frame', label, 'v', v_per_t, 'B/T', round(w['bytes'], 3), 'first', first,
              'limit', [round(m9.rates(w, f, 1.5), 3) for f in (150, 200)],
              {f: [round(m9.frame(w, t, f, 1.5)['planning_ms'], 3)
                   for t in (1000, 5000, 10000)] for f in (150, 200)})
for attrs in (11, 16):
    r = results['probe', attrs, 10]
    print('setup selected', attrs, r['mean'], {f: round(f/r['mean'], 3) for f in (150, 200)})
print('vertex selected', d1, {f: round(f/d1, 3) for f in (150, 200)})
