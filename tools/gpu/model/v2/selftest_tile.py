"""selftest_tile.py — GPU v2 VT09–VT16 DDR pixel-consumer checks.
Independent Fraction/specification oracles and hand-built records/bin lists.
Run as a module; standard library only, no clock domain.
"""
from decimal import Decimal, localcontext
from fractions import Fraction as F
from itertools import product
import struct
import random

from .ddr import Ddr
from . import fp32, persp, setup, texture, tile


def r(v):
    v = F(v)
    if v < 0:
        return -r(-v)
    q, rem = divmod(v.numerator, v.denominator)
    return q + (2 * rem >= v.denominator)


def power(e):
    return F(1 << e) if e >= 0 else F(1, 1 << -e)


def physical(v):
    return v.m * power(v.e)


def n18(v):
    if not v:
        return (0, 0)
    e = abs(v).numerator.bit_length() - v.denominator.bit_length() - 17
    while abs(v) < (1 << 17) * power(e):
        e -= 1
    while abs(v) >= (1 << 18) * power(e):
        e += 1
    m = r(v / power(e))
    if abs(m) == 1 << 18:
        m //= 2
        e += 1
    return m, e


def norm(v):
    m, e = n18(v)
    return m * power(e)


def reference_uv(s, t, q):
    m, e = n18(q)
    if not m:
        return F(0), F(0)
    i = (abs(m) - (1 << 17)) // 128
    seed = r(F(1 << 17) / (1 + F(2 * i + 1, 2048)))
    correction = r(F(abs(m) * seed, 1 << 17))
    updated = r(F(seed * ((1 << 18) - correction), 1 << 17))
    inverse = norm((-1 if m < 0 else 1) * updated * power(-34 - e))
    return tuple(norm(norm(a) * inverse) for a in (s, t))


def difference(a, b):
    ma, ea = n18(a)
    mb, eb = n18(b)
    if not ma or not mb:
        return a - b
    unit = power(max(ea, eb) - 3)
    return norm((r(a / unit) - r(b / unit)) * unit)


def reference_lod(quad, width, height):
    span = max(r(abs(difference(quad[b][c] * size, quad[a][c] * size)) * 65536)
               for a, b in ((0, 1), (2, 3), (0, 2), (1, 3))
               for c, size in enumerate((width, height)))
    if not span:
        return 0
    e = span.bit_length() - 1
    i = int(F(span) / power(e - 8)) - 256
    with localcontext() as ctx:
        ctx.prec = 70
        entry = r(F((Decimal(1) + Decimal(i) / 256).ln() / Decimal(2).ln() * 256))
    return (e - 16) * 256 + entry


def test_perspective():
    count = 0
    values = (F(0), F(1), F(-1), F(262143, 131072), F(262145, 131072),
              F(1, 1 << 90), F(1 << 90), F(131071, 65536))
    for s, t, q in product(values, repeat=3):
        inputs = []
        for v in (s, t, q):
            inputs.append(setup.BF(v.numerator, -(v.denominator.bit_length() - 1)))
        actual = persp.coordinates(*inputs)
        expected = reference_uv(s, t, q)
        assert tuple(map(physical, actual)) == expected, (s, t, q, actual, expected)
        for width, height in ((1, 1), (2, 8), (256, 64)):
            assert persp.texel_q8(actual, width, height) == \
                tuple(r(v * size * 256) for v, size in zip(expected, (width, height)))
        count += 1
    for i in range(256):
        with localcontext() as ctx:
            ctx.prec = 70
            expected = r(F((Decimal(1) + Decimal(i) / 256).ln() / Decimal(2).ln() * 256))
        assert persp.log_entry(i) == expected
        count += 1
    for d, size in product((F(0), F(1, 1 << 20), F(1, 256), F(1, 2), F(1),
                            F(3, 2), F(255, 128), F(-5, 4)), ((1, 1), (8, 2), (256, 64))):
        quad = [(F(0), F(0)), (d, 0), (0, d * 2), (-d, d)]
        normalized = [tuple(setup.BF(*n18(F(v))) for v in uv) for uv in quad]
        physical_quad = [tuple(map(physical, uv)) for uv in normalized]
        assert persp.lod(normalized, *size) == reference_lod(physical_quad, *size)
        count += 1
    return count


