"""Check that retained per-lane state/operand selectors do not drive the other lane."""
import json
from pathlib import Path
ROOT = Path(__file__).resolve().parents[3]
p = ROOT / 'build/grp/resources/pix_color.json'
m=json.loads(p.read_text())['modules']['edrv32_gpu2_pix_color']
profiles=[set(),set()]
for name,net in m['netnames'].items():
 for lane in range(2):
  if f'g_lane[{lane}].' in name and name.endswith(('profile_r','feedback_r','first_tex0_r')):
   profiles[lane].update(b for b in net['bits'] if isinstance(b,int))
print('profile bits per lane:',*[len(p) for p in profiles])
print('shared bits:',len(profiles[0]&profiles[1]))
luts={c['connections']['Y'][0]:c['connections']['A'] for c in m['cells'].values() if c['type']=='$lut'}
depths={}
def lut_depth(bit):
 if bit not in depths:
  depths[bit]=max((lut_depth(x)+1 for x in luts.get(bit,())),default=0)
 return depths[bit]
apm_depth=max((lut_depth(b) for c in m['cells'].values()
               if c['type']=='edrv32_apm_gpu2_setup_head'
               for port in ('x_i','y_i') for b in c['connections'][port]),default=0)
env_apm_depth=max((lut_depth(b) for name,c in m['cells'].items()
                   if c['type']=='edrv32_apm_gpu2_setup_head' and '.u_env.' in name
                   for port in ('x_i','y_i') for b in c['connections'][port]),default=0)
print('APM X/Y maximum LUT6 levels:',apm_depth,'; env only:',env_apm_depth)
if apm_depth>4: raise SystemExit('APM input logic exceeds four levels')
for lane in range(2):
 cache={}
 def foreign(b):
  if b not in cache:
   cache[b]=b in profiles[1-lane] or any(foreign(x) for x in luts.get(b,()))
  return cache[b]
 hits=[]
 for name,c in m['cells'].items():
  if c['type']=='edrv32_apm_gpu2_setup_head' and f'g_lane[{lane}].' in name:
   for port in ('x_i','y_i'):
    if any(foreign(b) for b in c['connections'][port]): hits.append(name+'.'+port)
 # Include the new normalization capture, where source selection and subtract now end.
 normalization=set()
 for label,net in m['netnames'].items():
  if f'g_lane[{lane}].u_env.' in label and label.endswith(('x_input_r','y_input_r','base_input_r')):
   normalization.update(net['bits'])
 for label,c in m['cells'].items():
  if 'DFF' in c['type'] and normalization.intersection(c['connections']['Q']):
   if any(foreign(b) for b in c['connections']['D']): hits.append(label+'.D')
 print('foreign selector paths to APM/preparation, lane',lane,':',len(hits))
 if hits: raise SystemExit(hits)
if profiles[0]&profiles[1]: raise SystemExit('lane selector FFs merged')
print('PASS independent registered lane profiles; no cross-lane APM selection path')
