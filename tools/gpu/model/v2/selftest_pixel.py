"""selftest_pixel.py — gpu-v2-spec §§2.8–2.10 independent numeric oracles.
Host exhaustive/directed tests, no clock domain. Run from repository root.
No oracle calls the operation under test to construct its expected result.
"""
from dataclasses import replace
from fractions import Fraction
from itertools import product

from . import env, pixel, texture


# ES 1.1.12 Table 3.14: input fields, packed input, expanded RGBA8.
BASE_FORMATS = (
    ('A8', (211,), lambda c: c[0], lambda c: (0, 0, 0, c[0])),
    ('L8', (23,), lambda c: c[0], lambda c: (c[0], c[0], c[0], 255)),
    ('LA88', (23, 211), lambda c: c[0] * 256 + c[1], lambda c: (c[0], c[0], c[0], c[1])),
    ('RGB8', (23, 59, 137), lambda c: c, lambda c: (c[0], c[1], c[2], 255)),
    ('RGBA8', (23, 59, 137, 211), lambda c: c, lambda c: (c[0], c[1], c[2], c[3])),
)


def test_base_formats():
    count = 0
    for name, fixed, packed, expanded in BASE_FORMATS:
        for channel in range(len(fixed)):
            for value in range(256):
                channels = list(fixed)
                channels[channel] = value
                expected = expanded(channels)
                actual = texture.decode(name, packed(channels))
                assert actual == expected, (name, channels, expected, actual)
                count += 1
    return count


def nearest(value):
    return (2 * value.numerator + value.denominator) // (2 * value.denominator)


def repeated(value, bits):
    # Concatenate the source bit string until it covers eight output bits.
    text = format(value, '0%db' % bits)
    return int((text * 8)[:8], 2)


def test_formats():
    fields = {'RGB565': (5, 6, 5), 'RGBA4444': (4, 4, 4, 4),
              'RGBA5551': (5, 5, 5, 1), 'LA88': (8, 8)}
    count = 0
    for name, widths in fields.items():
        for word in range(65536):
            rest = 16
            channels = []
            for bits in widths:
                rest -= bits
                channels.append(repeated((word >> rest) % (1 << bits), bits))
            if name == 'LA88':
                expected = (channels[0],) * 3 + (channels[1],)
            else:
                expected = tuple(channels) + ((255,) if name == 'RGB565' else ())
            assert texture.decode(name, word) == expected, (name, word)
            if name == 'RGB565':
                assert pixel.rgb565_to_rgba8(word) == expected
                raw = (word >> 11, (word >> 5) % 64, word % 32)
                assert pixel.destination_rgba8(raw, 'RGB565') == expected
            count += 1
    for value in range(256):
        assert texture.decode('A8', value) == (0, 0, 0, value)
        assert texture.decode('L8', value) == (value, value, value, 255)
        for name, length in (('RGB8', 3), ('RGBA8', 4)):
            for c in range(length):
                channels = [0] * length
                channels[c] = value
                expected = tuple(channels) + ((255,) if length == 3 else ())
                assert texture.decode(name, channels) == expected
                count += 1
    return count + 512


