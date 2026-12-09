from pathlib import Path
import re
p=Path('G:/orca/p185/EdRV32-FPGA/gpu2_geom')
for k in ['seed','step']:
 n='ip_rom_gpu2_sfu_'+k;s=(p/f'ipcore/{n}/rev_1/synthesize/{n}_syn.vm').read_text().split('endmodule')[0]
 primitives=[]
 for b in re.split(r'(?=    GTP_)',s)[1:]:
  typ=re.match(r'    (GTP_\w+)',b)[1]; ports=dict(re.findall(r'\.(\w+)\s*\(\s*([^()]*)\s*\)',b));primitives.append((typ,ports))
 words=[]
 for a in range(4):
  v={f'addr[{i}]':(a>>i)&1 for i in range(8)}
  def get(x):
   x=x.strip();
   if not x:return 0
   if x in v:return v[x]
   m=re.fullmatch(r"(\d+)'([bh])([0-9a-fA-F]+)",x)
   if m:return int(m[3],2 if m[2]=='b' else 16)
   raise KeyError(x)
  for _ in range(20):
   for typ,d in primitives:
    try:
     if typ.startswith(('GTP_LUT','GTP_ROM')): val=(get(d['INIT'])>>sum(get(d[f'I{i}'])<<i for i in range(6 if typ.startswith('GTP_ROM') else int(re.search(r'\d+',typ)[0]))))&1
     elif typ.startswith('GTP_MUX2'):val=get(d['I1'] if get(d['S']) else d['I0'])
     else:continue
     v[d['Z'].strip()]=val
     if typ=='GTP_LUT6D':v[d['Z5'].strip()]=(get(d['INIT'])>>sum(get(d[f'I{i}'])<<i for i in range(5)))&1
    except KeyError:pass
  # aliases are emitted as direct assigns
  for _ in range(5):
   for dst,src in re.findall(r'assign\s+(\S+)\s*=\s*([^;]+);',s):
    try:v[dst]=get(src)
    except KeyError:pass
  full=(p/f'ipcore/{n}/rev_1/synthesize/{n}_syn.vm').read_text()
  for bit,val in re.findall(r'\.O \(rd_data\[(\d+)\]\),\s*\.I \(1\x27b([01])\)',full):v[f'rd_data[{bit}]']=int(val)
  if k=='step':
   for i in range(26,30):v[f'rd_data[{i}]']=v['nt_rd_data[26]']
  words.append(sum(get(f'rd_data[{i}]')<<i for i in range(32)))
 expected=[int(x,16) for x in (p/f'ipcore/{n}/{k}.hex').read_text().splitlines()[:4]]
 print(k,[f'{x:08x}' for x in words],words==expected)
 assert words==expected



