"""G vertex engine issue estimate: per-context in-order issue, one instruction per clock,
fixed latency L, DP in three passes, SFU in two passes (design 2026-12-08 section 2)."""
import sys
sys.path.insert(0, __import__('os').path.dirname(__file__))
import m8_vertex as m, m5_vertex as v
SFU={'RSQ':75,'RCP':50,'LOG2':95,'EXP2':70}
def prog(st):
    ops=[]
    for i in m.compile_state(st):
        if i.op=='LOAD_CONST': continue
        if i.op=='END': ops.append(('ctl',1)); continue
        if i.op=='STORE_VERTEX': ops.append(('st',6))
        elif i.op in SFU: ops+=[('sfu',SFU[i.op]),('alu',None)]
        elif i.op.startswith('DP'): ops+=[('alu',None)]*3
        else: ops.append(('alu',None))
    return ops
def sim(ops,C,L,N=600):
    pc=[0]*C; rdy=[0]*C; done=0; t=0; rr=0; busy=0
    while done<N:
        for k in range(C):
            c=(rr+k)%C
            if rdy[c]<=t:
                kind,a=ops[pc[c]]
                rdy[c]=t+(a+9 if kind=='sfu' else a if kind in('st','ctl') else L)
                pc[c]+=1
                if pc[c]==len(ops): pc[c]=0; done+=1
                rr=c+1; busy+=1; break
        t+=1
    return t/N, busy/t
for name,st in [('D1',v.State(lights=1,texture=True)),('D8',v.State(lights=8,texture=True))]:
    ops=prog(st); print(name,'slots',len(ops))
    for L in (13,):
        print(' L',L,' '.join('C%d=%.1f(%.0f%%)'%(C,*[x*(100 if i else 1) for i,x in enumerate(sim(ops,C,L))]) for C in (8,10,12,16)))
