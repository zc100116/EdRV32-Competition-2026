"""P-package LUT4 proxy; cut three-register native APM boundaries."""
import json
import subprocess
from collections import Counter
from pathlib import Path

out = Path('build/grp/synth')
out.mkdir(parents=True, exist_ok=True)
out.joinpath('tech.v').write_text('''(* blackbox *) module edrv32_apm_gpu2_setup_head (
input clk_i, input enable_i, input [24:0] x_i, input [17:0] y_i,
input [47:0] unused_cpi_i, output [47:0] cpo_o, output [47:0] p_o);
endmodule
''')
names = ('pix_compare', 'pix_stencil', 'pix_logic', 'pix_tests', 'pix_env', 'pix_fog',
         'pix_blend')
sources = ' '.join('rtl/gpu2/edrv32_gpu2_' + n + '.v'
                   for n in (*names, 'pix_env_args', 'pix_env_math', 'pix_env_config', 'pix_env_pick'))
for name in names:
    top = 'edrv32_gpu2_' + name
    script = (f'read_verilog {out}/tech.v {sources}; synth -top {top} -flatten -noabc; '
              f'abc -lut 4; stat; write_json {out}/{name}.json')
    with out.joinpath(name + '.log').open('w') as log:
        subprocess.run(['yosys', '-p', script], stdout=log, stderr=subprocess.STDOUT,
                       check=True)
    module = json.loads(out.joinpath(name + '.json').read_text())['modules'][top]
    cells = module['cells']
    counts = Counter(c['type'] for c in cells.values())
    luts = {c['connections']['Y'][0]: c['connections']['A'] for c in cells.values()
            if c['type'] == '$lut'}
    depths = {}

    def depth(node):
        if node not in depths:
            depths[node] = max((depth(n) + 1 for n in luts.get(node, ())), default=0)
        return depths[node]

    endpoints = []
    for cell in cells.values():
        for port, direction in cell['port_directions'].items():
            if (direction == 'input' and
                    (('DFF' in cell['type'] and port == 'D') or
                     cell['type'] == 'edrv32_apm_gpu2_setup_head')):
                endpoints += cell['connections'][port]
    for port in module['ports'].values():
        if port['direction'] == 'output':
            endpoints += port['bits']
    levels = max(map(depth, endpoints))
    ff = sum(n for t, n in counts.items() if 'DFF' in t)
    print(f'{name}: LUT4={counts["$lut"]} FF={ff} '
          f'APM={counts["edrv32_apm_gpu2_setup_head"]} DRM=0 levels={levels}', flush=True)
