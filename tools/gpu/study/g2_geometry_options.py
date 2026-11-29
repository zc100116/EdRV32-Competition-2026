"""g2_geometry_options.py — GPU v2 §§2.4–2.5 unresolved rounding candidates.
Fraction references; clipping edge reversal and viewport Q4 boundary probes.
No formal model policy selection or §2.6.9 UV arithmetic; no clock domain.
"""
from fractions import Fraction as Q
import json
import random
from tools.gpu.model.v2 import fp32 as f
from tools.gpu.model.v2.sfu import sfu
from tools.gpu.model.v2.selftest_geometry import rational, rounded


def divide_word(numerator, denominator):
    return rounded(rational(numerator) / rational(denominator))


def clip_wide(a, b, da, db):
    return rounded((rational(a)*rational(db) - rational(b)*rational(da))
                   / (rational(db)-rational(da)))


def clip_staged(a, b, da, db):
    numerator = f.add(f.mul(a, db), f.mul(b, da) ^ 0x80000000)
    denominator = f.add(db, da ^ 0x80000000)
    return divide_word(numerator, denominator)


def clip_fma(a, b, da, db):
    numerator = f.fma(a, db, f.mul(b, da) ^ 0x80000000)
    denominator = f.add(db, da ^ 0x80000000)
    return divide_word(numerator, denominator)


def nearest(x, even=False):
    sign = -1 if x < 0 else 1
    q, r = divmod(abs(x).numerator, abs(x).denominator)
    d = abs(x).denominator
    q += 2*r > d or (2*r == d and (q % 2 if even else True))
    return sign*q


def measure_clip(rng):
    functions = (clip_wide, clip_staged, clip_fma)
    rows = {fn.__name__: dict(n=0, reversal_mismatch=0, rounded_mismatch=0,
                              max_abs=Q(0), max_nonzero_rel=Q(0), worst=None)
            for fn in functions}
    for sample in range(12000):
        # Opposite signs are the actual clipping crossing domain. Equal scalar
        # attributes and nearly cancelling weighted sums are retained.
        a, b = [f.pack(rng.randrange(-2**23, 2**23), rng.randrange(-26, 8))
                for _ in range(2)]
        if sample % 4 == 0:
            b = a
        da = f.pack(-rng.randrange(1, 2**24), rng.randrange(-30, 5))
        db = f.pack(rng.randrange(1, 2**24), rng.randrange(-30, 5))
        exact = (rational(a)*rational(db)-rational(b)*rational(da)) / (
            rational(db)-rational(da))
        target = rounded(exact)
        for fn in functions:
            word = fn(a, b, da, db)
            reverse = fn(b, a, db, da)
            row = rows[fn.__name__]
            row['n'] += 1
            row['reversal_mismatch'] += word != reverse
            row['rounded_mismatch'] += word != target
            error = abs(rational(word)-exact)
            if error > row['max_abs']:
                row['max_abs'] = error
                row['worst'] = [hex(v) for v in (a, b, da, db)]
            if exact:
                row['max_nonzero_rel'] = max(row['max_nonzero_rel'], error/abs(exact))
    for name, row in rows.items():
        for k in ('max_abs', 'max_nonzero_rel'):
            row[k] = float(row[k])
    rows['costs'] = {
        'clip_wide': '2 full products + 2 full differences + 1 correctly rounded divider',
        'clip_staged': '2 FP MUL + 2 FP ADD + 1 correctly rounded divider',
        'clip_fma': '1 FP MUL + 1 FP FMA + 1 FP ADD + 1 correctly rounded divider'}
    rows['recommendation'] = ('Wide symmetric numerator and denominator with one quotient '
                              'RNE preserves direction; specify internal widths and divider. '
                              'Staged is cheaper but less accurate; asymmetric FMA fails reversal.')
    return rows


def viewport(x, w, origin, extent, path):
    ndc = f.mul(x, sfu('RCP', w))
    if path == 'mul_add':
        return f.add(f.mul(f.add(ndc, 0x3f800000), f.pack(8*extent, 0)),
                     f.pack(16*origin, 0))
    if path == 'fma_after_add':
        return f.fma(f.add(ndc, 0x3f800000), f.pack(8*extent, 0), f.pack(16*origin, 0))
    if path == 'folded_fma':
        return f.fma(ndc, f.pack(8*extent, 0), f.pack(16*origin+8*extent, 0))
    raise ValueError(path)


