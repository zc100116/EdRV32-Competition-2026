from pathlib import Path
import re
root=Path('G:/orca/EdRV32-FPGA/cpu2_core2/ipcore')
for p in sorted(root.glob('*/*.idf')):
 name=p.stem; text=p.with_suffix('.v').read_text(); assert re.search(r'module\s+'+name+r'\s*\(',text)
 params={k:v.strip('"') for k,v in re.findall(r'localparam\s+(\w+)\s*=\s*([^;]+?)\s*;',text)}
 ports={}
 for dr,expr,n in re.findall(r'\b(input|output)\s+(?:wire\s+)?(?:\[([^\]]+)\]\s*)?(\w+)\s*;',text):
  w=1
  if expr:
   a,b=expr.split(':'); env={k:int(v) for k,v in params.items() if v.isdigit()}; w=eval(a,{'__builtins__':{}},env)-int(b)+1
  ports[n]=(dr,w)
 lut='lutram' in name; aw=int(params['ADDR_WIDTH' if lut else 'WR_ADDR_WIDTH']); dw=int(params['DATA_WIDTH' if lut else 'WR_DATA_WIDTH'])
 expected={n:('input',w) for n,w in [('wr_clk',1),('rd_clk',1),('wr_en',1),('wr_addr',aw),('rd_addr',aw),('wr_data',dw)]}; expected['rd_data']=('output',dw)
 if lut: expected['rst']=('input',1); assert params['OUT_REG']=='0'
 else:
  for n in ['wr_rst','rd_rst','rd_clk_en']: expected[n]=('input',1)
  if params['WR_BYTE_EN']=='1': expected['wr_byte_en']=('input',dw//8); assert int(params['BE_WIDTH'])==dw//8
  assert params['OUTPUT_REG']=='0' and params['RD_CLK_EN']=='1' and int(params['RD_ADDR_WIDTH'])==aw and int(params['RD_DATA_WIDTH'])==dw
 assert ports==expected,(name,ports,expected)
 print(name,'PASS',str(2**aw)+'x'+str(dw),'read latency',0 if lut else 1,ports)
