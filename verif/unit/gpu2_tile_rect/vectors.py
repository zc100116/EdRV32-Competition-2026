"""Rectangle front vectors: pixel-center coverage and exact affine coordinates, spec 2.11."""
from pathlib import Path
import random
import struct
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import persp, pixel, tile


def f32(value):
    return struct.unpack('<I', struct.pack('<f', value))[0]


def expected(cfg, words):
    tx, ty, width, height, enable, sx, sy, sw, sh, depth24, tex1, _ = cfg
    x0, y0, x1, y1 = words[:4]
    # Enumerate at most 64 candidates per axis, directly from the coverage inequalities.
    xs = [x for x in range(tx * 64, tx * 64 + 64)
          if x < width and x0 <= 16 * x + 8 < x1
          and (not enable or sx <= x < sx + sw)]
    ys = [y for y in range(ty * 64, ty * 64 + 64)
          if y < height and y0 <= 16 * y + 8 < y1
          and (not enable or sy <= y < sy + sh)]
    if not xs or not ys:
        return []
    first_x = -((8 - x0) // 16)
    first_y = -((8 - y0) // 16)
    dx, dy = (xs[0] & ~1) - first_x, ys[0] - first_y
    maximum = (1 << (24 if depth24 else 16)) - 1
    z = min(maximum, max(0, pixel.nearest(tile.fp_exact(words[4]) * maximum)))
    head = (6 | ((xs[0] & 63) << 3) | ((ys[0] & 63) << 9)
            | ((xs[-1] & 63) << 15) | ((ys[-1] & 63) << 21)
            | (z << 27) | (words[5] << 51) | ((words[6] & 0x3fff) << 83))
    jobs = []
    for unit in range(1 + tex1):
        s0, t0, dsdx, dtdx, dsdy, dtdy = words[8 + unit * 8:14 + unit * 8]
        s = (s0 + dx * dsdx + dy * dsdy) & ((1 << 33) - 1)
        t = (t0 + dx * dtdx + dy * dtdy) & ((1 << 33) - 1)
        lod = persp.lod_span(max(abs(v) for v in (dsdx, dtdx, dsdy, dtdy))) & 8191
        job = head if unit == 0 else 7
        job |= s << 97 | t << 130
        for offset, value in zip((163, 195, 227, 259), (dsdx, dtdx, dsdy, dtdy)):
            job |= (value & 0xffffffff) << offset
        jobs.append(job | lod << 291)
    return jobs


def generate(output, seed=1):
    rng = random.Random(seed)
    cases = []
    base = [0, 0, 256, 256, 1, 2, 0, 4095, 4095, 1, 1, 0]
    record = [0, 0, 64 * 16, 64 * 16, f32(0.5), 0x12345678, 0x3000, 0]
    record += [0, 0, 65536, 0, 0, 65536, 0, 0] * 2
    # The scissor endpoint exceeds 4095 but its intersection with the tile is nonempty.
    cases.append((base[:], record[:]))
    for scissor in ((0, 2, 4095, 4095), (0, 0, 0, 32), (0, 0, 32, 0), (63, 63, 1, 1)):
        cfg = base[:]
        cfg[5:9] = scissor
        cases.append((cfg, record[:]))
    # Empty records can end while their Z quantization is still shifting. The following
    # record must start from its own FP32 input, not a step of that discarded calculation.
    cfg, rec = base[:], record[:]
    cfg[5:9] = [0, 0, 0, 32]
    cases.append((cfg, rec[:]))
    cfg = base[:]
    cfg[4], cfg[9] = 0, 0
    rec[4] = 0x3f0d9607
    cases.append((cfg, rec))
    for depth24 in (0, 1):
        for z in (0, 1, f32(-1), f32(0.5), f32(1), f32(2)):
            cfg, rec = base[:], record[:]
            cfg[4], cfg[9] = 0, depth24
            rec[0:4] = [9, 8, 41, 40]
            rec[4] = z
            cases.append((cfg, rec))
    # A far negative origin exercises the full offset width with legal small derivatives.
    cfg, rec = base[:], record[:]
    cfg[4] = 0
    rec[:4] = [-(1 << 31), -(1 << 31), 1024, 1024]
    rec[8:14] = [-(1 << 31), (1 << 31) - 1, 1, -1, 1, -1]
    rec[16:22] = [(1 << 31) - 1, -(1 << 31), -1, 1, -1, 1]
    cases.append((cfg, rec))
    for n in range(500):
        width, height = rng.randrange(1, 2049), rng.randrange(1, 2049)
        tx, ty = rng.randrange((width + 63) // 64), rng.randrange((height + 63) // 64)
        ox, oy = tx * 64, ty * 64
        cfg = [tx, ty, width, height, rng.randrange(2), max(0, ox + rng.randrange(-64, 64)),
               max(0, oy + rng.randrange(-64, 64)), rng.randrange(130), rng.randrange(130),
               rng.randrange(2), rng.randrange(2), n % 4]
        x0, y0 = (ox + rng.randrange(-96, 64)) * 16, (oy + rng.randrange(-96, 64)) * 16
        rec = [x0 + rng.randrange(16), y0 + rng.randrange(16),
               x0 + rng.randrange(160) * 16, y0 + rng.randrange(160) * 16,
               f32(rng.uniform(-0.1, 1.1)), rng.getrandbits(32), rng.randrange(4097) | (n % 2 << 13), 0]
        for unit in range(2):
            steps = [rng.randrange(-262144, 262145) for _ in range(4)]
            if n % 8 == 0:
                steps = [0] * 4
            rec += [rng.randrange(-(1 << 30), 1 << 30), rng.randrange(-(1 << 30), 1 << 30)] + steps + [0, 0]
        cases.append((cfg, rec))
    lines = [str(len(cases))]
    for cfg, words in cases:
        jobs = expected(cfg, words)
        beats = [sum((v & 0xffffffff) << (32 * j) for j, v in enumerate(words[i:i + 8]))
                 for i in (0, 8, 16)]
        fields = cfg + beats + [len(jobs)] + jobs + [0] * (2 - len(jobs))
        lines.append(' '.join(f'{v:x}' for v in fields))
    (output / 'vectors.txt').write_text('\n'.join(lines) + '\n')
    return len(cases)
