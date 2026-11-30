"""Existing setup corpus, exact raster edges and the source48 area reciprocal."""
from pathlib import Path
import importlib.util
import random
import sys

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import setup, raster
spec = importlib.util.spec_from_file_location(
    'setup_corpus',ROOT/'verif/block/gpu2_tile/setup_math/vectors.py')
corpus = importlib.util.module_from_spec(spec)
spec.loader.exec_module(corpus)


def generate(output):
    triangles = corpus.generate(output,count=512)
    triangles += [((8,8),(8,8),(8,8)),((0,0),(1024,1024),(2048,2048))]
    rows = []
    for number,vertices in enumerate(triangles):
        a,b,c = vertices
        area = raster.edge(a,b,c)
        anchor = setup.anchor(vertices)
        ox,oy = (16*anchor[k]+8-a[k] for k in range(2))
        tx,ty = number%32,(number//32)%32
        rx,ry = ((tx-anchor[0]//64)&127,(ty-anchor[1]//64)&127)
        clockwise = (number//3)&1
        fields = [b[0]-a[0],b[1]-a[1],c[0]-a[0],c[1]-a[1],ox,oy]
        raw = sum((value&0x3ffff)<<(18*k) for k,value in enumerate(fields))
        raw |= rx<<108 | ry<<115 | clockwise<<122
        oriented = (a,c,b) if area<0 else (a,b,c)
        a,b,c = oriented
        geom = sum((value&0x3ffff)<<(18*k) for k,value in enumerate(
            (b[0]-a[0],b[1]-a[1],c[0]-a[0],c[1]-a[1],ox,oy)))
        geom |= rx<<108 | ry<<115
        p = (tx*1024+8,ty*1024+8)
        pairs = ((a,b),(b,c),(c,a))
        edges = sum((raster.edge(u,v,p)&((1<<37)-1))<<(37*k)
                    for k,(u,v) in enumerate(pairs))
        steps = 0
        top = 0
        for k,(u,v) in enumerate(pairs):
            dx,dy = v[0]-u[0],v[1]-u[1]
            steps |= ((-dy*16)&((1<<22)-1))<<(44*k)
            steps |= ((dx*16)&((1<<22)-1))<<(44*k+22)
            top |= int(dy<0 or (dy==0 and dx>0))<<k
        inv = setup.inverse_area(abs(area)) if area else setup.BF(0,0)
        flags = int(area==0) | int((area>=0)!=bool(clockwise))<<1 | int(area<0)<<2
        rows.append(f'{number%10:x} {32 if number%3==0 else 30:x} {raw:031x} '
                    f'{flags:x} {((inv.e&1023)<<32)|inv.m:011x} '
                    f'{geom:031x} {edges:028x} {steps:033x} {top:x}')
    (output/'headers.txt').write_text(str(len(rows))+'\n'+'\n'.join(rows)+'\n')
    rng = random.Random(0xB130)
    products = []
    for k in range(1024):
        a = rng.randrange(-(1<<48),1<<48)
        b = rng.randrange(-(1<<32),1<<32)
        products.append(f'{a&((1<<49)-1):013x} {b&((1<<33)-1):09x} '
                        f'{a*b&((1<<82)-1):021x}')
    (output/'products.txt').write_text(str(len(products))+'\n'+'\n'.join(products)+'\n')
