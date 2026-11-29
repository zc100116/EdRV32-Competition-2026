"""Final trilinear weights from immutable texture.sample, all 256 fractions."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import texture


def rgba(word):
    return tuple(word >> (8*i) & 255 for i in range(4))


def generate(path):
    rng = random.Random(0x8b1e4)
    colors = (0, 0xffffffff, 0x7f0180fe, 0xfe80017f, 0x01010101, 0x80808080)
    values = [(a, b, fraction) for a in colors for b in colors for fraction in range(256)]
    values += [(rng.getrandbits(32), rng.getrandbits(32), rng.randrange(256))
               for _ in range(4096)]
    with path.open('w') as output:
        output.write(f'{len(values)}\n')
        for a, b, fraction in values:
            aa, bb = rgba(a), rgba(b)
            levels = (((aa, aa),), ((bb,),))
            result = texture.sample(levels, ((0, 0), (0, 0)), fraction,
                                    'NEAREST_MIPMAP_LINEAR', 'NEAREST', 'REPEAT', 'REPEAT')
            expected = sum(value << (8*i) for i, value in enumerate(result))
            output.write(f'{a:x} {b:x} {fraction:x} {expected:x}\n')
