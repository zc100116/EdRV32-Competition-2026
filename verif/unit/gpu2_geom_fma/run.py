"""FP32 FMA lane test: generate vectors for one seed, build, simulate, report PASS/FAIL."""
from pathlib import Path
import subprocess
import sys
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
count = int(sys.argv[2]) if len(sys.argv) > 2 else 200000
output = ROOT / 'build/gpu2rw/geom_fma'
case = output / f'seed{seed}'
case.mkdir(parents=True, exist_ok=True)
generate(case / 'vectors.txt', seed, count)
sources = ['rtl/tech/edrv32_apm_gpu2_head.v', 'rtl/tech/edrv32_apm_gpu2_shift16.v',
           'rtl/tech/edrv32_apm_gpu2_u24xu24.v', 'rtl/gpu2/edrv32_gpu2_geom_fma.v']
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '-Wno-fatal', '-Wno-lint',
                '-Wno-style', '-Wno-INITIALDLY', '-DSIM_MODE', '-Irtl/include', '--top-module', 'tb', '--Mdir',
                str(output / 'obj'), '-o', 'sim', *sources, 'verif/unit/gpu2_geom_fma/tb.sv'],
               check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
result = subprocess.run([str(output / 'obj/sim'), f'+DIR={case}'],
                        cwd=ROOT, capture_output=True, text=True)
print('\n'.join(l for l in result.stdout.splitlines() if 'PASS' in l or 'FAIL' in l) or result.stderr)
sys.exit(0 if 'PASS' in result.stdout else 1)
