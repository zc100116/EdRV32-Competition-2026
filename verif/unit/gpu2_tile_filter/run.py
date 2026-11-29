"""Build and run one exact filtering and texel expansion datapath test."""
from pathlib import Path
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(Path(__file__).parent))
from vectors import generate

output = ROOT / 'build/grt/filter'
output.mkdir(parents=True, exist_ok=True)
generate(output)
sources = ['rtl/tech/edrv32_apm_gpu2_head.v', 'rtl/gpu2/edrv32_gpu2_tile_filter.v',
           'rtl/gpu2/edrv32_gpu2_tile_decode.v', 'rtl/gpu2/edrv32_gpu2_tile_mip.v',
           'verif/unit/gpu2_tile_filter/tb.sv']
subprocess.run(['verilator', '--binary', '--timing', '-j', '1', '--top-module', 'tb',
                '-DSIM_MODE', '-Irtl/include', '--Mdir', str(output / 'obj'), '-o', 'sim',
                *sources], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
