"""selftest_geometry.py — GPU v2 §§2.4–2.7 numerical acceptance.
Independent Fraction scalar oracle and preserved M5/M6/M8 fixtures.
Run on sim-vm: python3 -B -m tools.gpu.model.v2.selftest_geometry.
"""
from collections import Counter
from fractions import Fraction as Q
import math
from pathlib import Path
import random
import sys

from . import fp32 as f, raster, setup, sfu, vertex

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT / 'tools/gpu/study'))


def rational(word):
    sign = -1 if word >> 31 else 1
    exp = (word >> 23) & 255
    frac = word & 0x7fffff
    return sign * Q(frac + (0x800000 if exp else 0)) * Q(2) ** ((exp or 1) - 150)


def rounded(value):
    """Fraction -> IEEE RNE via exact rational quantization, no DUT helpers."""
    if not value:
        return 0
    sign = 0x80000000 if value < 0 else 0
    x = abs(value)
    exponent = x.numerator.bit_length() - x.denominator.bit_length()
    if x < Q(2) ** exponent:
        exponent -= 1
    unit = Q(2) ** max(exponent - 23, -149)
    quotient, remainder = divmod(x, unit)
    quotient = int(quotient)
    quotient += remainder * 2 > unit or (remainder * 2 == unit and quotient % 2)
    if quotient == 1 << 24:
        quotient >>= 1
        exponent += 1
    if exponent > 127:
        return sign | 0x7f800000
    if exponent < -126:
        return sign | quotient
    return sign | ((exponent + 127) << 23) | (quotient & 0x7fffff)


def finite_random(rng):
    word = rng.getrandbits(32)
    return word if word & 0x7f800000 != 0x7f800000 else word ^ 0x00800000


def fp32_tests():
    rng = random.Random(20261127)
    directed = [0, 1, 2, 3, 0x7fffff, 0x800000, 0x800001, 0x3effffff,
                0x3f000000, 0x3f000001, 0x3f7fffff, 0x3f800000, 0x3f800001,
                0x7f7fffff, 0x00800001]
    def check(a, b, c):
        qa, qb, qc = map(rational, (a, b, c))
        for op, expected in ((f.add, qa + qb), (f.mul, qa * qb)):
            actual = op(a, b)
            target = rounded(expected)
            # Exact zero signs checked separately against IEEE directed literals.
            assert actual & 0x7fffffff == target & 0x7fffffff if not expected else (
                actual == target), (op.__name__, hex(a), hex(b), hex(actual), hex(target))
        target = rounded(qa * qb + qc)
        actual = f.fma(a, b, c)
        assert (actual & 0x7fffffff == 0 if not qa * qb + qc else actual == target), (
            'fma', hex(a), hex(b), hex(c), hex(actual), hex(target))
    for a in directed:
        for b in directed:
            for c in (a ^ 0x80000000, b, 1):
                check(a, b, c)
                check(a ^ 0x80000000, b, c)
    for _ in range(200000):
        check(*(finite_random(rng) for _ in range(3)))
    # Independent Fraction staged tree; reject overflowing products here by using
    # bounded exponents, while scalar overflow is exercised across all exponents.
    for n in (3, 4):
        for _ in range(10000):
            a, b = [[(rng.getrandbits(32) & 0x807fffff) | (rng.randrange(50, 180) << 23)
                     for _ in range(4)] for _ in range(2)]
            p = [rounded(rational(a[i]) * rational(b[i])) if i < n else 0
                 for i in range(4)]
            sums = [rounded(rational(p[i]) + rational(p[i + 1])) for i in (0, 2)]
            expected = rounded(sum(map(rational, sums)))
            assert f.dot(a, b, n) == expected, (n, a, b)
    for op, args, target in (
        (f.add, (0x80000000, 0x80000000), 0x80000000),
        (f.add, (0x80000000, 0), 0),
        (f.mul, (0x80000000, 0x3f800000), 0x80000000),
        (f.mul, (1, 0x3f000000), 0), (f.mul, (3, 0x3f000000), 2),
        (f.mul, (0x7f7fffff, 0x40000000), 0x7f800000),
        (f.add, (0x7f800000, 0xff800000), 0x7fc00000),
        (f.mul, (0x7f800000, 0), 0x7fc00000),
        (f.fma, (0x3f800001, 0x3f7ffffe, 0xbf800000), 0xa8800000)):
        assert op(*args) == target, (op.__name__, args)
    assert f.dot([0x3f800001, 0x3f800000, 0, 0],
                 [0x3f7ffffe, 0xbf800000, 0, 0], 3) == 0
    print('FP32 PASS random_scalar=200000 operations=600000 DP=20000 directed=1350 '
          'Fraction mismatches=0; G2-07 IEEE initial specials only')


