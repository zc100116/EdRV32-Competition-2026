"""Compare native IP counts in the full P package and its registered PDS probe."""
import json
import subprocess
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from regress import expand_files

OUT = ROOT / 'build/grp/cmdpix_probe'
OUT.mkdir(parents=True, exist_ok=True)
files = expand_files(ROOT / 'rtl/filelists/gpu2_probe_cmdpix.f')
subprocess.run(['verilator', '--lint-only', '-Wall', '+define+SIM_MODE',
                '--top-module', 'edrv32_fpga_probe_gpu2_cmdpix_top', *files],
               cwd=ROOT, check=True)
tech = ('edrv32_apm_gpu2_setup_head', 'edrv32_ram_gpu2_queue',
        'edrv32_ram_gpu2_pixel32', 'edrv32_ram_gpu2_tile18')
libraries = ' '.join('rtl/tech/' + name + '.v' for name in tech)
business = ' '.join(p for p in files if not p.startswith('+incdir+') and '/tech/' not in p)
results = []
for name in ('edrv32_gpu2_cmdpix', 'edrv32_fpga_probe_gpu2_cmdpix_top'):
    script = (f'read_verilog -lib -D SIM_MODE -Irtl/include {libraries}; '
              f'read_verilog {business}; synth -top {name} -flatten -noabc; '
              f'abc -lut 6; stat; write_json {OUT}/{name}.json')
    with (OUT / (name + '.log')).open('w') as log:
        subprocess.run(['yosys', '-p', script], cwd=ROOT, stdout=log,
                       stderr=subprocess.STDOUT, check=True)
    cells = json.loads((OUT / (name + '.json')).read_text())['modules'][name]['cells']
    counts = Counter(c['type'] for c in cells.values())
    native = {n: counts[n] for n in tech}
    result = dict(top=name, lut6=counts['$lut'],
                  ff=sum(n for t, n in counts.items() if 'DFF' in t), native=native)
    results.append(result)
    print(json.dumps(result), flush=True)
assert results[0]['native'] == results[1]['native'], results
(OUT / 'summary.json').write_text(json.dumps(results, indent=2) + '\n')
print('PASS probe preserves all package APM/DRM/LUTRAM instances')
