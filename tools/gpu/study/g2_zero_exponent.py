"""Compare spec 2.6 setup with a variant whose exponent maxima ignore zero values.
Run at dd68c62aa from the repository root: python3 -B tools/gpu/study/g2_zero_exponent.py
"""
import random, re, sys, types
from fractions import Fraction as Fr
sys.path.insert(0, '.')
from tools.gpu.model.v2 import setup as old, fp32
src = open('tools/gpu/model/v2/setup.py').read()
a = 'e = max(v.e for v in attrs)'
b = 'common = max(v.e + abs(v.m).bit_length() for v in (start, gx, gy)) - 47'
assert src.count(a) == 1 and src.count(b) == 1
src = src.replace(a, 'e = max((v.e for v in attrs if v.m), default=0)')
src = src.replace(b, 'common = max((v.e + abs(v.m).bit_length() for v in (start, gx, gy) if v.m), default=47) - 47')
new = types.ModuleType('tools.gpu.model.v2.setup_fixed'); new.__package__ = 'tools.gpu.model.v2'
sys.modules[new.__name__] = new
exec(compile(src, 'setup_fixed', 'exec'), new.__dict__)
E = lambda u, v, w: (v[0]-u[0])*(w[1]-u[1])-(v[1]-u[1])*(w[0]-u[0])
def run(mod, tri, words, x, y):
    r = mod.source48(tri, [mod.from_fp32(w) for w in words])
    g = mod.evaluate(r, mod.anchor(tri), x, y)
    return Fr(g.m)*Fr(2)**g.e, r
rng = random.Random(20261129)
kinds = {'no zero': 0, 'one zero': 1, 'two zeros': 2, 'constant': 3}
for name, k in kinds.items():
    worst = {'old': 0, 'fixed': 0}; same = n = 0
    while n < 3000:
        tri = tuple((rng.randrange(0, 1280*16), rng.randrange(0, 720*16)) for _ in range(3))
        area = E(*tri)
        if abs(area) < 4096: continue
        vals = [rng.choice((1, -1))*rng.uniform(.5, 1)*2.0**rng.randrange(-20, 8) for _ in range(3)]
        if k == 1: vals[rng.randrange(3)] = 0.
        if k == 2:
            keep = rng.randrange(3); vals = [v if i == keep else 0. for i, v in enumerate(vals)]
        if k == 3: vals = [vals[0]]*3
        words = [fp32.bits(v) for v in vals]
        x = sum(p[0] for p in tri)//48; y = sum(p[1] for p in tri)//48
        p = (16*x+8, 16*y+8); ex = [fp32.value(w) for w in words]
        exact = sum(Fr(v)*E(*q) for v, q in zip(ex, ((tri[1], tri[2], p), (tri[2], tri[0], p), (tri[0], tri[1], p))))/area
        span = max(abs(Fr(v)) for v in ex)
        res = {}
        for label, mod in (('old', old), ('fixed', new)):
            got, rec = run(mod, tri, words, x, y); res[label] = rec
            worst[label] = max(worst[label], abs(got-exact)/span)
        same += res['old'] == res['fixed']; n += 1
    print(name, n, 'triangles; max |error|/max|attr|:', {l: float(v) for l, v in worst.items()}, 'identical', same)
for vs in ((0., .25, 1.), (0., .5, .5), (0., 0., 0.)):
    tri = ((160, 160), (1600, 320), (320, 1760)); w = [fp32.bits(v) for v in vs]
    print(vs, 'old %.9g' % float(run(old, tri, w, 40, 40)[0]), 'fixed %.9g' % float(run(new, tri, w, 40, 40)[0]))
