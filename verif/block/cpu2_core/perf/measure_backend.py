#!/usr/bin/env python3
# File: measure_backend.py; cpu-v2-spec 7 and BE1; clock: host.
"""Map a fixed CPU2 probe with the same IP geometry, with/without hierarchy flattening."""
import argparse
from collections import Counter, defaultdict
from graphlib import TopologicalSorter
import csv
import importlib.util
import json
from pathlib import Path
import re
import subprocess
import sys

ROOT = Path(__file__).resolve().parents[4]
sys.path.insert(0, str(ROOT))
from tools.synth.yosys_synth import read_filelist
from tools.synth.netlist_paths import analyze, is_lut, is_ff, is_lutram, is_srl, is_mux, is_carry


def hierarchy_counts(design, top):
    counts = defaultdict(Counter)
    # Stateless return helpers belong to the CPU2 module instantiating them.
    helpers = {'edrv32_cpu2_late_mux8', 'edrv32_cpu2_payload_leaf16',
               'edrv32_cpu2_signed_fill', 'edrv32_cpu2_load_format'}

    def visit(kind, owner):
        module = design['modules'][kind]
        hdlname = module.get('attributes', {}).get('hdlname', kind)
        match = re.search(r'edrv32_cpu2_\w+', hdlname)
        if match and match[0] not in helpers:
            owner = match[0]
        for cell in module['cells'].values():
            typ = cell['type']
            if is_lut(typ):
                category, count = 'LUT', 1
            elif is_ff(typ):
                category, count = 'FF', len(cell['connections']['Q'])
            elif is_lutram(typ):
                category, count = 'LUTRAM', 1
            elif is_srl(typ):
                category, count = 'SRL', 1
            elif is_mux(typ):
                category, count = 'MUX', 1
            elif is_carry(typ):
                category, count = 'carry', 1
            elif typ == 'INV':
                category, count = 'INV', 1
            elif typ == 'DSP48E1':
                category, count = 'APM_proxy', 1
            elif typ in design['modules']:
                child = design['modules'][typ]
                if int(child.get('attributes', {}).get('blackbox', '0'), 2):
                    category, count = 'DRM_IP', 1
                else:
                    visit(typ, owner)
                    continue
            elif typ == '$scopeinfo':
                continue
            else:
                raise ValueError('unsupported mapped cell: '+typ)
            counts[owner][category] += count

    visit(top, 'probe')
    totals = Counter()
    for count in counts.values():
        totals.update(count)
    return dict(totals=totals, by_module=counts)


def write_paths(paths, destination):
    # Source spans identify mapped cells; named aliases alone also include untraversed fanout.
    # Keep ABC provenance gaps explicit rather than assigning them to a guessed module.
    with destination.open('w', newline='') as stream:
        writer = csv.writer(stream)
        writer.writerow(['rank','levels','LUT','MUX','carry','INV','start','end',
                         'known_modules','source_chain'])
        for rank, path in enumerate(paths, 1):
            modules = []
            for signal in (path['start']['signal'], path['end']['signal']):
                match = re.search(r'u_core\.(u_[^.]+)', signal)
                if match and match[1] not in modules:
                    modules.append(match[1])
            for step in path['steps']:
                for location in step['src']:
                    match = re.search(r'rtl/cpu2/(?:fpu/)?edrv32_cpu2_(\w+)\.v', location)
                    if match and 'u_'+match[1] not in modules:
                        modules.append('u_'+match[1])
            chain = ' -> '.join(f"{step['src']} x{step['levels']}" for step in path['sources'])
            writer.writerow([rank,path['levels'],path['lut_levels'],path['mux_levels'],
                             path['carry_levels'],path['inv_levels'],path['start']['signal'],
                             path['end']['signal'],';'.join(modules),chain])


