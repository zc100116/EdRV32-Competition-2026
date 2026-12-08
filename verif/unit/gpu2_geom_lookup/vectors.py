"""Index lookup vectors: random DRAW_ARRAYS/DRAW_ELEMENTS; expected misses and primitive
vertices from the Python v2 model (geometry.assemble, 64-entry FIFO index cache per draw).
Misses are numbered across draws; miss m uses output slot m mod 128.
"""
from collections import OrderedDict
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import geometry as g  # noqa: E402

INDEX_BASE = 0x10000000
BEATS = 4096


def generate(directory, seed, count, big):
    rng = random.Random(seed)
    memory = bytearray(BEATS * 32)
    used = 0
    draws = []
    for _ in range(count):
        kind = rng.randrange(7)
        n = rng.choice((0, 1, 2, 3, 4, 5, rng.randrange(6, 40), rng.randrange(40, 400)))
        if rng.random() < 0.5 and used + 2 * n + 64 < len(memory) - 4096:
            start = used + 2 * rng.randrange(16)
            span = rng.choice((4, 30, 70, 300, 65536))
            low = rng.randrange(65536 - min(span, 65535))
            values = [low + rng.randrange(span) if rng.random() < 0.7 else
                      low + (i % span) for i in range(n)]
            for i, x in enumerate(values):
                memory[start + 2 * i:start + 2 * i + 2] = x.to_bytes(2, 'little')
            used = start + 2 * n
            draws.append((kind, 1, INDEX_BASE + start, 0, values))
        else:
            first = rng.choice((0, rng.randrange(1 << 16), rng.randrange(1 << 31)))
            draws.append((kind, 0, 0, first, list(range(first, first + n))))
    # Window stress: every fourth triangle's first vertex hits the oldest cache entry and its
    # other two miss (a reference 66 misses back); the rest miss three times.
    for _ in range(3):
        cache = OrderedDict()
        values = []
        fresh = rng.randrange(1000)
        for t in range(200):
            tri = ([next(iter(cache))] if len(cache) == 64 and t % 4 == 0 else
                   [fresh + 3 * t + 2])
            tri += [fresh + 3 * t, fresh + 3 * t + 1]
            for x in tri:
                if x not in cache:
                    if len(cache) == 64:
                        cache.popitem(last=False)
                    cache[x] = 1
            values += tri
        start = used + 2 * rng.randrange(16)
        for i, x in enumerate(values):
            memory[start + 2 * i:start + 2 * i + 2] = x.to_bytes(2, 'little')
        used = start + 2 * len(values)
        draws.insert(rng.randrange(len(draws) + 1), (4, 1, INDEX_BASE + start, 0, values))
    if big:
        # ARRAYS positions 0 and 65536 share the low 16 index bits.
        draws.append((6, 0, 0, 5, list(range(5, 5 + 65600))))
        draws.append((2, 0, 0, 0x30000, list(range(0x30000, 0x30000 + 65540))))
    misses = []
    prims = []
    for kind, _, _, _, indices in draws:
        cache = OrderedDict()
        for positions, _ in g.assemble(kind, len(indices)):
            refs = []
            for i in positions:
                index = indices[i]
                if index not in cache:
                    if len(cache) == 64:
                        cache.popitem(last=False)
                    cache[index] = len(misses)
                    misses.append(index)
                refs.append(cache[index])
            prims.append(refs)
    directory.mkdir(parents=True, exist_ok=True)
    (directory / 'draws.txt').write_text(''.join(
        '%x %x %08x %08x %08x\n' % (k, x, b, f, len(i)) for k, x, b, f, i in draws))
    (directory / 'beats.txt').write_text(''.join(
        memory[32 * b:32 * b + 32][::-1].hex() + '\n' for b in range(BEATS)))
    (directory / 'misses.txt').write_text(''.join('%08x\n' % x for x in misses))
    (directory / 'prims.txt').write_text(''.join(
        '%x %x %x %x\n' % (len(r), *(r + [0] * (3 - len(r)))) for r in prims))
    (directory / 'counts.txt').write_text('%d %d %d\n' % (len(draws), len(misses), len(prims)))
    return len(draws), len(misses), len(prims)
