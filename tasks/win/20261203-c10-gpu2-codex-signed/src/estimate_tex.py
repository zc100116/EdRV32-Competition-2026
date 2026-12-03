"""Paired C09/C10 parent-tex LUT6 proxy; run sequentially on sim-vm."""
from pathlib import Path
import json
import subprocess

root = Path(__file__).resolve().parents[4]
output = root / 'build/codex173/c10/tags'
filelist = root / 'rtl/filelists/gpu2_tile.f'
sources = [(filelist.parent / name).resolve() for name in filelist.read_text().split()
           if name.startswith('../gpu2/') or name.startswith('../common/')]
blackbox = root / 'tasks/win/20261203-c04-gpu2-codex-structure/src/bb.v'
top = 'edrv32_gpu2_tile_tex'
results = {}
for variant in ('baseline', 'candidate'):
    inputs = [str(output / 'baseline-tex-tags.v')
              if variant == 'baseline' and path.name == 'edrv32_gpu2_tile_tex_tags.v' else str(path)
              for path in sources]
    report = output / (variant + '.txt')
    netlist = output / (variant + '.json')
    script = 'read_verilog -Irtl/include ' + str(blackbox) + ' ' + ' '.join(inputs)
    script += '; synth -top ' + top + ' -flatten -noabc; abc -lut 6; opt_clean;'
    script += ' tee -o ' + str(report) + ' stat; write_json ' + str(netlist)
    (output / (variant + '.ys')).write_text(script + '\n')
    with (output / (variant + '.log')).open('w') as log:
        subprocess.run(['yosys', '-Q', '-q', '-p', script], cwd=root,
                       stdout=log, stderr=subprocess.STDOUT, check=True)
    cells = json.loads(netlist.read_text())['modules'][top]['cells']
    counts = {}
    for cell in cells.values():
        kind = cell['type']
        counts[kind] = counts.get(kind, 0) + 1
    ff = sum(count for kind, count in counts.items() if 'DFF' in kind.upper())
    results[variant] = {'lut6': counts.get('$lut', 0), 'ff_all_variants': ff,
                        'cell_types': counts}
    print(variant, results[variant], flush=True)
(output / 'resources.json').write_text(json.dumps(results, indent=2) + '\n')