def write_violations(paths_by_kind, directory):
    """Export every over-budget endpoint, and its worst endpoint-class row."""
    clauses = {
        'ib': '4;6.5;9', 'fetch': '4;6.5;9', 'snapshot': '5',
        'issue': '6.1;6.5', 'alu': '6.2;6.3;6.4;6.5', 'branch': '8',
        'completion': '7.1;7.2;7.3', 'commit': '7.3', 'lsu': '6.1;6.3;7.1;9',
        'icache': '4;9', 'dcache': '6.1;6.3;9', 'id_agu': '6.1;6.5;9',
        'frontend': '5;8;9', 'predictor': '5;9', 'tage': '5;9',
        'tage_update': '5;9', 'rf': '6.1;6.2', 'csr': '7.3',
        'mul': '6.2;7.1', 'div': '6.3;7.1', 'cache_ctrl': '9',
        'top': '3', 'probe': 'probe wrapper',
    }

    def owner(point):
        location = '.'.join(point.get(key, '') for key in ('scope', 'signal', 'pin'))
        location = location.replace('\\', '')
        units = re.findall(r'\.u_(\w+)(?=\.|\[)', location)
        units = ['id_agu' if unit in ('agu0', 'agu1') else unit for unit in units]
        owners = [unit for unit in units if unit in clauses]
        return owners[-1] if owners else 'top' if 'u_core.' in location else 'probe'

    header = ['module', 'start_class', 'endpoint_class', 'pin', 'LUT',
              'carry', 'MUX', 'INV', 'microarchitecture', 'start']
    limits = {'register': 7, 'exception_register': 7, 'ram_output': 2, 'icache_output': 2}
    rows, classes = [], {}
    for kind, paths in paths_by_kind.items():
        for path in paths:
            if path['lut_levels'] <= limits[kind]:
                continue
            unit = owner(path['end'])
            endpoint = re.sub(r'\[\d+\]', '[]', path['end']['signal'])
            pin = path['end']['pin'].rsplit('.', 1)[-1].split('[')[0]
            row = [unit, kind+':'+owner(path['start']), endpoint, pin,
                   path['lut_levels'], path['carry_levels'], path['mux_levels'],
                   path['inv_levels'], clauses[unit], path['start']['signal']]
            rows.append(row)
            key = tuple(row[:4])
            if key not in classes or row[4] > classes[key][4]:
                classes[key] = row
    for name, records in [('violations.csv', rows),
                          ('violations-by-endpoint.csv', classes.values())]:
        with (directory/name).open('w', newline='') as stream:
            writer = csv.writer(stream)
            writer.writerow(header)
            writer.writerows(sorted(records, key=lambda row: (-row[4], row[:4])))


def capture_paths(graph, logic, roots, endpoints, order, starts, markers):
    """Longest path through the registered async tag match into an operand capture."""
    prefix, prefix_previous = {}, {}
    for bit in order:
        if bit in starts:
            prefix[bit] = (0, 0)
        elif bit in roots:
            prefix[bit] = None
        else:
            choices = [source for source in graph[bit] if prefix[source] is not None]
            if choices:
                source = max(choices, key=lambda source: (prefix[source], -source))
                prefix[bit] = (prefix[source][0] + int(is_lut(logic[bit][1])),
                               prefix[source][1] + 1)
                prefix_previous[bit] = source
            else:
                prefix[bit] = None
    depth, previous = {}, {}
    for bit in order:
        if bit in markers and prefix[bit] is not None:
            depth[bit] = prefix[bit]
        elif bit in roots:
            depth[bit] = None
        else:
            choices = [source for source in graph[bit] if depth[source] is not None]
            if choices:
                source = max(choices, key=lambda source: (depth[source], -source))
                depth[bit] = (depth[source][0] + int(is_lut(logic[bit][1])),
                              depth[source][1] + 1)
                previous[bit] = source
            else:
                depth[bit] = None
    ends = [end for end in endpoints if '.u_alu.' in end['signal'] and
            any(field in end['signal'] for field in
                ('held_data_r','held_ready_r','base_r','base_ready_r','select_r')) and
            depth[end['bit']] is not None]
    ranked = sorted(ends, key=lambda end: (depth[end['bit']],end['pin']), reverse=True)
    paths = []
    for end in ranked[:20]:
        bit, steps = end['bit'], []
        while bit in previous:
            name, kind, src = logic[bit]
            steps.append(dict(cell=name,type=kind,src=src,
                              input_bit=previous[bit],output_bit=bit))
            bit = previous[bit]
        while bit in prefix_previous:
            name, kind, src = logic[bit]
            steps.append(dict(cell=name,type=kind,src=src,
                              input_bit=prefix_previous[bit],output_bit=bit))
            bit = prefix_previous[bit]
        steps.reverse()
        sources = []
        for step in steps:
            source = '|'.join(step['src']) or '<ABC:no-src>'
            if sources and sources[-1]['src'] == source:
                sources[-1]['levels'] += 1
            else:
                sources.append(dict(src=source,levels=1))
        paths.append(dict(start=starts[bit],end=end,levels=len(steps),
            lut_levels=sum(is_lut(step['type'])for step in steps),
            carry_levels=sum(is_carry(step['type'])for step in steps),
            mux_levels=sum(is_mux(step['type'])for step in steps),
            inv_levels=sum(step['type']=='INV'for step in steps),sources=sources,steps=steps))
    return paths


