"""vertex.py — GPU v2 §2.4 instruction-object interpreter.
Vec4 bit patterns, fixed loops and relative constants; no encoding/scheduling.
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


@dataclass(frozen=True)
class Instruction:
    op: str
    dst: object = ''
    args: tuple = ()
    mask: str = 'xyzw'
    key: object = ''
    count: int = 0
    body: tuple = ()
    base: int = 0
    stride: int = 0
    field: int = 0


def flatten(program):
    for ins in program:
        yield ins
        if ins.op == 'LOOP' and ins.body:
            yield from flatten(ins.body)
            yield Instruction('ENDLOOP')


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
            vals = [registers[source.reg]['xyzw'.index(c)] for c in source.swizzle]
            if source.absolute:
                vals = [v & 0x7fffffff for v in vals]
            if source.negate:
                vals = [v ^ 0x80000000 for v in vals]
            args.append(vals)
        if op == 'LOAD_ATTR':
            value = attributes[ins.key][:]
        elif op == 'LOAD_CONST':
            value = constants[ins.key][:]
        elif op == 'LOAD_CONST_REL':
            value = constants[ins.base + loops[-1][2] * ins.stride + ins.field][:]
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
