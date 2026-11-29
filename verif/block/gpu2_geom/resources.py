#!/usr/bin/env python3
"""XC7 LUT6/CARRY4 reference proxy; fixed Pango RAM/APM wrappers stay as macros."""
from pathlib import Path
import json
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT))
from tools.regress import expand_files

OUT = ROOT / 'build/grg/resources'
OUT.mkdir(parents=True, exist_ok=True)
macros = {
    'edrv32_apm_gpu2_head': (1, 0, 0),
    'edrv32_apm_gpu2_shift16': (1, 0, 0),
    'edrv32_apm_gpu2_geom_s18xs18': (1, 0, 0),
    'edrv32_ram_gpu2_sdp36': (0, 1, 0),
    'edrv32_ram_gpu2_sdp72': (0, 1, 0),
    'edrv32_rom_gpu2_sfu': (0, 1, 0),
    'edrv32_ram_gpu2_sfu_scratch': (0, 1, 0),
    'edrv32_ram_gpu2_queue': (0, 0, 8),
    'edrv32_ram_gpu2_sfu_word16': (0, 0, 8),
    'edrv32_ram_gpu2_sfu_word5': (0, 0, 3),
    'edrv32_ram_gpu2_geom_word16': (0, 0, 128),
    'edrv32_ram_gpu2_geom_word16_64': (0, 0, 16),
    'edrv32_ram_gpu2_geom_word16_128': (0, 0, 32),
    'edrv32_ram_gpu2_geom_word16_256': (0, 0, 64),
}
sources = []
for path in expand_files(ROOT / 'rtl/filelists/gpu2_probe_geom.f'):
    if path.startswith('+'):
        continue
    source = Path(path)
    if source.stem in macros:
        text = source.read_text()
        header = text[re.search(r'^module\s', text, re.M).start():].split(');', 1)[0] + ');'
        destination = OUT / source.name
        destination.write_text('(* blackbox *)\n' + header + '\nendmodule\n')
        sources.append(destination)
    else:
        sources.append(source)
tops = sys.argv[1:] or [
    'edrv32_gpu2_geom_assemble', 'edrv32_gpu2_geom_index', 'edrv32_gpu2_geom_math',
    'edrv32_gpu2_geom_q4', 'edrv32_gpu2_geom_intersect',
    'edrv32_gpu2_geom_vertex', 'edrv32_gpu2_geom_clip', 'edrv32_gpu2_geom_area',
    'edrv32_gpu2_geom_bin', 'edrv32_gpu2_geom_write', 'edrv32_gpu2_geom_bbox',
    'edrv32_gpu2_geom_source', 'edrv32_gpu2_geom_fields', 'edrv32_gpu2_geom_references',
    'edrv32_gpu2_geom_front', 'edrv32_gpu2_geom_post',
    'edrv32_gpu2_geom_draw',
    'edrv32_gpu2_geom',
]
version = subprocess.check_output(['yosys', '-V'], text=True).strip()
(OUT / 'version.txt').write_text(version + '\n')
for top in tops:
    output = OUT / top
    script = output.with_suffix('.ys')
    script.write_text('read_verilog -I' + str(ROOT / 'rtl/include') + ' '
                      + ' '.join(str(source) for source in sources) + '\n'
                      + f'synth_xilinx -top {top} -family xc7 -flatten -noiopad -noclkbuf '
                        '-nobram -nodsp\n'
                      + f'write_json {output}.json\nstat\n')
    subprocess.run(['yosys', '-Q', '-T', '-l', str(output.with_suffix('.log')),
                    '-s', str(script)], check=True, cwd=ROOT, stdout=subprocess.DEVNULL)
    design = json.loads(output.with_suffix('.json').read_text())['modules'][top]
    cells = design['cells']
    lut = sum(c['type'].startswith('LUT') for c in cells.values())
    ff = sum(c['type'].startswith('FD') for c in cells.values())
    # XC7 compresses fixed-tap FF pipelines into SRL16E cells. Also report the
    # equivalent pipeline FF count; PG2L PDS can implement these as fabric FF.
    srl_ff = sum(1 + sum(int(c['connections']['A'+str(i)][0]) << i for i in range(4))
                 for c in cells.values() if c['type'] == 'SRL16E')
    apm, drm, lr = (sum(macros.get(c['type'], (0, 0, 0))[i] for c in cells.values())
                    for i in range(3))
    lut += lr
    # Count ordinary LUT depth; XC7 carry elements propagate depth without adding a LUT.
    depth = {}
    for port in design['ports'].values():
        if port['direction'] == 'input':
            depth.update((bit, 0) for bit in port['bits'])
    combinational = []
    endpoints = []
    for port in design['ports'].values():
        if port['direction'] == 'output':
            endpoints.extend(port['bits'])
    for cell in cells.values():
        inputs, outputs = [], []
        for name, bits in cell['connections'].items():
            (outputs if cell['port_directions'][name] == 'output' else inputs).extend(bits)
        if cell['type'] in macros or cell['type'].startswith(('FD', 'SRL')):
            depth.update((bit, 0) for bit in outputs)
            endpoints.extend(inputs)
        else:
            combinational.append((cell['type'], inputs, outputs))
    while combinational:
        pending = []
        progressed = False
        for kind, inputs, outputs in combinational:
            if all(isinstance(bit, str) or bit in depth for bit in inputs):
                value = max((depth.get(bit, 0) for bit in inputs), default=0)
                value += int(kind.startswith('LUT'))
                depth.update((bit, value) for bit in outputs)
                progressed = True
            else:
                pending.append((kind, inputs, outputs))
        if not progressed:
            raise RuntimeError(f'{top}: unresolved combinational graph')
        combinational = pending
    levels = max((depth.get(bit, 0) for bit in endpoints), default=0)
    instances = {kind: sum(c['type'] == kind for c in cells.values()) for kind in macros}
    row = dict(top=top, lut=lut, ff=ff, srl_ff=srl_ff, ff_with_srl=ff+srl_ff,
               apm=apm, drm=drm, lutram=lr, lut_levels=levels,
               ip_instances={kind: count for kind, count in instances.items() if count})
    output.with_suffix('.result.json').write_text(json.dumps(row, indent=2) + '\n')
    print(json.dumps(row), flush=True)
