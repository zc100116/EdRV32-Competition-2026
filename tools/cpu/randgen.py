#!/usr/bin/env python3
# File: randgen.py
# Spec: cpu-spec 2/4; cpu-testplan P-09; cpu-v2-testplan CV01-CV09/CV14/T02.
# Description: Generate reproducible legacy streams and resumable CPU2 dependency motifs.
# Clock domain: host; generated instructions execute in clk_sys.
"""Seeded CPU random streams; all generated artifacts go to build/cpu/rand/."""
import argparse
from collections import Counter
from dataclasses import dataclass
from pathlib import Path
import random
import subprocess
import sys

from run_spike import ISA, run, symbols
from trace_compare import spike_events

ROOT = Path(__file__).resolve().parents[2]
ENV = ROOT / 'verif/block/cpu/env'
OUT = ROOT / 'build/cpu/rand'
REGS = tuple(reg for reg in range(1, 31) if reg != 8)
CATEGORIES = ('alu', 'load', 'store', 'mul', 'div', 'branch', 'csr', 'fence')
DISTANCES = ('1', '2', '3', '4-8', '9+', 'entry')

# Category weights sum to 100. Distance weights apply per bucket, then a source
# is chosen uniformly among registers in that bucket. "entry" means no producer
# in the body yet. Branch distances count forward generation slots (1-3 insns).
# No command-line tuning: configurations are the reproducible workload contract.
CONFIGS = {
    'high-dep': {
        'mix': (55, 12, 8, 10, 4, 5, 4, 2),
        'distance': (76, 14, 5, 3, 1, 1),
        'memory': (0, 256), 'branch_distance': (1, 2, 3, 4),
        'slots': 1024, 'compressed_percent': 25, 'waw_percent': 20,
    },
    'low-dep': {
        'mix': (78, 5, 4, 4, 2, 4, 2, 1),
        'distance': (0, 0, 0, 10, 80, 10),
        'memory': (0, 1024), 'branch_distance': (1, 2, 4, 8),
        'slots': 1024, 'compressed_percent': 25, 'waw_percent': 20,
    },
    'memory': {
        'mix': (18, 34, 34, 4, 2, 4, 2, 2),
        'distance': (40, 25, 15, 10, 8, 2),
        'memory': (0, 2048), 'branch_distance': (1, 2, 4, 8),
        'slots': 1024, 'compressed_percent': 25, 'waw_percent': 20,
    },
    'branch': {
        'mix': (37, 8, 6, 4, 2, 38, 3, 2),
        'distance': (35, 25, 15, 15, 8, 2),
        'memory': (0, 512), 'branch_distance': (1, 2, 4, 8, 16, 32),
        'slots': 1024, 'compressed_percent': 25, 'waw_percent': 20,
    },
}


@dataclass
class Instruction:
    asm: str
    category: str
    sources: tuple = ()
    dest: int = 0
    size: int = 4


def distance_bucket(distance):
    if distance <= 3:
        return str(distance)
    return '4-8' if distance <= 8 else '9+'


class Statistics:
    """Count actual emitted instructions and mutable-register RAW distances."""

    def __init__(self):
        self.categories = Counter()
        self.distances = Counter()
        self.compressed = 0
        self.last_write = {}
        self.count = 0

    def add(self, instruction):
        self.categories[instruction.category] += 1
        self.compressed += instruction.size == 2
        for reg in instruction.sources:
            if reg in REGS:
                bucket = (distance_bucket(self.count - self.last_write[reg])
                          if reg in self.last_write else 'entry')
                self.distances[bucket] += 1
        if instruction.dest in REGS:
            self.last_write[instruction.dest] = self.count
        self.count += 1

    def merge(self, other):
        self.categories.update(other.categories)
        self.distances.update(other.distances)
        self.compressed += other.compressed
        self.count += other.count