def measure_viewport(rng):
    names = ('mul_add', 'fma_after_add', 'folded_fma')
    rows = {name: dict(n=0, q4_diff=0, q4_max=0, midpoint_diff=0,
                       max_abs=Q(0), worst=None) for name in names}
    cases = []
    for _ in range(12000):
        w = f.pack(rng.randrange(2**23, 2**24), rng.randrange(-45, 2))
        x = rounded(rational(w)*Q(rng.randrange(-65536, 65537), 65536))
        cases.append((x, w, rng.randrange(-1024, 1025), rng.randrange(1, 2049), False))
    # Exact Q4 half-integers: sx = 8*extent*(X+1), W=1. Perturb each side by
    # one FP32 ulp to exercise both near-midpoint boundaries as well.
    for extent in (1, 16, 64, 1024):
        for n in range(-64, 65):
            x = rounded(Q(2*n+1, 16*extent)-1)
            for d in (-1, 0, 1):
                cases.append((x+d, 0x3f800000, 0, extent, d == 0))
    even_vs_away = 0
    for x, w, origin, extent, midpoint in cases:
        exact = 16*origin+8*extent*(rational(x)/rational(w)+1)
        target = nearest(exact)
        even_vs_away += nearest(exact, True) != target
        for name in names:
            result = rational(viewport(x, w, origin, extent, name))
            q = nearest(result)
            row = rows[name]
            row['n'] += 1
            row['q4_diff'] += q != target
            row['q4_max'] = max(row['q4_max'], abs(q-target))
            row['midpoint_diff'] += midpoint and q != target
            error = abs(result-exact)
            if error > row['max_abs']:
                row['max_abs'] = error
                row['worst'] = [hex(x), hex(w), origin, extent]
    for row in rows.values():
        row['max_abs'] = float(row['max_abs'])
    rows['exact_midpoint_RNE_vs_away_count'] = even_vs_away
    rows['costs_excluding_shared_rcp'] = {
        'mul_add': '2 MUL + 2 ADD', 'fma_after_add': '1 MUL + 1 ADD + 1 FMA',
        'folded_fma': '1 MUL + 1 FMA; viewport scale/bias prepared once'}
    rows['recommendation'] = ('Folded FMA reduces operations and measured error; Q4 midpoint '
                              'tie rule and exact SFU/MUL/FMA ordering require specification. '
                              'Y uses negated Y with the identical positive-extent expression.')
    return rows


def specials():
    words = (0x7fc12345, 0x7fa12345, 0x80000000, 0, 0xbf800000, 0x3f800000)
    def compare(a, b, maximum):
        if (a | b) & 0x7fffffff == 0:
            return (a & b) if maximum else (a | b)
        return (a if rational(a) > rational(b) else b) if maximum else (
            a if rational(a) < rational(b) else b)
    result = {}
    for policy in ('propagate_nan', 'number_preferred', 'ordered_second'):
        rows = []
        for a in words:
            for b in words:
                pair = []
                for maximum in (False, True):
                    an, bn = f.nan(a), f.nan(b)
                    if policy == 'ordered_second' and (an or bn):
                        out = b
                    elif policy == 'ordered_second' and (a | b) & 0x7fffffff == 0:
                        out = b
                    elif an or bn:
                        out = (0x7fc00000 if policy == 'propagate_nan' or an and bn
                               else b if an else a)
                    else:
                        out = compare(a, b, maximum)
                    pair.append(hex(out))
                rows.append([hex(a), hex(b), *pair])
        result[policy] = rows
    result['SELECT_candidates'] = {
        'ordered_ge_zero': {'qNaN': 'false', 'sNaN': 'false', '+0': 'true', '-0': 'true'},
        'sign_bit': {'qNaN_positive': 'true', 'sNaN_positive': 'true',
                     '+0': 'true', '-0': 'false'},
        'nan_propagate': {'qNaN': 'canonical qNaN', 'sNaN': 'canonical qNaN',
                          '+0': 'true', '-0': 'true'}}
    result['recommendation'] = ('Number-preferred MIN/MAX with min(-0,+0)=-0 and '
                                'max(-0,+0)=+0; SELECT ordered >=0. Specify qNaN payload, '
                                'sNaN quieting and signed-zero ties explicitly; not frozen.')
    result['cost'] = 'MIN/MAX: 1 comparator + NaN/zero classification + mux; SELECT: test + mux'
    return result


def main():
    rng = random.Random(20261129)
    print(json.dumps(dict(seed=20261129, clipping=measure_clip(rng),
                          viewport=measure_viewport(rng), specials=specials()), indent=2))


if __name__ == '__main__':
    main()