def level_reference(image, uv, linear, wraps):
    # Rational tensor-product tent filter, independently enumerated taps.
    u, v = uv
    if linear:
        u, v = Fraction(u, 256) - Fraction(1, 2), Fraction(v, 256) - Fraction(1, 2)
        x, y = u.numerator // u.denominator, v.numerator // v.denominator
        taps = [(x + dx, y + dy, (u - x if dx else 1 - u + x) *
                 (v - y if dy else 1 - v + y)) for dx, dy in product(range(2), repeat=2)]
    else:
        taps = [(u // 256, v // 256, Fraction(1))]
    result = [Fraction(0) for _ in range(4)]
    for x, y, weight in taps:
        indices = []
        for index, size, wrap in zip((x, y), (len(image[0]), len(image)), wraps):
            if wrap == 'REPEAT':
                index -= (index // size) * size
            else:
                index = sorted((0, index, size - 1))[1]
            indices.append(index)
        for c in range(4):
            result[c] += weight * image[indices[1]][indices[0]][c]
    return tuple(nearest(c) for c in result)


def sample_reference(levels, coordinates, lod, minimum, maximum, wraps):
    threshold = (Fraction(1, 2) if maximum == 'LINEAR' and minimum in
                 ('NEAREST_MIPMAP_NEAREST', 'NEAREST_MIPMAP_LINEAR') else Fraction(0))
    lam = Fraction(lod, 256)
    if lam <= threshold:
        return level_reference(levels[0], coordinates[0], maximum == 'LINEAR', wraps)
    linear = minimum.startswith('LINEAR')
    if 'MIPMAP' not in minimum:
        return level_reference(levels[0], coordinates[0], linear, wraps)
    lam = min(len(levels) - 1, max(0, lam))
    if minimum.endswith('NEAREST'):
        # Select closest level, resolving equal distance toward the lower index.
        level = min(range(len(levels)), key=lambda k: (abs(k - lam), k))
        return level_reference(levels[level], coordinates[level], linear, wraps)
    lo = lam.numerator // lam.denominator
    hi = min(len(levels) - 1, lo + 1)
    a = level_reference(levels[lo], coordinates[lo], linear, wraps)
    b = level_reference(levels[hi], coordinates[hi], linear, wraps)
    return tuple(nearest(Fraction(x) * (1 - lam + lo) + Fraction(y) * (lam - lo))
                 for x, y in zip(a, b))


def test_texture():
    count = 0
    minimums = ('NEAREST', 'LINEAR', 'NEAREST_MIPMAP_NEAREST', 'LINEAR_MIPMAP_NEAREST',
                'NEAREST_MIPMAP_LINEAR', 'LINEAR_MIPMAP_LINEAR')
    for width, height in ((1, 1), (8, 2), (2, 8), (4, 4)):
        dimensions = []
        w, h = width, height
        while True:
            dimensions.append((w, h))
            if w == h == 1:
                break
            w, h = max(1, w // 2), max(1, h // 2)
        assert texture.mip_dimensions(width, height) == tuple(dimensions)
        levels = [tuple(tuple(tuple((x * 31 + y * 57 + level * 73 + c * 41) % 256
                                    for c in range(4)) for x in range(w)) for y in range(h))
                  for level, (w, h) in enumerate(dimensions)]
        lambdas = {-513, -1, 0, 1, 127, 128, 129, 255, 256, 257, len(levels) * 256}
        for level in range(len(levels)):
            lambdas.update((level * 256 + 127, level * 256 + 128, level * 256 + 129))
        for u, v in ((-513, -257), (-129, -128), (-1, 0), (0, 128), (127, 129),
                     (128, 128), (255, 256), (width * 256 - 1, height * 256),
                     (width * 256 + 128, height * 256 + 1)):
            # Deliberately independent per-level values: sampler must not shift level0.
            coords = [(u // (1 << k) + k * 3, v // (1 << k) - k * 5)
                      for k in range(len(levels))]
            for minimum, maximum, ws, wt, lod in product(
                    minimums, ('NEAREST', 'LINEAR'), ('REPEAT', 'CLAMP_TO_EDGE'),
                    ('REPEAT', 'CLAMP_TO_EDGE'), sorted(lambdas)):
                expected = sample_reference(levels, coords, lod, minimum, maximum, (ws, wt))
                actual = texture.sample(levels, coords, lod, minimum, maximum, ws, wt)
                assert actual == expected, (width, height, coords, lod, minimum, maximum)
                count += 1
    return count


def test_env():
    count = 0
    for a, b in product(range(256), repeat=2):
        multiplied = (a * b * 2 + 255) // 510
        for base in ('A', 'L', 'LA', 'RGB', 'RGBA'):
            rgb, alpha = base != 'A', base in ('A', 'LA', 'RGBA')
            for mode in ('REPLACE', 'MODULATE', 'ADD'):
                c = {'REPLACE': b, 'MODULATE': multiplied, 'ADD': min(255, a + b)}[mode]
                d = b if mode == 'REPLACE' else multiplied
                expected = (c if rgb else a,) * 3 + (d if alpha else a,)
                assert env.apply((a,) * 4, (b,) * 4, base, mode) == expected
                count += 1
    # Nonuniform channels detect accidental channel replication/swapping.
    for mode in ('REPLACE', 'MODULATE', 'ADD'):
        for base in ('A', 'L', 'LA', 'RGB', 'RGBA'):
            a, b = (7, 91, 200, 32), (23, 59, 211, 129)
            expected = []
            for c in range(4):
                active = base != 'A' if c < 3 else base in ('A', 'LA', 'RGBA')
                result = (b[c] if mode == 'REPLACE' else
                          min(255, a[c] + b[c]) if mode == 'ADD' and c < 3 else
                          nearest(Fraction(a[c] * b[c], 255)))
                expected.append(result if active else a[c])
            assert env.apply(a, b, base, mode) == tuple(expected)
    return count


def comparison_reference(name, a, b):
    relation = -1 if a < b else 1 if a > b else 0
    return relation in {'NEVER': (), 'LESS': (-1,), 'EQUAL': (0,), 'LEQUAL': (-1, 0),
                        'GREATER': (1,), 'NOTEQUAL': (-1, 1), 'GEQUAL': (0, 1),
                        'ALWAYS': (-1, 0, 1)}[name]


def stencil_reference(op, old, ref, mask):
    values = {'KEEP': old, 'ZERO': 0, 'REPLACE': ref, 'INCR': min(old + 1, 255),
              'DECR': max(old - 1, 0), 'INVERT': 255 - old}
    return sum(((values[op] if mask & (1 << b) else old) >> b & 1) << b for b in range(8))


def test_pixel():
    count = 0
    old = pixel.Pixel((11, 29, 67, 193), 100, 81)
    src, blended = (37, 88, 201, 0), (101, 102, 103, 104)
    for func, a, b in product(pixel.COMPARES, (0, 1, 127, 128, 254, 255),
                              (0, 1, 127, 128, 254, 255)):
        expected = comparison_reference(func, a, b)
        assert pixel.compare(func, a, b) == expected
        for test in ('alpha', 'stencil', 'depth'):
            state = pixel.State(**{test + '_enabled': True, test + '_func': func})
            if test == 'alpha':
                state = replace(state, alpha_ref=b)
                stored, alpha, depth = old, a, 50
            elif test == 'stencil':
                state = replace(state, stencil_ref=a)
                stored, alpha, depth = replace(old, stencil=b), 0, 50
            else:
                stored, alpha, depth = replace(old, depth=b), 0, a
            result = pixel.fragment(stored, state, alpha, depth, src, blended)
            assert result.color == (blended if expected else stored.color)
            count += 1
    for op, mask, old_s, ref in product(pixel.STENCIL_OPS, range(256),
                                       (0, 1, 127, 128, 254, 255), (0, 81, 255)):
        assert pixel.stencil(op, old_s, ref, mask) == stencil_reference(op, old_s, ref, mask)
        count += 1
    for mask, func, ref, stored_s in product(range(256), pixel.COMPARES,
                                           (0, 85, 255), (0, 170, 255)):
        state = pixel.State(stencil_enabled=True, stencil_func=func, stencil_ref=ref,
                            stencil_read_mask=mask, sfail='INVERT', zpass='ZERO')
        stored = replace(old, stencil=stored_s)
        result = pixel.fragment(stored, state, 0, 50, src, blended)
        passed = comparison_reference(func, ref & mask, stored_s & mask)
        assert result.stencil == (0 if passed else 255 - stored_s)
        assert result.color == (blended if passed else old.color)
        count += 1
    for path, op, mask in product(('sfail', 'zfail', 'zpass'), pixel.STENCIL_OPS, range(256)):
        state = pixel.State(stencil_enabled=True, stencil_func='ALWAYS', stencil_ref=201,
                            depth_enabled=True, depth_func='ALWAYS', stencil_write_mask=mask)
        state = replace(state, **{path: op})
        if path == 'sfail':
            state = replace(state, stencil_func='NEVER')
        if path == 'zfail':
            state = replace(state, depth_func='NEVER')
        result = pixel.fragment(old, state, 0, 50, src, blended)
        assert result.stencil == stencil_reference(op, old.stencil, 201, mask)
        count += 1
    for enabled, write, passing in product((False, True), repeat=3):
        state = pixel.State(depth_enabled=enabled, depth_write=write,
                            depth_func='ALWAYS' if passing else 'NEVER')
        result = pixel.fragment(old, state, 0, 50, src, blended)
        assert result.depth == (50 if enabled and write and passing else old.depth)
        assert result.color == (blended if not enabled or passing else old.color)
    # Truth table per source/destination bit for the sixteen named Boolean operations.
    truth = (0b0000, 0b1000, 0b0100, 0b1100, 0b0010, 0b1010, 0b0110, 0b1110,
             0b0001, 0b1001, 0b0101, 0b1101, 0b0011, 0b1011, 0b0111, 0b1111)
    for index, op in enumerate(pixel.LOGIC_OPS):
        for bits in (5, 6, 8):
            for s, d in ((0, 0), (0, (1 << bits) - 1), ((1 << bits) - 1, 0),
                         ((1 << bits) - 1, (1 << bits) - 1), (21, 10)):
                expected = sum(((truth[index] >> (((s >> b & 1) << 1) | (d >> b & 1)))
                                & 1) << b for b in range(bits))
                assert pixel.logic(op, s, d, bits) == expected
    for target, writes, logic_op in product(('RGBA8', 'RGB565'), range(16), pixel.LOGIC_OPS):
        widths = (8, 8, 8, 8) if target == 'RGBA8' else (5, 6, 5)
        color = tuple((i * 13 + 11) % (1 << b) for i, b in enumerate(widths))
        source = tuple((i * 31 + 19) % (1 << b) for i, b in enumerate(widths))
        mask = tuple(bool(writes & (1 << i)) for i in range(4))
        stored = replace(old, color=color)
        state = pixel.State(target=target, logic_enabled=True, logic_op=logic_op, color_mask=mask)
        result = pixel.fragment(stored, state, 0, 0, source, (0,) * len(widths))
        table = truth[pixel.LOGIC_OPS.index(logic_op)]
        expected = tuple(sum(((table >> (((s >> b & 1) << 1) | (d >> b & 1))) & 1) << b
                             for b in range(bits)) if mask[c] else d
                         for c, (s, d, bits) in enumerate(zip(source, color, widths)))
        assert result.color == expected
        count += 1
    # Alpha zero passes ALWAYS; disabled depth never writes; serial stencil/depth/color RMW.
    state = pixel.State(alpha_enabled=True, stencil_enabled=True, zpass='INCR',
                        depth_enabled=True, depth_func='LESS', logic_enabled=True, logic_op='XOR')
    first = pixel.fragment(old, state, 0, 50, src, blended)
    second = pixel.fragment(first, state, 0, 40, src, blended)
    assert first == pixel.Pixel(tuple(a ^ b for a, b in zip(src, old.color)), 50, 82)
    assert second == pixel.Pixel(old.color, 40, 83)
    rejected = pixel.fragment(first, state, 0, 60, src, blended)
    assert rejected == first
    return count


def round_signed(value):
    return -nearest(-value) if value < 0 else nearest(value)


def clamp_round(value, maximum=255):
    return max(0, min(maximum, round_signed(value)))


def combine_reference(previous, texel, primary, constant, config):
    lookup = dict(zip(('TEXTURE', 'CONSTANT', 'PRIMARY_COLOR', 'PREVIOUS'),
                      (texel, constant, primary, previous)))

    def argument(source, operand, c):
        v = Fraction(lookup[source][3 if operand.endswith('ALPHA') else c], 255)
        return 1 - v if operand.startswith('ONE_MINUS') else v

    def formula(name, a):
        x, y, z = a
        return {'REPLACE': lambda: x, 'MODULATE': lambda: x * y,
                'ADD': lambda: x + y, 'ADD_SIGNED': lambda: x + y - Fraction(1, 2),
                'INTERPOLATE': lambda: x * z + y * (1 - z),
                'SUBTRACT': lambda: x - y}[name]()

    rgb = []
    a = [[argument(s, op, c) for c in range(3)]
         for s, op in zip(config.rgb_sources, config.rgb_operands)]
    for c in range(3):
        if config.rgb_func.startswith('DOT3'):
            v = 4 * sum((x - Fraction(1, 2)) * (y - Fraction(1, 2))
                        for x, y in zip(a[0], a[1]))
        else:
            v = formula(config.rgb_func, [x[c] for x in a])
        rgb.append(clamp_round(v * config.rgb_scale * 255))
    alpha = (rgb[0] if config.rgb_func == 'DOT3_RGBA' else
             clamp_round(formula(config.alpha_func,
                         [argument(s, op, 3) for s, op in
                          zip(config.alpha_sources, config.alpha_operands)])
                         * config.alpha_scale * 255))
    return (*rgb, alpha)


def test_complete_env():
    count = 0
    previous, texel, primary, constant = ((0, 127, 128, 255), (255, 1, 254, 128),
                                         (37, 201, 91, 0), (128, 255, 0, 127))
    sources = ('TEXTURE', 'CONSTANT', 'PRIMARY_COLOR', 'PREVIOUS')
    operands = ('SRC_COLOR', 'ONE_MINUS_SRC_COLOR', 'SRC_ALPHA', 'ONE_MINUS_SRC_ALPHA')
    # Each RGB argument tuple and all RGB scales, including DOT3 alpha broadcast.
    for func, src, ops, scale in product(env.FUNCTIONS, product(sources, repeat=3),
                                         product(operands, repeat=3), (1, 2, 4)):
        config = env.Combine(rgb_func=func, rgb_sources=src, rgb_operands=ops,
                             rgb_scale=scale, alpha_scale=4)
        expected = combine_reference(previous, texel, primary, constant, config)
        actual = env.apply(previous, texel, 'A', 'COMBINE', constant, primary, config)
        assert actual == expected, (config, actual, expected)
        count += 1
    for func, src, ops, scale in product(env.FUNCTIONS[:6], product(sources, repeat=3),
                                         product(operands[2:], repeat=3), (1, 2, 4)):
        config = env.Combine(alpha_func=func, alpha_sources=src, alpha_operands=ops,
                             alpha_scale=scale)
        assert env.apply(previous, texel, 'RGBA', 'COMBINE', constant, primary, config) == \
            combine_reference(previous, texel, primary, constant, config)
        count += 1
    for p, t, k in product((0, 1, 127, 128, 254, 255), repeat=3):
        a, b, constant = (p, 128, 255 - p, p), (t, 255 - t, 127, t), (k,) * 4
        for base in ('A', 'L', 'LA', 'RGB', 'RGBA'):
            rgb = tuple(clamp_round(Fraction(c * (255 - v) + k * v, 255))
                        if base != 'A' else c for c, v in zip(a[:3], b[:3]))
            alpha = nearest(Fraction(p * t, 255)) if base in ('A', 'LA', 'RGBA') else p
            assert env.apply(a, b, base, 'BLEND', constant) == (*rgb, alpha)
            count += 1
        for base in ('RGB', 'RGBA'):
            rgb = (b[:3] if base == 'RGB' else
                   tuple(nearest(Fraction(c * (255 - t) + v * t, 255))
                         for c, v in zip(a[:3], b[:3])))
            assert env.apply(a, b, base, 'DECAL') == (*rgb, p)
            count += 1
    return count


def test_blend_output():
    src_factors = ('ZERO', 'ONE', 'DST_COLOR', 'ONE_MINUS_DST_COLOR', 'SRC_ALPHA',
                   'ONE_MINUS_SRC_ALPHA', 'DST_ALPHA', 'ONE_MINUS_DST_ALPHA',
                   'SRC_ALPHA_SATURATE')
    dst_factors = ('ZERO', 'ONE', 'SRC_COLOR', 'ONE_MINUS_SRC_COLOR', 'SRC_ALPHA',
                   'ONE_MINUS_SRC_ALPHA', 'DST_ALPHA', 'ONE_MINUS_DST_ALPHA')
    count = 0

    def factor(name, source, dest, c):
        s, d = [Fraction(v, 255) for v in source], [Fraction(v, 255) for v in dest]
        return {'ZERO': 0, 'ONE': 1, 'SRC_COLOR': s[c], 'ONE_MINUS_SRC_COLOR': 1 - s[c],
                'DST_COLOR': d[c], 'ONE_MINUS_DST_COLOR': 1 - d[c], 'SRC_ALPHA': s[3],
                'ONE_MINUS_SRC_ALPHA': 1 - s[3], 'DST_ALPHA': d[3],
                'ONE_MINUS_DST_ALPHA': 1 - d[3],
                'SRC_ALPHA_SATURATE': 1 if c == 3 else min(s[3], 1 - d[3])}[name]

    for target, sf, df, a, b in product(('RGBA8', 'RGB565'), src_factors, dst_factors,
                                        (0, 1, 63, 127, 128, 254, 255),
                                        (0, 1, 63, 127, 128, 254, 255)):
        source = (a, 255 - a, b, b)
        if target == 'RGB565':
            raw = (b % 32, b % 64, (b + 7) % 32)
            dest = tuple(repeated(v, n) for v, n in zip(raw, (5, 6, 5))) + (255,)
            widths = (5, 6, 5)
        else:
            dest, widths = (b, a, 255 - b, a), (8,) * 4
        expected = tuple(clamp_round((Fraction(source[c], 255) * factor(sf, source, dest, c)
                                     + Fraction(dest[c], 255) * factor(df, source, dest, c))
                                    * ((1 << bits) - 1), (1 << bits) - 1)
                         for c, bits in enumerate(widths))
        assert pixel.blend(source, dest, sf, df, target) == expected
        count += 1
    for c in range(256):
        for target, widths in (('RGB565', (5, 6, 5)), ('RGBA8', (8, 8, 8, 8))):
            expected = tuple(nearest(Fraction(c * ((1 << b) - 1), 255)) for b in widths)
            assert pixel.output((c,) * 4, target) == expected
            count += 1
    return count


def test_fog_depth_rounds():
    count = 0
    for q, p, k in product((-1, 0, 1, 2047, 2048, 4095, 4096, 4097),
                            (0, 1, 127, 128, 254, 255), (0, 127, 255)):
        for half in (Fraction(-1, 2), Fraction(0), Fraction(1, 2)):
            value = (q + half) / 4096
            f = nearest(min(1, max(0, value)) * 4096)
            expected = nearest(Fraction(f * p + (4096 - f) * k, 4096))
            assert pixel.fog((p, p, p, 91), value, (k, k, k)) == (expected,) * 3 + (91,)
            count += 1
    for bits in (5, 6, 8, 16, 24):
        maximum = (1 << bits) - 1
        for k, d in product((-1, 0, 1, maximum // 2, maximum - 1, maximum),
                             (Fraction(-1, 1000), Fraction(0), Fraction(1, 1000))):
            value = (Fraction(k) + Fraction(1, 2) + d) / maximum
            assert pixel.quantize(value, bits) == clamp_round(value * maximum, maximum)
            count += 1
    for bits, z, gx, gy, factor, units in product(
            (16, 24), (Fraction(-1, 2), Fraction(0), Fraction(1, 2), Fraction(1)),
            (Fraction(0), Fraction(-1, 8)), (Fraction(0), Fraction(1, 16)),
            (Fraction(-1), Fraction(0), Fraction(3, 2)),
            (Fraction(-3, 2), Fraction(-1, 2), Fraction(1, 2), Fraction(3, 2))):
        maximum = (1 << bits) - 1
        expected = clamp_round(z * maximum + max(abs(gx), abs(gy)) * factor * maximum
                               + units, maximum)
        assert pixel.depth(z, gx, gy, factor, units, bits) == expected
        count += 1
    for a, n in product(range(256), range(17)):
        assert pixel.coverage_alpha(a, Fraction(n, 16)) == nearest(Fraction(a * n, 16))
        count += 1
    return count


def main():
    counts = {name: test() for name, test in (('base_formats', test_base_formats),
              ('formats', test_formats),
              ('texture', test_texture), ('env', test_env), ('pixel', test_pixel),
              ('complete_env', test_complete_env), ('blend_output', test_blend_output),
              ('fog_depth_rounds', test_fog_depth_rounds))}
    print('PASS', counts)


if __name__ == '__main__':
    main()
