"""Setup attribute pipeline vectors: random triangles/lines/points, FP32 attributes, tiles ->
model source48 / relocate / fixed_plane. Context fields follow gpu-v2-spec 2.6 exactly."""
from pathlib import Path
import random
import struct
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import pixel, setup
from tools.gpu.model.v2 import tile as model_tile
from tools.gpu.model.v2.raster import edge

WIDTH = {1: 26, 2: 31, 3: 42, 4: 42}
SCALE = {1: 255, 2: 4096, 3: 65535, 4: (1 << 24) - 1}


def fp32(rng):
    kind = rng.randrange(12)
    if kind == 0:
        return 0
    if kind == 1:
        return 0x80000000
    if kind == 2:
        return rng.randrange(1, 1 << 23) | (rng.randrange(2) << 31)
    if kind < 6:
        return struct.unpack('<I', struct.pack('<f', rng.uniform(-2, 2)))[0]
    if kind < 9:
        return struct.unpack('<I', struct.pack('<f', rng.uniform(0, 1)))[0]
    exponent = rng.randrange(1, 255)
    return (rng.randrange(2) << 31) | (exponent << 23) | rng.getrandbits(23)


def context(vertices, tile, qx0, qy0):
    """Positive-order vertex permutation and the setup context of gpu-v2-spec 2.6."""
    order = [0, 1, 2][:len(vertices)]
    if len(vertices) == 3 and edge(*vertices) < 0:
        order = [0, 2, 1]
    a = vertices[0]
    p = [vertices[i] for i in order]
    if len(p) == 3:
        dx1, dy1 = p[1][0] - a[0], p[1][1] - a[1]
        dx2, dy2 = p[2][0] - a[0], p[2][1] - a[1]
        inv = setup.inverse_area(edge(*p))
    elif len(p) == 2:
        dx1, dy1 = p[1][0] - a[0], p[1][1] - a[1]
        dx2, dy2 = -dy1, dx1
        squared = dx1 * dx1 + dy1 * dy1
        inv = setup.inverse_area(squared) if squared else setup.BF(0, 0)
    else:
        dx1 = dy1 = dx2 = dy2 = 0
        inv = setup.BF(0, 0)
    ax, ay = setup.anchor(vertices)
    ox, oy = 16 * ax + 8 - a[0], 16 * ay + 8 - a[1]
    x0, y0 = tile[0] + 2 * qx0, tile[1] + 2 * qy0
    return order, dict(dx1=dx1, dy1=dy1, dx2=dx2, dy2=dy2, inv_m=inv.m, inv_e=inv.e, ox=ox,
                       oy=oy, rx_tex=x0 - ax, ry_tex=y0 - ay, rx_fix=tile[0] - ax,
                       ry_fix=tile[1] - ay, qx0=qx0, qy0=qy0), (ax, ay)


def primitive(rng):
    count = rng.choice((3, 3, 3, 2, 1))
    while True:
        base = (rng.randrange(-20000, 80000), rng.randrange(-20000, 60000))
        span = 1 << rng.randrange(2, 17)
        vertices = [(base[0] + rng.randrange(-span, span), base[1] + rng.randrange(-span, span))
                    for _ in range(count)]
        if count == 3 and edge(*vertices) == 0:
            continue
        if count == 2 and vertices[0] == vertices[1]:
            continue
        if all(abs(v[k] - w[k]) < (1 << 17) for v in vertices for w in vertices for k in (0, 1)):
            return vertices


