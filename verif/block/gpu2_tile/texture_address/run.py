"""Texture layout sub-block only; cache and final sampling comparisons are separate."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[4]
output = ROOT / 'build/grt/texture_address'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
sources = ['rtl/tech/edrv32_ram_gpu2_tile_16x32.v',
           'rtl/gpu2/edrv32_gpu2_tile_mip_bases.v',
           'rtl/gpu2/edrv32_gpu2_tile_texel_address.v']
for top in ('edrv32_gpu2_tile_mip_bases', 'edrv32_gpu2_tile_texel_address'):
    subprocess.run(['verilator', '--lint-only', '-Wall', '-DSIM_MODE', '-Irtl/include',
                    '--top-module', top, *sources], check=True, cwd=ROOT)
subprocess.run(['verilator', '--binary', '--timing', '-DSIM_MODE', '-Irtl/include',
                '-j', '1', '--top-module', 'tb', '--Mdir', str(output / 'obj'), '-o', 'sim',
                *sources, 'verif/block/gpu2_tile/texture_address/tb.sv'], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
