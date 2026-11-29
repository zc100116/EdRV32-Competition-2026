"""Compare exact signed62 interpolation over full tiles against v2 setup.evaluate."""
from pathlib import Path
import random
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import setup

output=ROOT/'build/grt/interpolate'
output.mkdir(parents=True,exist_ok=True)
rng=random.Random(0x62ab04)
attributes=(2,4,5,6,7,8,9,10,11,12,13,14)
with (output/'vectors.txt').open('w') as file:
    file.write('8\n')
    for triangle in range(8):
        records=[]
        for attr in attributes:
            source=tuple(rng.randrange(-(1<<47),(1<<47)) for _ in range(3))
            if triangle==0:source=(0,0,0)
            e=rng.randrange(-512,512)
            record=setup.relocate((*source,e),(0,0),(127*64,127*64))
            records.append(record)
            file.write(' '.join(f'{v&((1<<bits)-1):x}' for v,bits in
                               zip((attr,*record),(4,62,48,48,10)))+'\n')
        for y in range(0,64,2):
            for x in range(0,64,2):
                for yy in (y,y+1):
                    for record in records:
                        pair=sum((setup.evaluate(record,(0,0),xx,yy).m&((1<<62)-1))<<(62*lane)
                                 for lane,xx in enumerate((x,x+1)))
                        file.write(f'{pair:031x}\n')
subprocess.run(['verilator','--lint-only','-Wall','--top-module',
                'edrv32_gpu2_tile_interpolate','rtl/gpu2/edrv32_gpu2_tile_interpolate.v'],
               check=True,cwd=ROOT)
subprocess.run(['verilator','--binary','--timing','-j','2','--top-module','tb',
                '--Mdir',str(output/'obj'),'-o','sim',
                'rtl/gpu2/edrv32_gpu2_tile_interpolate.v',
                'verif/unit/gpu2_tile_interpolate/tb.sv'],check=True,cwd=ROOT)
subprocess.run([str(output/'obj/sim')],check=True,cwd=ROOT)
