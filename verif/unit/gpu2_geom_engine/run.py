"""Vertex engine test: generate vectors for one seed, build, simulate, report PASS/FAIL.
Usage: run.py [seed] [vertices] [mode random|d1]
"""
from pathlib import Path
import subprocess
import sys
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
count = int(sys.argv[2]) if len(sys.argv) > 2 else 3000
mode = sys.argv[3] if len(sys.argv) > 3 else 'random'
output = ROOT / 'build/gpu2rw/geom_engine'
case = output / f'{mode}{seed}'
generate(case, seed, count, mode)
sources = ['rtl/tech/edrv32_apm_gpu2_head.v', 'rtl/tech/edrv32_apm_gpu2_shift16.v',
           'rtl/tech/edrv32_apm_gpu2_u24xu24.v', 'rtl/tech/edrv32_ram_gpu2_geom_rf512.v',
           'rtl/tech/edrv32_ram_gpu2_sdp36.v', 'rtl/tech/edrv32_ram_gpu2_sdp72.v',
           'rtl/tech/edrv32_ram_gpu2_tile_16x32.v', 'rtl/gpu2/edrv32_gpu2_geom_fma.v',
           'rtl/gpu2/edrv32_gpu2_geom_short.v', 'rtl/gpu2/edrv32_gpu2_geom_engine.v']
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '-Wno-fatal', '-Wno-lint',
                '-Wno-style', '-Wno-INITIALDLY', '-Wno-MULTIDRIVEN', '-DSIM_MODE', '-Irtl/include',
                '--top-module', 'tb', '--Mdir', str(output / 'obj'), '-o', 'sim', *sources,
                'verif/unit/gpu2_geom_engine/tb.sv'],
               check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
args = [f'+DIR={case}']
if mode == 'd1':
    args += ['+SFU_MIN=75', '+SFU_SPAN=0', '+GAPS=0']
result = subprocess.run([str(output / 'obj/sim'), *args], cwd=ROOT, capture_output=True,
                        text=True)
print('\n'.join(l for l in result.stdout.splitlines() if 'PASS' in l or 'FAIL' in l)
      or result.stdout[-2000:] + result.stderr[-2000:])
sys.exit(0 if 'PASS' in result.stdout and 'FAIL' not in result.stdout else 1)
