"""Vertex engine vectors: random programs (write before read), attributes and constants;
expected STORE_VERTEX rows from the Python v2 model vertex.execute, SFU results from sfu.sfu.
"""
from pathlib import Path
import random
import struct
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import vertex as v  # noqa: E402
from tools.gpu.model.v2 import sfu as s  # noqa: E402

OPS = {name: i for i, name in enumerate(v.OPCODES)}
SFU_OPS = ('RCP', 'RSQ', 'LOG2', 'EXP2')


def f2w(x):
    return struct.unpack('<I', struct.pack('<f', x))[0]


def encode(op, dst=0, mask=15, s0=(0, 0xe4, 0, 0), s1=(0, 0, 0xe4, 0), s2=(0, 0, 0xe4, 0)):
    """s0 = (reg, swizzle, negate, absolute); s1/s2 = (type, index, swizzle, negate)."""
    w = OPS[op] | dst << 5 | mask << 10
    w |= s0[0] << 14 | s0[1] << 19 | s0[2] << 27 | s0[3] << 28
    w |= s1[0] << 29 | s1[1] << 30 | s1[2] << 37 | s1[3] << 45
    w |= s2[0] << 46 | s2[1] << 47 | s2[2] << 54 | s2[3] << 62
    return w


def value(rng):
    r = rng.random()
    if r < 0.03:
        return rng.choice((0, 0x80000000, 0x7f800000, 0xff800000, 0x7fc00000, 0xffc00001,
                           0x00000001, 0x807fffff, 0x7f7fffff))
    if r < 0.08:
        return rng.getrandbits(32)
    sign = rng.getrandbits(1) << 31
    exponent = rng.randint(110, 144)
    return sign | exponent << 23 | rng.getrandbits(23)


def random_program(rng, length):
    """Registers read are always fully written: the program starts with LOAD_ATTRs."""
    words = []
    full = set()
    for _ in range(rng.randrange(2, 7)):
        reg = rng.randrange(32)
        words.append(encode('LOAD_ATTR', reg, 15, s1=(0, rng.randrange(6), 0xe4, 0)))
        full.add(reg)

    def src0():
        return (rng.choice(sorted(full)), rng.getrandbits(8), rng.getrandbits(1),
                rng.getrandbits(1))

    def src12():
        if rng.random() < 0.35:
            return (1, rng.randrange(128), rng.getrandbits(8), rng.getrandbits(1))
        return (0, rng.choice(sorted(full)), rng.getrandbits(8), rng.getrandbits(1))

    in_loop = False
    stored = False
    while len(words) < length:
        r = rng.random()
        op = rng.choice(('MOV', 'ADD', 'MUL', 'FMA', 'MIN', 'MAX', 'SELECT', 'DP3', 'DP4',
                         'ADD', 'MUL', 'FMA', 'DP4') + SFU_OPS)
        # A partially written destination must already be full; a new one gets all four.
        dst = rng.randrange(32)
        mask = rng.randrange(1, 16) if dst in full else 15
        if r < 0.08:
            words.append(encode('STORE_VERTEX', rng.randrange(7), rng.randrange(16),
                                s1=src12()))
            stored = True
            continue
        if r < 0.11:
            words.append(encode('LOAD_ATTR', dst, mask, s1=(0, rng.randrange(6), 0xe4, 0)))
            full.add(dst)
            continue
        if r < 0.13 and not in_loop:
            count = rng.randrange(8)
            body = rng.randrange(1, 4)
            words.append(encode('LOOP', s1=(0, count, 0, 0)))
            for _ in range(body):
                d = rng.choice(sorted(full))
                words.append(encode('LOAD_CONST_REL', d, rng.randrange(1, 16),
                                    s1=(0, rng.randrange(64), 0, 0),
                                    s2=(0, rng.randrange(9), 0, 0)))
                words.append(encode(rng.choice(('ADD', 'MUL', 'MAX')), d, 15, s0=src0(),
                                    s1=src12()))
                words.append(encode('STORE_VERTEX', rng.randrange(7), 15, s1=(0, d, 0xe4, 0)))
            words.append(encode('ENDLOOP'))
            stored = True
            continue
        words.append(encode(op, dst, mask, s0=src0(), s1=src12(), s2=src12()))
        full.add(dst)
    if not stored:
        words.append(encode('STORE_VERTEX', 0, 15, s1=(0, rng.choice(sorted(full)), 0xe4, 0)))
    words.append(encode('END'))
    return words


