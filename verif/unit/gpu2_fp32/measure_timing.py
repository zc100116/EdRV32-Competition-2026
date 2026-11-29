#!/usr/bin/env python3
"""GP-C4 scalar/adder resources and depths; XC7 is a structural proxy, not PDS."""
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

def levels(net, top, start, end, carry_inputs=False):
    module = net['modules'][top]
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
                    for index, b in enumerate(bs):
                        if not isinstance(b, int):
                            continue
                        inputs = inp
                        if typ == 'CARRY4':
                            # O[i] uses carry-in to bit i; CO[i] includes bit i.
                            # All-port dependencies create false feedback through LUTs.
                            width = index + int(p == 'CO')
                            inputs = conn['CI'] + conn['CYINIT']
                            inputs += conn['DI'][:width] + conn['S'][:width]
                            if p == 'O':
                                inputs += [conn['S'][index]]
                        cost = (int(typ.startswith('LUT')), int(typ.startswith('CARRY')),
                                int(typ.startswith('MUXF')))
                        drivers[b] = (inputs, cost)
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
out = root / 'build/gpc4'
out.mkdir(parents=True, exist_ok=True)
tops = ('edrv32_gpu2_fp32_scalar', 'edrv32_gpu2_fp32_add')
dependencies = tuple('edrv32_gpu2_fp32_' + name for name in ('lz24', 'lz56', 'lz77'))
for top in tops + dependencies:
    (out / (top + '-before.v')).write_bytes(subprocess.check_output(
        ['git', 'show', args.baseline + ':rtl/gpu2/' + top + '.v'], cwd=root))
(out / 'tech.v').write_text('''(* blackbox *) module edrv32_apm_gpu2_u24xu24 (
 input clk_i, input [5:0] enable_i, input [23:0] a_i, input [23:0] b_i,
 output [47:0] product_o); endmodule
''')

def sources(mode, top):
    return ' '.join(str(out / (name + '-before.v') if mode == 'base'
                        else root / ('rtl/gpu2/' + name + '.v'))
                    for name in (top,) + dependencies)

for mode in ('base', 'new'):
    target = out / (mode + '6')
    target.mkdir(exist_ok=True)
    for top in tops:
        script = f'read_verilog {out}/tech.v {sources(mode, top)}; '
        script += (f'synth -top {top} -flatten -noabc; abc -lut 6; stat; ltp -noff; '
                   f'write_json {target}/{top}.json')
        (target / (top + '.ys')).write_text(script)
        with (target / (top + '.log')).open('w') as log:
            subprocess.run(['yosys', '-s', str(target / (top + '.ys'))], stdout=log,
                           stderr=subprocess.STDOUT, check=True, cwd=root)
for mode, top in ((mode, top) for mode in ('base', 'new') for top in tops):
    script = f'read_verilog {out}/tech.v {sources(mode, top)}; '
    script += (f'synth_xilinx -top {top} -family xc7 '
               '-flatten -noiopad -noclkbuf -nobram; ')
    stem = f'{mode}-{top}'
    script += f'write_json {out}/{stem}-xc7.json'
    (out / f'{stem}-xc7.ys').write_text(script)
    with (out / f'{stem}-xc7.log').open('w') as log:
        subprocess.run(['yosys', '-s', str(out / f'{stem}-xc7.ys')], stdout=log,
                       stderr=subprocess.STDOUT, check=True, cwd=root)
    net = json.loads((out / f'{stem}-xc7.json').read_text())
    segments = [('A', r's2_(product_exp|c_exp|c_exp_m1|product_zero|c_zero)_r',
                 r'(s3_c_shift_r|product_shift_r\[3\])'),
                ('B', r'(s6_product_(partial|high)_r|s6_sticky_groups_r)',
                 r's7_(forward|reverse)_r'),
                ('B_sticky', r's6_sticky_groups_r', r's7_(forward|reverse)_r'),
                ('B_shift', r's6_product_(partial|high)_r', r's7_(forward|reverse)_r'),
                ('mask', r'product_shift_r\[4\]', r's5_sticky_mask_r'),
                ('jam', r's5_product_w', r's6_sticky_groups_r'),
                ('E8', r's7_(forward|reverse)_r', r's8_shift_r'),
                ('E7_mark', r'base_exp_r\[6\]', r's7_limit_mark_r'),
                ('E9', r's8_.*_r', r's9_.*_r'),
                ('E10', r's9_.*_r', r'result_o')]
    if top.endswith('_add'):
        segments = [('DP_shift', r'[ab]_i', r's1_shift_r'),
                    ('DP_other', r'[ab]_i', r's1_(?!shift).*_r')]
        segments += [(name, r'[ab]_i', name) for name in net['modules'][top]['netnames']
                     if re.fullmatch(r's1_.*_r', name)]
    result = {}
    for name, start, end in segments:
        result[name] = levels(net, top, start, end)
    if top.endswith('_add'):
        # Mapping merges some s1 names into later aliases. Include every first
        # register reachable from the input pins, excluding the shift outputs.
        nets = net['modules'][top]['netnames']
        other = {b for value in nets.values() for b in value['bits'] if isinstance(b, int)}
        other -= set(nets['s1_shift_r']['bits'])
        nets['other_first_registers'] = {'bits': list(other)}
        result['DP_other'] = levels(net, top, r'[ab]_i', r'other_first_registers')
    result['lut6'] = paths(out / f'{mode}6/{top}.json')['resources']
    (out / f'{stem}-summary.json').write_text(json.dumps(result, indent=2))
    print(stem, json.dumps(result), flush=True)