class Generator:
    def __init__(self, config, seed, compressed):
        self.config = CONFIGS[config]
        self.rng = random.Random(seed)
        self.compressed = compressed
        self.stats = Statistics()
        self.instructions = []
        self.lines = []
        self.previous_dest = 1

    def emit(self, asm, category, sources=(), dest=0, size=4):
        instruction = Instruction(asm, category, sources, dest, size)
        self.instructions.append(instruction)
        self.stats.add(instruction)
        if size == 2:
            self.lines.extend(['    .option rvc', '    ' + asm, '    .option norvc'])
        else:
            self.lines.append('    ' + asm)
        if dest in REGS:
            self.previous_dest = dest

    def source(self):
        buckets = {bucket: [] for bucket in DISTANCES}
        for reg in REGS:
            bucket = (distance_bucket(self.stats.count - self.stats.last_write[reg])
                      if reg in self.stats.last_write else 'entry')
            buckets[bucket].append(reg)
        # Empty buckets carry no weight; low-dep always has registers older than
        # three instructions, since each instruction writes at most one GPR.
        weights = [weight if buckets[bucket] else 0
                   for bucket, weight in zip(DISTANCES, self.config['distance'])]
        bucket = self.rng.choices(DISTANCES, weights)[0]
        return self.rng.choice(buckets[bucket])

    def dest(self):
        if self.rng.randrange(100) < self.config['waw_percent']:
            return self.previous_dest
        return self.rng.choice((0,) + REGS)

    def alu(self, compressed):
        rng = self.rng
        src = self.source()
        if compressed:
            op = rng.choice(('c.add', 'c.mv', 'c.addi', 'c.li'))
            # These encodings require nonzero rd; reuse a source as rd for
            # read-modify-write forms so the requested dependency is retained.
            if op == 'c.add':
                rhs = self.source()
                self.emit(f'{op} x{src}, x{rhs}', 'alu', (src, rhs), src, 2)
            elif op == 'c.addi':
                imm = rng.choice(tuple(range(-32, 0)) + tuple(range(1, 32)))
                self.emit(f'{op} x{src}, {imm}', 'alu', (src,), src, 2)
            else:
                dest = rng.choice(REGS)
                operand = f'x{src}' if op == 'c.mv' else str(rng.randint(-32, 31))
                sources = (src,) if op == 'c.mv' else ()
                self.emit(f'{op} x{dest}, {operand}', 'alu', sources, dest, 2)
            return
        dest = self.dest()
        form = rng.randrange(4)
        if form == 0:
            op = rng.choice(('lui', 'auipc'))
            self.emit(f'{op} x{dest}, {rng.randrange(1 << 20)}', 'alu', dest=dest)
        elif form == 1:
            op = rng.choice(('addi', 'slti', 'sltiu', 'xori', 'ori', 'andi'))
            self.emit(f'{op} x{dest}, x{src}, {rng.randint(-2048, 2047)}',
                      'alu', (src,), dest)
        elif form == 2:
            op = rng.choice(('slli', 'srli', 'srai'))
            self.emit(f'{op} x{dest}, x{src}, {rng.randrange(32)}', 'alu', (src,), dest)
        else:
            op = rng.choice(('add', 'sub', 'sll', 'slt', 'sltu', 'xor',
                             'srl', 'sra', 'or', 'and'))
            rhs = self.source()
            self.emit(f'{op} x{dest}, x{src}, x{rhs}', 'alu', (src, rhs), dest)

    def memory(self, category):
        load = category == 'load'
        op, width = self.rng.choice((('lb', 1), ('lbu', 1), ('lh', 2),
                                    ('lhu', 2), ('lw', 4)) if load else
                                   (('sb', 1), ('sh', 2), ('sw', 4)))
        low, high = self.config['memory']
        offset = self.rng.randrange(low // width, high // width) * width
        reg = self.dest() if load else self.source()
        self.emit(f'{op} x{reg}, {offset}(x8)', category,
                  (8,) if load else (8, reg), reg if load else 0)

    def branch(self, slot):
        rng = self.rng
        target = min(slot + rng.choice(self.config['branch_distance']), self.config['slots'])
        label = f'rand_slot_{target}'
        form = rng.randrange(10)
        if form == 0:
            # A reserved target register prevents arbitrary data from becoming
            # an address. Explicit AUIPC/ADDI retain a one-instruction metadata map.
            anchor = f'rand_target_{slot}'
            self.lines.append(anchor + ':')
            self.emit(f'auipc x31, %pcrel_hi({label})', 'alu', dest=31)
            self.emit(f'addi x31, x31, %pcrel_lo({anchor})', 'alu', (31,), 31)
            dest = self.dest()
            self.emit(f'jalr x{dest}, 0(x31)', 'branch', (31,), dest)
        elif form <= 2:
            dest = self.dest()
            self.emit(f'jal x{dest}, {label}', 'branch', dest=dest)
        else:
            lhs = self.source()
            rhs = self.source()
            op = rng.choice(('beq', 'bne', 'blt', 'bge', 'bltu', 'bgeu'))
            self.emit(f'{op} x{lhs}, x{rhs}, {label}', 'branch', (lhs, rhs))

    def generate(self):
        for slot in range(self.config['slots']):
            self.lines.append(f'rand_slot_{slot}:')
            category = self.rng.choices(CATEGORIES, self.config['mix'])[0]
            compressed = (self.compressed and
                          self.rng.randrange(100) < self.config['compressed_percent'])
            if category == 'alu':
                self.alu(compressed)
            elif category in ('load', 'store'):
                self.memory(category)
            elif category in ('mul', 'div'):
                op = self.rng.choice(('mul', 'mulh', 'mulhsu', 'mulhu') if category == 'mul'
                                     else ('div', 'divu', 'rem', 'remu'))
                lhs, rhs, dest = self.source(), self.source(), self.dest()
                self.emit(f'{op} x{dest}, x{lhs}, x{rhs}', category, (lhs, rhs), dest)
            elif category == 'branch':
                self.branch(slot)
            elif category == 'csr':
                dest = self.dest()
                if self.rng.randrange(2):
                    src = self.source()
                    op = self.rng.choice(('csrrw', 'csrrs', 'csrrc'))
                    self.emit(f'{op} x{dest}, mscratch, x{src}', 'csr', (src,), dest)
                else:
                    op = self.rng.choice(('csrrwi', 'csrrsi', 'csrrci'))
                    self.emit(f'{op} x{dest}, mscratch, {self.rng.randrange(32)}',
                              'csr', dest=dest)
            else:
                self.emit(self.rng.choice(('fence rw, rw', 'fence.i')), 'fence')
        self.lines.append(f"rand_slot_{self.config['slots']}:")
        return self.lines


def write_program(config, seed, compressed):
    out = OUT / config / ('c' if compressed else 'no-c') / f'seed-{seed}'
    out.mkdir(parents=True, exist_ok=True)
    generator = Generator(config, seed, compressed)
    body = generator.generate()
    # All source GPRs and all bytes in the data region have defined entry values.
    init = [f'    li x{reg}, {generator.rng.randint(-2048, 2047)}' for reg in REGS]
    data = [f'    .word 0x{generator.rng.getrandbits(32):08x}'
            for _ in range(generator.config['memory'][1] // 4)]
    lines = [
        '# File: program.S; cpu-spec 2, 4.2, 4.3; clock: clk_sys.',
        f'# Configuration: {config}; seed: {seed}; C: {compressed}.',
        '.option norvc', '.option norelax', '.section .text.init,"ax",@progbits',
        '.globl _start', '_start:', *init, '    la x8, rand_data',
        '    csrrwi x0, mscratch, 0', '.globl rand_body', 'rand_body:', *body,
        '.globl rand_end', 'rand_end:', '    la x31, tohost', '    addi x1, x0, 1',
        '    sw x1, 0(x31)', '1:  jal x0, 1b',
        '.section .tohost,"aw",@progbits', '.balign 64', '.globl tohost',
        'tohost: .dword 0', '.globl fromhost', 'fromhost: .dword 0',
        '.section .data,"aw",@progbits', '.balign 16', 'rand_data:', *data,
    ]
    source = out / 'program.S'
    source.write_text('\n'.join(lines) + '\n')
    return out, source, generator


def build_run(out, source, generator, compressed):
    elf = out / 'program.elf'
    isa = ISA if compressed else ISA.replace('imc_', 'im_')
    args = ['riscv-none-elf-gcc', '-march=' + isa, '-mabi=ilp32', '-mcmodel=medany',
            '-nostdlib', '-nostartfiles', '-static', '-Wl,--no-relax', '-DTEST_ENTRY=_start',
            '-T' + str(ENV / 'link.ld'), str(ENV / 'boot.S'), str(source), '-o', str(elf)]
    with (out / 'build.log').open('w') as log:
        subprocess.run(args, stdout=log, stderr=subprocess.STDOUT, check=True)
    with (out / 'program.dis').open('w') as listing:
        subprocess.run(['riscv-none-elf-objdump', '-d', '-M', 'no-aliases', str(elf)],
                       stdout=listing, check=True)
    subprocess.run([sys.executable, str(ROOT / 'tools/elf2mem.py'), str(elf), str(out)],
                   check=True)
    image = []
    for region, base in (('rom', 0), ('sram', 0x10000000), ('ddr', 0x80000000)):
        for line in (out / (region + '.hex')).read_text().splitlines():
            image.append(f'@{int(line[1:], 16) + base:08x}' if line.startswith('@') else line)
    (out / 'mem.hex').write_text('\n'.join(image) + '\n')
    run(elf, out, compressed=compressed)
    pc = symbols(elf)['rand_body']
    instructions = {}
    for instruction in generator.instructions:
        instructions[pc] = instruction
        pc += instruction.size
    retired = Statistics()
    for event in spike_events(out / 'spike.log'):
        if event.cause is not None:
            raise RuntimeError(f'{elf}: unexpected Spike trap {event.cause:#x}')
        if event.pc in instructions:
            retired.add(instructions[event.pc])
    return retired


def format_statistics(title, stats):
    lines = [title, f'body instructions: {stats.count}; compressed: {stats.compressed}']
    for label, keys, counts in (('category', CATEGORIES, stats.categories),
                                ('RAW distance', DISTANCES, stats.distances)):
        total = sum(counts.values())
        lines.append(label + ': ' + ', '.join(
            f'{key}={counts[key]} ({counts[key] / total:.2%})' for key in keys))
    return '\n'.join(lines)


def cpu2_program(seed, blocks):
    """CV01-CV09/CV14: shuffled dependency motifs, no C or timing-CSR oracle.

    Each block executes its complete motif after traps. Full's 1024 blocks
    guarantee at least 10000 body retirements, independently of branch paths.
    Positions request pairing/early eligibility; unit environments check timing.
    """
    generator = Generator('high-dep', seed, False)
    rng = generator.rng
    late = ('add', 'sub', 'and', 'or', 'xor', 'slt', 'sltu',
            'sh1add', 'sh2add', 'sh3add')
    motifs = []
    # Both program orders request normal and swapped execution-pipeline allocation.
    for special in ('lw x12, 0(x8)', 'sw x12, 4(x8)', 'div x12, x3, x4',
                    'mul x12, x3, x4', 'beq x3, x4, 1f', 'jal x0, 1f'):
        for swap in (False, True):
            pair = ['addi x11, x5, 1', special]
            motifs.append([*(reversed(pair) if swap else pair), '1:'])
    # RAW, WAW, WAR and x0, late-supported operations and forbidden shift consumers.
    for op in late + ('sll', 'srl', 'sra'):
        for rd, rs in ((12, 12), (12, 3), (3, 12), (0, 0)):
            motifs.append([f'addi x{rd}, x3, 1', f'{op} x12, x{rs}, x4'])
    # RF/WB eligibility and unretired address producers, same-group/EX/MEM distances.
    for distance in range(7):
        motifs.append(['addi x28, x8, 32', *['addi x14, x14, 1'] * distance,
                       'lw x12, 0(x28)', 'add x13, x12, x4'])
    # Cold lines and pending same-word stores force early failure/load waits.
    for offset in (0, 32, 64, 128, 256, 512, 1024, 1536):
        motifs.append([f'lw x12, {offset}(x8)', 'add x13, x12, x3',
                       'lw x14, 0(x8)', 'add x15, x14, x4'])
        motifs.append([f'sw x3, {offset}(x8)', f'lw x12, {offset}(x8)',
                       'add x13, x12, x4'])
    # Taken/not-taken and JALR flush stores/long operations on the wrong path.
    motifs += [['beq x3, x3, 1f', 'sw x4, 0(x8)', 'div x12, x3, x4', '1:'],
               ['bne x3, x3, 1f', 'addi x12, x12, 1', '1:'],
               ['la x31, 1f', 'jalr x1, 0(x31)', 'sw x4, 0(x8)', '1:']]
    for op in ('div', 'divu', 'rem', 'remu', 'mul', 'mulh', 'mulhsu', 'mulhu'):
        for value in (0, -1, 1, -2147483648):
            motifs.append([f'li x3, {value}', f'{op} x12, x3, x4',
                           'addi x13, x5, 1', 'add x14, x12, x13'])
    motifs += [['ecall', 'addi x12, x12, 1'], ['ebreak', 'addi x12, x12, 1'],
               ['.word 0xffffffff', 'addi x12, x12, 1'],
               ['lw x12, 1(x8)', 'addi x12, x12, 1'],
               ['sw x12, 1(x8)', 'addi x12, x12, 1'],
               ['csrrw x12, mscratch, x3', 'csrrs x13, mscratch, x0'],
               ['fence rw,rw'], ['fence.i']]
    # Zbb: one-cycle and M-stage words before consumers at distances 0 to 3, next to MUL
    # and DIV, and overwritten by the next instruction.
    zbb_two = ('andn', 'orn', 'xnor', 'rol', 'ror', 'min', 'minu', 'max', 'maxu')
    zbb_one = ('sext.b', 'sext.h', 'zext.h', 'clz', 'ctz', 'cpop', 'orc.b', 'rev8')
    zbb = [f'{op} x12, x3, x4' for op in zbb_two] + [f'{op} x12, x3' for op in zbb_one]
    zbb.append(f'rori x12, x3, {rng.randrange(32)}')
    for word in zbb:
        for distance in range(4):
            motifs.append([word, *['addi x14, x14, 1'] * distance, 'add x13, x12, x4',
                           'sw x12, 8(x8)'])
        motifs.append([word, 'bne x12, x4, 1f', 'addi x13, x13, 1', '1:'])
        motifs.append(['mul x13, x4, x5', word, 'div x14, x12, x13', word,
                       'addi x12, x14, 1'])
        motifs.append(['lw x3, 0(x8)', word, 'lw x4, 4(x8)', 'sub x13, x12, x4'])
    # CV02 Cartesian adjacency matrix: both orders of every integer type pair,
    # including pairs that must serialize (two controls/LSUs/MULs and CSR).
    # Copy-producing operands keep RAW addresses/JALR targets legal; exceptions
    # are inserted explicitly above rather than creating arbitrary jump targets.
    kinds = ('A', 'B', 'J', 'M', 'L', 'ST', 'SA', 'D', 'S')

    def operation(kind, rd, src):
        return {
            'A': f'addi x{rd}, x{src}, 0',
            'B': f'bne x{src}, x{src}, 1f',
            'J': f'jalr x{rd}, 0(x{src})',
            'M': f'mul x{rd}, x{src}, x26',
            'L': f'lw x{rd}, 0(x{src})',
            'ST': f'sw x{src}, 4(x8)',
            'SA': f'sw x3, 4(x{src})',
            'D': f'div x{rd}, x{src}, x26',
            'S': f'csrrw x{rd}, mscratch, x{src}',
        }[kind]

    for older in kinds:
        for younger in kinds:
            for relation in ('RAW', 'WAW', 'WAR', 'x0'):
                target = '1f' if 'J' in (older, younger) else 'rand_data'
                prep = [f'la x25, {target}', 'li x26, 1', 'csrw mscratch, x25',
                        'sw x25, 0(x8)', 'addi x12, x25, 0', 'addi x13, x8, 0']
                # Spike does not log raw data for load-to-x0; V01 rejects it.
                # Keep x0 as consumer here; load-to-x0 is in signature/unit tests.
                old_rd = 0 if relation == 'x0' and older != 'L' else 12
                new_rd = 13
                old_src = 8 if older in ('L', 'SA') else 25
                new_src = 25 if younger == 'J' else (8 if younger in ('L', 'SA') else 3)
                if relation == 'RAW':
                    new_src = 12
                elif relation == 'WAW':
                    new_rd = 12
                elif relation == 'WAR':
                    old_src = 13
                    if older == 'J':
                        prep[-1] = 'addi x13, x25, 0'
                elif younger not in ('J', 'L', 'SA'):
                    new_src = 0
                motifs.append([f'# types={older}/{younger} relation={relation}', *prep,
                               '.balign 8', operation(older, old_rd, old_src),
                               operation(younger, new_rd, new_src), '1:'])
    body = []
    order = list(range(len(motifs)))
    for block in range(blocks):
        if block % len(order) == 0:
            rng.shuffle(order)
        body += [f'# motif={order[block % len(order)]} block={block}', '.balign 8']
        body += motifs[order[block % len(order)]]
        # Ten always-executed instructions per block guarantee full's retirement budget.
        for _ in range(10):
            rd, rs = rng.sample(tuple(range(1, 8)) + tuple(range(9, 25)), 2)
            body.append(f'addi x{rd}, x{rs}, {rng.randint(-2048, 2047)}')
    init = [f'li x{reg}, {rng.randint(1, 127)}'
            for reg in range(1, 29) if reg != 8]
    return cpu2_wrap(init + body, rng)


def cpu2_fp_program(seed, blocks, double=False):
    """FV01-FV15: random F words on few registers, mixed with integer words, loads and
    stores, branches, FP CSR accesses, FS changes, reserved rounding modes and traps.
    With double, most words are D words and S words also read values that are not boxed."""
    rng = random.Random(seed)
    modes = ('rne', 'rtz', 'rdn', 'rup', 'rmm', 'dyn')
    special = (0x00000000, 0x80000000, 0x00000001, 0x807fffff, 0x00800000, 0x3f800000,
               0xbf800000, 0x40490fdb, 0x4effffff, 0xcf000000, 0x4f7fffff, 0x7f7fffff,
               0x7f800000, 0xff800000, 0x7fc00000, 0x7f800001, 0xffc12345)

    special_double = (0, 1 << 63, 1, 0x800fffffffffffff, 0x0010000000000000,
                      0x3ff0000000000000, 0xbff0000000000000, 0x400921fb54442d18,
                      0x41dfffffffc00000, 0xc1e0000000200000, 0x41efffffffe00000,
                      0x7fefffffffffffff, 0x7ff0000000000000, 0xfff0000000000000,
                      0x7ff8000000000000, 0x7ff0000000000001, 0xfff8123400000000,
                      0x47efffffefffffff, 0x380fffffffffffff, 0x3690000000000000)

    def f():
        return f'f{rng.randrange(6)}'

    def x():
        return f'x{rng.randrange(12, 18)}'

    def offset():
        return 4 * rng.choice((0, 1, 2, 3, 8, 64, 256, 500))

    def word():
        kind = rng.choices(('add', 'mul', 'fma', 'div', 'short', 'compare', 'move', 'f2i',
                            'i2f', 'flw', 'fsw', 'value', 'int', 'mem', 'mul32', 'div32',
                            *(('f2f',) if double else ())),
                           (14, 12, 12, 3, 8, 6, 5, 6, 6, 8, 8, 24, 12, 5, 4, 2,
                            *((10,) if double else ())))[0]
        rm = rng.choice(modes)
        s = 'd' if double and rng.randrange(3) else 's'
        if s == 'd' and kind in ('flw', 'fsw'):
            return [f'{kind[:-1]}d {f()}, {8 * rng.choice((0, 1, 2, 3, 4, 32, 128, 250))}(x8)']
        if s == 'd' and kind == 'value':
            if rng.randrange(3):
                exponent = rng.randint(1020, 1030) if rng.randrange(4) else \
                    rng.randint(860, 1160)
                value = rng.getrandbits(1) << 63 | exponent << 52 | rng.getrandbits(52)
            else:
                value = rng.choice(special_double)
            return [f'li x18, {value & 0xffffffff:#x}', 'sw x18, 2040(x8)',
                    f'li x18, {value >> 32:#x}', 'sw x18, 2044(x8)', f'fld {f()}, 2040(x8)']
        if kind == 'f2f':
            return [f'fcvt.s.d {f()}, {f()}, {rm}' if s == 's' else f'fcvt.d.s {f()}, {f()}']
        if kind == 'add':
            return [f'{rng.choice(("fadd", "fsub"))}.{s} {f()}, {f()}, {f()}, {rm}']
        if kind == 'mul':
            return [f'fmul.{s} {f()}, {f()}, {f()}, {rm}']
        if kind == 'fma':
            op = rng.choice(('fmadd', 'fmsub', 'fnmadd', 'fnmsub'))
            return [f'{op}.{s} {f()}, {f()}, {f()}, {f()}, {rm}']
        if kind == 'div':
            if rng.randrange(2):
                return [f'fdiv.{s} {f()}, {f()}, {f()}, {rm}']
            return [f'fsqrt.{s} {f()}, {f()}, {rm}']
        if kind == 'short':
            op = rng.choice(('fsgnj', 'fsgnjn', 'fsgnjx', 'fmin', 'fmax'))
            return [f'{op}.{s} {f()}, {f()}, {f()}']
        if kind == 'compare':
            return [f'{rng.choice(("feq", "flt", "fle"))}.{s} {x()}, {f()}, {f()}']
        if kind == 'move':
            op = rng.choice(('fclass.s', 'fmv.x.w'))
            return [f'{"fclass.d" if s == "d" else op} {x()}, {f()}']
        if kind == 'f2i':
            return [f'{rng.choice(("fcvt.w", "fcvt.wu"))}.{s} {x()}, {f()}, {rm}']
        if kind == 'i2f':
            op = rng.choice(('w', 'wu'))
            # A 32-bit integer is always exact in D, so the assembler takes no mode.
            return [f'fcvt.{s}.{op} {f()}, {x()}' + (f', {rm}' if s == 's' else '')]
        if kind == 'flw':
            return [f'flw {f()}, {offset()}(x8)']
        if kind == 'fsw':
            return [f'fsw {f()}, {offset()}(x8)']
        if kind == 'value':
            # Mostly close exponents, so that additions cancel and divisions stay normal.
            if rng.randrange(3):
                value = rng.getrandbits(1) << 31 | rng.randint(120, 134) << 23 | \
                    rng.getrandbits(23)
            else:
                value = rng.choice(special)
            return [f'li x18, {value:#x}', f'fmv.w.x {f()}, x18']
        if kind == 'int':
            return [rng.choice((f'cpop {x()}, {x()}', f'xor {x()}, {x()}, {x()}',
                                f'addi {x()}, {x()}, {rng.randint(-99, 99)}',
                                f'sub {x()}, {x()}, {x()}'))]
        if kind == 'mem':
            return [rng.choice((f'lw {x()}, {offset()}(x8)', f'sw {x()}, {offset()}(x8)'))]
        op = 'mul' if kind == 'mul32' else 'div'
        return [f'{op} {x()}, {x()}, {x()}']

    def words(count):
        return [line for _ in range(count) for line in word()]

    double_events = (
        lambda: [f'fld {f()}, {rng.choice((1, 4, 12))}(x8)', *words(1)],
        lambda: [f'fsd {f()}, {rng.choice((2, 4, 20))}(x8)', *words(1)],
        # A branch either way, next to a pair of accesses.
        lambda: [f'fld {f()}, 24(x8)', f'bltu {x()}, {x()}, 1f', f'fsd {f()}, 24(x8)',
                 *words(2), '1:', f'fld {f()}, 24(x8)'],
        # FCVT.D.W and FCVT.D.S are exact but still reject a reserved rounding mode.
        lambda: [f'.insn r 0x53, {rng.randrange(8)}, 0x69, f1, x12, x0', *words(1)],
        lambda: [f'.insn r 0x53, {rng.randrange(8)}, 0x21, f1, f2, f0', *words(1)],
        # FMV.X.D and FCVT.L.D exist only in RV64; FCVT.D.D does not exist.
        lambda: ['.insn r 0x53, 0, 0x71, x12, f1, f0', *words(1)],
        lambda: ['.insn r 0x53, 0, 0x61, x12, f1, f2', *words(1)],
        lambda: ['.insn r 0x53, 0, 0x21, f1, f1, f1', *words(1)])

    def event():
        mask = rng.randrange(32)
        return rng.choice((
            lambda: [f'bne {x()}, {x()}, 1f', *words(rng.randint(1, 4)), '1:'],
            lambda: ['beq x0, x0, 1f', *words(4), '1:'],
            lambda: [f'frflags {x()}'],
            lambda: [f'fsflags {x()}, {x()}'],
            lambda: [f'csrrsi {x()}, fflags, {mask}'],
            lambda: [f'fsrmi {x()}, {rng.randrange(5)}'],
            lambda: [f'frcsr {x()}'],
            lambda: [f'li x18, {rng.randrange(5) << 5 | mask}', f'fscsr {x()}, x18'],
            # A reserved frm makes words with dynamic rounding illegal.
            lambda: [f'fsrmi {rng.randint(5, 7)}', *words(3), f'fsrmi {rng.randrange(5)}'],
            # Reserved static rounding mode, and a word of a missing format.
            lambda: [f'.insn r 0x53, {rng.choice((5, 6))}, 0, f1, f2, f3', *words(1)],
            lambda: [f'.insn r 0x53, 0, {2 if double else 1}, f1, f2, f3', *words(1)],
            lambda: [f'csrr {x()}, mstatus'],
            # FS Clean or Initial, one FP word, then FS is read again.
            lambda: ['li x18, 0x6000', 'csrc mstatus, x18',
                     f'li x18, {rng.choice((0x2000, 0x4000))}', 'csrs mstatus, x18',
                     *word(), f'csrr {x()}, mstatus'],
            # FS Off: FP words and FP CSRs are illegal.
            lambda: ['li x18, 0x6000', 'csrc mstatus, x18', *words(2),
                     f'frflags {x()}', 'li x18, 0x2000', 'csrs mstatus, x18'],
            lambda: [*words(1), 'ecall', *words(1)],
            lambda: [f'flw {f()}, 1(x8)', *words(1)],
            lambda: [f'fsw {f()}, 2(x8)', *words(1)],
            lambda: ['fence.i'], *(double_events if double else ())))()

    body = ['li x18, 0x2000', 'csrs mstatus, x18', 'fscsr x0']
    body += [f'fld f{reg}, {8 * reg}(x8)' if double else f'flw f{reg}, {4 * reg}(x8)'
             for reg in range(32)]
    body += [f'li x{reg}, {rng.randint(1, 1 << 30)}' for reg in range(12, 18)]
    for _ in range(blocks):
        body += words(rng.randint(8, 16)) + event()
    body += ['li x18, 0x2000', 'csrs mstatus, x18', 'frcsr x12']
    return cpu2_wrap(body, rng)


def cpu2_wrap(body, rng):
    """Shared M-only entry and resumable 32-bit synchronous trap handler."""
    return '\n'.join([
        '# File: program.S; cpu-v2-testplan CV01-CV14; clock: clk_sys.',
        '.option norvc', '.option norelax', '.section .text.init,"ax",@progbits',
        '.globl _start', '_start:', 'la x8, rand_data',
        'la x29, trap_handler', 'csrw mtvec, x29', *body,
        'la x31, tohost', 'li x1, 1', 'sw x1, 0(x31)', '1: j 1b',
        '.balign 4', 'trap_handler:', 'csrr x29, mepc', 'addi x29, x29, 4',
        'csrw mepc, x29', 'mret',
        '.section .tohost,"aw",@progbits', '.balign 64', '.globl tohost',
        'tohost: .dword 0', '.globl fromhost', 'fromhost: .dword 0',
        '.section .data,"aw",@progbits', '.balign 32', 'rand_data:',
        *[f'.word 0x{rng.getrandbits(32):08x}' for _ in range(512)], ''])


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    modes = parser.add_subparsers(dest='mode', required=True)
    for mode in ('generate', 'batch'):
        sub = modes.add_parser(mode)
        sub.add_argument('config', choices=CONFIGS)
        if mode == 'generate':
            sub.add_argument('seed', type=int)
        else:
            sub.add_argument('first_seed', type=int)
            sub.add_argument('stop_seed', type=int, help='exclusive upper bound')
        sub.add_argument('--c', action='store_true', help='include compressed ALU instructions')
    args = parser.parse_args()
    seeds = ([args.seed] if args.mode == 'generate'
             else range(args.first_seed, args.stop_seed))
    generated = Statistics()
    retired = Statistics()
    for seed in seeds:
        out, source, generator = write_program(args.config, seed, args.c)
        generated.merge(generator.stats)
        if args.mode == 'batch':
            retired.merge(build_run(out, source, generator, args.c))
        else:
            print(source)
    report = [f'config={args.config}; C={args.c}; seeds={seeds}',
              format_statistics('Generated (static)', generated)]
    if args.mode == 'batch':
        report.append(format_statistics('Spike retired (dynamic)', retired))
    text = '\n\n'.join(report) + '\n'
    report_dir = OUT / args.config / ('c' if args.c else 'no-c')
    name = (f'seed-{args.seed}/statistics.txt' if args.mode == 'generate' else
            f'statistics-{args.first_seed}-{args.stop_seed}.txt')
    (report_dir / name).write_text(text)
    print(text)


if __name__ == '__main__':
    main()
