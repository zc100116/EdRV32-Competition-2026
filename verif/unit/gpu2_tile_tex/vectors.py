"""Texture unit vectors: textures in a DDR image, requests and model results.

Expected colors come from tools/gpu/model/v2/texture.sample with per-level Q8
coordinates from persp.texel_q8 (normalized) or the 2.11 rectangle rule
(Q16.16 level-0 texels arithmetically right-shifted by 8+k).
"""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import ddr as ddr_model, persp, setup, texture  # noqa: E402

MEMORY = 8 << 20
MIN_FILTERS = ('NEAREST', 'LINEAR', 'NEAREST_MIPMAP_NEAREST', 'LINEAR_MIPMAP_NEAREST',
               'NEAREST_MIPMAP_LINEAR', 'LINEAR_MIPMAP_LINEAR')
WRAPS = ('REPEAT', 'CLAMP_TO_EDGE', 'MIRRORED_REPEAT')
BYTES_CODE = {1: 0, 2: 1, 4: 2}


class Texture:
    pass


def make_texture(rng, ddr, cursor, linear):
    t = Texture()
    t.format = rng.randrange(8)
    t.base_format = rng.randrange(5)
    t.swap = rng.random() < 0.3
    b = texture.BYTES[t.format]
    t.linear = linear
    if linear:
        t.width = rng.choice((1, 2, 3, 5, 17, 64, 100, 257, 300))
        t.height = rng.choice((1, 2, 7, 33, 64, 120))
        t.pitch = (t.width * b + 3) // 4 * 4 + 4 * rng.choice((0, 0, 1, 9))
        t.base = (cursor + 4 * rng.randrange(16)) & ~3
        t.count = 1
        t.lw = t.lh = 0
        t.minimum = rng.randrange(2)
        t.maximum = rng.randrange(2)
        t.wrap_s = t.wrap_t = 1
        size = t.pitch * t.height
    else:
        t.lw = rng.choice((0, 1, 2, 3, 4, 5, 6, 7, 8))
        t.lh = rng.choice((0, 1, 2, 3, 4, 5, 6, 7, 8))
        if rng.random() < 0.05:
            t.lw, t.lh = 10, 2
        t.width, t.height = 1 << t.lw, 1 << t.lh
        full = max(t.lw, t.lh) + 1
        t.count = rng.choice((1, full, full, rng.randrange(1, full + 1)))
        t.base = (cursor + 63) & ~63
        t.pitch = 0
        t.minimum = rng.randrange(6)
        t.maximum = rng.randrange(2)
        t.wrap_s = rng.randrange(3)
        t.wrap_t = rng.randrange(3)
        size = texture.texel_address(0, t.width, t.height, texture.FORMATS[t.format], t.count,
                                     0, 0)
    data = bytes(rng.randrange(256) for _ in range(size + 64))
    ddr.write(t.base, data)
    fmt = texture.FORMATS[t.format]
    if linear:
        t.levels = texture.read_linear(ddr, t.base, t.pitch, t.width, t.height, fmt, t.swap)
    else:
        t.levels = texture.read_levels(ddr, t.base, t.width, t.height, fmt, t.count, t.swap)
    return t, t.base + size + 64


def state_word(t):
    b = texture.BYTES[t.format]
    return (t.base | BYTES_CODE[b] << 32 | t.linear << 34 | t.lw << 35 | t.lh << 39 |
            (t.width - 1 if t.linear else 0) << 43 | (t.height - 1 if t.linear else 0) << 53 |
            t.pitch << 63 | t.wrap_s << 79 | t.wrap_t << 81 | t.minimum << 83 |
            t.maximum << 86 | (t.count - 1) << 87 | t.format << 91 | t.swap << 94 |
            t.base_format << 95)


def base_expand(rgba, base_format):
    r, g, b, a = rgba
    return ((0, 0, 0, a), (r, r, r, 255), (r, r, r, a), (r, g, b, 255),
            (r, g, b, a))[base_format]


