"""Texture unit test: build, generate vectors for one seed, simulate, report PASS/FAIL."""
from pathlib import Path
import subprocess
import sys
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
count = int(sys.argv[2]) if len(sys.argv) > 2 else 4000
output = ROOT / 'build/gpu2rw/tex'
case = output / f'seed{seed}'
case.mkdir(parents=True, exist_ok=True)
print('vectors', generate(case, seed, count))
sources = [line for line in (ROOT / 'build/gpu2rw/tex.f').read_text().split() if line]
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '-Wno-fatal', '-Wno-lint',
                '-Wno-style', '-Wno-INITIALDLY', '-Irtl/include', '--top-module', 'tb', '--Mdir',
                str(output / 'obj'), '-o', 'sim', *sources, 'verif/unit/gpu2_tile_tex/tb.sv'],
               check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
result = subprocess.run([str(output / 'obj/sim'), f'+DIR={case}', f'+SEED={seed}'],
                        cwd=ROOT, capture_output=True, text=True)
print('\n'.join(l for l in result.stdout.splitlines() if 'PASS' in l or 'FAIL' in l) or result.stderr)
sys.exit(0 if 'PASS' in result.stdout else 1)
