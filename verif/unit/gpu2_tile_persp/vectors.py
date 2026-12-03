"""Perspective unit vectors: random signed62 plane values and exponents -> model coordinates."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import persp
from tools.gpu.model.v2.setup import BF


def value(rng):
    """Signed62 value with a random bit length, including zero and exact powers of two."""
    kind = rng.randrange(10)
    if kind == 0:
        return 0
    length = rng.randrange(1, 62)
    if kind == 1:
        m = 1 << (length - 1)
    elif kind == 2:
        m = (1 << length) - 1
    else:
        m = rng.getrandbits(length) | (1 << (length - 1))
    if length == 61 and rng.randrange(2):
        m = (1 << 61) - rng.randrange(1, 1 << 20)
    return -m if rng.randrange(2) else m


def word(m, e):
    mag = abs(m.m)
    return (1 if m.m < 0 else 0), mag, e & 0xfff


def generate(output, seed, count):
    rng = random.Random(seed)
    lines = []
    for _ in range(count):
        planes = [(value(rng), rng.randrange(-512, 512)) for _ in range(3)]
        u, v = persp.coordinates(*(BF(m, e) for m, e in planes))
        fields = []
        for m, e in planes:
            fields += [m & ((1 << 62) - 1), e & 0x3ff]
        for c in (u, v):
            fields += [1 if c.m < 0 else 0, abs(c.m), c.e & 0xfff]
        lines.append(' '.join(f'{f:x}' for f in fields))
    (output / 'vectors.txt').write_text(f'{count}\n' + '\n'.join(lines) + '\n')
    return count
