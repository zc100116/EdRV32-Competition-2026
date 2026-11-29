"""Packet expectations use exact dyadic offsets and the immutable pixel rounding model."""
from fractions import Fraction as F
from pathlib import Path
import random
import sys

ROOT=Path(__file__).resolve().parents[3]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import pixel


def power(e):return F(2)**e


def floor(value):return value.numerator//value.denominator


def clip(value,bound):return min(bound,max(-bound,value))


def packet(offset,exponent,maximum):
    biased=offset+F(1,2)
    if -85<=exponent<0:return 0,clip(floor(biased/power(exponent)),1<<110),0
    if 0<=exponent<24:return 1,clip(floor(biased),1<<110),0
    if exponent>=24:
        a,b=divmod(floor(biased),1<<exponent)
        return 2,clip(a,1<<110),min(maximum,b)
    integer=floor(offset)
    if integer<0:return 4,0,0
    if integer>=maximum:return 4,0,maximum
    return 3,clip(floor((offset-integer-F(1,2))/power(exponent)),1<<86),integer


def generate(output):
    rng=random.Random(0x0ff5e7)
    cases=[]
    for bits in (16,24):
        maximum=(1<<bits)-1
        for e in (-512,-200,-87,-86,-85,-48,-1,0,1,23,24,100,511):
            for integer in (-maximum,-1,0,1,127,maximum-1,maximum,maximum+1):
                for eps in (-1,0,1):
                    t=rng.randrange(-(1<<61),1<<61)
                    for offset in (F(integer)+F(1,2)+eps*power(max(-661,e-90)),
                                   -t*maximum*power(e)+integer-F(1,2)):
                        values=[t,-(1<<61),-1,0,1,(1<<61)-1]
                        values += [min((1<<61)-1,max(-(1<<61),t+v)) for v in (-1,1)]
                        cases.append((bits,e,offset,values))
        for _ in range(256):
            e=rng.randrange(-512,512)
            slope=rng.randrange(1<<47)
            factor=rng.randrange(-(1<<24),1<<24)
            offset=slope*factor*maximum*power(e+rng.randrange(-149,105)) +\
                rng.randrange(-(1<<24),1<<24)*power(rng.randrange(-149,105))
            cases.append((bits,e,offset,[rng.randrange(-(1<<61),1<<61) for _ in range(8)]))
    with (output/'vectors.txt').open('w') as file:
        file.write(f'{len(cases)}\n')
        for bits,e,offset,values in cases:
            maximum=(1<<bits)-1
            mode,a,b=packet(offset,e,maximum)
            file.write(f'{int(bits==24):x} {e&1023:x} {mode:x} {a&((1<<112)-1):028x} {b:06x} {len(values)}\n')
            for value in values:
                code=min(maximum,max(0,pixel.nearest(value*maximum*power(e)+offset)))
                file.write(f'{value&((1<<62)-1):016x} {code:06x}\n')