def d1_program():
    """D1-shaped program (study m8 D1 order): transform, normal, light, two texcoords."""
    c = lambda i, swz=0xe4: (1, i, swz, 0)  # noqa: E731
    r = lambda i, swz=0xe4: (0, i, swz, 0)  # noqa: E731
    xxxx, yyyy, zzzz, wwww = 0x00, 0x55, 0xaa, 0xff
    w = [encode('LOAD_ATTR', 0, 15, s1=(0, 0, 0xe4, 0)),
         encode('MUL', 2, 15, s0=(0, xxxx, 0, 0), s1=c(0)),
         encode('FMA', 4, 15, s0=(0, yyyy, 0, 0), s1=c(1), s2=r(2)),
         encode('FMA', 6, 15, s0=(0, zzzz, 0, 0), s1=c(2), s2=r(4)),
         encode('FMA', 8, 15, s0=(0, wwww, 0, 0), s1=c(3), s2=r(6)),
         encode('STORE_VERTEX', 0, 15, s1=r(8)),
         encode('LOAD_ATTR', 9, 15, s1=(0, 1, 0xe4, 0)),
         encode('MUL', 11, 15, s0=(9, xxxx, 0, 0), s1=c(4)),
         encode('FMA', 13, 15, s0=(9, yyyy, 0, 0), s1=c(5), s2=r(11)),
         encode('FMA', 15, 15, s0=(9, zzzz, 0, 0), s1=c(6), s2=r(13)),
         encode('DP3', 16, 1, s0=(15, 0xe4, 0, 0), s1=r(15)),
         encode('RSQ', 17, 1, s1=r(16, xxxx)),
         encode('MUL', 18, 15, s0=(15, 0xe4, 0, 0), s1=r(17, xxxx)),
         encode('DP3', 23, 1, s0=(18, 0xe4, 0, 0), s1=c(7)),
         encode('MAX', 24, 1, s0=(23, xxxx, 0, 0), s1=c(8)),
         encode('FMA', 26, 15, s0=(24, xxxx, 0, 0), s1=c(9), s2=c(10)),
         encode('MAX', 27, 15, s0=(26, 0xe4, 0, 0), s1=c(8)),
         encode('MIN', 28, 15, s0=(27, 0xe4, 0, 0), s1=c(11)),
         encode('MOV', 28, 8, s1=c(12)),
         encode('STORE_VERTEX', 1, 15, s1=r(28)),
         encode('LOAD_ATTR', 29, 15, s1=(0, 3, 0xe4, 0)),
         encode('STORE_VERTEX', 3, 15, s1=r(29)),
         encode('LOAD_ATTR', 30, 15, s1=(0, 4, 0xe4, 0)),
         encode('STORE_VERTEX', 4, 15, s1=r(30)),
         encode('END')]
    return w


def scan_attrs(words, entry):
    """Attributes loaded and outputs stored (dst 0-6) up to END."""
    mask = 0
    outs = 0
    for w in words[entry:]:
        op = w & 31
        if op == OPS['LOAD_ATTR'] and (w >> 30 & 7) < 6:
            mask |= 1 << (w >> 30 & 7)
        if op == OPS['STORE_VERTEX'] and (w >> 5 & 7) < 7:
            outs |= 1 << (w >> 5 & 7)
        if op == OPS['END']:
            return mask, outs
    raise ValueError('program without END')


def generate(directory, seed, count, mode):
    rng = random.Random(seed)
    memory = [encode('END')] * 1024
    entries = []
    if mode == 'd1':
        prog = d1_program()
        memory[100:100 + len(prog)] = prog
        entries = [100]
    else:
        at = 0
        for _ in range(6):
            prog = random_program(rng, rng.randrange(8, 48))
            memory[at:at + len(prog)] = prog
            entries.append(at)
            at += len(prog) + rng.randrange(3)
    constants = [[value(rng) for _ in range(4)] for _ in range(128)]
    if mode == 'd1':
        constants = [[f2w(rng.uniform(-1, 1)) for _ in range(4)] for _ in range(128)]
        constants[8] = [0] * 4
        constants[11] = [f2w(1.0)] * 4
    sfu_table = {}
    original = s.sfu

    def recording(op, word):
        # The stand-in SFU answers 0 outside the model's domain (sfu.py header): non-finite
        # inputs, and EXP2 with |x| >= 256 whose scaling the model does not bound.
        exponent = word >> 23 & 0xff
        if exponent == 0xff or (op == 'EXP2' and exponent >= 135):
            out = 0
        else:
            out = original(op, word)
        sfu_table[(SFU_OPS.index(op), word)] = out
        return out

    v.sfu = recording
    lines = []
    for n in range(count):
        entry = rng.choice(entries)
        if mode == 'd1':
            attrs = [[f2w(rng.uniform(-2, 2)) for _ in range(3)] + [f2w(1.0)]
                     for _ in range(6)]
        else:
            attrs = [[value(rng) for _ in range(4)] for _ in range(6)]
        code = [v.decode(w) for w in memory[entry:]]
        out = v.execute(code, dict(zip(v.ATTRIBUTES, attrs)), constants)
        valid = 0
        rows = []
        for slot, key in enumerate(v.OUTPUTS + ('point_size',)):
            if key in out:
                valid |= 1 << slot
                rows.append(out[key])
            else:
                rows.append([0] * 4)
        pack = lambda vec: ''.join('%08x' % x for x in reversed(vec))  # noqa: E731
        lines.append(' '.join(['%03x' % entry] + [pack(a) for a in attrs] +
                              ['%02x' % valid] + [pack(r) for r in rows]))
    v.sfu = original
    directory.mkdir(parents=True, exist_ok=True)
    (directory / 'prog.txt').write_text(''.join('%016x\n' % w for w in memory))
    (directory / 'const.txt').write_text(''.join(
        ''.join('%08x' % x for x in reversed(c)) + '\n' for c in constants))
    (directory / 'scan.txt').write_text(''.join('%03x %02x %02x\n' % (e, *scan_attrs(memory, e))
                                                for e in entries))
    (directory / 'verts.txt').write_text('\n'.join(lines) + '\n')
    (directory / 'sfu.txt').write_text(''.join('%x %08x %08x\n' % (op, x, y)
                                               for (op, x), y in sfu_table.items()))
    (directory / 'counts.txt').write_text('%d %d %d\n' % (count, len(entries), len(sfu_table)))
