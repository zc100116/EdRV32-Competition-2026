"""Exact sample coordinate-to-address integration."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
output = ROOT / 'build/grt/texture_coordinates'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
sources = ['rtl/tech/edrv32_ram_gpu2_tile_16x32.v',
           'rtl/gpu2/edrv32_gpu2_tile_texel_axis.v',
           'rtl/gpu2/edrv32_gpu2_tile_texel_address.v',
           'rtl/gpu2/edrv32_gpu2_tile_texture_address.v']
subprocess.run(['verilator', '--lint-only', '-Wall', '-DSIM_MODE', '-Irtl/include',
                '--top-module', 'edrv32_gpu2_tile_texture_address', *sources], check=True, cwd=ROOT)
subprocess.run(['verilator', '--binary', '--timing', '-DSIM_MODE', '-Irtl/include',
                '-j', '1', '--top-module', 'tb', '--Mdir', str(output / 'obj'), '-o', 'sim',
                *sources, 'verif/unit/gpu2_tile_texture_address/tb.sv'], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
