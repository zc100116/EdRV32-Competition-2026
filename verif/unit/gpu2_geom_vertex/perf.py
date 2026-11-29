#!/usr/bin/env python3
"""Compile the canonical M8 D1 into the physical ISA and measure RTL, not a cycle model.

M8 is used only as the existing static instruction scheduler: its trace becomes PROGRAM
wait bytes. Its cycle estimate is neither reported nor compared. Numerical expectations
come exclusively from v2.vertex. RF visibility includes the two operand stages and the
write edge; SFU admission is aligned to the existing modulo-four hardware phase.
"""
from pathlib import Path
import random
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
sys.path.insert(0, str(ROOT / 'tools/gpu/study'))
import m8_vertex as compiler
from tools.gpu.model.v2 import fp32 as f, vertex as v
from tools.gpu.emu2.encode import program as encode
from tools.regress import expand_files

OUT = ROOT / 'build/grg/perf'
OUT.mkdir(parents=True, exist_ok=True)
ssa = compiler.compile_state(compiler.v.State(lights=1, texture=True))
original_duration = compiler.duration


def instruction_latency(ins, lanes):
    # Encoding uses measured macro latencies plus operand capture and RF visibility.
    delay = ({'RCP': 59, 'RSQ': 82, 'LOG2': 105, 'EXP2': 94}.get(ins.op)
             or (19 if ins.op in ('DP3', 'DP4') else 15 if ins.op in ('ADD', 'MUL', 'FMA')
                 else 6))
    return 1, delay


compiler.duration = instruction_latency
schedule = compiler.schedule(ssa, 4, 14)
compiler.duration = original_duration
code = [ins for ins in ssa if ins.op != 'LOAD_CONST']
constant_names = {ins.dst: ins.key for ins in ssa if ins.op == 'LOAD_CONST'}
constant_indices = {name: index for index, name in enumerate(constant_names)}
ordered = [code[index] for index in schedule['order']]
last_use = {source.reg: index for index, ins in enumerate(ordered) for source in ins.args
            if source.reg not in constant_names}
physical, free = {}, set(range(32))
result = []
for index, ins in enumerate(ordered):
    args = tuple(v.Source(constant_indices[source.reg] if source.reg in constant_names
                          else physical[source.reg], source.swizzle, source.negate,
                          source.absolute, source.reg in constant_names) for source in ins.args)
    tied = physical[ins.args[0].reg] if ins.op == 'MOV' and len(ins.args) == 2 else None
    if tied is not None:
        args = args[1:]
    for source in ins.args:
        if source.reg not in constant_names and last_use[source.reg] == index:
            free.add(physical[source.reg])
    destination = ''
    if ins.dst:
        destination = tied if tied is not None else min(free)
        free.discard(destination)
        physical[ins.dst] = destination
    result.append(v.Instruction(ins.op, destination, args, ins.mask, ins.key))
rng = random.Random(20261129)
inputs = compiler.v.random_inputs(rng)
constants = {index: [f.bits(x) for x in inputs[constant_names[name]]]
             for name, index in constant_indices.items()}
bodies, banks = encode(result, constants)
trace = schedule['trace']
waits = {}
previous = -1
for start, context, original_index in trace:
    waits[original_index, context] = start - previous - 1
    previous = start
program = []
for original_index, body in zip(schedule['order'], bodies):
    controls = sum(waits[original_index, context] << (8 * context) for context in range(14))
    assert all(waits[original_index, context] < 256 for context in range(14))
    program.append(body | controls << 64)
program += [0] * (1024 - len(program))
first_sfu = next(start for start, context, index in trace if code[index].op == 'RSQ')
phase = (-first_sfu - 6) & 3


def vector(words):
    return ''.join(f'{word:08x}' for word in reversed(words))


(OUT / 'program.hex').write_text(''.join(f'{word:044x}\n' for word in program))
(OUT / 'constants.hex').write_text(''.join(vector(words) + '\n' for words in banks))
attributes, expected = [], []
for context in range(14):
    data = compiler.v.random_inputs(rng)
    attrs = {key: [f.bits(x) for x in data.get(key, [1, 0, 0, 1])] for key in v.ATTRIBUTES}
    outputs = v.execute([v.decode(word) for word in bodies], attrs, constants)
    attributes.extend(attrs.get(key, [0] * 4) for key in (*v.ATTRIBUTES, '', ''))
    expected.extend(outputs.get(key, [0] * 4) for key in (*v.OUTPUTS, ''))
(OUT / 'attributes.hex').write_text(''.join(vector(words) + '\n' for words in attributes))
(OUT / 'expected.hex').write_text(''.join(vector(words) + '\n' for words in expected))
last_field = v.OUTPUTS.index(next(ins.key for ins in reversed(result)
                                if ins.op == 'STORE_VERTEX'))
if '--emit-only' in sys.argv:
    raise SystemExit(0)
subprocess.run([sys.executable, '-B', 'tools/gpu2/gen_sfu_rom.py'], cwd=ROOT, check=True)
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                *expand_files(ROOT / 'verif/unit/gpu2_geom_vertex/files.f')], cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim'), '+DATA=' + str(OUT), '+ENTRY=0', '+BATCHES=32',
                '+FIELDS=4', '+PHASE=' + str(phase), '+LAST=' + str(last_field)],
               cwd=ROOT, check=True)
