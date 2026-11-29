"""Exact rational expectations for the two-edge setup add/align datapath."""
from fractions import Fraction
from pathlib import Path
import random


def rounded(value):
    q, r = divmod(abs(value.numerator), value.denominator)
    magnitude = q + (2*r >= value.denominator)
    return -magnitude if value < 0 else magnitude


def generate(path):
    rng = random.Random(0xadd48)
    values = []
    for gap in (*range(60), 63, 64, 127, 511):
        for a in (1, -1, (1 << 47)-1, -((1 << 47)-1), 17, -17):
            for b in (1, -1, (1 << 46)+1, -((1 << 46)+1)):
                values.extend(((1, 0, a, b, -250, -250+gap),
                               (1, 0, a, b, -250+gap, -250)))
    for a, b in ((0, 0), (0, 1), (0, -17), (1, 0), (-17, 0)):
        for ea in (-500, 0, 500):
            for eb in (-500, 0, 500):
                values.append((1, 0, a, b, ea, eb))
    for _ in range(2048):
        values.append((0, rng.randrange(2), rng.randrange(-(1 << 80), 1 << 80),
                       rng.randrange(-(1 << 80), 1 << 80), rng.randrange(-300, 301),
                       rng.randrange(-300, 301)))
    values = [(bf, 0, sub, a, b, ea, eb, 0) for bf, sub, a, b, ea, eb in values]
    for _ in range(1024):
        ea, eb, ec = (rng.randrange(-150, 151) for _ in range(3))
        a, b = (rng.randrange(-(1 << 47)+1, 1 << 47) for _ in range(2))
        values.append((1, 1, 1, a, b, ea, eb, max(ea, eb, ec)))
    values += [(1, 1, 1, a, b, 0, 0, 60) for a, b in ((0, 1), (17, 0), (-17, 17))]
    with path.open('w') as output:
        output.write(f'{len(values)}\n')
        for bf, diff, sub, a, b, ea, eb, common in values:
            passthrough = 0
            if not bf:
                result, exponent = a-b if sub else a+b, ea
            elif diff:
                exponent = common
                left = rounded(Fraction(a) * Fraction(2)**(ea-exponent))
                right = rounded(Fraction(b) * Fraction(2)**(eb-exponent))
                result = left-right
            elif not a or not b:
                result = a if not b else b
                exponent = (ea if a else eb) if result else 0
                passthrough = 1
            else:
                exponent = max(ea, eb)-3
                left = rounded(Fraction(a) * Fraction(2)**(ea-exponent))
                right = rounded(Fraction(b) * Fraction(2)**(eb-exponent))
                result = left+right
            expected = ((passthrough << 92) | ((exponent & 1023) << 82) |
                        (result & ((1 << 82)-1)))
            output.write(f'{bf:x} {diff:x} {sub:x} {a & ((1 << 82)-1):x} '
                         f'{b & ((1 << 82)-1):x} {ea & 1023:x} {eb & 1023:x} '
                         f'{common & 1023:x} {expected:x}\n')
