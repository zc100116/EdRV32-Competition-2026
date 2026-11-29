"""Run one common-exponent coefficient-to-scratch timing and old-data collision comparison."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
from vectors import generate

output = ROOT / 'build/grt/pack48'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
sources = ['rtl/tech/edrv32_ram_gpu2_setup_lut92.v',
           'rtl/gpu2/edrv32_gpu2_tile_pack48.v', 'verif/unit/gpu2_tile_pack48/tb.sv']
subprocess.run(['verilator', '--lint-only', '-Wall', '-DSIM_MODE', '-Irtl/include',
                '--top-module', 'edrv32_gpu2_tile_pack48', *sources[:-1]],
               check=True, cwd=ROOT)
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '-DSIM_MODE', '-Irtl/include', '--Mdir', str(output / 'obj'), '-o', 'sim',
                *sources], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
