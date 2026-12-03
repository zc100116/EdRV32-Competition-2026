"""LOD unit vectors: random quads of N18 coordinates -> model persp.lod, saturated to 13 bits."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import persp
from tools.gpu.model.v2.setup import BF


def coordinate(rng, base):
    kind = rng.randrange(8)
    if kind == 0:
        return BF(0)
    if kind < 5 and base.m:
        # Near the base: small real delta, then N18 as persp would produce.
        delta = rng.randrange(-(1 << rng.randrange(1, 30)), 1 << rng.randrange(1, 30))
        return persp.normal(base.m * (1 << 20) + delta, base.e - 20)
    m = rng.randrange(1 << 17, 1 << 18) * rng.choice((1, -1))
    return BF(m, rng.randrange(-30, -8) if rng.randrange(5) else rng.randrange(-60, 20))


def generate(output, seed, count):
    rng = random.Random(seed)
    lines = []
    for _ in range(count):
        base = (coordinate(rng, BF(0)), coordinate(rng, BF(0)))
        quad = [tuple(coordinate(rng, b) for b in base) for _ in range(4)]
        if rng.randrange(6) == 0:
            quad = [quad[0]] * 4
        lw, lh = rng.randrange(11), rng.randrange(11)
        lod = min(4095, max(-4096, persp.lod(quad, 1 << lw, 1 << lh)))
        fields = [lw, lh, lod & 0x1fff]
        for u, v in quad:
            for c in (u, v):
                fields += [1 if c.m < 0 else 0, abs(c.m), c.e & 0xfff]
        lines.append(' '.join(f'{f:x}' for f in fields))
    (output / 'vectors.txt').write_text(f'{count}\n' + '\n'.join(lines) + '\n')
    return count
