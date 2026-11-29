"""Exercise shared arithmetic with ten real geometry contexts and all source48 planes."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT=Path(__file__).resolve().parents[4]
output=ROOT/'build/grt/setup_geometry'
output.mkdir(parents=True,exist_ok=True)
generate(output)
new=['rtl/gpu2/edrv32_gpu2_tile_geometry.v']
subprocess.run(['verilator','--lint-only','-Wall','-DSIM_MODE',
                '--top-module','edrv32_gpu2_tile_geometry','-F','rtl/filelists/gpu2_tile.f',
                *new],check=True,cwd=ROOT)
for attributes in (11,16):
    subprocess.run(['verilator','--binary','--timing','-j','2','-DSIM_MODE',
                    '--top-module','tb',f'-GATTRIBUTES={attributes}',
                    '--Mdir',str(output/f'obj{attributes}'),'-o','sim',
                    '-F','rtl/filelists/gpu2_tile.f',*new,
                    'verif/block/gpu2_tile/setup_geometry/tb.sv'],check=True,cwd=ROOT)
    subprocess.run([str(output/f'obj{attributes}/sim')],check=True,cwd=ROOT)
