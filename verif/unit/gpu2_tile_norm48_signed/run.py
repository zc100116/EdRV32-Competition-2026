"""C10 N10/S10 fixed directed vectors; original integer normal/plus references."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu.model.v2.setup import BF, normal, plus

output = ROOT / 'build/codex173/c10/signed/unit'
output.mkdir(parents=True, exist_ok=True)
coefficients = {0, 1, -1, -(1 << 80)}
for k in (7, 8, 45, 46, 47, 48, 65, 79):
    for m in ((1 << k) - 1, 1 << k, (1 << k) + 1):
        coefficients.update((m, -m))
for k in (1, 2, 18, 33):
    for m in (((1 << 46) + 1) * (1 << k) + (1 << (k - 1)),
              (1 << (47 + k)) - (1 << (k - 1))):
        for v in (m - 1, m, m + 1):
            coefficients.update((v, -v))
for z in (16, 17, 18):
    m = (1 << 64) + (1 << z)
    coefficients.update((m, -m))
norm_lines = []
for i, c in enumerate(sorted(coefficients)):
    e = (-196, -47, 0, 128)[i % 4]
    for frame in (0, 1):
        ref = normal(-c if frame else c, e)
        norm_lines.append('{:x} {:x} {:x} {:x} {:x} {:x}'.format(
            c & ((1 << 81) - 1), e & 4095, frame,
            int(ref.m < 0), abs(ref.m), ref.e & 4095))
(output / 'norm.txt').write_text(str(len(norm_lines)) + '\n' +
                                 '\n'.join(norm_lines) + '\n')
h = 1 << 46
pairs = [(0, 0, h, -10), (3, -7, 0, 0), (0, 0, 0, 0),
         (h, 0, -h, 0), (-h, 0, h, 0), (h, 0, h, 0), (-h, 0, -h, 0),
         (3, 0, h, -46), (3, 0, -h, -46),
         (h, 0, -h, -3), (h, 0, h, -4), (h, 0, -h, -50),
         (h, 0, h, -51), (h, 0, -h, -52),
         (h, -4, -h, 0), (-h, -4, h, 0)]
plus_lines = []
for am, ae, bm, be in pairs:
    ref = plus(BF(am, ae), BF(bm, be))
    fields = (int(am < 0), abs(am), ae & 4095,
              int(bm < 0), abs(bm), be & 4095,
              int(ref.m < 0), abs(ref.m), ref.e & 4095, abs(ref.m).bit_length())
    plus_lines.append(' '.join('{:x}'.format(v) for v in fields))
(output / 'plus.txt').write_text(str(len(plus_lines)) + '\n' +
                                 '\n'.join(plus_lines) + '\n')
print('N10 {} coefficients / {} vectors; S10 {} vectors'.format(
      len(coefficients), len(norm_lines), len(plus_lines)), flush=True)
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '-Wall', '-Wno-BLKSEQ',
                '--top-module', 'tb', '--Mdir', str(output / 'obj'), '-o', 'sim',
                '-F', 'verif/unit/gpu2_tile_norm48_signed/files.f'],
               check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
subprocess.run([str(output / 'obj/sim'), '+DIR={}'.format(output)], check=True, cwd=ROOT)
