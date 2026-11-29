"""Compare the integer diamond datapath to the v0.34 rational model and map its logic."""
from pathlib import Path
import subprocess
from vectors import generate
ROOT=Path(__file__).resolve().parents[3]
output=ROOT/'build/grt/diamond'
output.mkdir(parents=True,exist_ok=True)
generate(output)
rtl='rtl/gpu2/edrv32_gpu2_tile_diamond.v'
subprocess.run(['verilator','--lint-only','-Wall','--top-module','edrv32_gpu2_tile_diamond',rtl],
               check=True,cwd=ROOT)
subprocess.run(['verilator','--binary','--timing','-j','2','--top-module','tb',
                '--Mdir',str(output/'obj'),'-o','sim',rtl,
                'verif/unit/gpu2_tile_diamond/tb.sv'],check=True,cwd=ROOT)
subprocess.run([str(output/'obj/sim')],check=True,cwd=ROOT)
script=f'read_verilog {rtl}\nsynth -top edrv32_gpu2_tile_diamond -flatten -lut 6\nstat\nltp -noff\n'
(output/'resources.ys').write_text(script)
with (output/'resources.log').open('w') as log:
    subprocess.run(['yosys','-s',str(output/'resources.ys')],check=True,cwd=ROOT,
                   stdout=log,stderr=subprocess.STDOUT)
