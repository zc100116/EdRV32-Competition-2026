#!/usr/bin/env python3
# File: report_resources.py; cpu-v2-spec 7; clock: host.
"""Export inclusive first-level CPU2 resources from a mapped probe JSON."""
from collections import Counter
import csv
import json
from pathlib import Path
import sys

from measure_backend import (hierarchy_counts, is_lut, is_ff, is_lutram,
                             is_srl, is_mux, is_carry)


def report(path):
    design = json.loads(path.read_text())
    modules = design['modules']
    top, = [name for name, module in modules.items()
            if int(module.get('attributes', {}).get('top', '0'), 2)]
    core = modules[top]['cells']['u_core']['type']
    fields = ['LUT_including_LUTRAM', 'LUT', 'LUTRAM', 'FF', 'DRM_IP',
              'APM_proxy', 'carry', 'INV', 'MUX', 'SRL']
    records, children = [], Counter()

    def append(instance, kind, counts):
        values = dict(counts)
        values['LUT_including_LUTRAM'] = counts.get('LUT', 0) + counts.get('LUTRAM', 0)
        records.append(dict(instance=instance, module=kind,
                            **{field: values.get(field, 0) for field in fields}))

    for instance, cell in sorted(modules[core]['cells'].items()):
        kind = cell['type']
        if kind not in modules or kind in ('INV', 'DSP48E1', '$scopeinfo') or any(
                check(kind) for check in (is_lut, is_ff, is_lutram, is_srl, is_mux, is_carry)):
            continue
        counts = (Counter(DRM_IP=1) if int(
            modules[kind].get('attributes', {}).get('blackbox', '0'), 2)
            else Counter(hierarchy_counts(design, kind)['totals']))
        append(instance, kind, counts)
        children.update(counts)
    core_total = Counter(hierarchy_counts(design, core)['totals'])
    glue = core_total.copy()
    glue.subtract(children)
    append('top_glue', core, glue)
    append('core_total', core, core_total)
    total = Counter(hierarchy_counts(design, top)['totals'])
    overhead = total.copy()
    overhead.subtract(core_total)
    append('probe_overhead', top, overhead)
    append('probe_total', top, total)
    destination = path.parent/'first-level.csv'
    with destination.open('w', newline='') as stream:
        writer = csv.DictWriter(stream, ['instance', 'module'] + fields)
        writer.writeheader()
        writer.writerows(records)
    print(destination)


if __name__ == '__main__':
    for argument in sys.argv[1:]:
        report(Path(argument))
