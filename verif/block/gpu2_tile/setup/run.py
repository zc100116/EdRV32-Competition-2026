"""Exercise the setup context FIFO, real arithmetic, attribute requests and plane RAM."""
from pathlib import Path
import subprocess
import runpy

ROOT=Path(__file__).resolve().parents[4]
output=ROOT/'build/grt/setup'
output.mkdir(parents=True,exist_ok=True)
fixtures=runpy.run_path(str(Path(__file__).resolve().parents[1]/'setup_geometry/vectors.py'))
fixtures['generate'](output,512)
sources=[]
subprocess.run(['verilator','--lint-only','-Wall','-DSIM_MODE',
                '--top-module','edrv32_gpu2_tile_setup','-F','rtl/filelists/gpu2_tile.f',
                *sources],check=True,cwd=ROOT)
for attributes in (11,16):
    subprocess.run(['verilator','--binary','--timing','-j','2','-DSIM_MODE',
                    '--top-module','tb',f'-GATTRIBUTES={attributes}',
                    '--Mdir',str(output/f'obj{attributes}'),'-o','sim',
                    '-F','rtl/filelists/gpu2_tile.f',*sources,
                    'verif/block/gpu2_tile/setup/tb.sv'],check=True,cwd=ROOT)
    subprocess.run([str(output/f'obj{attributes}/sim')],check=True,cwd=ROOT)
