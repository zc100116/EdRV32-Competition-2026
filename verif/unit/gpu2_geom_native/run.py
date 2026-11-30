#!/usr/bin/env python3
"""Bit-exact fixed-ready native requests; reference values come from Python v2."""
from pathlib import Path
import random
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2 import fp32 as f
from tools.regress import expand_files

OUT = ROOT / 'build/grg/native'
OUT.mkdir(parents=True, exist_ok=True)
rng = random.Random(20261130)
count = 2048
boundaries = [0, 0x80000000, 1, 0x80000001, 0x007fffff, 0x00800000,
              0x3f800000, 0xbf800000, 0x7f7fffff, 0x7f800000, 0xff800000, 0x7fc00000]


def vector(words):
    return ''.join(f'{word:08x}' for word in reversed(words))


with (OUT / 'vectors.txt').open('w') as stream:
    stream.write(f'{count}\n')
    for index in range(count):
        op = index % 4
        a, b, c = [[rng.getrandbits(32) for _ in range(4)] for _ in range(3)]
        if index < 256:
            a = [boundaries[(index + lane) % len(boundaries)] for lane in range(4)]
            b = [boundaries[(index // 4 + lane) % len(boundaries)] for lane in range(4)]
        if op == 2:
            a[3], b[3] = 0x7fc00000, 0x7f800000
        result = [f.fma(a[lane], b[lane], c[lane]) if op == 1
                  else f.mul(a[lane], b[lane]) for lane in range(4)]
        dot = f.dot(a, b, 3 if op == 2 else 4)
        stream.write(f'{op:x} {vector(a)} {vector(b)} {vector(c)} '
                     f'{vector(result)} {dot:08x}\n')
subprocess.run(['verilator', '--binary', '--timing', '--timescale', '1ns/1ps', '-j', '1',
                '--top-module', 'tb', '--Mdir', str(OUT / 'obj'), '-o', 'sim',
                *expand_files(ROOT / 'verif/unit/gpu2_geom_native/files.f')],
               cwd=ROOT, check=True)
subprocess.run([str(OUT / 'obj/sim'), '+VECTORS=' + str(OUT / 'vectors.txt')],
               cwd=ROOT, check=True)
