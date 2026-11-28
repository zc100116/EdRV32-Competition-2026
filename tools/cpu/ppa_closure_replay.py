#!/usr/bin/env python3
# File: ppa_closure_replay.py; CPU2 PPA-1 alternative evaluation; clock: host.
"""Replay early AGU disabled against the archived C07 CoreMark model reference."""
import csv
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools/cpu/eval'))
from ooo_model import memory_trace
from pipe_model import program_and_trace, simulate
from run_frontend_t2_eval import IcacheProbe
from run_v2_round2 import divider_cycles
from run_v2_round4 import BASES
from v2_round4_structures import RamTage


def main():
    directory = ROOT / 'build/cpu-v2/isa/zba/coremark'
    program, symbols, trace = program_and_trace(directory)
    addresses = memory_trace(directory, program, trace)
    references = {int(r['width']): int(r['model_cycles']) for r in csv.DictReader(
        (ROOT / 'build/be1/results/tables/workloads.csv').open()) if r['workload'] == 'coremark'}
    output = ROOT / 'build/cpu2_ppa_closure/early-replay.jsonl'
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open('w') as stream:
        for width, base, mode in ((1, 'small', 'early-div'), (2, 'full', 'radix4-early')):
            divs = divider_cycles(directory, program, trace, mode, complete_schedule=True)
            options = dict(BASES[base], early_address=False)
            if width == 2:
                options.update(direction_predictor=RamTage(4, 512),
                               second_level=True, unaligned_fetch=True)
            result = simulate(program, trace, symbols['start_time'], symbols['stop_time'],
                              'V3s', **options, division_cycles=divs,
                              frontend_probe=IcacheProbe(1), frontend_registered_margin=True,
                              completion_entries=None, completion_addresses=addresses)
            row = dict(width=width, early=False, baseline_cycles=references[width],
                       delta=result['cycles']-references[width], **result)
            stream.write(json.dumps(row)+'\n')
            stream.flush()
            print(width, result['cycles'], row['delta'], 1e7/result['cycles'], flush=True)


if __name__ == '__main__':
    main()
