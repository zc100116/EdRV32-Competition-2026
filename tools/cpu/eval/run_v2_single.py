#!/usr/bin/env python3
# File: run_v2_single.py; Spec: CPU v2 2.2/7; Clock: host.
# Replay the fixed full single-issue + Zba configuration (CPU v2 v0.7).
# Keep one workload per process; generated results stay in build/.
"""Source edrv32 env; python3 tools/cpu/eval/run_v2_single.py coremark."""
import argparse
import json
import math
from pathlib import Path

from ooo_model import memory_trace
from pipe_model import program_and_trace, simulate
from run_frontend_t2_eval import IcacheProbe
from run_v2_round2 import divider_cycles
from run_v2_round4 import BASES
from v2_round4_estimates import estimate
from v2_round2_estimates import LATE, BRANCH
from v2_round4_structures import RamTage
from memory_system import MemorySystem


def configuration():
    """The round-four full point with the fixed W1 execution and fetch structure."""
    options = dict(BASES['full'])
    options.update(issue_width=1, late_execute=None, late_pair=False, slot1_mul=False,
                   slot1_control=False, queue_depth=8, unaligned_fetch=False,
                   direction_predictor=RamTage(4, 512), second_level=True,
                   btb_word_index=True)
    return options


def resources():
    from run_v2_round4 import EXPERIMENTS
    EXPERIMENTS['single-full-zba'] = dict(tage=(4, 512), zba=True, rf='async')
    area = estimate('full', 'single-full-zba')
    del EXPERIMENTS['single-full-zba']
    # SP-C2: retain the full predictor/IB/HPM/DIV, remove the second execution lane.
    area['lut'] -= LATE[0] + 128 + BRANCH[0] + 96 + 64 + 492 + 396 + 32 + 200 + 100
    area['ff'] -= LATE[1] + 64 + BRANCH[1] + 32 + 32 + 63 + 128 + 200 + 150
    area['clm'] = math.ceil(max(area['lut'] / 4, area['ff'] / 8) / .70)
    return {key: area[key] for key in ('lut', 'ff', 'clm', 'drm', 'apm')}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('workload', choices=('coremark', 'vision', 'render'))
    parser.add_argument('--completion-entries', type=int, default=8)
    parser.add_argument('--completion-same-cycle-credit', action='store_true')
    parser.add_argument('--completion-head-authorization', action='store_true')
    args = parser.parse_args()
    directory = Path('build/cpu-v2/isa/zba') / args.workload
    program, symbols, trace = program_and_trace(directory)
    addresses = memory_trace(directory, program, trace)
    divs = divider_cycles(directory, program, trace, 'radix4-early', complete_schedule=True)
    options = configuration()
    options['memory_system'] = MemorySystem()
    result = simulate(program, trace, symbols['start_time'], symbols['stop_time'],
                      'V3s', **options, division_cycles=divs,
                      completion_entries=args.completion_entries, completion_addresses=addresses,
                      completion_same_cycle_credit=args.completion_same_cycle_credit,
                      completion_head_authorization=args.completion_head_authorization,
                      dcache_read_port='single_tag', ib_bypass=True,
                      frontend_probe=IcacheProbe(1), frontend_registered_margin=True)
    instructions = trace.index(symbols['stop_time']) - trace.index(symbols['start_time'])
    result.update(workload=args.workload, name='single-full-zba', instructions=instructions,
                  ipc=instructions / result['cycles'], resources=resources())
    if args.workload == 'coremark':
        result['coremark_per_mhz'] = 1e7 / result['cycles']
    suffix = (f'-n{args.completion_entries}'
              if args.completion_entries and args.completion_entries != 8 else '')
    output = Path('build/cpu-v2-single') / (args.workload + suffix + '.json')
    output.parent.mkdir(parents=True, exist_ok=True)
    output.write_text(json.dumps(result, indent=2) + '\n')
    print(json.dumps(result), flush=True)


if __name__ == '__main__':
    main()
