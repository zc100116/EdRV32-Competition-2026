"""encode.py — gpu-v2 §§2.2/2.4: test/CLI sparse images and instruction bodies.
Standard-library file conversion; no clock domain.
"""
import struct
from pathlib import Path
from tools.gpu.model.v2 import vertex


def image(path, ddr, size):
    data = bytearray(struct.pack('<II', size, len(ddr.pages)))
    for page, block in sorted(ddr.pages.items()):
        data += struct.pack('<II', page * 4096, len(block)) + block
    Path(path).write_bytes(data)


def actions(path, sequence):
    Path(path).write_bytes(struct.pack('<I', len(sequence)) +
                          b''.join(struct.pack('<III', *a) for a in sequence))


def program(code, constants):
    """Assign symbolic test registers/constants to physical ISA indices."""
    registers = {}
    consts = {k: k for k in constants if isinstance(k, int)}
    for k in constants:
        if k not in consts:
            consts[k] = next(i for i in range(128) if i not in consts.values())
    for ins in code:
        if ins.dst != '' and ins.dst not in registers:
            registers[ins.dst] = (ins.dst if isinstance(ins.dst, int) else
                                  next(i for i in range(32) if i not in registers.values()))

    def source(s, which):
        shifts = ((14, 19, 27, None), (30, 37, 45, 29), (47, 54, 62, 46))
        ix, sw, neg, typ = shifts[which]
        index = (consts if s.constant else registers)[s.reg]
        word = index << ix | sum('xyzw'.index(c) << (sw + 2*i)
                                  for i, c in enumerate(s.swizzle)) | int(s.negate) << neg
        if typ is not None:
            word |= int(s.constant) << typ
        else:
            assert not s.constant
            word |= int(s.absolute) << 28
        return word

    bodies = []
    for ins in code:
        w = vertex.OPCODES.index(ins.op)
        mask = sum(1 << 'xyzw'.index(c) for c in ins.mask)
        if ins.op == 'STORE_VERTEX':
            w |= vertex.OUTPUTS.index(ins.key) << 5 | mask << 10 | source(ins.args[0], 1)
        elif ins.op == 'LOAD_ATTR':
            w |= registers[ins.dst] << 5 | mask << 10 | vertex.ATTRIBUTES.index(ins.key) << 30
        elif ins.op == 'LOOP':
            w |= (ins.count - 1) << 30
        elif ins.op == 'LOAD_CONST_REL':
            w |= registers[ins.dst] << 5 | mask << 10 | ins.base << 30 | ins.stride << 47
        elif ins.op not in ('END', 'ENDLOOP'):
            w |= registers[ins.dst] << 5 | mask << 10
            first = 1 if len(ins.args) == 1 else 0
            for i, s in enumerate(ins.args):
                w |= source(s, first + i)
        bodies.append(w)
    banks = [[0] * 4 for _ in range(128)]
    for k, value in constants.items():
        banks[consts[k]] = value
    return bodies, banks
