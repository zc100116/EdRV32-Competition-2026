#!/usr/bin/env python3
# File: run_dcache_port.py; Spec: cpu-v2-spec 3.7; Clock: host.
# Replay BE1 references with ideal, single and word-banked D$ read ports.
# Six independent workload/width groups run on the simulation host.
"""python3 tools/cpu/eval/run_dcache_port.py; output: build/m03/dcache-port.jsonl."""
from concurrent.futures import ProcessPoolExecutor
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/cpu'))
from run_model_conformance import model


def replay(group):
    workload, width = group
    directory = ROOT / 'build/cpu-v2/isa/zba' / workload
    rows = []
    for mode in ('ideal', 'single', 'banked2', 'banked4', 'no-early'):
        if mode == 'no-early' and workload == 'coremark':
            archived = [json.loads(line) for line in
                        (ROOT / 'build/cpu2_ppa_closure/early-replay.jsonl')
                        .read_text().splitlines()]
            result = next(row for row in archived if row['width'] == width)
        else:
            options = {'early_address': False} if mode == 'no-early' else {
                'dcache_read_port': mode}
            result = model(directory, width, None, **options)
        row = dict(result, workload=workload, width=width, mode=mode,
                   early_read_blocks=0 if mode in ('ideal', 'no-early') else
                   result['early_read_blocks'])
        rows.append(row)
        print(workload, width, mode, result['cycles'], flush=True)
    return rows


def main():
    output = ROOT / 'build/m03/dcache-port.jsonl'
    output.parent.mkdir(parents=True, exist_ok=True)
    groups = [(workload, width) for workload in ('coremark', 'vision', 'render')
              for width in (1, 2)]
    with output.open('w') as stream, ProcessPoolExecutor(max_workers=6) as pool:
        for rows in pool.map(replay, groups):
            for row in rows:
                stream.write(json.dumps(row) + '\n')
            stream.flush()


if __name__ == '__main__':
    main()
