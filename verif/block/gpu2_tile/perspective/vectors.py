"""Full two-lane perspective/LOD expectations from immutable v2 arithmetic."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import setup, persp
from verif.unit.gpu2_tile_relocate.vectors import large_viewport


def packed(value):
    return ((value.e & 1023) << 19) | ((value.m < 0) << 18) | abs(value.m)


def generate(path):
    rng = random.Random(0x25c01417)
    quads = []
    for index in range(1024):
        raw = [tuple(setup.BF(rng.randrange(-(1 << 61), 1 << 61),
                              rng.randrange(-220, 101)) for _ in range(3))
               for _ in range(4)]
        if index % 17 == 0:
            raw[0] = (*raw[0][:2], setup.BF(0))
        if index % 19 == 0:
            raw = [(*pixel[:2], setup.BF(-(1 << 61), -60)) for pixel in raw]
        quads.append((index % 2 if index >= 512 else 0, index // 2,
                      rng.randrange(9), rng.randrange(9), raw))
    for case in large_viewport():
        raw = [(setup.evaluate(case['plane'], case['origin'], x, y), setup.BF(0),
                setup.BF(1)) for x, y in case['quad']]
        quads.append((0, 0xf000+len(quads), 0, 0, raw))
    with path.open('w') as output:
        output.write(f'{len(quads)}\n')
        for unit, tag, width, height, raw in quads:
            uv = [persp.coordinates(*pixel) for pixel in raw]
            lod = persp.lod(uv, 1 << width, 1 << height)
            output.write(f'{width:x} {height:x} {unit:x} {tag:x} '
                         f'{lod & ((1 << 20)-1):x} ')
            output.write(' '.join(f'{packed(value):x}' for sample in uv for value in sample))
            output.write(' '+' '.join(f'{value.m & ((1 << 62)-1):x} {value.e & 1023:x}'
                                      for pixel in raw for value in pixel)+'\n')
