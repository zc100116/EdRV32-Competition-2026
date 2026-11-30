"""One fixed frontend simulation against unchanged v2 model functions."""
from pathlib import Path
import subprocess
from vectors import generate

ROOT = Path(__file__).resolve().parents[4]
out = ROOT/'build/grt/fixed_front'
out.mkdir(parents=True,exist_ok=True)
generate(out)
subprocess.run(['verilator','--lint-only','-Wall','-DSIM_MODE','-Irtl/include',
                '--top-module','edrv32_gpu2_tile_fixed_front',
                '-F','verif/block/gpu2_tile/fixed_front/files.f'],check=True,cwd=ROOT)
subprocess.run(['verilator','--binary','--timing','-j','1','-DSIM_MODE',
                '--top-module','tb','--Mdir',str(out/'obj'),'-o','sim',
                '-F','verif/block/gpu2_tile/fixed_front/files.f'],check=True,cwd=ROOT)
subprocess.run([str(out/'obj/sim')],check=True,cwd=ROOT)
