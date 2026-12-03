"""Texture axis vectors: model Q8 rounding (persp.texel_q8) plus wrap/mirror taps."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import setup, texture  # noqa: E402


def wrap(index, size, mode):
    if mode == 2:
        index %= 2 * size
        return index if index < size else 2 * size - 1 - index
    return texture.address(index, size, ('REPEAT', 'CLAMP_TO_EDGE')[mode])


def generate(path):
    rng = random.Random(0x7a515)
    cases = []
    for _ in range(6000):
        rect = rng.random() < 0.3
        if rect:
            m = rng.randrange(-(1 << 32), 1 << 32)
            amount = 8 + rng.randrange(0, 11)
            # Small values reach the floor edges: exact multiples, -1, just below zero.
            if rng.random() < 0.3:
                m = rng.randrange(-4096, 4096)
        else:
            m = rng.choice((-1, 1)) * rng.randrange(1 << 17, 1 << 18)
            amount = rng.choice((rng.randrange(-560, 560), rng.randrange(-30, 30)))
        if rng.random() < 0.02:
            m = 0
        linear_size = rng.random() < 0.15
        log2 = rng.randrange(0, 11)
        size = rng.randrange(1, 1025) if linear_size else 1 << log2
        mode = 1 if linear_size else rng.randrange(3)
        filtering = rng.randrange(2)
        cases.append((m, amount, log2, linear_size, size, filtering, mode))
    with path.open('w') as output:
        output.write(f'{len(cases)}\n')
        for m, amount, log2, linear_size, size, filtering, mode in cases:
            q8 = setup.shift(m, amount)
            if filtering:
                integer, fraction = divmod(q8 - 128, 256)
            else:
                integer, fraction = divmod(q8, 256)
            i0, i1 = wrap(integer, size, mode), wrap(integer + 1, size, mode)
            output.write(f'{m & ((1 << 33) - 1):x} {amount & 0x7ff:x} {log2:x} '
                         f'{int(linear_size)} {size - 1:x} {filtering} {mode} '
                         f'{i0:x} {i1:x} {fraction:x}\n')


if __name__ == '__main__':
    generate(Path(sys.argv[1]))
