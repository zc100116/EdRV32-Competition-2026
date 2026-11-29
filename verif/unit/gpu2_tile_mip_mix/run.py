"""Exact final mip color interpolation."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
output = ROOT / 'build/grt/mip_mix'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
sources = ['rtl/tech/edrv32_apm_gpu2_head.v', 'rtl/gpu2/edrv32_gpu2_tile_mip_mix.v']
subprocess.run(['verilator', '--lint-only', '-Wall', '-DSIM_MODE', '-Irtl/include',
                '--top-module', 'edrv32_gpu2_tile_mip_mix', *sources], check=True, cwd=ROOT)
subprocess.run(['verilator', '--binary', '--timing', '-DSIM_MODE', '-Irtl/include',
                '-j', '1', '--top-module', 'tb', '--Mdir', str(output / 'obj'), '-o', 'sim',
                *sources, 'verif/unit/gpu2_tile_mip_mix/tb.sv'], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