def sfu_tests():
    from tools.gpu2.corpus import capture
    # capture itself checks the unit-test reference against original M6, including
    # replay of the underflows skipped by the historical summary.
    rows = capture(full=True)
    counts = Counter()
    for op, word, expected in rows:
        name = ('RCP', 'RSQ', 'LOG2', 'EXP2')[op]
        actual = sfu.sfu(name, word)
        assert actual == expected, (name, hex(word), hex(actual), hex(expected))
        category = 'subnormal_or_zero' if expected & 0x7f800000 == 0 else 'nonzero_exponent'
        counts[name, category] += 1
    print('SFU PASS M5/M6/unit corpus requests=', len(rows), dict(counts))


def vertex_tests():
    import m5_vertex as v
    import m6_sfu as small
    import m8_vertex as native
    original_builder, original_execute, original_sfu = v.Builder, v.execute, v.sfu
    counts, calls = Counter(), 0

    def compare(program, inputs):
        nonlocal calls
        v.execute = original_execute
        expected = native.execute(program, inputs, False)
        v.execute = compare
        # M5 CMP is a study pseudo-op, absent from the ISA. In these fixtures its
        # RHS is zero: lower to ADD(-a,+0), SELECT(-1,+1) to test a>0 exactly.
        code = []
        constant_sources = {}

        def source(s):
            return vertex.Source(constant_sources.get(s.reg, s.reg), s.swizzle,
                                 s.negate, s.absolute, s.reg in constant_sources)

        for ins in v.expanded(program):
            counts[ins.op] += 1
            if ins.op == 'LOAD_CONST':
                constant_sources[ins.dst] = ins.key
                continue
            args = tuple(source(s) for s in ins.args)
            constant_sources.pop(ins.dst, None)
            if ins.op == 'CMP':
                a, b = ins.args
                negative = vertex.Source(a.reg, a.swizzle, not a.negate, a.absolute)
                code.append(vertex.Instruction('ADD', '__condition',
                            (negative, vertex.Source('__zero', constant=True)), mask=ins.mask))
                code.append(vertex.Instruction('SELECT', ins.dst,
                            (vertex.Source('__condition'),
                             vertex.Source('__minus_one', constant=True),
                             vertex.Source('__one', constant=True)), mask=ins.mask))
            elif ins.op == 'MOV' and len(ins.args) == 2:
                # Study-only SSA MOV(old,new) lowers to two ordinary masked MOVs.
                code.append(vertex.Instruction('MOV', ins.dst, (args[0],)))
                code.append(vertex.Instruction('MOV', ins.dst, (args[1],), ins.mask))
            else:
                if ins.op == 'ADD' and args[0].constant:
                    args = args[::-1]
                code.append(vertex.Instruction(ins.op, ins.dst, args, ins.mask, ins.key))
        words = {k: list(map(f.bits, vals)) for k, vals in inputs.items()}
        constants = dict(words, __one=[0x3f800000] * 4,
                         __minus_one=[0xbf800000] * 4, __zero=[0] * 4)
        actual = vertex.execute(code, words, constants)
        target = {k: list(map(f.bits, vals)) for k, vals in expected.items()}
        assert actual == target, (calls, actual, target)
        calls += 1
        return expected

    v.Builder, v.execute, v.sfu = native.NativeBuilder, compare, small.sfu
    result = v.study()
    v.Builder, v.execute, v.sfu = original_builder, original_execute, original_sfu
    assert len(result['variants']) == 14
    print('VERTEX PASS variants=14 samples_each=128 seed=20261127 comparisons=', calls,
          'actual_fixture_opcodes=', sorted(counts), 'CMP lowered to ADD/SELECT')
    # Instructions absent from the fixture (loops and relative constants), plus
    # directed dots, modifiers and retained masks; hand integer results.
    I, S = vertex.Instruction, vertex.Source
    code = [I('LOAD_ATTR', 'a', key='a'), I('LOAD_ATTR', 'b', key='b'),
            I('DP4', 'd', (S('a'), S('b')), mask='x'),
            I('STORE_VERTEX', args=(S('d'),), key='dot', mask='x'),
            I('LOOP', count=3), I('LOAD_CONST_REL', 'c', base=11, stride=2),
            I('ADD', 'a', (S('a'), S('c')), mask='xy'), I('ENDLOOP'),
            I('MOV', 'a', (S('a', 'wzyx', True, True),), mask='zw'),
            I('STORE_VERTEX', args=(S('a'),), key='a'), I('END')]
    attrs = {'a': list(map(f.bits, (1, 2, 3, 4))), 'b': [f.bits(2)] * 4}
    constants = {11 + i * 2: [f.bits(i + 1)] * 4 for i in range(3)}
    got = vertex.execute(code, attrs, constants)
    assert got == {'dot': list(map(f.bits, (20, 0, 0, 0))),
                   'a': list(map(f.bits, (7, 8, -8, -7)))}
    # MIN/MAX/SELECT finite ordinary values: exact hand results.
    for a, b in ((-3, 2), (5, -7), (2, 3)):
        assert f.minimum(f.bits(a), f.bits(b)) == f.bits(min(a, b))
        assert f.maximum(f.bits(a), f.bits(b)) == f.bits(max(a, b))
        assert f.select(f.bits(a), f.bits(b), f.bits(9)) == f.bits(b if a > 0 else 9)
    print('VERTEX directed PASS LOOP/ENDLOOP/LOAD_CONST_REL/DP4/masks/modifiers/MIN/MAX/SELECT')