def carry_dependencies(connections):
    """CARRY4 dependencies after propagating only literal select constants."""
    # CO[i] = S[i] ? carry[i] : DI[i]; O[i] = S[i] ^ carry[i].
    # A constant-zero S resets the carry for later bits, but its own O still
    # observes the preceding carry. Dynamic selectors retain both branches.
    initial = connections['CI'] + connections['CYINIT']
    carry = set() if '1' in initial else {b for b in initial if isinstance(b, int)}
    result = {}
    for index, (select, data) in enumerate(zip(connections['S'], connections['DI'])):
        result['O', index] = carry | ({select} if isinstance(select, int) else set())
        if select == '0':
            carry = {data} if isinstance(data, int) else set()
        elif select != '1':
            carry = carry | {b for b in (select, data) if isinstance(b, int)}
        result['CO', index] = carry.copy()
    return result


def mapped_graph(design):
    graph, logic, roots, endpoints, loads, active = analyze(design, graph_only=True)
    top, = [module for module in design['modules'].values()
            if int(module.get('attributes', {}).get('top', '0'), 2)]
    for cell in top['cells'].values():
        if cell['type'] != 'CARRY4':
            continue
        connections = cell['connections']
        dependencies = carry_dependencies(connections)
        for port, bits in connections.items():
            if port not in ('O', 'CO'):
                continue
            for index, bit in enumerate(bits):
                if isinstance(bit, int):
                    graph[bit] = dependencies[port, index]
    return graph, logic, roots, endpoints, loads, active


