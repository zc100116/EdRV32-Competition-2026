"""SFU vectors: operands over all FP32 classes, expected bits from the model sfu.sfu.
fp32.rshift_even is replaced by an equal-valued form that returns 0 when every bit is shifted
out (the model would otherwise build 2**shift for EXP2 of large negative x).
"""
from pathlib import Path
import random
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import fp32 as f  # noqa: E402
from tools.gpu.model.v2 import sfu as s  # noqa: E402

OPS = ('RCP', 'RSQ', 'LOG2', 'EXP2')
_rshift_even = f.rshift_even


def rshift_even(number, shift):
    if shift > number.bit_length() + 1:
        return 0
    return _rshift_even(number, shift)


f.rshift_even = rshift_even


def operand(rng, op):
    r = rng.random()
    if r < 0.05:
        return rng.choice((0, 0x80000000, 0x7f800000, 0xff800000, 0x7fc00000, 0xffc00000,
                           0x7f800001, 0x00000001, 0x80000001, 0x007fffff, 0x00800000,
                           0x3f800000, 0xbf800000, 0x3c800000, 0xbc800000, 0x43ffffff,
                           0xc3ffffff, 0x44000000, 0xc4000000, 0x7f7fffff, 0xff7fffff))
    if r < 0.15:
        return rng.getrandbits(32)
    if r < 0.25:
        return rng.getrandbits(1) << 31 | rng.getrandbits(23)
    sign = rng.getrandbits(1) << 31
    if op == 'EXP2':
        if r < 0.45:
            # Near zero, both signs, including |x| < 1/64.
            exponent = rng.randint(90, 126)
        else:
            exponent = rng.randint(118, 136)
    else:
        exponent = rng.randint(1, 254) if r < 0.4 else rng.randint(100, 154)
    return sign | exponent << 23 | rng.getrandbits(23)


def generate(path, seed, count):
    rng = random.Random(seed)
    lines = []
    for _ in range(count):
        op = rng.randrange(4)
        x = operand(rng, OPS[op])
        lines.append('%x %08x %08x\n' % (op, x, s.sfu(OPS[op], x)))
    path.write_text(''.join(lines))