def setup_tests():
    import m5_setup as old
    import m6_setup as shared
    original = old.inverse_area
    old.inverse_area = shared.shared_inverse
    probes, identities, fields_checked = 0, 0, 0
    for name, vertices in old.corpus():
        anchor = setup.anchor(vertices)
        # Reproduce the exact M5/M6 boundary/helper corpus and both denominators.
        raw = []
        for i, p in enumerate(vertices):
            q = round(2**30 / (1, 1.25, 2)[i])
            u, v = ((512, 1024), (61440, 256), (256, 57344))[i]
            raw.append([*p, (1000, 64000, 24000)[i], q, u*q, v*q,
                        *[c*65536 for c in ((20, 80, 160), (220, 20, 80),
                                           (80, 240, 20))[i]]])
        points = [(p[0]//16, p[1]//16) for p in vertices]
        points.append((sum(p[0] for p in vertices)//48, sum(p[1] for p in vertices)//48))
        minx, maxx = min(p[0] for p in vertices)//16, max(p[0] for p in vertices)//16
        miny, maxy = min(p[1] for p in vertices)//16, max(p[1] for p in vertices)//16
        for y in range(miny, maxy+1, max(1, (maxy-miny)//8)):
            for x in range(minx, maxx+1, max(1, (maxx-minx)//8)):
                if all(old.edge(vertices[j], vertices[(j+1)%3], 16*x+8, 16*y+8) >= 0
                       for j in range(3)):
                    points.append((x, y))
        for bx in range((minx//64+1)*64, maxx+1, 64):
            for by in range(miny//64*64, maxy+1, 64):
                points.extend((bx+dx, by+dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1))
        points = list(dict.fromkeys(points))
        for texture in range(2):
            current = [v[:] for v in raw]
            for i, v in enumerate(current):
                v[3] *= (1, 2, 4)[i] if texture else 1
                if texture:
                    v[4], v[5] = v[5], -v[4]
            channels = [[v[k] for v in current] for k in range(2, 9)]
            channels.append([a*65536 for a in (32, 200, 128)])
            records = []
            for ch in channels:
                record = setup.source48(vertices, [setup.BF(v) for v in ch])
                assert all(-(1 << 47) <= v < 1 << 47 for v in record[:3]), record
                assert -(1 << 9) <= record[3] < 1 << 9, record
                expected, e = old.coefficients(vertices, ch, anchor, 48)
                assert record == (*expected, e), (name, ch, record, expected, e)
                reverse = (vertices[0], vertices[2], vertices[1])
                rev_values = [setup.BF(ch[i]) for i in (0, 2, 1)]
                assert setup.source48(reverse, rev_values) == (*expected, e)
                records.append(record)
                fields_checked += 1
            for x, y in points:
                probes += 1
                tile = (x//64*64, y//64*64)
                for ch, record in zip(channels, records):
                    relocated = setup.relocate(record, anchor, tile)
                    assert -(1 << 59) <= relocated[0] < 1 << 59, relocated
                    old_fields, old_e = shared.source_record(vertices, ch, tile)
                    assert relocated == (*old_fields, old_e)
                    direct = setup.evaluate(record, anchor, x, y)
                    local = setup.evaluate(relocated, tile, x, y)
                    assert direct == local
                    assert -(1 << 59) <= direct.m < 1 << 59
                    # Incremental row/lane evaluation must retain every integer bit.
                    right = setup.evaluate(relocated, tile, x+1, y)
                    down = setup.evaluate(relocated, tile, x, y+1)
                    assert right.m == direct.m + record[1]
                    assert down.m == direct.m + record[2]
        for values in ([1000, 64000, 24000], [2**30, 2**29, 2**28]):
            record = setup.source48(vertices, [setup.BF(v) for v in values])
            assert all(-(1 << 47) <= v < 1 << 47 for v in record[:3]), record
            assert -(1 << 9) <= record[3] < 1 << 9, record
            for offset in (64, 128, 192, 256, 512):
                x, y = anchor[0]+offset, anchor[1]
                a = setup.relocate(record, anchor, (x-64, y))
                b = setup.relocate(record, anchor, (x, y))
                c = setup.relocate(record, anchor, (x, y+64))
                assert all(-(1 << 59) <= r[0] < 1 << 59 for r in (a, b, c))
                assert a[1:] == b[1:] == c[1:]
                assert a[0] + 64*a[1] == b[0]
                assert b[0] + 64*b[2] == c[0]
                identities += 2
    old.inverse_area = original
    assert probes == 7918 and identities == 780
    # N48 ties/carry, FP input conversion and output saturation: Fraction oracle.
    for m in (0, 1, -1, 2**48-1, -(2**48-1), 2**100+2**52, -2**100-2**52):
        result = setup.normal(m)
        assert abs(Q(result.m)*Q(2)**result.e-m) <= Q(2)**(result.e-1)
        assert abs(result.m) < 1 << 47
    for word in (1, 0x800001, 0x3f800001, 0xbf800001):
        value = setup.from_fp32(word)
        assert Q(value.m)*Q(2)**value.e == rational(word)
    for bits in (8, 16, 24):
        for val in (Q(-1), Q(0), Q(1, 2), Q(1), Q(2), Q(1, 1 << 30)):
            bf = setup.BF(val.numerator, -(val.denominator.bit_length()-1))
            scaled = val*((1 << bits)-1)
            expected = min((1 << bits)-1, max(0, (scaled+Q(1, 2)).__floor__()))
            assert setup.quantize(bf, bits) == expected
    print('SETUP PASS triangles=39 denominators=2 probes=', probes,
          'integer_identities=', identities, 'source_records=', fields_checked,
          'source48/relocation/increments/output_quantization mismatches=0')


def exact_plane(vertices, values, x, y):
    """Original attributes and Q4 barycentrics; no setup arithmetic or coefficients."""
    def determinant(a, b, c):
        return ((b[0]-a[0])*(c[1]-a[1]) - (b[1]-a[1])*(c[0]-a[0]))
    a, b, c = vertices
    p = (16*x+8, 16*y+8)
    weights = [Q(determinant(u, v, p), determinant(a, b, c))
               for u, v in ((b, c), (c, a), (a, b))]
    return sum(v*w for v, w in zip(values, weights)), min(weights) >= 0


def plane_error_bound(vertices, maximum, x, y):
    """A priori absolute bound; derivation and reciprocal bound in geometry report."""
    a, b, c = vertices
    dx1, dy1 = b[0]-a[0], b[1]-a[1]
    dx2, dy2 = c[0]-a[0], c[1]-a[1]
    area = abs(dx1*dy2-dx2*dy1)
    lx, ly = [Q(16*(abs(p)+abs(q)), area)
              for p, q in ((dy1, dy2), (dx1, dx2))]
    ax, ay = (min(p[k] for p in vertices)//1024*64 for k in (0, 1))
    hx, hy = abs(Q(16*ax+8-a[0], 16)), abs(Q(16*ay+8-a[1], 16))
    px, py = abs(x-ax), abs(y-ay)
    u, rho = Q(1, 1 << 46), Q(1, 1 << 27)
    ex, ey = [maximum*l*(4*rho+16*u) for l in (lx, ly)]
    gx, gy = 2*maximum*lx+ex, 2*maximum*ly+ey
    scale = maximum+hx*gx+hy*gy
    start = maximum*u+hx*ex+hy*ey+16*u*scale
    packing = u*max(scale+start, gx, gy)
    return start+px*ex+py*ey+(1+px+py)*packing


def setup_precision_tests(samples=3000):
    rng = random.Random(20261129)
    failures = []

    def check(tri, words, point, constant=False):
        values = list(map(rational, words))
        maximum = max(map(abs, values))
        record = setup.source48(tri, [setup.from_fp32(w) for w in words])
        assert all(-(1 << 47) <= v < 1 << 47 for v in record[:3]), record
        assert -(1 << 9) <= record[3] < 1 << 9, record
        origin = setup.anchor(tri)
        errors, bounds = {}, {}
        for index, (x, y) in enumerate((point, (point[0]+64, point[1]))):
            tile = (x//64*64, y//64*64)
            local = setup.relocate(record, origin, tile) if index else record
            assert -(1 << 59) <= local[0] < 1 << 59, local
            result = setup.evaluate(local, tile if index else origin, x, y)
            assert -(1 << 59) <= result.m < 1 << 59, result
            actual = Q(result.m)*Q(2)**result.e
            exact, inside = exact_plane(tri, values, x, y)
            error = abs(actual-exact)
            bound = plane_error_bound(tri, maximum, x, y) if maximum else Q(0)
            category = 'inside' if inside else 'outside'
            errors[category] = max(errors.get(category, 0), error/maximum if maximum else error)
            bounds[category] = max(bounds.get(category, 0), bound/maximum if maximum else bound)
            if error > bound or (constant and (actual != exact or record[1:3] != (0, 0))):
                failures.append((tri, words, (x, y), actual, exact, error, bound))
        if not maximum and record != (0, 0, 0, 0):
            failures.append(('zero record', record))
        return errors, bounds

    tri = ((160, 160), (1600, 320), (320, 1760))
    directed = ((0, Q(1, 4), 1), (0, Q(1, 2), Q(1, 2)), (0, 0, 0),
                (Q(12345, 10000)*Q(2)**-32,)*3,
                (Q(12345, 10000)*Q(2)**-60,)*3)
    for values in directed:
        errors, bounds = check(tri, list(map(rounded, values)), (40, 40),
                               constant=len(set(values)) == 1)
        print('SETUP Fraction directed', tuple(map(str, values)),
              'max_error=', {k: float(v) for k, v in errors.items()})
    for kind in ('no_zero', 'one_zero', 'two_zeros', 'constant'):
        maxima, limits, counts, zeros = Counter(), Counter(), Counter(), Counter()
        n = 0
        while n < samples:
            tri = tuple((rng.randrange(1280*16), rng.randrange(720*16)) for _ in range(3))
            a, b, c = tri
            area = (b[0]-a[0])*(c[1]-a[1])-(b[1]-a[1])*(c[0]-a[0])
            if abs(area) < 4096:
                continue
            # Match the original study's distribution; explicitly quantize to FP32.
            words = [f.bits(rng.choice((1, -1))*rng.uniform(.5, 1)*2.0**rng.randrange(-20, 8))
                     for _ in range(3)]
            if kind == 'one_zero':
                words[rng.randrange(3)] = 0
            elif kind == 'two_zeros':
                keep = rng.randrange(3)
                words = [w if i == keep else 0 for i, w in enumerate(words)]
            elif kind == 'constant':
                words = [words[0]]*3
            zeros.update(i for i, word in enumerate(words) if word == 0)
            point = tuple(sum(p[k] for p in tri)//48 for k in (0, 1))
            errors, bounds = check(tri, words, point, constant=kind == 'constant')
            for key in errors:
                maxima[key] = max(maxima[key], errors[key])
                limits[key] = max(limits[key], bounds[key])
                counts[key] += 1
            n += 1
        if kind in ('one_zero', 'two_zeros'):
            assert all(zeros[i] for i in range(3)), (kind, zeros)
        print('SETUP Fraction', kind, 'triangles=', n, 'max_error=',
              {k: float(v) for k, v in maxima.items()}, 'max_bound=',
              {k: float(v) for k, v in limits.items()}, 'counts=', dict(counts),
              'zero_vertices=', dict(zeros))
    assert not failures, (len(failures), failures[:3])
    print('SETUP Fraction PASS independent FP32 barycentrics/constant/zero/widths/relocation')


def raster_tests():
    rng = random.Random(20261127)
    def reference(vertices, x, y):
        # Independent expanded line coefficients, rather than translated edges.
        a, b, c = vertices
        signed = sum(vertices[i][0]*vertices[(i+1)%3][1]
                     - vertices[i][1]*vertices[(i+1)%3][0] for i in range(3))
        if not signed:
            return False
        vv = (a, c, b) if signed < 0 else (a, b, c)
        for i, (ax, ay) in enumerate(vv):
            bx, by = vv[(i+1)%3]
            value = (ay-by)*(16*x+8)+(bx-ax)*(16*y+8)+ax*by-bx*ay
            if value < (0 if (by < ay or (by == ay and bx > ax)) else 1):
                return False
        return True
    samples, shared = 0, 0
    cases = [[(8, 8), (8, 8), (24, 24)], [(8, 8), (16008, 9), (16008, 10)],
             [(8, 8), (24, 24), (40, 40)]]
    cases += [[(rng.randrange(-160, 161), rng.randrange(-160, 161)) for _ in range(3)]
              for _ in range(300)]
    for tri in cases:
        for y in range(-12, 13):
            for x in range(-12, 13):
                assert raster.covered(tri, x, y) == reference(tri, x, y), (tri, x, y)
                samples += 1
    for _ in range(150):
        x0, y0 = rng.randrange(-10, 0), rng.randrange(-10, 0)
        x1, y1 = rng.randrange(1, 12), rng.randrange(1, 12)
        # Shift half a pixel to put many centers exactly on shared diagonals.
        a, b, c, d = [(16*x+8, 16*y+8) for x, y in
                      ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
        for tris in (((a, b, c), (a, c, d)), ((a, b, d), (b, c, d))):
            for y in range(y0, y1):
                for x in range(x0, x1):
                    assert sum(raster.covered(t, x, y) for t in tris) == 1
                    shared += 1
    print('RASTER PASS edge_reference_pixels=', samples, 'shared_rectangle_pixels=', shared)


def main():
    fp32_tests()
    sfu_tests()
    vertex_tests()
    setup_tests()
    setup_precision_tests()
    raster_tests()
    print('PASS GPU v2 geometry; unresolved special rules/clip/projection are study-only')


if __name__ == '__main__':
    main()
