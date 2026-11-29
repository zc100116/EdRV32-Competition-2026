"""Source48 datapath fixtures; the already-prepared area inverse is an input here."""
from pathlib import Path
import random
import sys
ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import setup, raster


def generate(output,count=112):
    rng=random.Random(0x405148)
    triangles=[((8,8),(1032,8),(8,1032)),((0,0),(1,0),(0,1)),
               ((0,0),(65535,65534),(65534,65533)),
               ((65536,0),(0,65536),(0,0)),
               ((-65528,-65528),(8,-65528),(-65528,8))]
    for i in range(count-5):
        a=(rng.randrange(-1024,1024),rng.randrange(-1024,1024))
        b=(a[0]+rng.randrange(32768,65536),a[1]+rng.randrange(1,1024))
        c=(a[0]+rng.randrange(1,1024),a[1]+rng.randrange(32768,65536))
        triangles.append((a,c,b) if i%2 else (a,b,c))
    special=[0,0x80000000,1,0x80000001,0x7fffff,0x807fffff,0x800000,
             0x3f800000,0xbf800000,0x3f000000,0x7f7fffff,0xff7fffff]
    with (output/'vectors.txt').open('w') as file:
        file.write(f'{len(triangles)}\n')
        for number,vertices in enumerate(triangles):
            area=raster.edge(*vertices)
            a,b,c=vertices
            if area<0:b,c=c,b
            inv=setup.inverse_area(abs(area))
            anchor=setup.anchor(vertices)
            factors=[b[0]-a[0],b[1]-a[1],c[0]-a[0],c[1]-a[1],
                     16*anchor[0]+8-a[0],16*anchor[1]+8-a[1]]
            file.write(f'{inv.m:x} {inv.e&1023:x} '+
                       ' '.join(f'{value&((1<<18)-1):x}' for value in factors)+
                       f' {int(area<0):x}\n')
            for attr in range(16):
                values=[special[(number*3+attr+v)%len(special)] if number<12 else
                        (rng.randrange(2)<<31 | rng.randrange(255)<<23 | rng.randrange(1<<23))
                        for v in range(3)]
                if attr%7==0:values=[values[0]]*3
                record=setup.source48(vertices,[setup.from_fp32(v) for v in values])
                packed=sum((v&((1<<48)-1))<<(48*k) for k,v in enumerate(record[:3]))
                packed|=(record[3]&1023)<<144
                raw=sum(value<<(32*k) for k,value in enumerate(values))
                file.write(f'{raw:024x} {packed:039x}\n')
    return triangles