def generate(output, seed, count):
    rng = random.Random(seed)
    lines = []
    for primitive_index in range(count):
        vertices = primitive(rng)
        anchor = setup.anchor(vertices)
        tile = tuple(anchor[k] + 64 * rng.randrange(0, 100) for k in (0, 1))
        qx0, qy0 = rng.randrange(32), rng.randrange(32)
        order, ctx, _ = context(vertices, tile, qx0, qy0)
        offset_en = len(vertices) == 3 and rng.randrange(2)
        factor = fp32(rng) if rng.randrange(3) else 0x3f800000
        units = fp32(rng) if rng.randrange(3) else 0xbf800000
        attrs = []
        for tag in range(rng.randrange(1, 9)):
            kind = rng.choice((0, 0, 1, 1, 2, 3, 4))
            words = [fp32(rng) for _ in vertices]
            # Cover every subnormal leading bit and the smallest normal, including
            # adjacent values. Keep the same RNG draws and use the independent model.
            if primitive_index < 24 and tag == 0:
                power = 1 << primitive_index
                sign = (primitive_index & 1) << 31
                words = [(value | sign) for value in (power, power - 1, power + 1)[:len(vertices)]]
            values = [setup.from_fp32(w) for w in words]
            record = setup.source48(vertices, values)
            s, gx, gy, e = record
            ordered = [words[i] for i in order] + [words[0]] * (3 - len(vertices))
            expect = [gx & ((1 << 48) - 1), gy & ((1 << 48) - 1), e & 0x3ff]
            if kind == 0:
                start = setup.relocate(record, anchor, (tile[0] + 2 * qx0, tile[1] + 2 * qy0))[0]
                expect += [start & ((1 << 62) - 1), 0, 0, 0]
            else:
                w = WIDTH[kind]
                ps, pgx, pgy, _ = setup.fixed_plane(setup.relocate(record, anchor, tile),
                                                    SCALE[kind], w)
                first = ps + 2 * qx0 * pgx + 2 * qy0 * pgy
                if offset_en and kind in (3, 4):
                    g = max(abs(pixel.exact(setup.BF(v, e))) for v in (gx, gy))
                    first += (pixel.nearest(g * model_tile.fp_exact(factor) * SCALE[kind] * 65536)
                              + pixel.nearest(model_tile.fp_exact(units) * 65536))
                first &= (1 << w) - 1
                expect += [0, pgx, pgy, first]
            attrs.append([kind, tag] + ordered + expect + [1, 2, 4, 0])
        fields = [ctx[k] for k in ('dx1', 'dy1', 'dx2', 'dy2')]
        fields = [f & 0x3ffff for f in fields]
        fields += [ctx['inv_m'], ctx['inv_e'] & 0xfff, 1 if ctx['ox'] < 0 else 0, abs(ctx['ox']),
                   1 if ctx['oy'] < 0 else 0, abs(ctx['oy']), ctx['rx_tex'], ctx['ry_tex'],
                   ctx['rx_fix'], ctx['ry_fix'], qx0, qy0, offset_en, factor, units,
                   len(attrs)]
        lines.append(' '.join(f'{f:x}' for f in fields))
        for a in attrs:
            lines.append(' '.join(f'{f:x}' for f in a))
    # Append the frozen F09 cases without consuming the original RNG stream.
    raw_groups = ((0, 0x80000000, 0), (1, 0x3f800000, 0x7f7fffff),
                  (0x007fffff, 0x00800000, 0x00800001),
                  (0x80000001, 0xbf800000, 0x3f800000),
                  (0x3f000000, 0, 0x80000000),
                  (0x00800000, 0x00000100, 0x00010000))
    for raw in raw_groups:
        for provoking in (None, 0, 1, 2):
            for swap in (False, True):
                vertices = [(16, 16), (528, 32), (32, 528)]
                if swap:
                    vertices[1], vertices[2] = vertices[2], vertices[1]
                order, ctx, anchor = context(vertices, (0, 0), 1, 2)
                attrs = []
                for kind, tag in ((1, 1), (2, 5)):
                    flat = kind == 1 and provoking is not None
                    mapping = [provoking] * 3 if flat else order
                    # The model receives values in original geometric/list order.
                    # It performs its own positive-area permutation inside source48.
                    words = [raw[provoking]] * 3 if flat else raw
                    record = setup.source48(vertices, [setup.from_fp32(w) for w in words])
                    _, gx, gy, exponent = record
                    ps, pgx, pgy, _ = setup.fixed_plane(
                        setup.relocate(record, anchor, (0, 0)), SCALE[kind], WIDTH[kind])
                    first = (ps + 2 * pgx + 4 * pgy) & ((1 << WIDTH[kind]) - 1)
                    expect = [gx & ((1 << 48) - 1), gy & ((1 << 48) - 1),
                              exponent & 0x3ff, 0, pgx, pgy, first]
                    attrs.append([kind, tag] + list(raw) + expect +
                                 [1 << vertex for vertex in mapping] + [int(flat)])
                fields = [ctx[k] & 0x3ffff for k in ('dx1', 'dy1', 'dx2', 'dy2')]
                fields += [ctx['inv_m'], ctx['inv_e'] & 0xfff,
                           int(ctx['ox'] < 0), abs(ctx['ox']),
                           int(ctx['oy'] < 0), abs(ctx['oy']), ctx['rx_tex'], ctx['ry_tex'],
                           ctx['rx_fix'], ctx['ry_fix'], 1, 2, 0, 0, 0, len(attrs)]
                lines.append(' '.join(f'{field:x}' for field in fields))
                for attr in attrs:
                    lines.append(' '.join(f'{field:x}' for field in attr))
    total = count + 48
    (output / 'vectors.txt').write_text(f'{total}\n' + '\n'.join(lines) + '\n')
    return total