def test_original_probes():
    # M5/M6 fixture, reproduced without importing the v0.6 arithmetic modules.
    rng = random.Random(20261127)
    cases = [[(8, 8), (9, 8), (8, 9)], [(8, 8), (24, 8), (8, 40)],
             [(8, 8), (16008, 16007), (16009, 16008)],
             [(2**30 + 8, 2**30 + 8), (2**30 + 1032, 2**30 + 9),
              (2**30 + 9, 2**30 + 1032)],
             [(1000, 1000), (2088, 1016), (1016, 2088)],
             [(8, 8), (16008, 9), (16008, 10)], [(8, 8), (2048, 24), (24, 2048)]]
    for _ in range(32):
        x, y = rng.randrange(500) * 16, rng.randrange(250) * 16
        cases.append([(x + 8, y + 8), (x + rng.randrange(1, 100) * 16, y + 9),
                      (x + 9, y + rng.randrange(1, 100) * 16)])

    def determinant(a, b, p):
        return ((b[0] - a[0]) * (p[1] - a[1])
                - (b[1] - a[1]) * (p[0] - a[0]))

    probes, identities = 0, 0
    for vertices in cases:
        points = [(p[0] // 16, p[1] // 16) for p in vertices]
        points.append(tuple(sum(p[c] for p in vertices) // 48 for c in range(2)))
        minx, maxx = min(p[0] for p in vertices) // 16, max(p[0] for p in vertices) // 16
        miny, maxy = min(p[1] for p in vertices) // 16, max(p[1] for p in vertices) // 16
        for y in range(miny, maxy + 1, max(1, (maxy - miny) // 8)):
            for x in range(minx, maxx + 1, max(1, (maxx - minx) // 8)):
                if all(determinant(vertices[j], vertices[(j + 1) % 3], (16*x + 8, 16*y + 8))
                       >= 0 for j in range(3)):
                    points.append((x, y))
        for bx in range((minx // 64 + 1) * 64, maxx + 1, 64):
            for by in range(miny // 64 * 64, maxy + 1, 64):
                points.extend((bx + dx, by + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1))
        points = list(dict.fromkeys(points))
        anchor = setup.anchor(vertices)
        for unit in range(2):
            q = [r(F(1 << 30) / denom) * ((1, 2, 4)[i] if unit else 1)
                 for i, denom in enumerate((F(1), F(5, 4), F(2)))]
            st = [(512, 1024), (61440, 256), (256, 57344)]
            st = [(v, -u) for u, v in st] if unit else st
            attributes = [q, [u * qq for (u, v), qq in zip(st, q)],
                          [v * qq for (u, v), qq in zip(st, q)]]
            planes = [setup.source48(vertices, [setup.BF(v) for v in values])
                      for values in attributes]
            for x, y in points:
                quad = []
                for yy in (y & ~1, (y & ~1) + 1):
                    for xx in (x & ~1, (x & ~1) + 1):
                        values = [setup.evaluate(p, anchor, xx, yy) for p in planes]
                        expected = reference_uv(*(physical(values[i]) for i in (1, 2, 0)))
                        actual = persp.coordinates(values[1], values[2], values[0])
                        assert tuple(map(physical, actual)) == expected
                        assert persp.texel_q8(actual, 1, 1) == tuple(r(v * 256) for v in expected)
                        quad.append(actual)
                expected_lod = reference_lod([tuple(map(physical, uv)) for uv in quad], 1, 1)
                assert persp.lod(quad, 1, 1) == expected_lod
                probes += 1
        for values in ([1000, 64000, 24000], [2**30, 2**29, 2**28]):
            record = setup.source48(vertices, [setup.BF(v) for v in values])
            for offset in (64, 128, 192, 256, 512):
                x, y = anchor[0] + offset, anchor[1]
                left = setup.relocate(record, anchor, (x - 64, y))
                current = setup.relocate(record, anchor, (x, y))
                down = setup.relocate(record, anchor, (x, y + 64))
                assert left[0] + 64 * record[1] == current[0]
                assert current[0] + 64 * record[2] == down[0]
                identities += 2
    assert probes == 7918 and identities == 780
    return probes, identities


def expanded(format, word):
    if format in ('RGBA8', 'RGB8'):
        return tuple(word >> (8 * c) & 255 for c in range(3)) + \
            ((word >> 24 & 255,) if format == 'RGBA8' else (255,))
    if format in ('A8', 'L8'):
        return (0, 0, 0, word) if format == 'A8' else (word, word, word, 255)
    if format == 'LA88':
        return (word // 256,) * 3 + (word % 256,)
    widths = {'RGB565': (5, 6, 5), 'RGBA4444': (4, 4, 4, 4),
              'RGBA5551': (5, 5, 5, 1)}[format]
    fields, left = [], 16
    for bits in widths:
        left -= bits
        v = word >> left & ((1 << bits) - 1)
        binary = format_bits(v, bits)
        fields.append(int((binary * 8)[:8], 2))
    return tuple(fields) + ((255,) if format == 'RGB565' else ())


def format_bits(v, bits):
    return bin(v)[2:].zfill(bits)


def test_storage():
    count = 0
    for fmt, (width, height) in product(texture.FORMATS,
                                       ((1, 1), (16, 2), (2, 16), (16, 16))):
        ddr, base, offset = Ddr(), 0x1000, 0
        b = {'RGBA8': 4, 'RGB8': 4, 'L8': 1, 'A8': 1}.get(fmt, 2)
        bw, bh = {1: (8, 8), 2: (8, 4), 4: (4, 4)}[b]
        expected = []
        for level in range(max(width, height).bit_length()):
            w, h = max(1, width >> level), max(1, height >> level)
            # Independent sequential block walk, including padded texels.
            for by in range(0, h, bh):
                for bx in range(0, w, bw):
                    for yy in range(bh):
                        for xx in range(bw):
                            address = base + offset
                            value = (offset * 191 + level * 37 + 0x8f23) % (1 << (b * 8))
                            if fmt == 'RGB8':
                                value &= 0xffffff
                            ddr.write(address, value.to_bytes(b, 'little'))
                            if bx + xx < w and by + yy < h:
                                expected.append((level, bx + xx, by + yy, address,
                                                 expanded(fmt, value)))
                            offset += b
        for level, x, y, address, value in expected:
            assert texture.texel_address(base, width, height, fmt, level, x, y) == address
            assert texture.read_texel(ddr, base, width, height, fmt, level, x, y) == value
            count += 1
    return count


class Scene:
    target = 0x100
    state = 0x200
    clear_address = 0x300
    bins = 0x1000
    color_base, depth_base, stencil_base = 0x10000, 0x20000, 0x30000

    def __init__(self, width=8, height=8, rgba=True, packed=False, load=0, store=7):
        self.ddr = Ddr()
        self.width, self.height = width, height
        self.rgba, self.packed = rgba, packed
        self.cb, self.db = (4 if rgba else 2), (4 if packed else 2)
        self.cp, self.dp, self.sp = width * self.cb + 8, width * self.db + 8, width + 8
        self.put(self.target, [self.color_base, self.depth_base, self.stencil_base, self.cp,
                              self.dp | self.sp << 16, width | height << 12 | int(rgba) << 24
                              | int(packed) << 25 | load << 26 | store << 29, 0x4000, self.bins])
        self.states = {}
        self.set_state()
        for i in range(((width + 63) // 64) * ((height + 63) // 64)):
            self.list(i, [])

    def put(self, address, words):
        self.ddr.write(address, struct.pack('<' + 'I' * len(words), *words))

    def set_state(self, flags=0, address=None, modify=None):
        address = self.state if address is None else address
        w = [0] * 32
        w[0] = (15 << 18) | flags
        w[6] = 7 | (255 << 11) | (255 << 19)
        if modify:
            for i, value in modify.items():
                w[i] = value
        self.put(address, w)
        self.states[address] = w

    def vertex(self, index, x, y, color=(F(1), F(0), F(0), F(1)), z=F(1, 2),
               back=None, stq=((0, 0, 1), (0, 0, 1)), fog=F(1)):
        address = 0x4000 + index * 128
        values = (z, F(1), *stq[0], *stq[1], *color, fog)
        # All test inputs dyadic: constructing the FP32 words is exact.
        bits = [fp32.pack(F(v).numerator, -(F(v).denominator.bit_length() - 1)) for v in values]
        self.put(address, [x & 0xffffffff, y & 0xffffffff, *bits, 0])
        if back is not None:
            self.put(address + 64, [fp32.pack(F(v).numerator,
                                             -(F(v).denominator.bit_length() - 1))
                                    for v in back] + [0] * 4)
        return address

    def list(self, number, entries):
        address = self.bins + number * 64
        for chunk in range(max(1, (len(entries) + 4) // 5)):
            group = entries[chunk * 5:chunk * 5 + 5]
            next_address = (0x8000 + number * 0x1000 + chunk * 64
                            if len(entries) > (chunk + 1) * 5 else 0)
            w = [a for entry in group for a in entry]
            self.put(address, w + [0] * (15 - len(w)) + [next_address // 64 | len(group) << 26])
            address = next_address

    def item(self, kind, *addresses, provoking=0):
        a = [v // 32 for v in addresses] + [0] * (3 - len(addresses))
        a[0] |= kind << 27 | provoking << 30
        return a

    def render(self, tile_range=None):
        tile.render_frame(self.ddr, self.target, tile_range or
                          (0, 0, (self.width - 1) // 64, (self.height - 1) // 64))

    def read(self, x, y):
        ddr = self.ddr
        c = self.color_base + y * self.cp + x * self.cb
        d = self.depth_base + y * self.dp + x * self.db
        s = d + 3 if self.packed else self.stencil_base + y * self.sp + x
        raw = int.from_bytes(ddr.read(c, self.cb), 'little')
        color = tuple(raw >> (8 * k) & 255 for k in range(4)) if self.rgba else \
            (raw >> 11, raw >> 5 & 63, raw & 31)
        return (color, int.from_bytes(ddr.read(d, 3 if self.packed else 2), 'little'),
                ddr.read(s, 1)[0])


def test_clear_load_store():
    count = 0
    for packed, rgba, load, store in product((False, True), (False, True), range(8), range(8)):
        s = Scene(3, 2, rgba, packed, load, store)
        c = bytes((83,)) * s.cb
        d = bytes((97,)) * (3 if packed else 2)
        for y, x in product(range(2), range(3)):
            s.ddr.write(s.color_base + y * s.cp + x * s.cb, c)
            s.ddr.write(s.depth_base + y * s.dp + x * s.db, d)
            address = (s.depth_base + y * s.dp + x * 4 + 3 if packed else
                       s.stencil_base + y * s.sp + x)
            s.ddr.write(address, b'\xa5')
        s.render()
        for y, x in product(range(2), range(3)):
            color, depth, stencil = s.read(x, y)
            color_kept = not (store & 1) or bool(load & 1)
            expected_c = ((83,) * 4 if rgba else (int.from_bytes(c, 'little') >> 11,
                           int.from_bytes(c, 'little') >> 5 & 63, 83 & 31))
            assert color == (expected_c if color_kept else (0,) * len(color))
            assert depth == (int.from_bytes(d, 'little') if not store & 2 or load & 2 else 0)
            assert stencil == (165 if not store & 4 or load & 4 else 0)
        count += 1
    for rgba, mask, channels, scissor in product((False, True), range(16), range(8), (False, True)):
        s = Scene(9, 7, rgba=rgba)
        s.put(s.clear_address, [0x804020ff, 0x9a003579,
                                channels | mask << 3 | 128 | 0x55 << 8
                                | int(scissor) << 16 | 1 << 17,
                                2 | 1 << 12, 4 | 3 << 12, 0, 0, 0])
        s.list(0, [s.item(4, s.clear_address)])
        s.render()
        widths = (8, 8, 8, 8) if rgba else (5, 6, 5)
        for y, x in product(range(7), range(9)):
            active = not scissor or 2 <= x < 6 and 1 <= y < 4
            color = tuple(r(F(v * ((1 << b) - 1), 255))
                          if active and channels & 1 and mask & (1 << i) else 0
                          for i, (v, b) in enumerate(zip((255, 32, 64, 128), widths)))
            assert s.read(x, y) == (color, 0x3579 if active and channels & 2 else 0,
                                     0x9a & 0x55 if active and channels & 4 else 0)
        count += 1
    # Depth clear mask and stencil partial preservation, across all four edge tiles.
    s = Scene(70, 66, load=7)
    s.ddr.write(s.color_base, bytes([0x6b]) * (s.cp * s.height + 16))
    s.ddr.write(s.depth_base, bytes([0x35]) * (s.dp * s.height + 16))
    s.ddr.write(s.stencil_base, bytes([0xa5]) * (s.sp * s.height + 16))
    s.put(s.clear_address, [0x12345678, 0x3c00ffff, 7 | 15 << 3 | 0x0f << 8, 0, 0, 0, 0, 0])
    for i in range(4):
        s.list(i, [s.item(4, s.clear_address)])
    s.render((1, 0, 1, 1))
    for y, x in product(range(66), range(70)):
        expected = ((120, 86, 52, 18), 0x3535, 0xac) if x >= 64 else ((107,) * 4, 0x3535, 0xa5)
        assert s.read(x, y) == expected
    for y in range(66):
        assert s.ddr.read(s.color_base + y * s.cp + 70 * 4, 8) == bytes([0x6b]) * 8
    assert s.ddr.read(s.color_base + s.cp * 66, 16) == bytes([0x6b]) * 16
    return count + 1


def test_triangles():
    count = 0
    # Exact power-of-two area keeps source48 arithmetic equal to rational planes.
    for rgba, reverse, flat, provoking in product((False, True), (False, True),
                                                  (False, True), range(3)):
        s = Scene(9, 9, rgba=rgba)
        positions = ((0, 0), (128, 0), (0, 128))
        colors = ((F(0), F(1), F(1, 4), F(1)), (F(1), F(0), F(1, 2), F(1)),
                  (F(0), F(0), F(3, 4), F(1)))
        addresses = [s.vertex(i, *p, color=c) for i, (p, c) in enumerate(zip(positions, colors))]
        if reverse:
            addresses[1:3] = addresses[2:0:-1]
        s.set_state(flags=int(flat) << 7)
        s.list(0, [s.item(3, s.state), s.item(0, *addresses, provoking=provoking)])
        s.render()
        for y, x in product(range(9), range(9)):
            covered = x + y < 7
            if covered:
                weights = (1 - F(2 * x + 1, 16) - F(2 * y + 1, 16),
                           F(2 * x + 1, 16), F(2 * y + 1, 16))
                cs = list(colors)
                if reverse:
                    cs[1:3] = cs[2:0:-1]
                primary = [r((cs[provoking][c] if flat else
                              sum(w * v[c] for w, v in zip(weights, colors))) * 255)
                           for c in range(4)]
                widths = (8, 8, 8, 8) if rgba else (5, 6, 5)
                expected = tuple(r(F(v * ((1 << b) - 1), 255))
                                 for v, b in zip(primary, widths))
            else:
                expected = (0,) * (4 if rgba else 3)
            assert s.read(x, y)[0] == expected, (rgba, reverse, flat, provoking, x, y)
        count += 1
    # Shared diagonal increments stencil once; repeated source references cross blocks.
    s = Scene(70, 66)
    a = [s.vertex(i, x, y) for i, (x, y) in enumerate(((0, 0), (2048, 0),
                                                      (2048, 2048), (0, 2048)))]
    s.set_state(flags=1 << 14, modify={7: 3 << 3})
    entries = [s.item(3, s.state), s.item(0, *a[:3]), s.item(0, a[0], a[2], a[3])]
    for i in range(4):
        s.list(i, entries)
    s.render()
    for y, x in product(range(66), range(70)):
        assert s.read(x, y) == ((255, 0, 0, 255), 0, 1)
    count += 1
    # State switches, masked color, alpha rejection, depth failure/zfail and zpass.
    for packed in (False, True):
        s = Scene(8, 8, packed=packed)
        a = [s.vertex(i, x, y) for i, (x, y) in enumerate(((0, 0), (128, 0), (0, 128)))]
        flags = (1 << 12) | (1 << 13) | (1 << 14) | (7 << 25)
        s.set_state(flags, modify={7: 3 << 3})
        s.set_state(flags | (1 << 11), address=0x400, modify={7: 3 << 3})  # NEVER alpha
        s.set_state((1 << 12) | (1 << 14), address=0x500, modify={7: 3})  # NEVER Z
        entries = [s.item(3, s.state)] + [s.item(0, *a)] * 6
        entries += [s.item(3, 0x400), s.item(0, *a), s.item(3, 0x500), s.item(0, *a)]
        s.list(0, entries)
        s.render()
        maximum = (1 << (24 if packed else 16)) - 1
        for y, x in product(range(8), range(8)):
            expected = ((255, 0, 0, 255), r(F(maximum, 2)), 7) if x + y < 7 else ((0,) * 4, 0, 0)
            assert s.read(x, y) == expected
        count += 1
    for cw, reverse, flat, provoking in product((False, True), (False, True),
                                                (False, True), range(3)):
        s = Scene()
        colors = ((F(1, 16), F(1, 8), F(1, 4), 1),
                  (F(1, 4), F(1, 16), F(1, 8), 1),
                  (F(1, 8), F(1, 4), F(1, 16), 1))
        backs = tuple((1 - c[0], 1 - c[1], 1 - c[2], 1) for c in colors)
        addresses = [s.vertex(i, *p, color=c, back=b) for i, (p, c, b) in
                     enumerate(zip(((0, 0), (128, 0), (0, 128)), colors, backs))]
        indices = [0, 2, 1] if reverse else [0, 1, 2]
        s.set_state((1 << 8) | int(cw) << 9 | int(flat) << 7)
        s.list(0, [s.item(3, s.state), s.item(0, *(addresses[i] for i in indices),
                                            provoking=provoking)])
        s.render()
        selected = colors if (not reverse) == cw else backs
        for y, x in product(range(8), range(8)):
            if x + y >= 7:
                continue
            weights = (1 - F(2 * x + 1, 16) - F(2 * y + 1, 16),
                       F(2 * x + 1, 16), F(2 * y + 1, 16))
            expected = tuple(r(255 * (selected[indices[provoking]][c] if flat else
                                      sum(w * col[c] for w, col in zip(weights, selected))))
                             for c in range(4))
            assert s.read(x, y)[0] == expected, (cw, reverse, flat, provoking, x, y,
                                                 s.read(x, y)[0], expected)
        count += 1
    return count


def test_two_textures():
    count = 0
    for negative, qzero, scissor in product((False, True), repeat=3):
        s = Scene(8, 8)
        # Distinct constant mip colors make a helper-derived level observable.
        for unit, base in enumerate((0x40000, 0x41000)):
            for level, size in enumerate((4, 2, 1)):
                value = ((32 + 64 * level, 71, 129, 255) if unit == 0 else
                         (201, 64 + 32 * level, 19, 255))
                # 4-byte formats fit exactly one block at every level here.
                for y, x in product(range(size), repeat=2):
                    s.ddr.write(base + level * 64 + (y * 4 + x) * 4, bytes(value))
        direction = -1 if negative else 1
        q = 0 if qzero else direction
        vertices = []
        for i, (x, y) in enumerate(((0, 0), (128, 0), (0, 128))):
            u, v = F(x, 16) * direction, F(y, 32) * direction
            vertices.append(s.vertex(i, x, y, color=(F(1, 2),) * 4,
                                      stq=((u, v, q), (-u, v * 2, -2 * direction)),
                                      fog=F(1, 2)))
        t0 = 1 | 4 << 4 | 2 << 7 | 2 << 11 | 2 << 15 | 2 << 19 | 3 << 25
        t1 = t0 & ~(7 << 25) | 5 << 25
        # RGB ADD(TEXTURE, PREVIOUS), alpha REPLACE(PRIMARY).
        combine = 2 | 3 << 8 | 2 << 12
        flags = int(scissor) | 1 << 10
        s.set_state(flags, modify={1: 1 | 1 << 12, 2: 2 | 2 << 12, 5: 0x2b1f1100,
                                   8: t0, 9: 0x40000, 12: t1, 13: 0x41000, 15: combine})
        s.list(0, [s.item(3, s.state), s.item(0, *vertices)])
        s.render()
        # Unit0 spans four base texels (mip2), unit1 spans two (mip1).
        level = 0 if qzero else 2
        rgb0 = (32 + 64 * level, 71, 129)
        rgb1 = (201, 96, 19)
        combined = tuple(min(255, a + b) for a, b in zip(rgb0, rgb1))
        expected = tuple(r(F(a + b, 2)) for a, b in zip(combined, (17, 31, 43))) + (128,)
        for y, x in product(range(8), repeat=2):
            active = x + y < 7 and (not scissor or 1 <= x < 3 and 1 <= y < 3)
            assert s.read(x, y)[0] == (expected if active else (0,) * 4), (x, y, expected)
        count += 1
    return count


def test_pipeline():
    count = 0
    for rgba, packed, logic, write_mask, units in product(
            (False, True), (False, True), (False, True), (0, 5, 15), (F(-1, 2), F(1, 2))):
        s = Scene(rgba=rgba, packed=packed)
        maximum = (1 << (24 if packed else 16)) - 1
        clear = [0xbfff8040, maximum | 7 << 24, 7 | 15 << 3 | 128 | 255 << 8, 0, 0, 0, 0, 0]
        s.put(s.clear_address, clear)
        # Constant dyadic source, quantized once to PRIMARY=(255,128,64,128).
        a = [s.vertex(i, x, y, color=(1, F(1, 2), F(1, 4), F(1, 2)))
             for i, (x, y) in enumerate(((0, 0), (128, 0), (0, 128)))]
        flags = ((1 << 6) | (1 << 11) | (1 << 12) | (1 << 13) | (1 << 14)
                 | (1 << 15) | (int(logic) << 16) | (1 << 17) | write_mask << 18
                 | 7 << 22 | 1 << 25 | 6 << 28)
        stencil_state = 6 | 10 << 3 | 255 << 11 | 0x0f << 19
        s.set_state(modify={0: flags, 4: fp32.pack(units.numerator, -1),
                            6: stencil_state, 7: 5 << 3 | 6 << 6 | 7 << 10})
        s.list(0, [s.item(4, s.clear_address), s.item(3, s.state), s.item(0, *a)])
        s.render()
        widths = (8, 8, 8, 8) if rgba else (5, 6, 5)
        old = tuple(r(F(c * ((1 << b) - 1), 255))
                    for c, b in zip((64, 128, 255, 191), widths))
        dest = old if rgba else tuple(int((format_bits(v, b) * 8)[:8], 2)
                                     for v, b in zip(old, widths)) + (255,)
        primary = (255, 128, 64, 128)
        if logic:
            new = tuple(r(F(c * ((1 << b) - 1), 255)) ^ d
                        for c, d, b in zip(primary, old, widths))
        else:
            new = tuple(r(F(c * 128 + d * 127, 255 * 255) * ((1 << b) - 1))
                        for c, d, b in zip(primary, dest, widths))
        expected_color = tuple(n if write_mask & (1 << i) else d
                               for i, (n, d) in enumerate(zip(new, old)))
        for y, x in product(range(8), repeat=2):
            expected = ((expected_color, r(F(maximum, 2) + units), 8)
                        if x + y < 7 else (old, maximum, 7))
            assert s.read(x, y) == expected, (rgba, packed, logic, write_mask, units, x, y)
        count += 1
    return count


def test_rects():
    count = 0
    for discard, scissor in product((False, True), repeat=2):
        s = Scene(8, 8)
        base = 0x40000
        for y, x in product(range(4), repeat=2):
            s.ddr.write(base + (y * 4 + x) * 4, bytes((40 * x, 40 * y, 7, 255)))
        # RGBA8 4x4, one level, NEAREST, REPLACE.
        t0 = 1 | 4 << 4 | 2 << 7 | 2 << 11 | 3 << 25
        s.set_state(int(scissor), modify={1: 2 | 1 << 12, 2: 6 | 6 << 12, 8: t0, 9: base})
        # Pixel centers 16x+8 in [16, 80): x, y = 1..4; one texel per pixel, s starts at -1
        # texel when discarding so column 1 leaves through the out-of-range rule.
        s0 = -(1 << 16) if discard else 0
        record = [16, 16, 80, 80, fp32.pack(1, -1), 0xff0000ff, int(discard) << 13, 0,
                  s0 & 0xffffffff, 0, 1 << 16, 0, 0, 1 << 16] + [0] * 10
        s.put(0x5000, record)
        s.list(0, [s.item(3, s.state), s.item(5, 0x5000)])
        s.render()
        for y, x in product(range(8), repeat=2):
            u = x - 1 + s0 // 65536
            active = (1 <= x <= 4 and 1 <= y <= 4 and (not scissor or 2 <= x < 8 and 1 <= y < 7)
                      and (not discard or u >= 0))
            expected = (40 * u, 40 * (y - 1), 7, 255) if active else (0,) * 4
            assert s.read(x, y)[0] == expected, (discard, scissor, x, y, s.read(x, y))
        count += 1
    return count


def main():
    counts = {name: test() for name, test in (('perspective_lod', test_perspective),
              ('texture_storage', test_storage), ('clear_load_store', test_clear_load_store),
              ('triangles', test_triangles), ('two_textures', test_two_textures),
              ('pipeline', test_pipeline), ('rects', test_rects))}
    counts['original_probes'], counts['integer_identities'] = test_original_probes()
    print('PASS', counts)


if __name__ == '__main__':
    main()
