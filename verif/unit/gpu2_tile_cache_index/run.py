"""Exact set/tag arithmetic for every supported cache capacity."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[3]
output = ROOT / 'build/grt/cache_index'
output.mkdir(parents=True, exist_ok=True)
generate(output / 'vectors.txt')
sources = ['rtl/tech/edrv32_apm_gpu2_head.v', 'rtl/gpu2/edrv32_gpu2_tile_product18.v',
           'rtl/gpu2/edrv32_gpu2_tile_cache_index.v']
for kib in (64, 128, 192):
    subprocess.run(['verilator', '--lint-only', '-Wall', '-DSIM_MODE', '-Irtl/include',
                    '--top-module', 'edrv32_gpu2_tile_cache_index', f'-GCACHE_KIB={kib}',
                    *sources], check=True, cwd=ROOT)
subprocess.run(['verilator', '--binary', '--timing', '-DSIM_MODE', '-Irtl/include', '-j', '1',
                '--top-module', 'tb', '--Mdir', str(output / 'obj'), '-o', 'sim',
                *sources, 'verif/unit/gpu2_tile_cache_index/tb.sv'], check=True, cwd=ROOT)
subprocess.run([str(output / 'obj/sim')], check=True, cwd=ROOT)
