#!/usr/bin/env python3
# File: run_ib_bypass_limits.py; Spec: cpu2-backend-microarch 4, 9; Clock: host.
# Measure bypass-only early-address and pairing restrictions with selected D$ ports.
"""python3 tools/cpu/eval/run_ib_bypass_limits.py; output: build/m05/ib-bypass-limits.jsonl."""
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
    port = 'single' if width == 1 else 'banked4'
    rows = []
    for bypass in (True, 'no-early', 'no-early-single'):
        result = model(directory, width, None, dcache_read_port=port, ib_bypass=bypass)
        rows.append(dict(result, workload=workload, width=width,
                         dcache_read_port=port, ib_bypass=bypass))
        print(workload, width, port, bypass, result['cycles'], flush=True)
    return rows


def main():
    output = ROOT / 'build/m05/ib-bypass-limits.jsonl'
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
