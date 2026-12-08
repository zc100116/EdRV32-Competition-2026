"""FP32 FMA vectors: random words, special values, subnormals, cancellation, overflow edges.
Expectations from the Python v2 model (fp32.fma; ADD/MUL issued as FMA forms)."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import fp32 as f

SPECIAL = [0x00000000, 0x80000000, 0x3f800000, 0xbf800000, 0x7f800000, 0xff800000,
           0x7fc00000, 0xffc00001, 0x7f800001, 0x00000001, 0x80000001, 0x007fffff,
           0x00800000, 0x7f7fffff, 0xff7fffff, 0x33800000, 0x34000000, 0x4b800000]


def word(rng):
    kind = rng.random()
    if kind < 0.08:
        return rng.choice(SPECIAL)
    if kind < 0.20:
        # Subnormal or near the minimum normal.
        return (rng.getrandbits(1) << 31) | rng.getrandbits(24) & 0x00ffffff
    if kind < 0.30:
        # Large: near overflow.
        return (rng.getrandbits(1) << 31) | (rng.randint(0xf0, 0xfe) << 23) | rng.getrandbits(23)
    if kind < 0.55:
        # Exponent near 1.0 so products and addends interact.
        return (rng.getrandbits(1) << 31) | (rng.randint(110, 145) << 23) | rng.getrandbits(23)
    return rng.getrandbits(32)


def generate(path, seed, count):
    rng = random.Random(seed)
    lines = []
    for _ in range(count):
        a = word(rng)
        b = word(rng)
        c = word(rng)
        form = rng.random()
        if form < 0.15:
            b = 0x3f800000              # ADD
        elif form < 0.30:
            c = ((a ^ b) >> 31) << 31   # MUL
        elif form < 0.45:
            # Cancellation: c close to -(a*b).
            p = f.mul(a, b)
            c = (p ^ 0x80000000) ^ rng.choice([0, 1, 2, 3, 0x10])
        lines.append('%08x %08x %08x %08x' % (a, b, c, f.fma(a, b, c)))
    Path(path).write_text('%d\n' % count + '\n'.join(lines) + '\n')
    return count
