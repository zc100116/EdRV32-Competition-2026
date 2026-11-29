"""Expected coverage comes directly from G-M07 symbolic rational slab clipping."""
from pathlib import Path
import random
import sys
ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import raster

def generate(output):
    rng=random.Random(0x6469616d)
    cases=[]
    for ax,ay in ((0,0),(8,8),(16,16),(1008,1008),(-8,-8)):
        for dx,dy in ((0,0),(1,0),(-1,0),(0,1),(0,-1),(64,0),(-64,0),
                      (0,64),(0,-64),(64,64),(-64,64),(64,-64),(-64,-64)):
            for x in (0,2,60,62):
                for y in (0,1,62,63):cases.append(((ax,ay),(ax+dx,ay+dy),x,y))
    for trial in range(50000):
        a=tuple(rng.randrange(-65536,65537) for _ in range(2))
        d=tuple(rng.randrange(-65536,65537) for _ in range(2))
        if trial%3==0:d=tuple(rng.randrange(-32,33) for _ in range(2))
        if trial%31==0:d=(0,0)
        b=tuple(a[k]+d[k] for k in range(2))
        n=rng.randrange(1025)
        probe=tuple((a[k]*(1024-n)+b[k]*n)//(1024*16)+rng.randrange(-2,3) for k in range(2))
        x,y=rng.randrange(32)*2,rng.randrange(64)
        translation=(16*(probe[0]-x),16*(probe[1]-y))
        a=tuple(a[k]-translation[k] for k in range(2))
        b=tuple(b[k]-translation[k] for k in range(2))
        cases.append((a,b,x,y))
    with (output/'vectors.txt').open('w') as file:
        file.write(f'{len(cases)}\n')
        for a,b,x,y in cases:
            delta=(b[0]-a[0],b[1]-a[1])
            edges=[raster.edge(a,b,(16*(x+lane)+8,16*y+8)) for lane in (0,1)]
            mask=sum(int(raster.diamond(a,b,x+lane,y))<<lane for lane in (0,1))
            values=[*(v&((1<<18)-1) for v in (*a,*delta)),x,y,
                    *(v&((1<<37)-1) for v in edges),mask]
            file.write(' '.join(f'{v:x}' for v in values)+'\n')
