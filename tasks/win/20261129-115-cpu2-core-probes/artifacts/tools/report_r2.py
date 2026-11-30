from pathlib import Path
from collections import Counter
import re
base=Path('tasks/win/20261129-115-cpu2-core-probes')
s=['# Card 115 round 2 results','- HEAD: b7895cf3669365bfbfd068022803bb804da01bf4; CPU RTL 0856e2902.','- PDS 2022.2-SP6.1 build 138931; PG2L200H-6 FBB676; 6.061 ns; no bitstream.','- IP: 12 types per project generated using ip_generate.exe -i. Old IDFs/init files copied from round 1; new 108/54-bit IDFs created from installed library index.xml and wrapper template. All module names, ports, widths, depths and read latency checked against fpga/ip/*.md. LUTRAM asynchronous read; DRM synchronous one-cycle read, RD_CLK_EN=1, OUTPUT_REG=0; byte enable per specification.','- Reproduce: powershell -NoProfile -ExecutionPolicy Bypass -File run_coreN.ps1 in each project. Drivers source the unmodified repository flow.']
old=[[-5.115,89.4775,11996,7672,26.5,4,3358,1069],[-8.223,70.0084,18747,9885,29,4,5225,1775]]
ys=[[791,147,743,1769,4239,767,3567,819,890,770,106,85],[3489,540,1857,1813,5544,758,4752,910,1868,806,111,543]]
mods=['alu','branch','completion','csr','dcache','div','frontend','icache','issue','lsu','mul','rf']
compare=[]
for n in [1,2]:
 a=base/f'artifacts/core{n}'
 tim=(a/'timing_summary.txt').read_text(encoding='utf-8'); res=(a/'resource_summary.txt').read_text(encoding='utf-8'); cl=(a/'clm.txt').read_text(encoding='utf-8')
 s += [f'## W{n}','- Routed successfully; final unrouted nets: 0.']
 for c in ['Slow','Fast']:
  vals=[]
  for kind in ['Setup','Hold']:
   t=tim[tim.index(f'{kind} Summary({c} Corner)'):]
   vals += list(re.search(r'clk_cpu2_core\d\s+clk_cpu2_core\d\s+([-\d.]+)\s+([-\d.]+)',t).groups())
  s += [f'- {c}: WNS/TNS/WHS/THS (ns): '+ ' / '.join(vals)]
 freq=re.search(r'clk_cpu2_core\d\s+[\d.]+ MHz\s+([\d.]+) MHz',tim)[1]
 resources={}
 for k in ['LUT','FF','DRM','APM','Distributed RAM','IO']:
  m=re.search(r'^\| '+k+r'\s*\|\s*([\d.]+)\s*\|\s*([\d.]+)\s*\|\s*([\d.]+)',res,re.M)
  resources[k]=m[1]; s += [f'- {k}: {m[1]} ({m[3]}%)']
 cls=[re.search(r'Use of '+k+r'\s*\|\s*(\d+)',cl)[1] for k in ['CLMA','CLMS']]
 s += [f'- Estimated frequency: {freq} MHz; CLMA/CLMS: {"/".join(cls)}; '+re.search(r'Number of unique control sets : \d+',cl)[0]]
 rows=(a/'setup_top200.txt').read_text(encoding='utf-8').splitlines()[1:]
 counts=Counter(r.split('\t')[0].split('/')[1] for r in rows)
 s += ['- Top 200 by startpoint module: '+', '.join(f'{k}={v}' for k,v in counts.items()),'','| Startpoint | Endpoint | Slack(ns) | Levels |','|---|---|---:|---:|']
 for row in rows[:5]:
  p=row.split('\t'); s += [f'| `{p[0]}` | `{p[1]}` | {p[2]} | {p[3]} |']
 stages=[l.split('\t') for l in (a/'stages.tsv').read_text().splitlines()[1:] if not l.startswith('ip:')]
 s += ['','- Stage elapsed seconds: '+', '.join(f'{p[0]}={p[2]}' for p in stages)]
 compare += [f'| W{n} round 1 | '+' | '.join(map(str,old[n-1]))+' |',f'| W{n} round 2 | {rows[0].split(chr(9))[2]} | {freq} | '+ ' | '.join(resources[k] for k in ['LUT','FF','DRM','APM'])+' | '+' | '.join(cls)+' |']
 s += ['','### Yosys comparison','Yosys LUT includes LUTRAM; PDS LUT and Distributed RAM shown separately. Hierarchy includes children.','| Module | Yosys LUT | PDS LUT | PDS DistRAM | PDS FF | PDS DRM | PDS APM |','|---|---:|---:|---:|---:|---:|---:|']
 hier=(a/'resource_hier.txt').read_text(encoding='utf-8').splitlines()
 for mod,y in [('core',[15218,23589][n-1])]+list(zip(mods,ys[n-1])):
  matches=[l for l in hier if re.match(r'\| '+(' ' if mod=='core' else '  ')+r'\+ u_'+mod+r'\s*\|',l)]
  # exact name and indentation identify first level
  if not matches: matches=[l for l in hier if re.match(r'\|\s+\+ u_'+mod+r'\s*\|',l)]
  if matches:
   p=[x.strip() for x in matches[0].split('|')]
   s += [f'| {mod} | {y} | {p[2]} | {p[4]} | {p[3]} | {p[6]} | {p[5]} |']
 s += [f'- Yosys core FF/DRM instances/APM: {[7522,9709][n-1]}/{[25,39][n-1]}/4; estimated physical DRM {[30.5,33.5][n-1]}. Instance counts differ from physical block units.']
s += ['## Round 1 comparison','Source: f787e5e4 result.md; map totals include probe.','','| Run | WNS | MHz | LUT | FF | DRM | APM | CLMA | CLMS |','|---|---:|---:|---:|---:|---:|---:|---:|---:|']+compare
s += ['## Notes and local paths','- Both exceed the 6.061ns requirement; timing failure does not fail this measurement task.','- Known Flow-0048/0163 before first EDRV32_STAGE preserved in run.log. No stage errors. Unconstrained stim_i/rst_n_i/obs_o warnings retained.','- W1 placement -2.525ns; W2 placement -3.336ns reported via ask; coordinator authorized continued routing.','- Setup worst 200 selected from Slow/Fast 200 each; setup details and hold worst 20 preserve native text.','- No RTL, constraint, IP specification or repository flow changed. No recursive directory deletion attempted; original untracked video untouched.']
for n in [1,2]:
 r=f'G:/orca/p115/EdRV32-FPGA/cpu2_core{n}'; t=f'edrv32_fpga_probe_cpu2_core{n}_top'
 s += [f'- W{n}: {r}; run_core{n}.tcl/.ps1/.log; report_timing/{t}.rtr; device_map/{t}.dmr; place_route/{t}.prr; synthesize/{t}_controlsets.txt.']
(base/'result.md').write_text('\n'.join(s)+'\n',encoding='utf-8')
