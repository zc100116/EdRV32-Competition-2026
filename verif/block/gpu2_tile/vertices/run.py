"""Same-DDR vertex cache comparison, all flat/double/front-face states and pin conflicts."""
from pathlib import Path
import random
import struct
import subprocess
import sys

ROOT=Path(__file__).resolve().parents[4]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import setup,raster,tile

output=ROOT/'build/grt/vertices'
output.mkdir(parents=True,exist_ok=True)
rng=random.Random(0xcace64)
image=bytearray(65536)
slots=list(range(0,65536,128))
collisions=[a for a in slots if (a>>6&15)^(a>>10&15)==0]
others=[a for a in slots if a not in collisions]
allocation=iter(collisions[:18]+others)
addresses=[]
positions=[]
for triangle in range(30):
    a=(8+triangle%6*64,8+triangle//6*64)
    b=(a[0]+512+triangle,a[1])
    c=(a[0]+1,a[1]+512+triangle)
    if triangle==0:b=(a[0]+1,a[1]);c=(a[0],a[1]+1)
    if triangle==29:b=(a[0]+1,a[1]+1);c=(a[0]+2,a[1]+2)
    vertices=(a,c,b) if triangle%2 else (a,b,c)
    row=[]
    for v in vertices:
        address=next(allocation)
        row.append(address)
        record=[*v]+[rng.randrange(2)<<31 | rng.randrange(255)<<23 | rng.randrange(1<<23)
                      for _ in range(13)]+[0]
        back=[rng.randrange(2)<<31 | rng.randrange(255)<<23 | rng.randrange(1<<23)
              for _ in range(4)]+[0]*4
        image[address:address+96]=struct.pack('<24I',*(record+back))
    addresses.append(row)
    positions.append(vertices)
(output/'memory.hex').write_text(''.join(f'{v:08x}\n' for v in struct.unpack('<16384I',image)))


class DDR:
    def read(self,address,count):return image[address:address+count]


attributes=[2,4,5,6,7,8,9,10,11,12,13]
with (output/'vectors.txt').open('w') as file:
    file.write('8 64\n')
    for group in range(8):
        flat=bool(group&1)
        double=bool(group&2)
        cw=bool(group&4)
        for reference in range(64):
            index=(reference//2)%30
            vertices=positions[index]
            a,b,c=vertices
            area=raster.edge(a,b,c)
            back=(area>0)!=cw
            provoking=reference%3
            anchor=setup.anchor(vertices)
            factors=(b[0]-a[0],b[1]-a[1],c[0]-a[0],c[1]-a[1],
                     16*anchor[0]+8-a[0],16*anchor[1]+8-a[1])
            file.write(' '.join(f'{v:x}' for v in (*addresses[index],provoking,int(back),
                       int(area==0),*(v&((1<<18)-1) for v in factors),
                       (-anchor[0]//64)&127,(-anchor[1]//64)&127))+'\n')
            records=[tile.words(DDR(),address,24 if double else 16) for address in addresses[index]]
            for attr in attributes:
                selected=records
                if flat and 10<=attr<=13:selected=[records[provoking]]*3
                word=attr+6 if double and back and 10<=attr<=13 else attr
                expected=sum(record[word]<<(32*v) for v,record in enumerate(selected))
                file.write(f'{attr:x} {expected:024x}\n')
sources=[]
subprocess.run(['verilator','--lint-only','-Wall','-DSIM_MODE',
                '--top-module','edrv32_gpu2_tile_vertices','-F','rtl/filelists/gpu2_tile.f',
                *sources],check=True,cwd=ROOT)
subprocess.run(['verilator','--binary','--timing','-j','2','-DSIM_MODE','--top-module','tb',
                '--Mdir',str(output/'obj'),'-o','sim','-F','rtl/filelists/gpu2_tile.f',*sources,
                'verif/block/gpu2_tile/vertices/tb.sv'],check=True,cwd=ROOT)
subprocess.run([str(output/'obj/sim')],check=True,cwd=ROOT)
