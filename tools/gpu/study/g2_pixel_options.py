"""g2_pixel_options.py — gpu-v2-spec G2-10/G2-11 numeric candidates, not a model.
Host-only standard-library study; no clock domain. JSON lines go to stdout.

Reference: exact fractions.Fraction ES formulas, then half-away output rounding.
Extra ES 1.1.12 clauses: §3.7.12 texture env/operand/scale, §3.8 fog,
§3.9 coverage, §3.5.2 polygon offset, §4.1.7/Table4.1 legal
BlendFunc factors (nine source, eight destination), §2.12.8 color conversion.
https://registry.khronos.org/OpenGL/specs/es/1.1/es_full_spec_1.1.pdf
These clauses supply expressions, not a mandated implementation rounding rule.

Candidate widths/rounding (U unsigned, S signed; all sums full precision):
  final: U8 operands; products U16, two-product sum U17; ADD U9,
    ADD_SIGNED S11 half-unit numerator; SUBTRACT S9. DOT3 centered operands
    S9, products S17, sum S19. Scale1/2/4 adds 0/1/2 bits BEFORE one R;
    clamp only the final U8 result. Exact /255 uses a constant divider.
  staged: each U16 product R(/255) -> U8, sum U9; ADD_SIGNED R of S11/2;
    DOT3 each S17 product R(/255) -> S9 then S11 sum. R before scale,
    then clamp U8. No saturation between the two products of an interpolation.
  early8: final-precision sum R -> clamp U8, THEN scale -> clamp U8.
    This third env candidate isolates scale/early-clamp placement.
  fog: U8 colors, U8/Q8/Q12/Q16 factor. Qn is U(n+1), endpoints exact;
    quantize input R(f*2^n), products U(n+9), sum U(n+10), R(/2^n).
    UNORM8 factor uses R(f*255); products U16/sum U17; final vs staged.
  BlendFunc: U8 factors (SATURATE RGB=min(Sa,255-Da), alpha=255);
    two U16 products; final R(U17 sum/255) vs staged R each product then
    U9 add; clamp U8 only after sum. Counts are 2 multiplies + 1 add/channel;
    SATURATE adds a subtract and min, no extra multiplier.
  output: exact blend-like U17 numerator /255 kept until target conversion
    vs R->U8 then R to U5/U6 vs R->U8 then bit truncate to U5/U6.
    Target products are U22/U23/U25 for U5/U6/U8. RGBA8 also compares floor.
  coverage: U8 alpha * U8 coverage U16, R(/255) vs floor(/255).
  offset: Z Q16 depth-LSB U40, Q16 slope/factor/units S20; slope*factor S38,
    units*r S43 (D24). fused sum S64 R to depth integer then clamp;
    staged R Z and each contribution before sum; binary-r uses r=2^-depth_bits
    instead of the initial r=1/(2^depth_bits-1), S88 sum then fused R/clamp.
Core add counts exclude divider/round increment networks; round_sites records
their count where relevant. Blend costs bound the generic two-product datapath.
Each record includes error histogram against rounded ideal, max rational error
in target LSB, first worst input and estimated arithmetic counts. No selection
here changes the formal v2 model; recommendations remain pending user freeze.
"""
from collections import Counter
from fractions import Fraction as F
from itertools import product
import json
import random


SEED = 20261129
SAMPLES = 200000
EDGES = (0, 1, 127, 128, 254, 255)


