"""vertex.py — GPU v2 §2.4 instruction-object interpreter.
64-bit instruction decoding, vec4 bit patterns, flat fixed loops and constants.
Registers/constants/attributes are Python mappings; no clock domain.
"""
from dataclasses import dataclass
from . import fp32 as f
from .sfu import sfu


@dataclass(frozen=True)
class Source:
    reg: object
    swizzle: str = 'xyzw'
    negate: bool = False
    absolute: bool = False
    constant: bool = False


@dataclass(frozen=True)
class Instruction:
    op: str
    dst: object = ''
    args: tuple = ()
    mask: str = 'xyzw'
    key: object = ''
    count: int = 0
    base: int = 0
    stride: int = 0


def flatten(program):
    yield from program


OPCODES = ('END', 'MOV', 'ADD', 'MUL', 'FMA', 'MIN', 'MAX', 'SELECT', 'DP3',
           'DP4', 'RCP', 'RSQ', 'LOG2', 'EXP2', 'LOAD_ATTR', 'STORE_VERTEX',
           'LOOP', 'ENDLOOP', 'LOAD_CONST_REL')
ATTRIBUTES = ('position', 'normal', 'color', 'tex0', 'tex1', 'point_size')
OUTPUTS = ('position', 'color', 'back_color', 'tex0', 'tex1', 'fog', 'clip')


def decode(word):
    """Decode the little-endian uint64 body from §2.4 (not scheduling fields)."""
    op = OPCODES[word & 31]
    dst = word >> 5 & 31
    mask = ''.join(c for i, c in enumerate('xyzw') if word >> (10 + i) & 1)

    def source(index_shift, swizzle_shift, negate_shift, type_shift=None):
        constant = type_shift is not None and bool(word >> type_shift & 1)
        index = word >> index_shift & (127 if constant else 31)
        swizzle = ''.join('xyzw'[word >> (swizzle_shift + 2 * i) & 3]
                          for i in range(4))
        return Source(index, swizzle, bool(word >> negate_shift & 1),
                      bool(word >> 28 & 1) if type_shift is None else False, constant)

    src0 = source(14, 19, 27)
    src1 = source(30, 37, 45, 29)
    src2 = source(47, 54, 62, 46)
    if op == 'LOAD_ATTR':
        return Instruction(op, dst, mask=mask, key=ATTRIBUTES[word >> 30 & 7])
    if op == 'STORE_VERTEX':
        if dst in (5, 6):
            mask = 'x' if 'x' in mask else ''
        return Instruction(op, args=(src1,), mask=mask, key=OUTPUTS[dst])
    if op == 'LOOP':
        return Instruction(op, count=(word >> 30 & 7) + 1)
    if op == 'LOAD_CONST_REL':
        return Instruction(op, dst, mask=mask, base=word >> 30 & 127,
                           stride=word >> 47 & 15)
    if op in ('END', 'ENDLOOP'):
        return Instruction(op)
    args = ((src1,) if op in ('MOV', 'RCP', 'RSQ', 'LOG2', 'EXP2') else
            (src0, src1, src2) if op in ('FMA', 'SELECT') else (src0, src1))
    return Instruction(op, dst, args, mask)


def execute(program, attributes, constants):
    code = list(flatten(program))
    registers = {i.dst: [0] * 4 for i in code if i.dst != ''}
    outputs, loops = {}, []
    pc = 0
    while pc < len(code):
        ins = code[pc]
        pc += 1
        op = ins.op
        if op == 'LOOP':
            loops.append([pc, ins.count, 0])
            continue
        if op == 'ENDLOOP':
            loops[-1][2] += 1
            if loops[-1][2] < loops[-1][1]:
                pc = loops[-1][0]
            else:
                loops.pop()
            continue
        if op == 'END':
            break
        args = []
        for source in ins.args:
            bank = constants if source.constant else registers
            vals = [bank[source.reg]['xyzw'.index(c)] for c in source.swizzle]
            if source.absolute:
                vals = [v & 0x7fffffff for v in vals]
            if source.negate:
                vals = [v ^ 0x80000000 for v in vals]
            args.append(vals)
        if op == 'LOAD_ATTR':
            value = attributes[ins.key][:]
        elif op == 'LOAD_CONST_REL':
            value = constants[ins.base + loops[-1][2] * ins.stride][:]
        elif op == 'STORE_VERTEX':
            outputs[ins.key] = [v if c in ins.mask else 0
                                for c, v in zip('xyzw', args[0])]
            continue
        elif op == 'MOV':
            value = args[0]
        elif op in ('RCP', 'RSQ', 'LOG2', 'EXP2'):
            value = [sfu(op, args[0][0])] * 4
        elif op in ('DP3', 'DP4'):
            value = [f.dot(*args, int(op[-1])), 0, 0, 0]
        else:
            function = {'ADD': f.add, 'MUL': f.mul, 'FMA': f.fma,
                        'MIN': f.minimum, 'MAX': f.maximum, 'SELECT': f.select}[op]
            value = [function(*(a[i] for a in args)) for i in range(4)]
        old = registers[ins.dst][:]
        for c in ins.mask:
            i = 'xyzw'.index(c)
            old[i] = value[i]
        registers[ins.dst] = old
    return outputs
