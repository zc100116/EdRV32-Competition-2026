#!/usr/bin/env python3
# File: run_dcache_store_tag.py; Spec: cpu-v2-spec 3.7; Clock: host.
# Measure W1 early-load conflicts with store tag preparation on the shared read port.
"""python3 tools/cpu/eval/run_dcache_store_tag.py; output: build/m06/store-tag.jsonl."""
from concurrent.futures import ProcessPoolExecutor
import json
from pathlib import Path
import sys

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/cpu'))
from run_model_conformance import model


def replay(workload):
    directory = ROOT / 'build/cpu-v2/isa/zba' / workload
    rows = []
    for port in ('single', 'single_tag'):
        result = model(directory, 1, None, dcache_read_port=port, ib_bypass=True)
        rows.append(dict(result, workload=workload, width=1,
                         dcache_read_port=port, ib_bypass=True))
        print(workload, port, result['cycles'], flush=True)
    return rows


def main():
    output = ROOT / 'build/m06/store-tag.jsonl'
    output.parent.mkdir(parents=True, exist_ok=True)
    with output.open('w') as stream, ProcessPoolExecutor(max_workers=3) as pool:
        for rows in pool.map(replay, ('coremark', 'vision', 'render')):
            for row in rows:
                stream.write(json.dumps(row) + '\n')
            stream.flush()


if __name__ == '__main__':
    main()
