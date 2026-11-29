#!/usr/bin/env python3
"""GP-C3 scalar resources and LUT/carry depths; XC7 is a structural proxy, not PDS."""
from pathlib import Path
import argparse
import subprocess
import json
import sys
import re
from functools import lru_cache
ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.gpu2.timing_paths import paths

def levels(net, start, end, carry_inputs=False):
    module = net['modules']['edrv32_gpu2_fp32_scalar']
    nets = module['netnames']
    starts = {b for n, v in nets.items() if re.fullmatch(start, n) for b in v['bits']}
    ends = {b for n, v in nets.items() if re.fullmatch(end, n) for b in v['bits']}
    drivers = {}
    endpoints = []
    for name, cell in module['cells'].items():
        typ, conn = cell['type'], cell['connections']
        if carry_inputs and typ.startswith('CARRY'):
            endpoints.extend(b for p, bs in conn.items()
                             if cell['port_directions'][p] == 'input' for b in bs)
        elif typ.startswith('FD'):
            if any(q in ends for q in conn['Q']):
                endpoints.extend(conn['D'])
        elif typ.startswith(('LUT', 'CARRY', 'MUXF')) or typ == 'INV':
            inp = [b for p, bs in conn.items() if cell['port_directions'][p] == 'input' for b in bs]
            for p, bs in conn.items():
                if cell['port_directions'][p] == 'output':
                    for b in bs:
                        cost = (int(typ.startswith('LUT')), int(typ.startswith('CARRY')),
                                int(typ.startswith('MUXF')))
                        drivers[b] = (inp, cost)
    @lru_cache(None)
    def depth(bit):
        if bit in starts:
            return (0, 0, 0)
        if bit not in drivers:
            return None
        inp, cost = drivers[bit]
        previous = [v for b in inp if (v := depth(b)) is not None]
        if not previous:
            return None
        prior = max(previous, key=sum)
        return tuple(a+b for a, b in zip(prior, cost))
    result = [v for b in endpoints if (v := depth(b)) is not None]
    return max(result, key=sum) if result else None

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('--baseline', required=True)
args = parser.parse_args()
root = ROOT
out = root / 'build/gpc3'
out.mkdir(parents=True, exist_ok=True)
(out / 'before.v').write_bytes(subprocess.check_output(
    ['git', 'show', args.baseline + ':rtl/gpu2/edrv32_gpu2_fp32_scalar.v'], cwd=root))
for mode in ('base', 'new'):
    for lut in (4, 6):
        command = [sys.executable, 'tools/gpu2/synth.py', '--lut', str(lut),
                   '--out', f'build/gpc3/{mode}{lut}']
        if mode == 'base':
            command += ['--revision', args.baseline]
        command += ['edrv32_gpu2_fp32_scalar']
        subprocess.run(command, cwd=root, check=True)
for mode in ('base', 'new'):
    scalar = out / 'before.v' if mode == 'base' else root / 'rtl/gpu2/edrv32_gpu2_fp32_scalar.v'
    script = f'read_verilog {out}/base4/tech.v {scalar} '
    script += 'rtl/gpu2/edrv32_gpu2_fp32_lz24.v rtl/gpu2/edrv32_gpu2_fp32_lz56.v; '
    script += ('synth_xilinx -top edrv32_gpu2_fp32_scalar -family xc7 '
               '-flatten -noiopad -noclkbuf -nobram; ')
    script += f'write_json {out}/{mode}-xc7.json'
    (out / f'{mode}-xc7.ys').write_text(script)
    with (out / f'{mode}-xc7.log').open('w') as log:
        subprocess.run(['yosys', '-s', str(out / f'{mode}-xc7.ys')], stdout=log,
                       stderr=subprocess.STDOUT, check=True, cwd=root)
    net = json.loads((out / f'{mode}-xc7.json').read_text())
    segments = [('A', r's2_(product_exp|c_exp|c_exp_m1|product_zero|c_zero)_r',
                 r'(s3_c_shift_r|product_shift_r\[3\])'),
                ('B', r'(s6_product_(partial|high)_r|s6_sticky_groups_r)',
                 r's7_(forward|reverse)_r'),
                ('B_sticky', r's6_sticky_groups_r', r's7_(forward|reverse)_r'),
                ('B_shift', r's6_product_(partial|high)_r', r's7_(forward|reverse)_r'),
                ('mask', r'product_shift_r\[4\]', r's5_sticky_mask_r'),
                ('jam', r's5_product_w', r's6_sticky_groups_r')]
    result = {}
    for name, start, end in segments:
        result[name] = levels(net, start, end)
    result['B_sticky_entry'] = levels(net, r's6_sticky_groups_r', r'', carry_inputs=True)
    result['B_shift_entry'] = levels(net, r's6_product_(partial|high)_r', r'', carry_inputs=True)
    for lut in (4, 6):
        result[f'lut{lut}'] = paths(out / f'{mode}{lut}/edrv32_gpu2_fp32_scalar.json')['resources']
    (out / f'{mode}-summary.json').write_text(json.dumps(result, indent=2))
    print(mode, json.dumps(result), flush=True)
