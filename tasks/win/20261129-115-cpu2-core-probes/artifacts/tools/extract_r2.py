from pathlib import Path
import re,datetime,sys
n=int(sys.argv[1]); root=Path(f'G:/orca/p115/EdRV32-FPGA/cpu2_core{n}'); top=f'edrv32_fpga_probe_cpu2_core{n}_top'
out=Path(f'tasks/win/20261129-115-cpu2-core-probes/artifacts/core{n}'); out.mkdir(parents=True,exist_ok=True)
rt=(root/'report_timing'/(top+'.rtr')).read_text(); dm=(root/'device_map'/(top+'.dmr')).read_text(); pr=(root/'place_route'/(top+'.prr')).read_text()
def put(name,s): (out/name).write_text(s,encoding='utf-8')
put('timing_summary.txt',rt[:rt.index('Startpoint')])
blocks=re.split(r'(?=^Startpoint\s*:)',rt,flags=re.M)[1:]; setup=[]; hold=[]
for b in blocks:
 def field(p):
  m=re.search(p,b,re.M); return m.group(1).strip() if m else '未取得'
 row={'start':field(r'^Startpoint\s*:\s*(.+)'), 'end':field(r'^Endpoint\s*:\s*(.+)'), 'type':field(r'^Path Type\s*:\s*(.+)'), 'slack':field(r'^\s*Slack\s*\([^)]*\)\s+([-\d.]+)'), 'levels':field(r'Logic Levels:\s*(\d+)'),'detail':b}
 if row['slack']=='未取得': continue
 if row['type'].startswith('max') and 'Setup time' in b: setup.append(row)
 if row['type'].startswith('min') and 'Hold time' in b: hold.append(row)
for rows in [setup,hold]: rows.sort(key=lambda r:float(r['slack']))
put('setup_top200.txt','Startpoint\tEndpoint\tSlack(ns)\tLogic Levels\tPath Type\n'+'\n'.join('\t'.join(r[k] for k in ['start','end','slack','levels','type']) for r in setup[:200])+'\n')
put('setup_top20_detail.txt','\n'.join(r['detail'] for r in setup[:20])); put('hold_top20.txt','\n'.join(r['detail'] for r in hold[:20]))
start=dm.index('Device Utilization Summary:'); end=dm.index('Device Utilization Summary Of Each Module:')
put('resource_summary.txt','SOURCE: '+str(root/'device_map'/(top+'.dmr'))+'\n'+dm[start:end]+'\nP&R per-site totals (native values):\n'+pr[pr.index('Device Utilization Summary :'):pr.index('Global Clock Info:')])
hier=pr[pr.index('Device Utilization Summary Of Each Module:'):]; hier=hier[:hier.index('\n\n',hier.index('| '+top))] if '\n\n' in hier[hier.index('| '+top):] else hier
put('resource_hier.txt',hier)
control=(root/'synthesize'/(top+'_controlsets.txt')).read_text()
put('clm.txt','Detailed map未列出CLMA/CLMS；以下摘自原生P&R报告：\n'+pr[pr.index('Device Utilization Summary :'):pr.index('Global Clock Info:')]+'\n综合控制集：\n'+control[:control.index('\n',control.index('Number of unique control sets'))])
log=(root/f'run_core{n}.log').read_text(encoding='utf-8-sig'); lines=log.splitlines(); put('run.log','FIRST 200\n'+'\n'.join(lines[:200])+'\nLAST 200\n'+'\n'.join(lines[-200:])+'\nALL ERROR / CRITICAL WARNING\n'+'\n'.join(l for l in lines if re.search(r'\bE:|\bError\b|Critical Warning',l,re.I)))
beg={}; stages=['stage\tstart_utc\telapsed_seconds']
for l in lines:
 m=re.search(r'^(\S+) EDRV32_STAGE (BEGIN|END) (\S+)',l)
 if not m: continue
 stamp,act,stage=m.groups(); t=datetime.datetime.fromisoformat(stamp)
 if act=='BEGIN': beg[stage]=t
 else: stages.append(f'{stage}\t{beg[stage].astimezone(datetime.timezone.utc).isoformat()}\t{(t-beg[stage]).total_seconds():.3f}')
put('stages.tsv','\n'.join(stages)+'\n')
print('core',n,'setup/hold',len(setup),len(hold)); print('worst5',[(r['start'],r['end'],r['slack'],r['levels']) for r in setup[:5]]); print('\n'.join(stages))

