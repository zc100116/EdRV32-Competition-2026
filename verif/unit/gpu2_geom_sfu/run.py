"""SFU test: generate vectors for one seed, build, simulate, report PASS/FAIL."""
from pathlib import Path
import subprocess
import sys
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
seed = int(sys.argv[1]) if len(sys.argv) > 1 else 1
count = int(sys.argv[2]) if len(sys.argv) > 2 else 100000
rates = sys.argv[3:5] if len(sys.argv) > 4 else ['4', '6']
output = ROOT / 'build/gpu2rw/geom_sfu'
case = output / f'seed{seed}'
case.mkdir(parents=True, exist_ok=True)
generate(case / 'vectors.txt', seed, count)
subprocess.run([sys.executable, '-B', 'tools/gpu2/gen_sfu_rom.py'], check=True, cwd=ROOT,
               stdout=subprocess.DEVNULL)
sources = ['rtl/tech/edrv32_apm_gpu2_head.v', 'rtl/tech/edrv32_apm_gpu2_shift16.v',
           'rtl/tech/edrv32_apm_gpu2_u24xu24.v', 'rtl/tech/edrv32_rom_gpu2_sfu_seed.v',
           'rtl/tech/edrv32_rom_gpu2_sfu_step.v',
           'rtl/tech/edrv32_ram_gpu2_tile_16x32.v', 'rtl/gpu2/edrv32_gpu2_geom_fma.v',
           'rtl/gpu2/edrv32_gpu2_geom_sfu.v']
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '-Wno-fatal', '-Wno-lint',
                '-Wno-style', '-Wno-INITIALDLY', '-Wno-MULTIDRIVEN', '-DSIM_MODE', '-Irtl/include',
                '--top-module', 'tb', '--Mdir', str(output / 'obj'), '-o', 'sim', *sources,
                'verif/unit/gpu2_geom_sfu/tb.sv'],
               check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
result = subprocess.run([str(output / 'obj/sim'), f'+DIR={case}', f'+ENG_RATE={rates[0]}',
                         f'+POST_RATE={rates[1]}'], cwd=ROOT,
                        capture_output=True, text=True)
print('\n'.join(l for l in result.stdout.splitlines() if 'PASS' in l or 'FAIL' in l)
      or result.stdout[-2000:] + result.stderr[-2000:])
sys.exit(0 if 'PASS' in result.stdout and 'FAIL' not in result.stdout else 1)
