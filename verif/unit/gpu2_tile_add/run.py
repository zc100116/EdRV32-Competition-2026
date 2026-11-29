"""Run one full raw/BF setup-add comparison including scratch write timing."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
from vectors import generate

output = ROOT / 'build/grt/add'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
sources = ['rtl/tech/edrv32_ram_gpu2_setup_lut92.v',
           'rtl/gpu2/edrv32_gpu2_tile_align48.v', 'rtl/gpu2/edrv32_gpu2_tile_add.v',
           'verif/unit/gpu2_tile_add/tb.sv']
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '-DSIM_MODE', '-Irtl/include', '--Mdir', str(output / 'obj'), '-o', 'sim',
                *sources], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
