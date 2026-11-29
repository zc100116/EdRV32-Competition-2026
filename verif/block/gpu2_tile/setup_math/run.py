"""Compare all source48 coefficients; inverse preparation is outside this sub-block."""
from pathlib import Path
import subprocess
from vectors import generate
ROOT=Path(__file__).resolve().parents[4]
out=ROOT/'build/grt/setup_math'
out.mkdir(parents=True,exist_ok=True)
generate(out)
for attributes in (11,16):
    subprocess.run(['verilator','--binary','--timing','-j','2','-DSIM_MODE',
                    '--top-module','tb',f'-GATTRIBUTES={attributes}',
                    '--Mdir',str(out/f'obj{attributes}'),'-o','sim',
                    '-F','rtl/filelists/gpu2_tile.f',
                    'verif/block/gpu2_tile/setup_math/tb.sv'],check=True,cwd=ROOT)
    subprocess.run([str(out/f'obj{attributes}/sim')],check=True,cwd=ROOT)
