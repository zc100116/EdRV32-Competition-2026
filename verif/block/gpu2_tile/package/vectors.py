"""Generate same-DDR T-package expectations, including a host update before invalidation."""
from fractions import Fraction as F
from pathlib import Path
import random
import struct
import sys

ROOT=Path(__file__).resolve().parents[4]
sys.path.insert(0,str(ROOT))
from tools.gpu.model.v2 import ddr,fp32,setup,raster,persp,pixel,texture,tile


def rgba(c):return sum(v<<(8*i) for i,v in enumerate(c))


def expand(c,base):
    return {'A':(0,0,0,c[3]),'L':(c[0],c[0],c[0],255),'LA':(c[0],c[0],c[0],c[3]),
            'RGB':(*c[:3],255),'RGBA':c}[base]


def primitive_packets(memory,addresses,provoking,state,origin,width,height,bits):
    """Triangles, lines and points (model tile.primitive), quads in row-major order."""
    records=[tile.words(memory,a,16) for a in addresses]
    vertices=tuple(tuple(v-(1<<32) if v>>31 else v for v in record[:2]) for record in records)
    count=len(vertices)
    area=raster.edge(*vertices) if count==3 else 1
    if not area or count==2 and vertices[0]==vertices[1]:return
    back=count==3 and (area>0)!=bool(state.flags&(1<<9))
    colors=[tile.words(memory,a+64,8)[:4] for a in addresses] if back and state.flags&256 else\
        [r[10:14] for r in records]
    if state.flags&128:colors=[colors[provoking]]*count
    attrs={2:[r[2] for r in records]}
    attrs.update({10+c:[v[c] for v in colors] for c in range(4)})
    if state.flags&1024:attrs[14]=[r[14] for r in records]
    images={}
    for unit,t in enumerate(state.textures):
        if t.enabled:
            attrs.update({4+unit*3+c:[r[4+unit*3+c] for r in records] for c in range(3)})
            raw=texture.read_levels(memory,t.base,t.width,t.height,t.format,t.count)
            images[unit]=tuple(tuple(tuple(expand(c,t.base_format) for c in row) for row in image)
                               for image in raw)
    anchor=setup.anchor(vertices)
    planes={a:setup.relocate(setup.source48(vertices,[setup.from_fp32(v) for v in values]),
                              anchor,origin) for a,values in attrs.items()}
    def value(attr,x,y):return setup.evaluate(planes[attr],origin,x,y)
    def uv(unit,x,y):return persp.coordinates(*(value(4+unit*3+c,x,y) for c in range(3)))
    # gpu-v2-spec 2.6.11 (model tile.primitive): Q16 fixed planes, PolygonOffset terms
    # rounded separately and added to the Z start.
    depth_max=(1<<bits)-1
    offset=0
    if count==3 and state.flags&64:
        gx,gy=(pixel.exact(setup.BF(v,planes[2][3])) for v in planes[2][1:3])
        offset=(pixel.nearest(max(abs(gx),abs(gy))*state.factor*depth_max*(1<<setup.FIXED_BITS))
                +pixel.nearest(state.units*(1<<setup.FIXED_BITS)))
    fixed={2:setup.fixed_plane(planes[2],depth_max,42,offset)}
    fixed.update({10+c:setup.fixed_plane(planes[10+c],255,26) for c in range(4)})
    if 14 in planes:fixed[14]=setup.fixed_plane(planes[14],4096,31)
    def out(attr,x,y,maximum):return setup.fixed_output(fixed[attr],origin,x,y,maximum)
    coverage=raster.coverage(vertices,state.flags)
    for yy in range(0,64,2):
        for xx in range(0,64,2):
            lods={}
            for row in (0,1):
                mask=0
                for lane in (0,1):
                    x,y=origin[0]+xx+lane,origin[1]+yy+row
                    if x<width and y<height and coverage(x,y) and\
                       (not state.flags&1 or tile.inside(state.scissor,x,y)):mask|=1<<lane
                if not mask:continue
                depths=[];primaries=[];texels=[[],[]];fogs=[]
                for lane in (0,1):
                    x,y=origin[0]+xx+lane,origin[1]+yy+row
                    primaries.append(rgba(tuple(out(10+c,x,y,255) for c in range(4))))
                    depths.append(out(2,x,y,depth_max))
                    fogs.append(out(14,x,y,4096) if state.flags&1024 else 0)
                    for unit,t in enumerate(state.textures):
                        if not t.enabled:texels[unit].append(0);continue
                        if unit not in lods:
                            quad=[uv(unit,origin[0]+xx+dx,origin[1]+yy+dy)
                                  for dy in (0,1) for dx in (0,1)]
                            lods[unit]=persp.lod(quad,t.width,t.height)
                        coords=[persp.texel_q8(uv(unit,x,y),max(1,t.width>>k),max(1,t.height>>k))
                                for k in range(t.count)]
                        texels[unit].append(rgba(texture.sample(images[unit],coords,lods[unit],
                                                t.minimum,t.maximum,t.wrap_s,t.wrap_t)))
                yield (0,mask,xx|((xx+1)<<6),(yy+row)|((yy+row)<<6),
                       depths[0]|depths[1]<<24,primaries[0]|primaries[1]<<32,
                       texels[0][0]|texels[0][1]<<32,texels[1][0]|texels[1][1]<<32,
                       fogs[0]|fogs[1]<<13,
                       coverage(origin[0]+xx,origin[1]+yy+row)|
                       coverage(origin[0]+xx+1,origin[1]+yy+row)<<8)


