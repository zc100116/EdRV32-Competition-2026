"""v0.30 exact relocation and the two legal 4096-viewport accumulation cases."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import setup


def large_viewport():
    cases = (
        (((-24576, -24576), (40960, -24576), (-24576, 40960)),
         (0, 0x3f7fffff, 0x3f7fffff), ((1022, 0), (1023, 0), (1022, 1), (1023, 1))),
        (((-48144, 9200), (17392, -56336), (17392, 9200)),
         (0x3f01ec7c, 0x3f01ec7c, 0x3f7fffff),
         ((1086, 574), (1087, 574), (1086, 575), (1087, 575))),
    )
    result = []
    for vertices, words, quad in cases:
        source = setup.source48(vertices, tuple(setup.from_fp32(word) for word in words))
        anchor = setup.anchor(vertices)
        origin = quad[0][0]//64*64, quad[0][1]//64*64
        plane = setup.relocate(source, anchor, origin)
        result.append(dict(source=source, anchor=anchor, origin=origin, plane=plane, quad=quad))
    return result


def generate(path):
    rng = random.Random(0x6277)
    m = (1 << 47)-1
    coefficients = ((0, 0, 0), (m, m, m), (-m, -m, -m), (m, -m, m),
                    (-m, m, -m), (1, -1, 1), (-(1 << 47), -(1 << 47), -(1 << 47)))
    deltas = (0, 1, 31, 32, 63, 64, 65, 127)
    rows = [(s, gx, gy, dx, dy, 63, 63) for s, gx, gy in coefficients
            for dx in deltas for dy in deltas]
    rows += [(*(rng.randrange(-(1 << 47), 1 << 47) for _ in range(3)),
              rng.randrange(128), rng.randrange(128), rng.randrange(64), rng.randrange(64))
             for _ in range(4096)]
    for case in large_viewport():
        s, gx, gy, _ = case['source']
        dx = (case['origin'][0]-case['anchor'][0])//64
        dy = (case['origin'][1]-case['anchor'][1])//64
        rows.extend((s, gx, gy, dx, dy, x-case['origin'][0], y-case['origin'][1])
                    for x, y in case['quad'])
    with path.open('w') as output:
        output.write(f'{len(rows)}\n')
        for s, gx, gy, dx, dy, x, y in rows:
            plane = setup.relocate((s, gx, gy, 0), (0, 0), (dx*64, dy*64))
            pixel = setup.evaluate(plane, (dx*64, dy*64), dx*64+x, dy*64+y).m
            if not all(-(1 << 61) <= v < 1 << 61 for v in (plane[0], pixel)):
                raise ValueError('signed62 contract exceeded by generated coefficient case')
            values = (s & ((1 << 48)-1), gx & ((1 << 48)-1), gy & ((1 << 48)-1),
                      dx, dy, x, y, plane[0] & ((1 << 62)-1), pixel & ((1 << 62)-1))
            output.write(' '.join(f'{value:x}' for value in values)+'\n')
