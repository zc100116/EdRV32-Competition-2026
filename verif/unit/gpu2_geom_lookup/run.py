"""Index lookup test: run.py seed draws [big] [pop_rate]; builds, simulates, PASS/FAIL."""
from pathlib import Path
import subprocess
import sys
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
draws = int(sys.argv[2]) if len(sys.argv) > 2 else 300
big = len(sys.argv) > 3 and sys.argv[3] == 'big'
pop_rate = sys.argv[4] if len(sys.argv) > 4 else '3'
output = ROOT / 'build/gpu2rw/geom_lookup'
case = output / f'seed{seed}'
print('draws %d misses %d prims %d' % generate(case, seed, draws, big))
sources = ['rtl/tech/edrv32_ram_gpu2_tile_16x32.v', 'rtl/tech/edrv32_ram_gpu2_tile_32x32.v',
           'rtl/gpu2/edrv32_gpu2_geom_lookup.v']
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '-Wno-fatal', '-Wno-lint',
                '-Wno-style', '-DSIM_MODE', '-Irtl/include', '--top-module', 'tb',
                '--Mdir', str(output / 'obj'), '-o', 'sim', *sources,
                'verif/unit/gpu2_geom_lookup/tb.sv'],
               check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
result = subprocess.run([str(output / 'obj/sim'), f'+DIR={case}', f'+SEED={seed}',
                         f'+POP_RATE={pop_rate}'], cwd=ROOT, capture_output=True, text=True)
print('\n'.join(l for l in result.stdout.splitlines() if 'PASS' in l or 'FAIL' in l)
      or result.stdout[-2000:] + result.stderr[-2000:])
sys.exit(0 if 'PASS' in result.stdout and 'FAIL' not in result.stdout else 1)
