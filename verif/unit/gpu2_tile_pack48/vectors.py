"""Source common-exponent fields and exact FP32 ingress N48/alignment fusion."""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import setup, fp32


def generate(path):
    rng = random.Random(0x48c0)
    cases = []
    boundary = (0, 1, -1, (1 << 46)-1, 1 << 46, (1 << 47)-1, -(1 << 47))
    triplets = [(setup.BF(a, -100), setup.BF(b, 100), setup.BF(c, 0))
                for a in boundary for b in boundary for c in boundary]
    triplets += [tuple(setup.BF(rng.randrange(-(1 << 47), 1 << 47),
                                rng.randrange(-300, 301)) for _ in range(3))
                 for _ in range(4096)]
    for values in triplets:
        common = max((v.e+abs(v.m).bit_length() for v in values if v.m), default=47)-47
        for value in values:
            expected = setup.shift(value.m, common-value.e)
            # Signed48 operands and this common key cannot overflow the 47-bit magnitude.
            assert abs(expected) < 1 << 47
            cases.append((value.m, value.e, common, expected))
    words = (0, 0x80000000, 1, 0x007fffff, 0x00800000, 0x3f800000,
             0x7f7fffff, 0x807fffff, 0xff7fffff)
    inputs = [tuple(words[(index+offset) % len(words)] for offset in (0, 1, 3))
              for index in range(len(words))]
    for _ in range(4096):
        inputs.append(tuple((rng.getrandbits(1) << 31) | (rng.randrange(255) << 23) |
                            rng.randrange(1 << 23) for _ in range(3)))
    for words in inputs:
        normal = [setup.from_fp32(word) for word in words]
        common = max((value.e for value in normal if value.m), default=0)
        for word, value in zip(words, normal):
            m, e = fp32.finite(word)
            expected = setup.shift(value.m, common-value.e)
            cases.append((m, e, common, expected))
    with path.open('w') as output:
        output.write(f'{len(cases)}\n')
        for m, e, common, result in cases:
            expected = ((common & 1023) << 48) | (result & ((1 << 48)-1))
            output.write(f'{m & ((1 << 48)-1):x} {e & 1023:x} {common & 1023:x} {expected:x}\n')
