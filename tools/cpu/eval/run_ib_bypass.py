#!/usr/bin/env python3
# File: run_ib_bypass.py; Spec: cpu2-backend-microarch 4, 9; Clock: host.
# Measure IB registration with ideal and selected D$ read ports on BE1 workloads.
"""python3 tools/cpu/eval/run_ib_bypass.py; output: build/m04/ib-bypass.jsonl."""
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
    for port in ('ideal', 'single' if width == 1 else 'banked4'):
        for bypass in (True, False):
            result = model(directory, width, None, dcache_read_port=port, ib_bypass=bypass)
            rows.append(dict(result, workload=workload, width=width,
                             dcache_read_port=port, ib_bypass=bypass))
            print(workload, width, port, bypass, result['cycles'], flush=True)
    return rows


def main():
    output = ROOT / 'build/m04/ib-bypass.jsonl'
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
