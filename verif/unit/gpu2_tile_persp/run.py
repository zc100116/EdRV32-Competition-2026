"""Perspective unit test: generate vectors for one seed, build, simulate, report PASS/FAIL."""
from pathlib import Path
import subprocess
import sys
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
count = int(sys.argv[2]) if len(sys.argv) > 2 else 50000
output = ROOT / 'build/gpu2rw/persp'
case = output / f'seed{seed}'
case.mkdir(parents=True, exist_ok=True)
print('vectors', generate(case, seed, count))
sources = ['rtl/gpu2/edrv32_gpu2_tile_msb.v',
           'rtl/gpu2/edrv32_gpu2_tile_persp.v', 'rtl/tech/edrv32_apm_gpu2_tile_s25xs18.v',
           'rtl/tech/edrv32_rom_gpu2_tile_p18.v', 'rtl/tech/edrv32_ram_gpu2_tile_16x32.v']
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '-Wno-fatal', '-Wno-lint',
                '-Wno-style', '-DSIM_MODE', '-Irtl/include', '--top-module', 'tb', '--Mdir',
                str(output / 'obj'), '-o', 'sim', *sources, 'verif/unit/gpu2_tile_persp/tb.sv'],
               check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
result = subprocess.run([str(output / 'obj/sim'), f'+DIR={case}', f'+SEED={seed}'],
                        cwd=ROOT, capture_output=True, text=True)
print('\n'.join(l for l in result.stdout.splitlines() if 'PASS' in l or 'FAIL' in l) or result.stderr)
sys.exit(0 if 'PASS' in result.stdout else 1)
