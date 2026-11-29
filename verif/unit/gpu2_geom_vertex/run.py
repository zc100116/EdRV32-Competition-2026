#!/usr/bin/env python3
"""VT04/05: physical ISA, masked RF writes, constants, swizzles, loops and END drain."""
from pathlib import Path
import random
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import fp32 as f, vertex as v
from tools.gpu.emu2.encode import program as encode
from tools.regress import expand_files

OUT = ROOT / 'build/grg/vertex'
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(20261129)
constants = {i: [f.bits(rng.uniform(.1, 1)) for _ in range(4)] for i in range(128)}
constants[127] = [f.bits(.25)] * 4
code = [v.Instruction('LOAD_ATTR', i, key=key) for i, key in enumerate(v.ATTRIBUTES)]
code += [v.Instruction('MOV', i, (v.Source(i, constant=True),)) for i in range(6, 32)]
for op in range(1, 14):
    for variant in range(4):
        args = (v.Source(variant, 'wzyx' if variant & 1 else 'xyzw', variant == 1,
                         variant == 2),
                v.Source(127 if op >= 10 else 126, 'yxwz', variant == 1, constant=True),
                v.Source(125, 'zwxy', variant == 2, constant=True))
        args = ((args[1],) if op in (1, 10, 11, 12, 13) else args if op in (4, 7)
                else args[:2])
        code.append(v.Instruction(v.OPCODES[op], variant + 8, args,
                                  ('xyzw', 'x', 'yz', 'w')[variant]))
for stride, base, count in ((2, 96, 1), (8, 64, 8)):
    code += [v.Instruction('LOOP', count=count),
             v.Instruction('LOAD_CONST_REL', 30, base=base, stride=stride),
             v.Instruction('ADD', 0, (v.Source(0), v.Source(30))),
             v.Instruction('ENDLOOP')]
code += [v.Instruction('STORE_VERTEX', args=(v.Source(i),), key=key,
                       mask='x' if i >= 5 else 'xyzw') for i, key in enumerate(v.OUTPUTS)]
code += [v.Instruction('END')]
bodies, banks = encode(code, constants)
entry = 1024 - len(bodies)
rows = [0] * 1024
for i, body in enumerate(bodies):
    rows[entry + i] = body | 110 << 64
(OUT / 'program.hex').write_text(''.join(f'{row:044x}\n' for row in rows))
(OUT / 'entry.txt').write_text(str(entry))


def vector(words):
    return ''.join(f'{word:08x}' for word in reversed(words))


(OUT / 'constants.hex').write_text(''.join(vector(words) + '\n' for words in banks))
attrs, expected = [], []
for context in range(14):
    inputs = {key: [f.bits(rng.uniform(-2, 2)) for _ in range(4)] for key in v.ATTRIBUTES}
    outputs = v.execute([v.decode(word) for word in bodies], inputs, constants)
    attrs += [inputs.get(key, [0] * 4) for key in (*v.ATTRIBUTES, '', '')]
    expected += [outputs.get(key, [0] * 4) for key in (*v.OUTPUTS, '')]
(OUT / 'attributes.hex').write_text(''.join(vector(words) + '\n' for words in attrs))
(OUT / 'expected.hex').write_text(''.join(vector(words) + '\n' for words in expected))
subprocess.run([sys.executable, '-B', 'tools/gpu2/gen_sfu_rom.py'], cwd=ROOT, check=True)
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                *expand_files(ROOT / 'verif/unit/gpu2_geom_vertex/files.f')], cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim'), '+DATA=' + str(OUT), '+ENTRY=' + str(entry)],
               cwd=ROOT, check=True)
