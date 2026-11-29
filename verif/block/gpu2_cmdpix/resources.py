"""LUT6 reference counts/depth, with native multiplier and memory boundaries retained."""
import json
import subprocess
import sys
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
OUT = ROOT / 'build/grp/resources'
OUT.mkdir(parents=True, exist_ok=True)
TECH = ('edrv32_apm_gpu2_setup_head', 'edrv32_ram_gpu2_queue',
        'edrv32_ram_gpu2_pixel32', 'edrv32_ram_gpu2_tile18')
NAMES = ('pix_compare', 'pix_stencil', 'pix_logic', 'pix_tests', 'pix_env_args',
         'pix_env_config', 'pix_env_pick', 'pix_env_math', 'pix_env', 'pix_fog', 'pix_blend', 'pix_buffer', 'pix_rmw',
         'pix_color', 'pix_path', 'pix_address', 'pix_row', 'pix_dma', 'pix_stream', 'pix_backend',
         'cmd_regs', 'cmd_control', 'bus_arb', 'cmdpix')
LIB = ' '.join('rtl/tech/' + n + '.v' for n in TECH)
PIXEL_RTL = ' '.join('rtl/gpu2/edrv32_gpu2_' + n + '.v'
                     for n in NAMES if n.startswith('pix_'))
results = []
for name in (sys.argv[1:] or NAMES):
    top = 'edrv32_gpu2_' + name
    rtl = PIXEL_RTL if name.startswith('pix_') else f'rtl/gpu2/{top}.v'
    if name == 'cmdpix':
        rtl = PIXEL_RTL + ' rtl/common/edrv32_reset_copy.v ' + ' '.join(
            f'rtl/gpu2/edrv32_gpu2_{n}.v' for n in ('cmd_regs', 'cmd_control', 'bus_arb', 'cmdpix'))
    script = (f'read_verilog -lib -D SIM_MODE -Irtl/include {LIB}; '
              f'read_verilog {rtl}; synth -top {top} -flatten -noabc; '
              f'abc -lut 6; stat; write_json {OUT}/{name}.json')
    with (OUT / (name + '.log')).open('w') as log:
        subprocess.run(['yosys', '-p', script], cwd=ROOT, stdout=log,
                       stderr=subprocess.STDOUT, check=True)
    mod = json.loads((OUT / (name + '.json')).read_text())['modules'][top]
    cells = mod['cells']
    counts = Counter(c['type'] for c in cells.values())
    luts = {c['connections']['Y'][0]: c['connections']['A'] for c in cells.values()
            if c['type'] == '$lut'}
    endpoints = []
    memory = set()
    feedback = set()
    for label, net in mod['netnames'].items():
        if label.endswith('feedback_r') or label.endswith('feedback_valid_r'):
            feedback.update(net['bits'])
    for cell in cells.values():
        for port, direction in cell['port_directions'].items():
            if direction == 'input' and ((('DFF' in cell['type']) and port == 'D') or
                                         cell['type'] in TECH):
                endpoints.extend(cell['connections'][port])
            if direction == 'output' and cell['type'].startswith('edrv32_ram_'):
                memory.update(cell['connections'][port])
    for port in mod['ports'].values():
        if port['direction'] == 'output':
            endpoints.extend(port['bits'])

    def levels(sources=None):
        cache = {}
        def visit(bit):
            if bit not in cache:
                if sources is not None and bit in sources:
                    cache[bit] = 0
                elif bit in luts:
                    ds = [visit(b) for b in luts[bit]]
                    cache[bit] = max((d + 1 for d in ds if d is not None), default=None)
                else:
                    cache[bit] = 0 if sources is None else None
            return cache[bit]
        return max((v for bit in endpoints if (v := visit(bit)) is not None), default=0)

    result = dict(unit=name, lut6=counts['$lut'],
                  ff=sum(n for t, n in counts.items() if 'DFF' in t),
                  apm=counts[TECH[0]], drm=counts[TECH[3]],
                  lutram16x32=counts[TECH[1]], lutram32x32=counts[TECH[2]],
                  levels=levels(), ram_levels=levels(memory), feedback_levels=levels(feedback))
    results.append(result)
    print(json.dumps(result), flush=True)
(OUT / 'summary.json').write_text(json.dumps(results, indent=2) + '\n')
