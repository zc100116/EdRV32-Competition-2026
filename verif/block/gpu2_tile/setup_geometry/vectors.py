"""Source48 plus real shared-area inverse and positive-oriented Q4 edge fixtures."""
from pathlib import Path
import runpy
import sys

ROOT=Path(__file__).resolve().parents[4]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import setup,raster


def generate(output,count=112):
    math=runpy.run_path(str(Path(__file__).resolve().parents[1]/'setup_math/vectors.py'))
    triangles=math['generate'](output,count)
    with (output/'geometry.txt').open('w') as file:
        for number,vertices in enumerate(triangles):
            a,b,c=vertices
            anchor=setup.anchor(vertices)
            rel=(number%16,(number//16)%16)
            factors=(b[0]-a[0],b[1]-a[1],c[0]-a[0],c[1]-a[1],
                     16*anchor[0]+8-a[0],16*anchor[1]+8-a[1])
            positive=raster.positive(vertices)
            point=(16*(anchor[0]+64*rel[0])+8,16*(anchor[1]+64*rel[1])+8)
            edges=[raster.edge(positive[k],positive[(k+1)%3],point) for k in range(3)]
            sx=[-(positive[(k+1)%3][1]-positive[k][1])*16 for k in range(3)]
            sy=[(positive[(k+1)%3][0]-positive[k][0])*16 for k in range(3)]
            tl=sum(int(raster.top_left(positive[k],positive[(k+1)%3]))<<k for k in range(3))
            values=[*(v&((1<<18)-1) for v in factors),*rel,
                    *(v&((1<<37)-1) for v in edges),
                    *(v&((1<<22)-1) for v in (*sx,*sy)),tl]
            file.write(' '.join(f'{v:x}' for v in values)+'\n')