def lut_paths(design, scoped=False):
    """Rank all storage paths by ordinary LUT count; carry/MUX stay separate."""
    graph, logic, roots, endpoints, _, _ = mapped_graph(design)
    top, = [name for name, module in design['modules'].items()
            if int(module.get('attributes', {}).get('top', '0'), 2)]
    module = design['modules'][top]
    memory_outputs = {}
    aliases = {}
    for name, net in module['netnames'].items():
        if net['hide_name']:
            continue
        for index, bit in enumerate(net['bits']):
            if isinstance(bit, int) and bit not in aliases:
                aliases[bit] = name + (f'[{index}]' if len(net['bits']) > 1 else '')
    for name, cell in module['cells'].items():
        kind = cell['type']
        if not (is_lutram(kind) or kind.startswith(('ip_ram_', 'ip_lutram_'))):
            continue
        for port, bits in cell['connections'].items():
            if cell['port_directions'][port] == 'output':
                for index, bit in enumerate(bits):
                    if isinstance(bit, int):
                        memory_outputs[bit] = dict(bit=bit, boundary=kind,
                            signal=aliases.get(bit, f'<net {bit}>'),
                            pin=f'{name}.{port}[{index}]', src=[])
    order = list(TopologicalSorter(graph).static_order())
    def owned(info):
        if not scoped:
            return True
        name = info['pin']+' '+info['signal']
        if '.u_lsu.' in name or any('edrv32_cpu2_lsu.v:' in src for src in info['src']):
            return 'entry_' in name
        return any('.u_'+unit+'.' in name or any('edrv32_cpu2_'+unit+'.v:' in src
            for src in info['src']) for unit in
            ('ib','snapshot','decode','decode0','decode1','issue','alu','branch','completion','commit'))
    endpoints = [end for end in endpoints if end['boundary'] != 'top' and
                 not end['boundary'].startswith('ip_r1_cut_') and owned(end)]
    sets = {
        'register': {bit: info for bit, info in roots.items() if info['boundary'] == 'FF' and owned(info)},
        'ram_output': {bit: info for bit, info in memory_outputs.items()
                       if '.u_icache.' not in info['pin']},
        'icache_output': {bit: info for bit, info in memory_outputs.items()
                          if '.u_icache.' in info['pin']},
    }
    if scoped:
        sets['exception_register'] = sets['register']
    results = {}
    for label, starts in sets.items():
        depth, previous = {}, {}
        for bit in order:
            if bit in starts:
                depth[bit] = (0, 0)
            elif bit in roots:
                depth[bit] = None
            else:
                choices = [source for source in graph[bit] if depth[source] is not None]
                if choices:
                    source = max(choices, key=lambda source: (depth[source], -source))
                    depth[bit] = (depth[source][0] + int(is_lut(logic[bit][1])),
                                  depth[source][1] + 1)
                    previous[bit] = source
                else:
                    depth[bit] = None
        ranked = sorted((end for end in endpoints if depth[end['bit']] is not None and
                        (label != 'exception_register' or '.exception_tval_r' in end['signal'])),
                        key=lambda end: (depth[end['bit']], end['pin']), reverse=True)
        paths = []
        # All violating endpoints, deduplicated by storage signal and input port.
        # Preserve the worst twenty even if they meet the budget.
        seen = set()
        for rank, end in enumerate(ranked):
            limit = 7 if label in ('register', 'exception_register') else 2
            key = (re.sub(r'\[\d+\]', '[]', end['signal']),
                   end['pin'].rsplit('.', 1)[-1].split('[')[0])
            if key in seen or (rank >= 20 and depth[end['bit']][0] <= limit):
                continue
            seen.add(key)
            bit, steps = end['bit'], []
            while bit in previous:
                name, kind, src = logic[bit]
                steps.append(dict(cell=name, type=kind, src=src,
                                  input_bit=previous[bit], output_bit=bit))
                bit = previous[bit]
            steps.reverse()
            sources = []
            for step in steps:
                source = '|'.join(step['src']) or '<ABC:no-src>'
                if sources and sources[-1]['src'] == source:
                    sources[-1]['levels'] += 1
                else:
                    sources.append(dict(src=source, levels=1))
            paths.append(dict(start=starts[bit], end=end, levels=len(steps),
                lut_levels=sum(is_lut(step['type']) for step in steps),
                carry_levels=sum(is_carry(step['type']) for step in steps),
                mux_levels=sum(is_mux(step['type']) for step in steps),
                inv_levels=sum(step['type']=='INV' for step in steps),
                sources=sources, steps=steps))
        results[label] = paths
    if scoped:
        capture_markers = {bit for name, net in module['netnames'].items()
            if '.async_hit_w' in name
            for bit in net['bits'] if isinstance(bit,int)}
        registered_sources = {bit: info for bit, info in roots.items()
            if info['boundary'] == 'FF' or 'div_complete_' in info['signal']}
        results['load_capture_register'] = capture_paths(graph,logic,roots,endpoints,
            order,registered_sources,capture_markers)
        results['load_capture_ram'] = capture_paths(graph,logic,roots,endpoints,
            order,memory_outputs,capture_markers)
    return results


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('width', type=int, choices=(1, 2))
    parser.add_argument('--hierarchy', action='store_true')
    parser.add_argument('--r1-scope', action='store_true',
                        help='cut retained CPU modules for R1 internal path measurement')
    args = parser.parse_args()
    top = f'edrv32_fpga_probe_cpu2_core{args.width}_top'
    out = ROOT/'build/cpu2_backend_ppa'/f'w{args.width}'/('r1_scope' if args.r1_scope else 'hierarchy' if args.hierarchy else 'flatten')
    out.mkdir(parents=True, exist_ok=True)
    spec = importlib.util.spec_from_file_location('geometry', ROOT/'fpga/scripts/measure_probe_cpu2_core.py')
    geometry = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(geometry)
    models = out/'ip_models.v'
    models.write_text(geometry.ip_models())
    files, includes = [], set()
    read_filelist(ROOT/f'rtl/filelists/cpu2_probe_core{args.width}.f', files, includes)
    script = out/'synth.ys'
    script.write_text('\n'.join([
        'read_slang --allow-use-before-declare '+('--keep-hierarchy ' if args.hierarchy or args.r1_scope else '')+
        f'--top {top} -D FPGA_MODE '+
        ' '.join('-I'+p for p in sorted(includes))+' '+' '.join(files)+' '+str(models),
        f'hierarchy -check -top {top}',
        *((['proc', 'memory_map edrv32_cpu2_frontend*',
           # Keep both rewritten frontend children while cutting the retained parent logic.
           'select -set frontend_retained edrv32_cpu2_frontend*/c:* '+
               'edrv32_cpu2_frontend*/c:u_snapshot %d edrv32_cpu2_frontend*/c:u_ib %d',
           'submod -name r1_frontend_retained @frontend_retained',
           'select -clear',
           'blackbox r1_frontend_retained '+ ' '.join('edrv32_cpu2_'+name+'*' for name in
            ('fetch','predictor','tage','tage_update','icache','dcache','csr',
             'rf','mul','div','id_agu','cache_ctrl')),
           'setattr -set keep 1 w:*_r*',
           'setattr -set keep 1 edrv32_cpu2_alu*/w:*async_hit_w*']) if args.r1_scope else []),
        f'synth_xilinx -top {top} -family xc7 '+('' if args.hierarchy else '-flatten ')+
        '-noiopad -noclkbuf -nobram',
        'opt_clean', f'write_json {out}/xc7.json', f'tee -o {out}/stat.json stat -json',
    ])+'\n')
    (out/'version.txt').write_text(subprocess.check_output(['yosys','-V'], text=True))
    with (out/'synth.log').open('w') as log:
        subprocess.run(['yosys','-Q','-T','-s',str(script)],cwd=ROOT,stdout=log,
                       stderr=subprocess.STDOUT,check=True)
    design = json.loads((out/'xc7.json').read_text())
    if args.hierarchy:
        result = hierarchy_counts(design, top)
        (out/'modules.json').write_text(json.dumps(result,indent=2)+'\n')
        # Flatten only the mapped hierarchy, retaining the module mapping used
        # for resource budgets while exposing every cross-module timing path.
        timing_script = out/'timing.ys'
        timing_script.write_text(f'read_json {out}/xc7.json\n'
                                 f'hierarchy -top {top}\n'
                                 'setattr -mod -unset keep_hierarchy\n'
                                 'setattr -unset keep_hierarchy */c:*\nflatten\n'
                                 f'write_json {out}/timing.json\n')
        with (out/'timing.log').open('w') as log:
            subprocess.run(['yosys', '-Q', '-T', '-s', str(timing_script)], cwd=ROOT,
                           stdout=log, stderr=subprocess.STDOUT, check=True)
        timing = json.loads((out/'timing.json').read_text())
        timing['modules']['ip_dsp48e1'] = {'attributes': {'blackbox': '1'}}
        for cell in timing['modules'][top]['cells'].values():
            if cell['type'] == 'DSP48E1':
                cell['type'] = 'ip_dsp48e1'
        by_lut = lut_paths(timing)
        (out/'paths-by-lut.json').write_text(json.dumps(by_lut, indent=2)+'\n')
        for label, paths in by_lut.items():
            write_paths(paths, out/(label+'-endpoints.csv'))
    else:
        design['modules']['ip_dsp48e1'] = {'attributes': {'blackbox': '1'}}
        for cell in design['modules'][top]['cells'].values():
            if cell['type']=='DSP48E1':
                cell['type']='ip_dsp48e1'
        if args.r1_scope:
            # Hierarchical retained blocks are opaque timing boundaries, like DRM IPs.
            for index, (name, module) in enumerate(list(design['modules'].items())):
                if (name.startswith('edrv32_cpu2_') or name == 'r1_frontend_retained') and int(
                        module.get('attributes', {}).get('blackbox', '0'), 2):
                    cut = f'ip_r1_cut_{index}'
                    design['modules'][cut] = module
                    for cell in design['modules'][top]['cells'].values():
                        if cell['type'] == name:
                            cell['type'] = cut
        result = analyze(design)
        result['paths'] = result['paths'][:20]
        (out/'paths.json').write_text(json.dumps(result,indent=2)+'\n')
        write_paths(result['paths'], out/'worst20.csv')
        by_lut = lut_paths(design, scoped=args.r1_scope)
        (out/'paths-by-lut.json').write_text(json.dumps(by_lut, indent=2)+'\n')
        for label, paths in by_lut.items():
            write_paths(paths, out/(label+'-worst20.csv'))
    write_violations(by_lut, out)
    print(json.dumps(result['totals']),flush=True)


if __name__=='__main__':
    main()
