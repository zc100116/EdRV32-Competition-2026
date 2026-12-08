"""Attribute fetch vectors: random draw states (used attributes, address, stride, component
count) and miss indices; expected engine attribute rows by the model rule (geometry.draw
fetch: components from base + index * stride, missing ones (0, 0, 0, 1)), 32-bit addresses.
"""
from pathlib import Path
import random

MEM_BASE = 0x20000000
MEM_BYTES = 65536
ONE = 0x3f800000


def generate(directory, seed, draws):
    rng = random.Random(seed)
    memory = [rng.getrandbits(32) for _ in range(MEM_BYTES // 4)]
    draw_lines = []
    miss_lines = []
    total = 0
    for _ in range(draws):
        used = rng.choice((0, 1, 3, 0x1b, 0x3f, rng.randrange(64)))
        strides = [rng.choice((0, 4, 8, 12, 16, 20, 32, 64, 252, 4 * rng.randrange(64)))
                   for _ in range(6)]
        comps = [rng.randrange(4) for _ in range(6)]
        top = max(strides)
        limit = 32768 // top if top else 1 << 32
        far = rng.random() < 0.2
        origin = rng.randrange(1 << 32) if far else 0
        bases = []
        for k in range(6):
            offset = 4 * rng.randrange(8192 - 4)
            bases.append((MEM_BASE + offset - origin * strides[k]) % (1 << 32))
        n = rng.choice((1, 5, rng.randrange(10, 200)))
        pattern = rng.randrange(3)
        indices = []
        for i in range(n):
            if pattern == 0:
                step = i
            elif pattern == 1:
                step = rng.randrange(min(limit, 1 << 16))
            else:
                step = (i // 3 + rng.randrange(2)) % min(limit, 1 << 16)
            indices.append((origin + step % limit) % (1 << 32))
        draw_lines.append('%02x %s %s %s %x' % (
            used, ' '.join('%08x' % b for b in bases), ' '.join('%02x' % s for s in strides),
            ' '.join('%x' % c for c in comps), n))
        for index in indices:
            rows = []
            for k in range(6):
                values = [0, 0, 0, ONE]
                address = (bases[k] + index * strides[k]) % (1 << 32)
                for j in range(comps[k] + 1):
                    values[j] = memory[(address - MEM_BASE) // 4 + j]
                rows.append(''.join('%08x' % x for x in reversed(values)))
            miss_lines.append('%08x %s' % (index, ' '.join(rows)))
        total += n
    directory.mkdir(parents=True, exist_ok=True)
    (directory / 'mem.txt').write_text(''.join('%08x\n' % x for x in memory))
    (directory / 'draws.txt').write_text('\n'.join(draw_lines) + '\n')
    (directory / 'misses.txt').write_text('\n'.join(miss_lines) + '\n')
    (directory / 'counts.txt').write_text('%d %d\n' % (draws, total))
    return draws, total
