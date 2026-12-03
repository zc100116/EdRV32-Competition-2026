"""Triangle geometry vectors: random triangles, tiles, targets and scissors -> setup context
(spec 2.6) and raster parameters (spec 2.7, 2.5): clipped quad range and biased edges."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
import importlib.util
from tools.gpu.model.v2.raster import edge, top_left, positive

_spec = importlib.util.spec_from_file_location(
    'setup_attr_vectors', ROOT / 'verif/unit/gpu2_tile_setup_attr/vectors.py')
_attr = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_attr)
context = _attr.context


def triangle(rng):
    while True:
        base = (rng.randrange(0, 60000), rng.randrange(0, 40000))
        span = 1 << rng.randrange(3, 17)
        v = [(base[0] + rng.randrange(-span, span), base[1] + rng.randrange(-span, span))
             for _ in range(3)]
        if edge(*v) and all(abs(p[k] - q[k]) < (1 << 17) for p in v for q in v for k in (0, 1)):
            return v


def generate(output, seed, count):
    rng = random.Random(seed)
    lines = []
    for _ in range(count):
        v = triangle(rng)
        xs = [p[0] for p in v]
        ys = [p[1] for p in v]
        bx0, bx1 = (min(xs) - 8 + 15) // 16, (max(xs) - 8) // 16
        by0, by1 = (min(ys) - 8 + 15) // 16, (max(ys) - 8) // 16
        if rng.randrange(10):
            tx = max(0, min(4095 - 63, (rng.randrange(bx0, bx1 + 1) if bx1 >= bx0 else bx0)))
            ty = max(0, min(4095 - 63, (rng.randrange(by0, by1 + 1) if by1 >= by0 else by0)))
            tile = (tx // 64 * 64, ty // 64 * 64)
        else:
            tile = (rng.randrange(64) * 64, rng.randrange(64) * 64)
        target = (4095, 4095) if rng.randrange(10) < 7 else (rng.randrange(1, 4096),
                                                              rng.randrange(1, 4096))
        scissor = (rng.randrange(4096), rng.randrange(4096), rng.randrange(1, 4096),
                   rng.randrange(1, 4096)) if rng.randrange(10) < 3 else None
        cx0 = max(bx0, tile[0], scissor[0] if scissor else tile[0])
        cx1 = min(bx1, tile[0] + 63, target[0] - 1,
                  scissor[0] + scissor[2] - 1 if scissor else tile[0] + 63)
        cy0 = max(by0, tile[1], scissor[1] if scissor else tile[1])
        cy1 = min(by1, tile[1] + 63, target[1] - 1,
                  scissor[1] + scissor[3] - 1 if scissor else tile[1] + 63)
        empty = cx0 > cx1 or cy0 > cy1
        fields = [*(c & 0xffffffff for p in v for c in p), tile[0], tile[1], *target,
                  1 if scissor else 0, *(scissor or (0, 0, 1, 1)), 1 if empty else 0]
        if not empty:
            qx0, qy0 = (cx0 - tile[0]) >> 1, (cy0 - tile[1]) >> 1
            _, ctx, _ = context(v, tile, qx0, qy0)
            px, py = 16 * (tile[0] + 2 * qx0) + 8, 16 * (tile[1] + 2 * qy0) + 8
            a, b, c = positive(v)
            edges = []
            for p, q in ((a, b), (b, c), (c, a)):
                e = edge(p, q, (px, py)) - (0 if top_left(p, q) else 1)
                edges += [e & ((1 << 37) - 1), (-16 * (q[1] - p[1])) & 0x3fffff,
                          (16 * (q[0] - p[0])) & 0x3fffff]
            fields += [1 if edge(*v) < 0 else 0]
            fields += [ctx[k] & 0x3ffff for k in ('dx1', 'dy1', 'dx2', 'dy2')]
            fields += [ctx['inv_m'], ctx['inv_e'] & 0xfff, 1 if ctx['ox'] < 0 else 0,
                       abs(ctx['ox']), 1 if ctx['oy'] < 0 else 0, abs(ctx['oy']),
                       ctx['rx_tex'], ctx['ry_tex'], ctx['rx_fix'], ctx['ry_fix'], qx0, qy0,
                       (cx1 - tile[0]) >> 1, (cy1 - tile[1]) >> 1, cx0 - tile[0],
                       cy0 - tile[1], cx1 - tile[0], cy1 - tile[1]] + edges
        lines.append(' '.join(f'{f:x}' for f in fields))
    (output / 'vectors.txt').write_text(f'{count}\n' + '\n'.join(lines) + '\n')
    return count
