"""Exact source48 slope times finite FP32 factor/units; pixel model supplies final codes."""
from fractions import Fraction as F
from pathlib import Path
import random
import sys

ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import fp32,pixel
from verif.unit.gpu2_tile_depth.vectors import packet,power,clip,floor


def generate(output):
    rng=random.Random(0x0ff62)
    patterns=(0,1,0x80000001,0x800000,0x3f800000,0xbf800000,0x3f000000,
              0xbf000000,0x7f7fffff,0xff7fffff)
    cases=[]
    for bits in (16,24):
        for e in (-512,-200,-87,-86,-85,-48,-1,0,1,23,24,100,511):
            for gx in (-(1<<47),-1,0,1,(1<<47)-1):
                for index,factor in enumerate(patterns):
                    cases.append((bits,e,gx,(1<<46)-1 if index%2 else 0,factor,
                                  patterns[(index*3+e)%len(patterns)],True))
                cases.append((bits,e,gx,-gx if gx!=-(1<<47) else 0,0,0,False))
        for _ in range(256):
            fp=lambda:rng.randrange(2)<<31 | rng.randrange(255)<<23 | rng.randrange(1<<23)
            cases.append((bits,rng.randrange(-512,512),rng.randrange(-(1<<47),1<<47),
                          rng.randrange(-(1<<47),1<<47),fp(),fp(),True))
    with (output/'vectors.txt').open('w') as file:
        file.write(f'{len(cases)}\n')
        for bits,e,gx,gy,factor,units,enabled in cases:
            maximum=(1<<bits)-1
            fm,fe=fp32.finite(factor);um,ue=fp32.finite(units)
            offset=(max(abs(gx),abs(gy))*fm*maximum*power(e+fe)+um*power(ue)) if enabled else F(0)
            mode,a,b=packet(offset,e,maximum)
            if mode==3:
                a=clip(floor((offset-b-F(1,2))/power(e)),1<<110)
            if not enabled and e<-85:mode,a,b=4,0,0
            values=[-(1<<61),-1,0,1,(1<<61)-1]
            values += [rng.randrange(-(1<<61),1<<61) for _ in range(3)]
            file.write(f'{int(bits==24):x} {e&1023:x} {gx&((1<<48)-1):012x} '+
                       f'{gy&((1<<48)-1):012x} {factor:08x} {units:08x} {int(enabled):x} '+
                       f'{mode:x} {a&((1<<112)-1):028x} {b:06x} {len(values)}\n')
            for value in values:
                code=min(maximum,max(0,pixel.nearest(value*maximum*power(e)+offset)))
                file.write(f'{value&((1<<62)-1):016x} {code:06x}\n')
