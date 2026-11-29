"""Build and run exact sixth-edge product-to-scratch writes."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
from vectors import generate

output = ROOT / 'build/grt/multiply'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
sources = ['rtl/tech/edrv32_ram_gpu2_setup_lut92.v',
           'rtl/tech/edrv32_apm_gpu2_setup_head.v',
           'rtl/tech/edrv32_apm_gpu2_setup_shift16.v',
           'rtl/tech/edrv32_apm_gpu2_tile_s49xs33.v',
           'rtl/gpu2/edrv32_gpu2_tile_multiply.v', 'verif/unit/gpu2_tile_multiply/tb.sv']
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '-DSIM_MODE', '-Irtl/include', '--Mdir', str(output / 'obj'), '-o', 'sim',
                *sources], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