def rect_packets(memory,address,state,origin,width,height,bits):
    """gpu-v2-spec 2.11: x-even pixel pairs of the clipped rectangle in row order."""
    w=tile.words(memory,address,24)
    x0,y0,x1,y1=(tile.signed32(v) for v in w[:4])
    xs,ys=-((8-x0)//16),-((8-y0)//16)
    depth_max=(1<<bits)-1
    depth=min(depth_max,max(0,pixel.nearest(tile.fp_exact(w[4])*depth_max)))
    fog=w[6]&8191 if state.flags&1024 else 0
    discard=bool(w[6]&(1<<13))
    def coord(base,x,y):
        s0,t0,sx,tx,sy,ty=(tile.signed32(v) for v in w[base:base+6])
        s,t=s0+(x-xs)*sx+(y-ys)*sy,t0+(x-xs)*tx+(y-ys)*ty
        return s,t,max(abs(sx),abs(tx),abs(sy),abs(ty))
    units={}
    for unit,t in enumerate(state.textures):
        if t.enabled:
            raw=texture.read_levels(memory,t.base,t.width,t.height,t.format,t.count)
            units[unit]=(t,tuple(tuple(tuple(expand(c,t.base_format) for c in row) for row in image)
                                 for image in raw),persp.lod_span(coord(8+8*unit,0,0)[2]))
    def covered(x,y):
        if not (x0<=16*x+8<x1 and y0<=16*y+8<y1 and origin[0]<=x<origin[0]+64 and
                origin[1]<=y<origin[1]+64 and x<width and y<height):return False
        if state.flags&1 and not tile.inside(state.scissor,x,y):return False
        if not discard:return True
        s,t,_=coord(8,x,y)
        return 0<=s<state.textures[0].width<<16 and 0<=t<state.textures[0].height<<16
    for y in range(origin[1],origin[1]+64):
        for x in range(origin[0],origin[0]+64,2):
            mask=covered(x,y)|covered(x+1,y)<<1
            if not mask:continue
            texels=[0,0]
            for unit,(t,images,lod) in units.items():
                for lane in (0,1):
                    s,tt,_=coord(8+8*unit,x+lane,y)
                    coords=[(s>>(8+k),tt>>(8+k)) for k in range(t.count)]
                    texels[unit]|=rgba(texture.sample(images,coords,lod,t.minimum,t.maximum,
                                                      t.wrap_s,t.wrap_t))<<(32*lane)
            xx,yy=x-origin[0],y-origin[1]
            yield (0,mask,xx|((xx+1)<<6),yy|(yy<<6),depth|depth<<24,
                   (w[5]&0xffffffff)*0x100000001,texels[0],texels[1],fog|fog<<13,65535)


def generate(output,aligned=False,native_layout=True):
    rng=random.Random(0x7061636b)
    memory=ddr.Ddr()
    memory.write(0x20000,rng.getrandbits(131072*8).to_bytes(131072,'little'))
    def f(v):return int.from_bytes(struct.pack('<f',v),'little')
    vertex_next=0x10000
    def vertices(points,dual=False,tex0=False,tex1=False,fog=False):
        nonlocal vertex_next
        addresses=[]
        for index,(x,y) in enumerate(points):
            address=vertex_next;vertex_next+=128 if dual else 64
            if dual:address=(address+127)&~127;vertex_next=address+128
            words=[x&0xffffffff,y&0xffffffff,f((.125,.5,.875)[index]),f(1)]+[0]*6+\
                [f((.125,.75,1)[(index+c)%3]) for c in range(4)]+[f(index*.5) if fog else 0,0]
            for unit,enabled in enumerate((tex0,tex1)):
                if enabled:
                    words[4+unit*3:7+unit*3]=[f((.1,.8,-.3)[index]),f((.2,-.1,.9)[index]),
                                               f((1,2,-1)[index] if unit==0 else (2,0,-2)[index])]
            memory.write(address,struct.pack('<16I',*words))
            if dual:memory.write(address+64,struct.pack('<8I',*[f((.9,.2,.6)[(index+c)%3])
                                                               for c in range(4)],0,0,0,0))
            addresses.append(address)
        return tuple(addresses)
    def state(address,flags,cfg0=0,cfg1=0,factor=0,units=0,scissor=(0,0,70,66)):
        w=[0]*32;w[0]=flags;w[1]=scissor[0]|scissor[1]<<12;w[2]=scissor[2]|scissor[3]<<12
        w[3]=factor;w[4]=units;w[8]=cfg0;w[9]=0x20000;w[12]=cfg1;w[13]=0x30000
        memory.write(address,struct.pack('<32I',*w));return address
    def tex(fmt,bf,lw,lh,last,minimum,mag,ws=0,wt=0):
        return 1|fmt<<1|bf<<4|lw<<7|lh<<11|last<<15|minimum<<19|mag<<22|ws<<23|wt<<24
    sa=state(0x1000,0)
    sb=state(0x1080,0,tex(0,4,4,4,4,1,1))
    sc=state(0x1100,1|64|128|256|1024,tex(5,3,4,3,4,5,1,0,1),
             tex(3,1,5,3,5,4,1,1,0),f(.5),f(-1),(1,1,68,64))
    sd=state(0x1180,64|512,tex(7,4,2,4,4,2,1),0,f(-.5),f(.5))
    # Smooth points (2.7 TP coverage) with fog and unit 0.
    se=state(0x1200,2|1024,tex(0,4,4,4,4,1,1))
    clear=0x1800;memory.write(clear,struct.pack('<8I',0xff1a2640,0x7fff,7,0,70|66<<12,0,0,0))
    a=vertices(((0,0),(256,0),(0,256)))
    b=vertices(((256,0),(256,256),(0,256)))
    c=vertices(((0,0),(1,0),(0,1)),tex0=True)
    d=vertices(((32,16),(160,16),(32,144)),tex0=True)
    cross0=vertices(((62*16,0),(68*16,0),(62*16,8*16)),True,True,True,True)
    cross1=vertices(((68*16,0),(68*16,8*16),(62*16,8*16)),True,True,True,True)
    e=vertices(((16,16),(16,128),(128,16)),tex0=True)
    zero=vertices(((8,8),(16,16),(24,24)))
    # Reuse the same vertex records across all 8*6*2 sampler state combinations.
    # One general-Q triangle and one low-gradient Q=2 triangle exercise MIN and MAG.
    general=vertices(((16,16),(64,16),(16,64)),True,True,True,True)
    magnified=vertices(((80,16),(128,16),(80,64)),True,True,True,True)
    for index,address in enumerate(magnified):
        words=list(tile.words(memory,address,16))
        for unit in (0,1):
            words[4+unit*3:7+unit*3]=[f(.125+index/1024),f(.25-index/2048),f(2)]
        memory.write(address,struct.pack('<16I',*words))
    combinations=[]
    for fmt in range(8):
        for minimum in range(6):
            for mag in range(2):
                index=(fmt*6+minimum)*2+mag
                flags=256|1024|(128 if index&1 else 0)|(512 if index&2 else 0)
                address=state(0x8000+index*128,flags,
                              tex(fmt,index%5,4,3,4,minimum,mag,index&1,(index>>1)&1),
                              tex((fmt+3)%8,(index+2)%5,3,4,4,(minimum+3)%6,1-mag,
                                  (index>>1)&1,index&1))
                combinations.extend(((3,(address,0,0),0),(0,general,index%3),
                                     (0,magnified,(index+1)%3)))
    # gpu-v2-spec 2.11 rectangles, 128 B apart: Q4 box, Z, PRIMARY, fog/discard, two units.
    rect_next=0xc000
    def rect(box,z,primary,fog=0,discard=False,units=((0,)*6,(0,)*6)):
        nonlocal rect_next
        address=rect_next;rect_next+=128
        words=[v&0xffffffff for v in box]+[f(z),primary,fog|int(discard)<<13,0]
        for unit in units:words+=[v&0xffffffff for v in unit]+[0,0]
        memory.write(address,struct.pack('<24I',*words))
        return (address,0,0)
    q16=1<<16
    rects=[
        # Untextured: odd first pixel (lane 0 masked), Z clamp above 1.
        (3,(sa,0,0),0),(5,rect((3*16+8,5*16,20*16,11*16+8),1.5,0x80402010),0),
        # Unit 0 LINEAR mip chain, minified 2.5 texels per pixel, discard at both edges.
        (3,(sb,0,0),0),
        (5,rect((16,16,30*16,24*16),.25,0xff00ff00,discard=True,
                units=((-3*q16,q16//3,5*q16//2,q16//7,-q16//5,2*q16),(0,)*6)),0),
        # Magnified (span below one texel), unaligned box, negative Z clamps to 0.
        (5,rect((40*16+3,2*16-5,47*16+9,9*16+2),-.25,0x11223344,
                units=((q16//2+77,7*q16+5,q16//5,-q16//9,q16//11,q16//6),(0,)*6)),0),
        # Two units, scissor, fog: crosses tile x=64 and the scissor box.
        (3,(sc,0,0),0),
        (5,rect((58*16,4*16,69*16,13*16),.75,0x5a5a5a5a,fog=0x0abc,
                units=((q16,2*q16,q16,0,0,q16),(9*q16+333,-q16,-2*q16,q16//3,q16//4,3*q16))),0),
        # Empty after clipping (box ends before the first pixel center).
        (5,rect((16,16,16+8,64),.5,0xffffffff),0)]
    # Aliased lines (diamond-exit, half-open end) and size-1 points (2.7): shallow, steep,
    # 45-degree, axis-aligned, lattice-aligned ties (also on pixel borders), reversed, across
    # x=64, zero length.
    def line(p,q):return vertices((p,q,(0,0)),True,True,True,True)[:2]+(0,)
    def point(p):return vertices((p,(0,0),(0,0)),True,True,True,True)[:1]+(0,0)
    lines=[(1,line((24,40),(400,170)),0),(1,line((300,30),(260,500)),0),
           (1,line((40,600),(360,280)),0),(1,line((520,88),(520,88)),0),
           (1,line((16,24),(16,24+16*9)),0),(1,line((8*13,8*5),(8*61,8*5)),0),
           (1,line((8*3,8*3),(8*40,8*40)),0),(1,line((8*70,8*9),(8*9,8*70)),0),
           (1,line((600,700),(1100,500)),0),(1,line((1010,30),(1040,980)),0),
           (1,line((8*3,16*4),(8*50,16*4)),0),(1,line((16*3,16*20),(16*3,16*2)),0)]
    points=[(2,point((100,100)),0),(2,point((1023,8)),0),(2,point((16*5,16*60+15)),0),
            (2,point((16*70,16*3)),0)]
    smooth=[(2,point(p),0) for p in ((100,100),(16*20,16*7+8),(16*9+3,16*30+13),(1023,8),
                                      (16*64,16*12),(16*63+15,16*40+1),(5,6))]
    prims_aliased=[(3,(sa,0,0),0)]+lines[:5]+points[:2]+[(3,(sc,0,0),0)]+lines[5:]+points[2:]+\
        [(3,(sd,0,0),0)]+lines[:3]+[(3,(se,0,0),0)]+smooth
    bins=0x4000
    lists=[[(3,(sa,0,0),0),(0,a,0),(4,(clear,0,0),0),(0,b,0),(0,zero,0),
            (3,(sb,0,0),0),(0,c,0),(0,d,0),(3,(sc,0,0),0),(0,cross0,2),(0,cross1,1),
            (3,(sd,0,0),0),(0,e,0)]+rects+prims_aliased+([] if aligned else combinations),
           [(3,(sc,0,0),0),(0,cross0,2),(0,cross1,1)]+rects[-3:-1]+[(3,(sc,0,0),0)]+lines+
           [(3,(se,0,0),0)]+smooth,[],
           [(4,(clear,0,0),0)]]
    extra=bins+len(lists)*64
    for tile_index,entries in enumerate(lists):
        blocks=[entries[i:i+5] for i in range(0,len(entries),5)] or [[]]
        address=bins+tile_index*64
        for block_index,block in enumerate(blocks):
            next_address=extra if block_index+1<len(blocks) else 0
            if next_address:extra+=64
            w=[0]*16
            for i,(kind,addresses,provoking) in enumerate(block):
                w[3*i]=(addresses[0]>>5)|(kind<<27)|(provoking<<30)
                w[3*i+1]=addresses[1]>>5;w[3*i+2]=addresses[2]>>5
            w[15]=(len(block)<<26)|(next_address>>6)
            memory.write(address,struct.pack('<16I',*w));address=next_address
    jobs=[(0,0,0,bins,70,66,0),(1,0,0,0,0,0,0),(0,1,0,bins,70,66,1),
          (0,0,1,bins,70,66,1),(0,1,1,bins,70,66,1)]
    # Full-tile hit-stream measurements use constant coordinates and no output stalls.
    dense=vertices(((0,0),(2048,0),(0,2048)),True,True,True,True)
    for address in dense:
        words=list(tile.words(memory,address,16))
        words[4:10]=[f(.25),f(.25 if aligned else .5),f(2)]*2
        memory.write(address,struct.pack('<16I',*words))
    for unit_count in (1,2):
        state_address=state(0xb000+(unit_count-1)*128,0,tex(0,4,4,4,4,1,1),
                            tex(0,4,4,4,4,1,1) if unit_count==2 else 0)
        if aligned and native_layout:
            # Fresh addresses ensure native RGBA8 layout, without a prior L8 residency.
            words=list(tile.words(memory,state_address,32))
            words[9]=0x24000;words[13]=0x34000
            memory.write(state_address,struct.pack('<32I',*words))
        list_address=0x6000+(unit_count-1)*64
        words=[0]*16
        words[0]=(state_address>>5)|(3<<27)
        words[3:6]=[address>>5 for address in dense]
        words[15]=2<<26
        memory.write(list_address,struct.pack('<16I',*words))
        jobs.append((0,0,0,list_address,64,64,unit_count-1))
    initial_image=memory.read(0,262144)
    packets=[]
    for kind,tx,ty,base,width,height,depth24 in jobs:
        if kind:
            # The host changes the same image addresses before TEX_INVALIDATE.
            words=struct.unpack('<32768I',memory.read(0x20000,131072))
            memory.write(0x20000,struct.pack('<32768I',*(w^0x00ff55aa for w in words)))
            continue
        address=base+64*(ty*((width+63)//64)+tx)
        active=None
        while address:
            w=tile.words(memory,address,16)
            for index in range(w[15]>>26&7):
                words=w[index*3:index*3+3];k=words[0]>>27&7
                addrs=tuple((v&((1<<27)-1))*32 for v in words)
                if k in (3,4):
                    packets.append((1 if k==3 else 2,1,0,0,0,addrs[0],0,0,0,0))
                    if k==3:active=tile.read_state(memory,addrs[0],'RGBA8')
                elif k in (0,1,2):
                    packets.extend(primitive_packets(memory,addrs[:3-k],
                                                     words[0]>>30 if k==0 else 2-k,active,
                                                     (tx*64,ty*64),width,height,
                                                     24 if depth24 else 16))
                elif k==5:
                    packets.extend(rect_packets(memory,addrs[0],active,(tx*64,ty*64),
                                                width,height,24 if depth24 else 16))
            address=(w[15]&((1<<26)-1))*64
        packets.append((3,1,0,0,0,0,0,0,0,0))
    with (output/'vectors.txt').open('w') as file:
        file.write(f'{len(jobs)} {len(packets)}\n')
        for job in jobs:file.write(' '.join(f'{v:x}' for v in job)+'\n')
        for packet in packets:file.write(' '.join(f'{v:x}' for v in packet)+'\n')
    words=struct.unpack('<65536I',initial_image)
    (output/'memory.hex').write_text(''.join(f'{v:08x}\n' for v in words))