def model_sample(t, coords, lod):
    color = texture.sample(t.levels, coords, lod, MIN_FILTERS[t.minimum],
                           ('NEAREST', 'LINEAR')[t.maximum], WRAPS[t.wrap_s],
                           WRAPS[t.wrap_t])
    return base_expand(color, t.base_format)


def pack(rgba):
    return rgba[0] | rgba[1] << 8 | rgba[2] << 16 | rgba[3] << 24


def lod_value(rng):
    kind = rng.random()
    if kind < 0.25:
        return rng.randrange(-400, 1)
    if kind < 0.4:
        return rng.randrange(0, 200)
    return rng.randrange(0, 2900)


def mask33(v):
    return v & ((1 << 33) - 1)


def generate(directory, seed, count):
    rng = random.Random(seed)
    ddr = ddr_model.Ddr()
    cursor = 4096
    requests = []
    expects = []
    units = [None, None]
    made = []
    while len(requests) < count:
        if units[0] is None or rng.random() < 0.004:
            # DDR contents never change, so the cache never needs an invalidate here.
            for u in (0, 1):
                if cursor < MEMORY - (600 << 10):
                    units[u], cursor = make_texture(rng, ddr, cursor, rng.random() < 0.25)
                    made.append(units[u])
                else:
                    units[u] = rng.choice(made)
            requests.append((1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0,
                             state_word(units[0]), state_word(units[1])))
            continue
        if rng.random() < 0.002:
            requests.append((2,) + (0,) * 12)
            continue
        u = rng.randrange(2)
        t = units[u]
        lod = lod_value(rng)
        rect = t.linear or rng.random() < 0.4
        if not rect:
            e = rng.randrange(-21, -14)
            ms = rng.randrange(-(1 << 18), 1 << 18)
            mt = rng.randrange(-(1 << 18), 1 << 18)
            uv = (setup.BF(ms, e), setup.BF(mt, e))
            coords = [persp.texel_q8(uv, max(1, t.width >> k), max(1, t.height >> k))
                      for k in range(t.count)]
            color = model_sample(t, coords, lod)
            requests.append((0, u, 0, mask33(ms), mask33(mt), 0, 0,
                             (-e - 8 - t.lw) & 2047, (-e - 8 - t.lh) & 2047, 1,
                             lod & 8191, 0, 0))
            expects.append((1, u, pack(color)))
            continue
        span_s = max(t.width, 4) * 3 << 16
        span_t = max(t.height, 4) * 3 << 16
        s0 = rng.randrange(-span_s // 3, span_s)
        t0 = rng.randrange(-span_t // 3, span_t)
        if rng.random() < 0.3:
            s0 = (s0 >> 16 << 16) + 32768
            t0 = (t0 >> 16 << 16) + 32768
        pair = rng.random() < 0.7
        ds = rng.choice((0, 65536, 32768, 131072, -65536, rng.randrange(-300000, 300000)))
        dt = rng.choice((0, 0, 0, 65536, rng.randrange(-100000, 100000)))
        s1, t1 = s0 + ds, t0 + dt
        lanes = []
        for s, tt in ((s0, t0), (s1, t1))[:2 if pair else 1]:
            coords = [(s >> (8 + k), tt >> (8 + k)) for k in range(t.count)]
            lanes.append(pack(model_sample(t, coords, lod)))
        requests.append((0, u, int(pair), mask33(s0), mask33(t0), mask33(s1), mask33(t1),
                         8, 8, 0, lod & 8191, 0, 0))
        expects.append((3 if pair else 1, u, (lanes[1] << 32 if pair else 0) | lanes[0]))
    with open(directory / 'requests.txt', 'w') as f:
        f.write(f'{len(requests)}\n')
        for r in requests:
            f.write(' '.join(f'{v:x}' for v in r) + '\n')
    with open(directory / 'expects.txt', 'w') as f:
        f.write(f'{len(expects)}\n')
        for e in expects:
            f.write(' '.join(f'{v:x}' for v in e) + '\n')
    with open(directory / 'memory.hex', 'w') as f:
        for line in range(MEMORY // 32):
            data = ddr.read(line * 32, 32)
            f.write(data[::-1].hex() + '\n')
    return len(requests), len(expects)
