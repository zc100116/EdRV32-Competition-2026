"""Full signed product and exponent expectations for direct scratch writes."""
from pathlib import Path
import random


def generate(path):
    rng = random.Random(0x493306)
    left = (0, 1, -1, -(1 << 48), (1 << 48)-1, 1 << 24, -(1 << 24))
    right = (0, 1, -1, -(1 << 32), (1 << 32)-1, 1 << 16, -(1 << 16))
    pairs = [(a, b) for a in left for b in right]
    pairs += [(rng.randrange(-(1 << 48), 1 << 48), rng.randrange(-(1 << 32), 1 << 32))
              for _ in range(4096)]
    unsigned = (0, 1, (1 << 30)-1, 1 << 30, (1 << 30)+1,
                (1 << 31)-1, 1 << 31, (1 << 32)-1)
    pairs += [(a, b) for a in unsigned for b in unsigned]
    pairs += [(rng.randrange(1 << 32), rng.randrange(1 << 32)) for _ in range(4096)]
    with path.open('w') as output:
        output.write(f'{len(pairs)}\n')
        for a, b in pairs:
            ea, eb = rng.randrange(-150, 151), rng.randrange(-150, 151)
            expected = (((ea+eb) & 1023) << 82) | ((a*b) & ((1 << 82)-1))
            q31_valid = 0 <= a < 1 << 32 and 0 <= b < 1 << 32
            q31 = (a*b+(1 << 30)) >> 31 if q31_valid else 0
            output.write(f'{a & ((1 << 49)-1):x} {b & ((1 << 33)-1):x} '
                         f'{ea & 1023:x} {eb & 1023:x} {expected:x} '
                         f'{int(q31_valid):x} {q31:x}\n')
