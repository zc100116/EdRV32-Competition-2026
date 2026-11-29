"""Expected taps/weights from the immutable v2 texture model, not from RTL."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import texture


def packed(color):
    return sum(value << (channel*8) for channel, value in enumerate(color))


def generate(directory):
    rng = random.Random(0x208)
    fractions = [(x, y) for x in (0, 1, 127, 128, 129, 254, 255)
                 for y in (0, 1, 127, 128, 129, 254, 255)]
    fractions += [(rng.randrange(256), rng.randrange(256)) for _ in range(4096)]
    # An fx=fy=0 operation is nearest; fy=0 is also exact mip interpolation.
    fractions += [(x, 0) for x in range(256)]
    with (directory / 'filter.txt').open('w') as output:
        output.write(f'{len(fractions)}\n')
        for fx, fy in fractions:
            taps = [tuple(rng.randrange(256) for _ in range(4)) for _ in range(4)]
            image = (taps[:2], taps[2:])
            expected = texture.filter_level(image, fx+128, fy+128,
                                            'LINEAR', 'REPEAT', 'REPEAT')
            output.write(' '.join(f'{v:x}' for v in
                                 (*map(packed, taps), fx, fy, packed(expected))) + '\n')
    formats = texture.FORMATS
    with (directory / 'decode.txt').open('w') as output:
        output.write(f'{8*256*5}\n')
        for fmt, name in enumerate(formats):
            for _ in range(256):
                bits = texture.BYTES[fmt]*8
                raw = rng.randrange(1 << bits)
                value = (tuple(raw >> (8*k) & 255 for k in range(3)) if fmt == 1
                         else tuple(raw >> (8*k) & 255 for k in range(4)) if fmt == 0
                         else raw)
                r, g, b, a = texture.decode(name, value)
                # ES 1.1 table 3.14: A, L, LA, RGB, RGBA respectively.
                expanded = ((0, 0, 0, a), (r, r, r, 255), (r, r, r, a),
                            (r, g, b, 255), (r, g, b, a))
                for base, expected in enumerate(expanded):
                    output.write(f'{fmt:x} {base:x} {raw:x} {packed(expected):x}\n')
    lods = (-524288, -257, -1, 0, 1, 127, 128, 129, 255, 256,
            383, 384, 385, 511, 512, 513, 2047, 2048, 2049, 524287)
    with (directory / 'mip.txt').open('w') as output:
        output.write(f'{6*2*9*len(lods)}\n')
        for minimum in range(6):
            for maximum in range(2):
                for last in range(9):
                    levels = [tuple(tuple(tuple(rng.randrange(256) for _ in range(4))
                                          for _ in range(2)) for _ in range(2))
                              for _ in range(last+1)]
                    coordinates = [(217, 319)] * (last+1)
                    taps = [packed(texture.filter_level(image, 217, 319, method,
                                                        'REPEAT', 'REPEAT'))
                            for method in ('NEAREST', 'LINEAR') for image in levels]
                    # Pad each method's nine-entry bank for straightforward TB indexing.
                    banks = taps[:last+1] + [0]*(8-last) + taps[last+1:] + [0]*(8-last)
                    for lod in lods:
                        expected = texture.sample(levels, coordinates, lod,
                            ('NEAREST', 'LINEAR', 'NEAREST_MIPMAP_NEAREST',
                             'LINEAR_MIPMAP_NEAREST', 'NEAREST_MIPMAP_LINEAR',
                             'LINEAR_MIPMAP_LINEAR')[minimum],
                            ('NEAREST', 'LINEAR')[maximum], 'REPEAT', 'REPEAT')
                        values = (lod & ((1 << 20)-1), minimum, maximum, last,
                                  *banks, packed(expected))
                        output.write(' '.join(f'{v:x}' for v in values) + '\n')


if __name__ == '__main__':
    generate(Path(sys.argv[1]))
