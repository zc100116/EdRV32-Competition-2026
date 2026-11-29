"""Immutable DDR images and expected normalized-UV texture samples from the v2 model."""
from functools import lru_cache
from pathlib import Path
import random
import struct
import sys

ROOT=Path(__file__).resolve().parents[4]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import texture,persp,setup,tile


def packed(value):
    return ((value.e&1023)<<19) | ((value.m<0)<<18) | abs(value.m)


def generate(output):
    rng=random.Random(0x564cad)
    memory=rng.getrandbits(262144*8).to_bytes(262144,'little')
    class DDR:
        def read(self,address,count):return memory[address:address+count]
    (output/'memory.hex').write_text(''.join(f'{v:08x}\n' for v in struct.unpack('<65536I',memory)))
    @lru_cache(maxsize=None)
    def levels(base,lw,lh,last,fmt,bf):
        raw=texture.read_levels(DDR(),base,1<<lw,1<<lh,texture.FORMATS[fmt],last+1)
        def expand(c):
            return ((0,0,0,c[3]),(c[0],c[0],c[0],255),(c[0],c[0],c[0],c[3]),
                    (*c[:3],255),c)[bf]
        return tuple(tuple(tuple(expand(c) for c in row) for row in image) for image in raw)
    states=[]
    for dense in (1,2):
        cfgs=[]
        for unit in range(2):
            cfgs.append((0,4,4,4,4,1 if dense==1 else 5,1,0,0,0x1000+unit*0x8000))
        states.append((cfgs,512,dense,False))
    for fmt in range(8):
        for bf in range(5):
            for minimum in range(6):
                for maximum in range(2):
                    cfgs=[]
                    for unit in range(2):
                        f=(fmt+unit*3)%8;b=(bf+unit)%5
                        lw=(fmt+minimum+unit)%7;lh=(bf+maximum+unit)%7
                        last=(fmt+bf+minimum)%(max(lw,lh)+1)
                        cfgs.append((f,b,lw,lh,last,(minimum+unit*2)%6,maximum^unit,
                                     (fmt+unit)%2,(bf+unit)%2,0x1000+unit*0x28000))
                    states.append((cfgs,16,0,(len(states)%60)==1))
    with (output/'vectors.txt').open('w') as file:
        file.write(f'{len(states)}\n')
        for number,(cfgs,count,dense,invalidate) in enumerate(states):
            words=[]
            for fmt,bf,lw,lh,last,minimum,maximum,ws,wt,base in cfgs:
                cfg=1|(fmt<<1)|(bf<<4)|(lw<<7)|(lh<<11)|(last<<15)|\
                    (minimum<<19)|(maximum<<22)|(ws<<23)|(wt<<24)
                words.extend((cfg,base))
            file.write(' '.join(f'{v:x}' for v in words)+f' {count} {dense} {int(invalidate)}\n')
            for index in range(count):
                unit=index%2;row=(index//2)%2
                fmt,bf,lw,lh,last,minimum,maximum,ws,wt,base=cfgs[unit]
                lod=(0 if dense==1 else 128) if dense else \
                    (-4096,-1,0,1,127,128,129,255,256,383,384,385,1024,5000,-128,900)[index]
                uv=[]
                for lane in range(2):
                    if dense:
                        uv.append((setup.BF(180224+lane*16384,-20),setup.BF(180224,-20)))
                    else:
                        coords=[]
                        for component in range(2):
                            e=(-512,-25,-18,-17,-16,-1,0,511)[(index+lane+component)%8]
                            m=rng.randrange(1<<17,1<<18)*(-1 if (index+component)%3==0 else 1)
                            coords.append(setup.BF(m,e) if index%7 else setup.BF(0))
                        uv.append(tuple(coords))
                expected=[]
                images=levels(base,lw,lh,last,fmt,bf)
                for coords in uv:
                    positions=[persp.texel_q8(coords,max(1,(1<<lw)>>level),
                                             max(1,(1<<lh)>>level)) for level in range(last+1)]
                    color=texture.sample(images,positions,lod,tile.MIN_FILTERS[minimum],
                                         ('NEAREST','LINEAR')[maximum],
                                         ('REPEAT','CLAMP_TO_EDGE')[ws],
                                         ('REPEAT','CLAMP_TO_EDGE')[wt])
                    expected.append(sum(c<<(8*k) for k,c in enumerate(color)))
                u=sum(packed(coords[0])<<(29*lane) for lane,coords in enumerate(uv))
                v=sum(packed(coords[1])<<(29*lane) for lane,coords in enumerate(uv))
                rgba=expected[0]|expected[1]<<32
                tag=(number*521+index)&65535
                file.write(f'{unit:x} {row:x} {tag:x} {u:x} {v:x} {lod&1048575:x} {rgba:016x}\n')