def rdiv(n, d):
    return (-1 if n < 0 else 1) * ((abs(n) * 2 + d) // (2 * d))


def rounded(x):
    return rdiv(x.numerator, x.denominator)


def clamp(x, top=255):
    return min(top, max(0, x))


def samples(dimensions, edges=EDGES):
    yield from product(edges, repeat=dimensions)
    rng = random.Random(SEED + dimensions)
    for _ in range(SAMPLES):
        yield tuple(rng.randrange(256) for _ in range(dimensions))


def inputs(dimensions):
    return product(range(256), repeat=dimensions) if dimensions <= 2 else samples(dimensions)


def measure(name, stimulus, reference, candidates, cost):
    histograms = [Counter() for _ in candidates]
    maxima = [F(-1) for _ in candidates]
    worst = [None for _ in candidates]
    count = 0
    for values in stimulus:
        ideal = reference(values)
        target = rounded(ideal)
        # Numerator-domain comparison avoids Fraction construction per candidate.
        n, d = ideal.numerator, ideal.denominator
        for index, (_, candidate) in enumerate(candidates):
            actual = candidate(values)
            histograms[index][actual - target] += 1
            error_n = abs(actual * d - n)
            if error_n * maxima[index].denominator > maxima[index].numerator * d:
                maxima[index] = F(error_n, d)
                worst[index] = (values, str(ideal), actual)
        count += 1
    print(json.dumps({'name': name, 'n': count, 'cost': cost, 'candidates': [
        {'name': candidate[0], 'max_lsb': str(maxima[i]), 'delta_hist': dict(histograms[i]),
         'worst': worst[i]} for i, candidate in enumerate(candidates)]}), flush=True)


def numerator(op, values):
    a, b = values[:2]
    if op == 'REPLACE':
        return a * 255, 255
    if op == 'MODULATE':
        return a * b, 255
    if op == 'ADD':
        return a + b, 1
    if op == 'ADD_SIGNED':
        return 2 * (a + b) - 255, 2
    if op == 'SUBTRACT':
        return a - b, 1
    if op == 'INTERPOLATE':
        c = values[2]
        return a * c + b * (255 - c), 255
    if op in ('DOT3_RGB', 'DOT3_RGBA'):
        return sum((2 * x - 255) * (2 * y - 255)
                   for x, y in zip(values[:3], values[3:])), 255
    raise KeyError(op)


def staged(op, values):
    if op == 'INTERPOLATE':
        a, b, c = values
        return rdiv(a * c, 255) + rdiv(b * (255 - c), 255)
    if op in ('DOT3_RGB', 'DOT3_RGBA'):
        return sum(rdiv((2 * a - 255) * (2 * b - 255), 255)
                   for a, b in zip(values[:3], values[3:]))
    return rdiv(*numerator(op, values))


def env_reference(op, values, scale):
    a, b = (F(v, 255) for v in values[:2])
    if op == 'REPLACE':
        result = a
    elif op == 'MODULATE':
        result = a * b
    elif op == 'ADD':
        result = a + b
    elif op == 'ADD_SIGNED':
        result = a + b - F(1, 2)
    elif op == 'SUBTRACT':
        result = a - b
    elif op == 'INTERPOLATE':
        c = F(values[2], 255)
        result = a * c + b * (1 - c)
    else:
        result = 4 * sum((F(x, 255) - F(1, 2)) * (F(y, 255) - F(1, 2))
                         for x, y in zip(values[:3], values[3:]))
    return clamp(result * scale * 255)


def env_cases():
    for op in ('REPLACE', 'MODULATE', 'ADD', 'ADD_SIGNED', 'INTERPOLATE', 'SUBTRACT',
               'DOT3_RGB', 'DOT3_RGBA'):
        dim = 6 if op.startswith('DOT3') else 3 if op == 'INTERPOLATE' else 2
        for scale in (1, 2, 4):
            def reference(v):
                return env_reference(op, v, scale)

            def final(v):
                n, d = numerator(op, v)
                return clamp(rdiv(n * scale, d))

            candidates = [('final', final),
                          ('staged', lambda v: clamp(staged(op, v) * scale)),
                          ('early8', lambda v: clamp(clamp(rdiv(*numerator(op, v))) * scale))]
            mul = 3 if op.startswith('DOT3') else 2 if op == 'INTERPOLATE' else int(
                op == 'MODULATE')
            adds = {'REPLACE': 0, 'MODULATE': 0, 'ADD': 1, 'ADD_SIGNED': 2,
                    'INTERPOLATE': 2, 'SUBTRACT': 1, 'DOT3_RGB': 8, 'DOT3_RGBA': 8}[op]
            measure('env/' + op + '/scale' + str(scale), inputs(dim), reference, candidates,
                    {'mul': mul, 'add': adds, 'round_sites': [1, mul or 1, 1]})
    # Traditional BLEND and RGBA DECAL share C*(1-t)+K*t; RGB DECAL is exact copy.
    for name in ('BLEND', 'DECAL_RGBA'):
        measure('env/' + name, inputs(3),
                lambda v: F(v[0] * (255 - v[2]) + v[1] * v[2], 255),
                [('final', lambda v: rdiv(v[0] * (255 - v[2]) + v[1] * v[2], 255)),
                 ('staged', lambda v: rdiv(v[0] * (255 - v[2]), 255) +
                  rdiv(v[1] * v[2], 255))], {'mul': 2, 'add': 2, 'round_sites': [1, 2]})
    measure('env/DECAL_RGB', inputs(2), lambda v: F(v[1]),
            [('copy', lambda v: v[1]), ('copy_wide', lambda v: rdiv(v[1] * 255, 255))],
            {'mul': 0, 'add': 0})
    # All legal RGB/alpha operand functions; selectors require no arithmetic.
    # Components and alpha have independent U8 domains. Inversion is exact 255-x.
    for operand in ('SRC_COLOR', 'ONE_MINUS_SRC_COLOR', 'SRC_ALPHA', 'ONE_MINUS_SRC_ALPHA'):
        index = 1 if 'ALPHA' in operand else 0
        invert = operand.startswith('ONE_MINUS')
        measure('operand/' + operand, inputs(2),
                lambda v: F(255 - v[index] if invert else v[index]),
                [('subtract', lambda v: 255 - v[index] if invert else v[index]),
                 ('xor', lambda v: v[index] ^ 255 if invert else v[index])],
                {'mul': 0, 'add': int(invert)})


def fog_cases():
    # Rational factor spans fine Q16, all boundaries plus random; alpha untouched.
    edges = (0, 1, 127, 128, 254, 255)
    def stimulus():
        for a, b, f in samples(3, edges):
            # Map the boundary 8-bit factor to a Q16 grid without host floats.
            yield (a, b, f * 257)

    def mix(v, denominator, split=False):
        a, b, f = v
        factor = rdiv(f * denominator, 65535)
        n0, n1 = a * factor, b * (denominator - factor)
        return rdiv(n0, denominator) + rdiv(n1, denominator) if split else rdiv(
            n0 + n1, denominator)

    # Include genuinely fine factors, not only factors representable in UNORM8.
    def fine_stimulus():
        factor_edges = (0, 1, 127, 128, 129, 255, 256, 257,
                        32767, 32768, 32769, 65534, 65535)
        yield from product(EDGES, EDGES, factor_edges)
        yield from stimulus()
        rng = random.Random(SEED)
        for _ in range(SAMPLES):
            yield (rng.randrange(256), rng.randrange(256), rng.randrange(65536))

    measure('fog/factor_precision', fine_stimulus(),
            lambda v: F(v[0] * v[2] + v[1] * (65535 - v[2]), 65535),
            [('UNORM8_final', lambda v: mix(v, 255)),
             ('UNORM8_staged', lambda v: mix(v, 255, True)),
             ('Q8_final', lambda v: mix(v, 256)),
             ('Q12_final', lambda v: mix(v, 4096)),
             ('Q16_final', lambda v: mix(v, 65536))],
            {'mul': 2, 'add': 2, 'round_sites': [2, 3, 2, 2, 2]})


SOURCE = ('ZERO', 'ONE', 'DST_COLOR', 'ONE_MINUS_DST_COLOR', 'SRC_ALPHA',
          'ONE_MINUS_SRC_ALPHA', 'DST_ALPHA', 'ONE_MINUS_DST_ALPHA', 'SRC_ALPHA_SATURATE')
DESTINATION = ('ZERO', 'ONE', 'SRC_COLOR', 'ONE_MINUS_SRC_COLOR', 'SRC_ALPHA',
               'ONE_MINUS_SRC_ALPHA', 'DST_ALPHA', 'ONE_MINUS_DST_ALPHA')


def factor(name, s, d, sa, da, alpha):
    return {'ZERO': 0, 'ONE': 255, 'SRC_COLOR': s, 'ONE_MINUS_SRC_COLOR': 255 - s,
            'DST_COLOR': d, 'ONE_MINUS_DST_COLOR': 255 - d, 'SRC_ALPHA': sa,
            'ONE_MINUS_SRC_ALPHA': 255 - sa, 'DST_ALPHA': da,
            'ONE_MINUS_DST_ALPHA': 255 - da,
            'SRC_ALPHA_SATURATE': 255 if alpha else min(sa, 255 - da)}[name]


def blend_cases():
    # All 72 legal combinations, RGB/RGBA alpha/RGB565 Da=1 independently.
    for sf, df, channel in product(SOURCE, DESTINATION, ('rgb', 'alpha', 'rgb565')):
        def products(v):
            s, d, sa, da = v
            if channel == 'rgb565':
                da = 255
            if channel == 'alpha':
                s, d = sa, da
            return (s * factor(sf, s, d, sa, da, channel == 'alpha'),
                    d * factor(df, s, d, sa, da, channel == 'alpha'))

        def reference(v):
            s, d, sa, da = v
            if channel == 'rgb565':
                da = 255
            if channel == 'alpha':
                s, d = sa, da
            # Independent ES expression with exact common denominator 255.
            # Only the final construction creates a Fraction, avoiding millions
            # of intermediate Fraction allocations without rounding any term.
            components = {'COLOR_s': s, 'COLOR_d': d, 'ALPHA_s': sa, 'ALPHA_d': da}

            def es_factor(name):
                if name == 'ZERO':
                    return 0
                if name == 'ONE':
                    return 255
                if name == 'SRC_ALPHA_SATURATE':
                    return 255 if channel == 'alpha' else min(sa, 255 - da)
                parts = name.split('_')
                value = components[parts[-1] + ('_s' if parts[-2] == 'SRC' else '_d')]
                return 255 - value if parts[0] == 'ONE' else value

            return clamp(F(s * es_factor(sf) + d * es_factor(df), 255))

        def separate(v):
            a, b = products(v)
            return clamp(rdiv(a, 255) + rdiv(b, 255))

        adds = 1 + int(sf.startswith('ONE_MINUS')) + int(df.startswith('ONE_MINUS'))
        adds += int(sf == 'SRC_ALPHA_SATURATE' and channel != 'alpha')
        measure('blend/' + sf + '/' + df + '/' + channel, inputs(4), reference,
                [('final', lambda v: clamp(rdiv(sum(products(v)), 255))),
                 ('staged', separate)],
                {'mul': 2, 'add': adds, 'round_sites': [1, 2],
                 'sat_min': sf.endswith('SATURATE') and channel != 'alpha'})


def output_cases():
    for bits in (5, 6, 8):
        top = (1 << bits) - 1

        def wide(v):
            a, b, f = v
            return a * f + b * (255 - f)

        measure('output/U' + str(bits), inputs(3),
                lambda v: F((v[0] * v[2] + v[1] * (255 - v[2])) * top, 65025),
                [('final', lambda v: rdiv(wide(v) * top, 255 * 255)),
                 ('round8_round_target', lambda v: rdiv(rdiv(wide(v), 255) * top, 255)),
                 ('round8_truncate', lambda v: rdiv(wide(v), 255) >> (8 - bits)
                  if bits < 8 else wide(v) // 255)],
                {'mul': 3, 'add': 2, 'round_sites': [1, 2, 1 if bits < 8 else 0]})
    measure('coverage/alpha', inputs(2), lambda v: F(v[0] * v[1], 255),
            [('nearest', lambda v: rdiv(v[0] * v[1], 255)),
             ('floor', lambda v: v[0] * v[1] // 255)], {'mul': 1, 'add': 0})


def offset_cases():
    # Q16 slopes/factor/units include signed values and ±half-LSB offsets.
    edge = (-262144, -65536, -32768, -1, 0, 1, 32768, 65536, 262144)
    for bits in (16, 24):
        top = (1 << bits) - 1

        def stimulus():
            depths = (0, 1, 32767, 32768, 32769, 65535, 65536,
                      (top // 2) << 16, (top << 16) - 1, top << 16)
            yield from product(depths, edge, edge, edge, edge)
            rng = random.Random(SEED + bits)
            for _ in range(SAMPLES):
                yield (rng.randrange((top << 16) + 1),
                       *(rng.randrange(-262144, 262145) for _ in range(4)))

        def terms(v):
            z, dx, dy, factor_q, units_q = v
            return z, max(abs(dx), abs(dy)) * factor_q * top, units_q

        def reference(v):
            z, dx, dy, f, u = v
            offset = max(abs(F(dx, 65536)), abs(F(dy, 65536))) * F(f, 65536)
            offset += F(u, 65536) * F(1, top)
            return clamp(F(z, 65536) + offset * top, top)

        def fused(v):
            z, slope, units = terms(v)
            return clamp(rdiv((z << 16) + slope + units * 65536, 1 << 32), top)

        def staged_offset(v):
            z, slope, units = terms(v)
            return clamp(rdiv(z, 65536) + rdiv(slope, 1 << 32) + rdiv(units, 65536), top)

        def binary_r(v):
            z, slope, units = terms(v)
            return clamp(rdiv((z << (16 + bits)) + (slope << bits) + units * top * 65536,
                              1 << (32 + bits)), top)

        measure('offset/D' + str(bits), stimulus(), reference,
                [('fused', fused), ('staged', staged_offset), ('binary_r', binary_r)],
                {'mul': [2, 2, 3], 'add': 2, 'round_sites': [1, 3, 1], 'abs_max': 1})


def main():
    env_cases()
    fog_cases()
    blend_cases()
    output_cases()
    offset_cases()


if __name__ == '__main__':
    main()
