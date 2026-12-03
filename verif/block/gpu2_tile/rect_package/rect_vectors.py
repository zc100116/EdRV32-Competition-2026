"""vectors.py — gpu-v2 v0.44 §§2.11/7, RC06–RC08; host, no clock domain.
Build small DDR lists and exact external fragment expectations, independently of RTL.
Reuse the existing package triangle oracle and the Python numeric/sampler models.
"""
from collections import Counter
from pathlib import Path
import struct
import sys

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'package'))
from tools.gpu.model.v2 import ddr, persp, pixel, texture, tile
from vectors import triangle_packets


def fp(value):
    return int.from_bytes(struct.pack('<f', value), 'little')


def pack(values):
    return struct.pack('<' + 'I' * len(values), *(v & 0xffffffff for v in values))


def rgba(channels):
    return sum(v << (8 * c) for c, v in enumerate(channels))


def rect_pixels(memory, address, state, origin, width, height, bits):
    """Pixel-center inequalities and integer affine math from §2.11.
    Return only defined, valid-lane fields; no internal job encoding is involved.
    """
    w = tile.words(memory, address, 24)
    x0, y0, x1, y1 = (tile.signed32(v) for v in w[:4])
    xs, ys = -((8 - x0) // 16), -((8 - y0) // 16)
    maximum = (1 << bits) - 1
    depth = min(maximum, max(0, pixel.nearest(tile.fp_exact(w[4]) * maximum)))
    fog = w[6] & 8191 if state.flags & 1024 else 0
    units = {}
    for unit, t in enumerate(state.textures):
        if t.enabled:
            affine = tuple(tile.signed32(v) for v in w[8 + unit * 8:14 + unit * 8])
            images = texture.read_levels(memory, t.base, t.width, t.height, t.format, t.count)
            units[unit] = (affine, images, persp.lod_span(max(map(abs, affine[2:]))))
    result = []
    for y in range(origin[1], min(origin[1] + 64, height)):
        for x in range(origin[0], min(origin[0] + 64, width)):
            if not (x0 <= 16 * x + 8 < x1 and y0 <= 16 * y + 8 < y1):
                continue
            if state.flags & 1 and not tile.inside(state.scissor, x, y):
                continue
            texels = [0, 0]
            dropped = False
            for unit, (a, images, lod) in units.items():
                t = state.textures[unit]
                s = a[0] + (x - xs) * a[2] + (y - ys) * a[4]
                tt = a[1] + (x - xs) * a[3] + (y - ys) * a[5]
                if unit == 0 and w[6] & 8192 and not (
                        0 <= s < t.width * 65536 and 0 <= tt < t.height * 65536):
                    dropped = True
                    break
                coords = [(s >> (8 + k), tt >> (8 + k)) for k in range(t.count)]
                texels[unit] = rgba(texture.sample(images, coords, lod, t.minimum, t.maximum,
                                                   t.wrap_s, t.wrap_t))
            if not dropped:
                result.append((x - origin[0], y - origin[1], depth, w[5], *texels, fog, 255))
    return result


def triangle_pixels(memory, addresses, provoking, state, origin, width, height, bits):
    result = []
    for p in triangle_packets(memory, addresses, provoking, state, origin, width, height, bits):
        for lane in range(2):
            if p[1] & (1 << lane):
                result.append(tuple((p[field] >> (lane * size)) & ((1 << size) - 1)
                                    for field, size in ((2, 6), (3, 6), (4, 24), (5, 32),
                                                        (6, 32), (7, 32), (8, 13), (9, 8))))
    return result


def generate(output):
    memory = ddr.Ddr()
    state_next, rect_next, list_next = 0x1000, 0x4000, 0x2000
    jobs = []
    groups = []
    labels = []

    def image(base, seed):
        # 8x8 RGBA8: distinct axes, fractional filtering and host invalidation are visible.
        for y in range(8):
            for x in range(8):
                color = ((31 * x + 7 * y + seed) & 255,
                         (11 * x + 43 * y + seed * 3) & 255,
                         (59 * x + 13 * y + seed * 5) & 255,
                         (19 * x + 23 * y + 127) & 255)
                address = texture.texel_address(base, 8, 8, 'RGBA8', 0, x, y)
                memory.write(address, bytes(color))

    image(0x10000, 3)
    image(0x11000, 17)

    def state(flags=0, filters=(None, None), scissor=(0, 0, 70, 66)):
        nonlocal state_next
        address = state_next
        state_next += 128
        w = [0] * 32
        w[0] = flags
        w[1] = scissor[0] | scissor[1] << 12
        w[2] = scissor[2] | scissor[3] << 12
        # Enabled PolygonOffset must not affect a rectangle's constant Z.
        w[3:5] = [fp(2), fp(5)]
        for unit, filtering in enumerate(filters):
            if filtering is not None:
                w[8 + 4 * unit] = (1 | 4 << 4 | 3 << 7 | 3 << 11 |
                                  filtering << 19 | filtering << 22)
                w[9 + 4 * unit] = 0x10000 + unit * 0x1000
        memory.write(address, pack(w))
        return (3, (address, 0, 0), 0)

    def rect(box, z=.5, primary=0x7f39a6e1, fog=0, affine0=(0,) * 6,
             affine1=(0,) * 6, discard=False):
        nonlocal rect_next
        address = rect_next
        rect_next += 128
        w = [*box, fp(z), primary, fog | int(discard) << 13, 0,
             *affine0, 0, 0, *affine1, 0, 0]
        memory.write(address, pack(w))
        return (5, (address, 0, 0), 0)

    def submit(label, entries, tx=0, ty=0, width=70, height=66, depth24=0, period=0):
        nonlocal list_next
        # Leave room for the target's complete first-block array; test this tile only.
        base = list_next
        first_count = ((width + 63) // 64) * ((height + 63) // 64)
        list_next += first_count * 64
        address = base + 64 * (ty * ((width + 63) // 64) + tx)
        for start in range(0, len(entries), 5):
            block = entries[start:start + 5]
            following = list_next if start + 5 < len(entries) else 0
            if following:
                list_next += 64
            words = [0] * 16
            for i, (kind, addresses, provoking) in enumerate(block):
                words[3 * i:3 * i + 3] = [a >> 5 for a in addresses]
                words[3 * i] |= kind << 27 | provoking << 30
            words[15] = len(block) << 26 | following >> 6
            memory.write(address, pack(words))
            address = following
        jobs.append((0, tx, ty, base, width, height, depth24, period))
        labels.append(label)

    plain = state()
    constant = state(64 | 1024 | 128 | 256 | 512)
    # Half-open centers at exact and just-over boundaries; odd head and even tail.
    odd = rect((16, 48, 96, 128), fog=4096)
    center = rect((8, 8, 24, 24), z=-.25, primary=0x10203040)
    fractional = rect((9, -17, 41, 25), z=1.25, primary=0xfedcba98, fog=1234)
    empty = rect((64, 64, 64, 96))
    submit('RC06 constants D16', [constant, odd, center, fractional, empty])
    submit('RC06 constants D24', [constant, odd, center, fractional, empty], depth24=1)

    clipped = state(1 | 1024, scissor=(63, 63, 7, 3))
    cross = rect((61 * 16 + 9, 61 * 16, 72 * 16, 69 * 16), fog=2049)
    for ty in range(2):
        for tx in range(2):
            submit(f'RC06 cross/scissor {tx},{ty}', [clipped, cross], tx, ty, depth24=1)

    nearest = state(filters=(0, None))
    linear = state(1024, filters=(1, None))
    dual = state(1024, filters=(1, 0))
    affine = rect((16, 16, 144, 112), affine0=(-16384, 180224, 49152, 16384, -32768, 65536))
    cut = rect((16, 48, 320, 336), fog=3073, discard=True,
               affine0=(-32768, -16384, 32768, 16384, -16384, 32768))
    both = rect((-24, 24, 120, 104), z=.125, fog=17,
                affine0=(229376, -65536, -98304, 32768, 16384, 49152),
                affine1=(-147456, 114688, 32768, -16384, -49152, 32768))
    submit('RC06 NEAREST affine', [nearest, affine])
    submit('RC06 LINEAR discard', [linear, cut], depth24=1)
    submit('RC06 dual affine', [dual, both], depth24=1)

    # One small triangle before and after a rectangle under changing STATE.
    addresses = (0x8000, 0x8040, 0x8080)
    for i, (address, xy) in enumerate(zip(addresses, ((16, 16), (112, 16), (16, 112)))):
        words = [*xy, fp(.25 + i * .125), fp(1), fp(.125), fp(.25), fp(1),
                 0, 0, 0, fp(.25), fp(.5), fp(.75), fp(1), 0, 0]
        memory.write(address, pack(words))
    tri = (0, addresses, 0)
    clear = (4, (0x1800, 0, 0), 0)
    memory.write(0x1800, pack([0xff123456, 0x7fff, 7, 0, 70 | 66 << 12, 0, 0, 0]))
    mixed = [nearest, tri, affine, clear, constant, odd, plain, tri, nearest, affine]
    submit('RC07 mixed before INVALIDATE', mixed)
    jobs.append((1, 0, 0, 0, 0, 0, 0, 0))
    labels.append('RC07 host update / INVALIDATE')
    submit('RC07 mixed after INVALIDATE', mixed, depth24=1)

    warm = rect((0, 0, 128, 128), affine0=(32768, 32768, 65536, 0, 0, 65536))
    full = rect((0, 0, 1024, 1024), affine0=(32768, 32768, 65536, 0, 0, 65536))
    submit('RC08 warm all 8x8 texels', [nearest, warm], width=64, height=64)
    submit('RC08 NEAREST', [nearest, full], width=64, height=64, period=1)
    submit('RC08 LINEAR', [linear, full], width=64, height=64, period=2)

    initial = memory.read(0, 0x20000)
    counts = Counter()
    for job, label in zip(jobs, labels):
        kind, tx, ty, base, width, height, depth24, period = job
        if kind:
            # Exactly the host update performed by the SV BFM before invalidating.
            data = tile.words(memory, 0x10000, 64)
            memory.write(0x10000, pack([v ^ 0x00ff55aa for v in data]))
            continue
        origin = (tx * 64, ty * 64)
        address = base + 64 * (ty * ((width + 63) // 64) + tx)
        active = None
        while address:
            words = tile.words(memory, address, 16)
            for i in range(words[15] >> 26 & 7):
                item = words[3 * i:3 * i + 3]
                k = item[0] >> 27 & 7
                addrs = tuple((v & ((1 << 27) - 1)) << 5 for v in item)
                if k in (3, 4):
                    groups.append((1 if k == 3 else 2, addrs[0], []))
                    if k == 3:
                        active = tile.read_state(memory, addrs[0], 'RGBA8')
                else:
                    pixels = (rect_pixels(memory, addrs[0], active, origin, width, height,
                                          24 if depth24 else 16) if k == 5 else
                              triangle_pixels(memory, addrs, item[0] >> 30, active, origin,
                                              width, height, 24 if depth24 else 16))
                    if pixels:
                        groups.append((0, 0, pixels))
                    counts[label] += len(pixels)
            address = (words[15] & ((1 << 26) - 1)) << 6
        groups.append((3, 0, []))
        if period:
            assert counts[label] == 4096, (label, counts[label])
    output.mkdir(parents=True, exist_ok=True)
    with (output / 'vectors.txt').open('w') as stream:
        stream.write(f'{len(jobs)} {len(groups)}\n')
        for job in jobs:
            stream.write(' '.join(f'{v:x}' for v in job) + '\n')
        for kind, address, pixels in groups:
            stream.write(f'{kind:x} {address:x} {len(pixels):x}\n')
            for p in pixels:
                stream.write(' '.join(f'{v:x}' for v in p) + '\n')
    (output / 'memory.hex').write_text(''.join(f'{v:08x}\n' for v in
                                             struct.unpack('<32768I', initial)))
    for label, count in counts.items():
        print(f'{label}: {count} pixels')
    print(f'fixtures: {len(jobs)} jobs, {len(groups)} ordered groups, '
          f'{sum(counts.values())} pixels')


if __name__ == '__main__':
    generate(ROOT / 'build/grt/rect_package')
