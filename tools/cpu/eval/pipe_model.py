#!/usr/bin/env python3
# File: pipe_model.py; Spec: cpu-spec 2.3, 4.1-4.4, 4.10-4.11, 7.1; Clock: host.
# Replay Spike commits through a hit-only, cycle-stepped frontend and dual-issue backend.
# Retain speculative fetch/F1 indices; train surviving E/M controls under C-E7 late execution.
"""Cycle approximation, with HPM windows defined by retired start_time/stop_time PCs."""
import argparse
from bisect import bisect_left, bisect_right
from collections import deque
from dataclasses import dataclass, replace
import json
from pathlib import Path
import subprocess

from ipc_structures import (Direction, FUSIONS, Macro, SavedHistory, destinations,
                            fuse_program, operation)
from analyze import COMMIT, CONTROL, DISASM, decode

VARIANTS = ('V0', 'V1', 'V2', 'V2s', 'V2s+V5', 'V3', 'V3s', 'V4a', 'V3+V4a',
            'V4b', 'V3+V4b', 'V5', 'V3+V5',
            'L1', 'L1+V5', 'L2', 'L2+V5', 'L2b', 'L2b+V5', 'L2s', 'L2s+V5')
INORDER_VARIANTS = {
    'B0': {}, 'B1': {'swap': True},
    'B2-load': {'lsu': ('load',)}, 'B2': {'lsu': ('load', 'store')},
    'B3': {'mul': True}, 'B4': {'dual_control': True},
    'B5': {'mul_latency': 2}, 'B6': {'predictor': (128, 2048, 8)},
    'B6-ras': {'predictor': (64, 1024, 8)}, 'B7': {'late_jalr': True},
}
VARIANTS += tuple(INORDER_VARIANTS)
SLOT_CAUSES = ('effective', 'wrong_path', 'redirect_e', 'redirect_m', 'redirect_d',
               'frontend', 'load_use',
               'other_result', 'csr_serial', 'pair_raw', 'pair_structural',
               'pair_type', 'pair_one', 'training_structural')
PAIR_CAUSES = {5: 'pair_raw', 6: 'pair_structural', 7: 'pair_type', 8: 'pair_one'}


@dataclass
class Record:
    instruction: object
    hit: bool
    taken: bool
    target: int
    index: int
    checkpoint: tuple
    next_pc: int = 0
    d_redirect: bool = False
    trace_index: int = -1
    counted_issue: bool = False
    late: bool = False
    late_store_data: bool = False
    deferred_control: bool = False
    lcb: bool = False
    result_latency: int = 0
    direction_meta: object = None
    cache_group: int = -1
    early_load: bool = False
    early_read_blocked: bool = False
    adjacent_base: bool = False
    serial_pair: bool = False
    memory_checked: bool = False
    completion_order: int = -1
    issue_tick: int = 0
    ib_ready_tick: int = 0
    lsu_ready: object = None
    lsu_waited: bool = False
    # BE6.1: ID credit is independent of the eventual D$ outcome.
    load_credit: int = 0
    operands: tuple = ()
    operand_waits: tuple = ()
    execution_tick: object = None
    response_tick: object = None
    asynchronous: bool = False
    ordinary_request_tick: object = None
    completion_entry: object = None
    address: int = 0
    early_attempted: bool = False
    early_failed: bool = False
    lane: int = 0
    async_tick: object = None
    completion_tick: object = None


# M01 / CPU5.6: provisional I06P minimum, grant -> done capture -> retirement.
STORE_HEAD_CYCLES = 2


class Divider:
    """CPU5.4/BE6.1: registered kernel credit and a held local result."""

    def __init__(self, port):
        self.port = port
        self.run = None
        self.result = None
        self.accept_tick = 0
        self.latency = 0

    def output_busy(self):
        return self.result is not None and self.result.async_tick is None

    def id_ready(self, tick):
        if self.run is None:
            return True
        elapsed = tick - self.accept_tick
        # PREPARE/special, ALIGN/zero_work, ITERATE/last_round, CORRECT:
        # these are the current registered states exposing div_id_credit.
        return (elapsed >= 1 and self.latency - elapsed <= 1 and
                not self.output_busy())

    def ready(self, tick):
        return self.run is None or (tick - self.accept_tick == self.latency and
                                    not self.output_busy())

    def accept(self, record, tick, latency):
        self.run = record
        self.accept_tick = tick
        self.latency = latency

    def edge(self, tick):
        if (self.run is not None and tick - self.accept_tick >= self.latency and
                not self.output_busy()):
            self.result = self.run
            self.run = None
            self.port.submit(self.result, tick + 1, self.result.completion_entry)

    def cancel_after(self, record):
        if self.run and self.run.completion_order > record.completion_order:
            self.run = None
        if self.result and self.result.completion_order > record.completion_order:
            self.result = None


class CompletionWindow:
    """CPU5.1: ordered entries, registered done and next-cycle freed credit."""

    def __init__(self, capacity, width, same_cycle_credit=False):
        self.capacity = capacity if capacity else float('inf')
        self.width = width
        self.same_cycle_credit = same_cycle_credit
        self.entries = deque()
        self.credit = self.capacity
        self.sequence = 0

    def allocate(self, record, tick, latency, side_effect=False, beats=1):
        record.completion_order = self.sequence
        self.sequence += 1
        # latency is issue-to-result capture; retirement observes done next edge.
        self.entries.append([record, tick + latency + 1, side_effect, beats])
        self.credit -= 1

    def edge(self, tick):
        self.credit = self.capacity - len(self.entries)
        retired = []
        for _ in range(self.width):
            if not self.entries:
                break
            entry = self.entries[0]
            record, ready, side_effect, beats = entry
            if tick < ready:
                break
            if side_effect:
                if retired:
                    break
                # Only the head gets authorization; no younger side effect pairs.
                entry[1] = tick + STORE_HEAD_CYCLES + beats - 1
                entry[2] = False
                break
            retired.append(self.entries.popleft()[0])
        if self.same_cycle_credit:
            self.credit += len(retired)
        return retired

    def cancel_after(self, record):
        while self.entries and self.entries[-1][0].completion_order > record.completion_order:
            self.entries.pop()


def memory_info(instruction, address):
    device = not (0x10000000 <= address < 0x10010000 or
                  0x80000000 <= address < 0xc0000000)
    beats = 2 if instruction.bits & 0x7f in {0x07, 0x27} and (
        (instruction.bits >> 12) & 7) == 3 else 1
    return device, beats


class StoreQueue:
    """CPU v0.3 3.7: reserve beats, commit at retirement, drain one per edge.

    ID reserves registered capacity; an ordinary load checks at its AGU edge,
    an early load at issue. A conflicting load holds only the local LSU.
    """

    def __init__(self, capacity, load_latency, memory_system=None):
        self.capacity = capacity or float('inf')
        self.credit = self.capacity
        self.entries = deque()
        self.loads = []
        self.load_latency = load_latency
        self.wait_count = 0
        self.wait_cycles = 0
        self.full_cycles = 0
        self.buffer_until = 0
        self.read_addresses = []
        self.memory_system = memory_system

    def conflicts(self, address, beats=1):
        words = {address // 4 + beat for beat in range(beats)}
        return any(word in words for _, word, _ in self.entries)

    def allocate(self, record, address, beats):
        for beat in range(beats):
            self.entries.append([record, address // 4 + beat, False])
        if self.memory_system is not None:
            early = self.memory_system.early_result
            if early and early[1] // 4 in range(address // 4, address // 4 + beats):
                self.memory_system.early_result = None
        self.credit -= beats

    def commit(self, records):
        orders = {r.completion_order for r in records if r.instruction.kind == 'store'}
        if orders:
            for entry in self.entries:
                if entry[0].completion_order in orders:
                    entry[2] = True

    def load(self, record, address, tick, entry, decode_delay, active):
        request = (tick if record.load_credit else
                   tick + decode_delay + int(not record.early_load))
        self.loads.append([record, address, request, entry, False])
        if request == tick:
            self.advance_loads(tick, active)

    def advance_loads(self, tick, active):
        remaining = []
        for pending in self.loads:
            record, address, request, entry, waited = pending
            if tick < request:
                remaining.append(pending)
                continue
            _, beats = memory_info(record.instruction, address)
            if self.conflicts(address, beats):
                self.wait_count += not waited
                self.wait_cycles += active
                pending[4] = True
                record.lsu_waited = True
                record.early_load = False
                record.lsu_ready = float('inf')
                record.result_latency = float('inf')
                entry[1] = float('inf')
                remaining.append(pending)
            elif waited:
                # Retry through the ordinary AGU/D$ path; never reuse early data.
                self.read_addresses.append(address)
                record.lsu_ready = tick + self.load_latency + beats - 2
                record.result_latency = record.lsu_ready - record.issue_tick
                entry[1] = record.lsu_ready + 1
            if self.memory_system is not None and not self.conflicts(address, beats):
                ready = (record.lsu_ready if waited else
                         record.issue_tick + record.result_latency)
                self.memory_system.submit(record, address, tick, entry, ready)
        self.loads = remaining

    def edge(self, tick, active):
        self.read_addresses = []
        self.credit = self.capacity - len(self.entries)
        if self.entries and self.entries[0][2]:
            _, word, _ = self.entries.popleft()
            if self.memory_system is not None:
                self.memory_system.dcache.commit(word * 4)
                self.memory_system.array_write(word * 4)
            self.buffer_until = tick + 1
        self.advance_loads(tick, active)

    def cancel_after(self, record):
        self.entries = deque(e for e in self.entries if e[2] or
                             e[0].completion_order <= record.completion_order)
        self.loads = [p for p in self.loads if
                      p[0].completion_order <= record.completion_order]


class Predictor:
    """C-E2 grouped BTB/gshare/RAS algorithm, scheduled at F1 and E like the RTL."""

    def __init__(self, btb_size, pht_size, group_bytes, ras_size=4,
                 gshare_pc_shift=1, direction=None, registered=False, second_level=False):
        self.registered = registered
        self.second_level = second_level
        self.training = []
        self.btb = [None] * btb_size
        self.pht = [1] * pht_size
        self.history = 0
        self.direction = Direction(direction) if isinstance(direction, str) else direction
        self.gshare_pc_shift = gshare_pc_shift
        self.shift = group_bytes.bit_length() - 1
        self.stack = [0] * ras_size
        self.pointer = 0
        self.count = 0

    def snapshot(self):
        return self.pointer, self.count, self.stack[(self.pointer - 1) % len(self.stack)]

    def action(self, instruction):
        if instruction.pop and self.count:
            self.pointer = (self.pointer - 1) % len(self.stack)
            self.count -= 1
        if instruction.push:
            self.stack[self.pointer] = instruction.pc + instruction.size
            self.pointer = (self.pointer + 1) % len(self.stack)
            self.count = min(len(self.stack), self.count + 1)

    def restore(self, record):
        self.restore_snapshot(record.checkpoint)
        self.action(record.instruction)

    def restore_snapshot(self, checkpoint):
        self.pointer, self.count, top = checkpoint
        if self.count:
            self.stack[(self.pointer - 1) % len(self.stack)] = top

    def query(self, pc):
        entry = self.btb[(pc >> self.shift) & (len(self.btb) - 1)]
        if entry and (entry[0].pc >> self.shift != pc >> self.shift or entry[0].pc < pc):
            entry = None
        taken = False
        target = 0
        if entry:
            instruction, target = entry
            index = ((instruction.pc >> self.gshare_pc_shift) ^ self.history) & (
                len(self.pht) - 1)
            taken = instruction.kind != 'branch' or self.pht[index] >= 2
            if instruction.pop and self.count:
                target = self.stack[(self.pointer - 1) % len(self.stack)]
        history = self.history
        if self.direction and entry and instruction.kind == 'branch':
            second, token = self.direction.predict(instruction.pc, taken, index)
            if not self.second_level:
                taken = second
            history = SavedHistory(history)
            history.direction = (instruction.pc, token)
            history.second = second
        return entry, taken, target, history, self.snapshot()

    def edge(self, records):
        """4.4: F1 queries old state; registered decisions write one edge later."""
        for record in self.training if self.registered else records:
            self.update(record)
        if self.registered:
            self.training = list(records)

    def update(self, record):
        instruction = record.instruction
        if instruction.kind not in CONTROL:
            return
        if isinstance(instruction, Macro):
            instruction = instruction.members[-1]
        taken = record.next_pc != instruction.pc + instruction.size
        target = record.next_pc if instruction.kind == 'jalr' else instruction.target
        self.btb[(instruction.pc >> self.shift) & (len(self.btb) - 1)] = instruction, target
        if instruction.kind == 'branch':
            if self.direction and record.direction_meta is not None:
                self.direction.update(instruction.pc, taken, record.direction_meta)
            delta = 1 if taken else -1
            self.pht[record.index] = min(3, max(0, self.pht[record.index] + delta))
            self.history = ((self.history << 1) | taken) & (len(self.pht) - 1)


def program_and_trace(out):
    # -z decodes alignment zeros too: speculative fall-through can enter that padding.
    disasm = subprocess.check_output(
        ['riscv-none-elf-objdump', '-d', '-z', '-M', 'no-aliases,numeric',
         str(out / 'coremark.elf')], text=True)
    (out / 'numeric.dis').write_text(disasm)
    program = {}
    for line in disasm.splitlines():
        if match := DISASM.match(line):
            pc, bits = int(match[1], 16), int(match[2], 16)
            instruction = decode(pc, bits, match[3], match[4])
            if match[3] in {'unimp', 'c.unimp'}:
                instruction = replace(instruction, kind='illegal')
            program[pc] = instruction
    names = subprocess.check_output(['riscv-none-elf-nm', str(out / 'coremark.elf')], text=True)
    symbols = {parts[2]: int(parts[0], 16) for line in names.splitlines()
               if len(parts := line.split()) == 3}
    for pc, instruction in program.items():
        kind = instruction.kind
        if kind == 'muldiv':
            kind = 'div' if (instruction.bits >> 12) & 4 else 'mul'
        if kind == 'serial' and instruction.bits & 0x7f == 0x73:
            if (instruction.bits >> 12) & 7:
                kind = 'csr'
                bits = instruction.bits
                sources = () if bits & 0x4000 else ((bits >> 15) & 31,)
                instruction = replace(instruction, rd=(bits >> 7) & 31, sources=sources)
        program[pc] = replace(instruction, kind=kind)
    trace = []
    # Keep the prefix: predictor state at start_time is warm, as in the B2 run.
    with (out / 'spike.log').open() as log:
        for line in log:
            match = COMMIT.match(line)
            if match:
                pc = int(match[1], 16)
                trace.append(pc)
                if pc == symbols['stop_time']:
                    break
    return program, symbols, trace


def fetch_request(predictor, pc, cross, group_bytes=8, dual_query=False,
                  query_override=None, unaligned=False, bank_queries=None,
                  btb_word_index=False):
    """F1 hit request, including group truncation and a crossing instruction tail."""
    query = predictor.query(pc)
    first_query = query
    second_query = None
    midpoint = pc + 4 if unaligned else (pc & -group_bytes) + (4 if btb_word_index else 8)
    dual_query |= unaligned or btb_word_index
    if dual_query and pc < midpoint and cross is None:
        second_query = predictor.query(midpoint)
        if not query[1] and second_query[1]:
            query = second_query
    if bank_queries is not None:
        first_query, second_query = bank_queries
        query = first_query if first_query[1] or not second_query[1] else second_query
    if (unaligned or btb_word_index) and second_query:
        # Retain both simultaneous RAM reads even when the first taken branch
        # truncates the returned instructions. F2 corrects both saved decisions.
        saved = SavedHistory(first_query[3])
        saved.__dict__.update(getattr(first_query[3], '__dict__', {}))
        saved.banks = (first_query, second_query)
        first_query = (*first_query[:3], saved, first_query[4])
    group_end = pc + group_bytes if unaligned else (pc & -group_bytes) + group_bytes
    if query_override is not None:
        if (unaligned or btb_word_index) and second_query:
            if query_override[0][0].pc >= midpoint:
                second_query = query_override
            else:
                first_query = query_override
            query = first_query if first_query[1] or not second_query[1] else second_query
        else:
            query = first_query = query_override
            second_query = None
    entry, taken, target, history, checkpoint = query
    request_end = group_end
    next_cross = None
    if cross is not None:
        query = (None, False, 0, history, checkpoint)
        request_end = pc + 2
        next_fetch = cross
    elif taken:
        branch_end = entry[0].pc + entry[0].size
        request_end = min(group_end, branch_end)
        if branch_end > group_end:
            next_fetch = group_end
            next_cross = target
        else:
            next_fetch = target
    else:
        next_fetch = group_end
    if dual_query and second_query:
        response = [(address, first_query if address < midpoint else second_query)
                    for address in range(pc, request_end, 2)]
    else:
        response = [(address, query) for address in range(pc, request_end, 2)]
    return response, next_fetch, next_cross, query


def fill_ib(program, ib, halfwords, depth=4, pht_size=1024, gshare_pc_shift=1):
    """F2 appends up to two complete instructions using the saved F1 metadata."""
    for _ in range(min(2, depth - len(ib))):
        if not halfwords:
            break
        pc, meta = halfwords[0]
        instruction = program[pc]
        length = instruction.size // 2
        if len(halfwords) < length:
            break
        entry, taken, target, history, checkpoint = meta
        prediction_pc = (instruction.members[-1].pc if isinstance(instruction, Macro)
                         and instruction.kind in CONTROL else pc)
        hit = bool(entry and entry[0].pc == prediction_pc)
        ib.append(Record(instruction, hit, hit and taken, target,
                         ((prediction_pc >> gshare_pc_shift) ^ history) & (pht_size - 1),
                         checkpoint))
        saved = getattr(history, 'direction', None)
        if saved and saved[0] == prediction_pc:
            ib[-1].direction_meta = saved[1]
        del halfwords[:length]


def early_address_allowed(instruction, older, e, m, w, mul_latency, m2=None,
                          registered_early=True):
    """4.10 exclusion list, using stage occupancy at the start of D."""
    base = instruction.sources[-1] if instruction.sources else 0
    if not base:
        return True
    if isinstance(instruction, Macro):
        return False
    if any(base in destinations(r.instruction) for r in older + e):
        return False
    # A fused ADD+load's first destination belongs to its registered ALU result.
    if any((r.instruction.kind == 'csr' or
            r.instruction.kind == 'load' and
            (m2 is None or not registered_early or not r.early_load)) and
           base == r.instruction.rd for r in m + (m2 or [])):
        return False
    return not any(r.instruction.kind == 'mul' and age < mul_latency and
                   base in destinations(r.instruction)
                   for age, group in (((1, e), (2, m), (3, w)) if m2 is None else
                                     ((1, e), (2, m), (3, m2), (4, w))) for r in group)


def lcb_allowed(instruction, e, wait_kind):
    """4.11: every unavailable source is an E load with result latency exactly two."""
    if instruction.kind != 'branch':
        return False
    pending = {source for source in instruction.sources if wait_kind.get(source, 0)}
    loads = {r.instruction.rd for r in e if r.instruction.kind == 'load' and
             (r.result_latency or 2) == 2}
    return bool(pending) and pending <= loads and all(wait_kind[s] == 1 for s in pending)


def simulate(program, trace, begin, end, variant='V0', *, e_penalty=3, d_penalty=2,
             load_latency=2, mul_latency=3, perfect_prediction=False,
             perfect_frontend=False, relax_raw=False, all_slot1_types=False,
             statistics=None, btb_entries=None, gshare_entries=None, ras_entries=None,
             gshare_pc_shift=1, taken_bubble=0, lcb=None, fusion=(), loop_cache=False,
             early_address=0, direction_predictor=None, serial_alu=None,
             registered_control=False, second_level=False, dual_lsu=False, timeline=None,
             lcb_split=False, frontend_probe=None, frontend_registered_margin=False,
             alu_latency=1, shift_latency=None, compare_latency=None,
             decode_split=False, branch_register=False, memory_probe=None,
             line_predictor=False, memory_capture=False, capture_early='registered',
             csr_latency=None, system_capture=True, issue_width=2,
             late_execute=None, division_cycles=None, late_pair=False,
             slot1_mul=False, slot1_lsu=False, control_slots=1, slot1_control=False,
             ideal_pairing=False,
             fetch_bytes=None, queue_depth=None, prediction_capture=None,
             fixed_predictions=None, unaligned_fetch=False, load_merge=None,
             completion_entries=None, completion_addresses=None, completion_same_cycle_credit=False,
             completion_head_authorization=False, store_queue_model=False, store_queue_entries=0,
             dcache_read_port='ideal', memory_system=None,
             btb_word_index=False):
    if memory_system is not None:
        store_queue_model = True
        store_queue_entries = 4
        completion_entries = 8 if issue_width == 1 else 16
    if fusion:
        program, trace = fuse_program(program, trace, fusion, begin, end)
    changes = INORDER_VARIANTS.get(variant, {})
    if variant in INORDER_VARIANTS:
        variant = 'L2b+V5'
    mul_latency = changes.get('mul_latency', mul_latency)
    swap = variant in {'V1', 'V3', 'V3s', 'V3+V4a', 'V3+V4b', 'V3+V5'}
    swap |= changes.get('swap', False)
    late_backend = variant.startswith('L') or bool(late_execute)
    late_both = bool(late_execute) or variant in {'L2', 'L2+V5', 'L2b', 'L2b+V5', 'L2s', 'L2s+V5'}
    late_branch = late_execute == 'alu_branch' or variant in {'L2b', 'L2b+V5'}
    late_store = variant in {'L2s', 'L2s+V5'}
    branch_lane = late_backend or variant in {
        'V2', 'V2s', 'V2s+V5', 'V3', 'V3s', 'V3+V4a', 'V3+V4b', 'V3+V5'}
    single_control = late_backend or variant in {'V2s', 'V2s+V5', 'V3s'}
    single_control &= not changes.get('dual_control', False) and control_slots == 1
    late_controls = {'branch', 'jalr'} if changes.get('late_jalr') else {'branch'}
    dual_query = variant in {'V4b', 'V3+V4b'}
    group_bytes = 16 if variant in {'V4a', 'V3+V4a', 'V4b', 'V3+V4b'} else 8
    group_bytes = fetch_bytes or group_bytes
    depth = queue_depth or (8 if group_bytes == 16 else 4)
    large_predictor = variant in {'V5', 'V3+V5', 'V2s+V5'} or (
        late_backend and variant.endswith('+V5'))
    btb, pht = (64, 1024) if large_predictor else (32, 512)
    btb, pht, ras = changes.get('predictor', (btb, pht, 4))
    btb = btb if btb_entries is None else btb_entries
    pht = pht if gshare_entries is None else gshare_entries
    ras = ras if ras_entries is None else ras_entries
    predictor = Predictor(btb, pht, 4 if unaligned_fetch or btb_word_index else
                          8 if dual_query else group_bytes, ras,
                          gshare_pc_shift, direction_predictor, registered_control, second_level)
    experimental = dict(lcb_branches=0, lcb_misses=0, fused=0, early_loads=0,
                        loads=0, adjacent_load_base=0, serial_pairs=0,
                        cache_instructions=0, cache_hits=0, branches=0, direction_misses=0,
                        f2_corrections=0, control_misses=0)
    window = (CompletionWindow(completion_entries, issue_width, completion_same_cycle_credit)
              if completion_entries or completion_head_authorization or store_queue_model else None)
    stores = (StoreQueue(store_queue_entries, load_latency, memory_system)
              if store_queue_model else None)
    divider = Divider(memory_system.async_port) if memory_system is not None else None
    read_banks = {'ideal': 0, 'single': 1, 'single_tag': 1,
                  'banked2': 2, 'banked4': 4}[dcache_read_port]
    early_read_blocks = 0
    ib_wait_redirect = 0
    ib_wait_empty = 0
    window_stalls = 0
    retired_instructions = 0
    store_load_waits = 0
    last_writes = {}
    previous_instruction = None
    cache = {}
    static_pcs = sorted(program) if loop_cache else []
    learned_groups = deque(maxlen=16)
    replay = None
    replay_position = 0
    cache_sequence = 0
    ib = deque()
    halfwords = []
    pending = []
    fetch_pc = trace[0]
    cross_target = None
    e, m, w = [], [], []
    m1 = []
    w2 = []
    cursor = 0
    active = False
    cycles = 0
    tick = 0
    counters = [0] * 17
    late_retired = [0, 0, 0]
    pair_breakdown = {}
    one_breakdown = {}
    training_pending = deque()
    training_conflicts = 0
    training_peak = 0
    training_over_one = 0
    slots = dict.fromkeys(SLOT_CAUSES, 0)
    division_left = 0
    recovery = None
    registered_redirect = None
    extra_redirect = None
    extra_training = []
    decode_pending = []
    line_targets = [None] * 128
    fetch_delay = 0
    instruction_ready = 0
    ideal_wait = 0
    oracle_cursor = 0
    front_cursor = 0
    ideal_group = None
    ideal_query = None
    hold_cycles = hold_ex_cycles = hold_mem_cycles = 0
    early_failures = branch_mispredicts = jalr_mispredicts = 0
    tail_pc = end + program[end].size
    latencies = {'load': load_latency, 'mul': mul_latency, 'csr': csr_latency if csr_latency is not None else 3 if memory_capture else 2}
    long_results = max(load_latency, mul_latency) > 3
    if statistics is not None:
        statistics.update(load_use_load_address_cycles=0, load_use_store_address_cycles=0)

    def hazard(instruction, forwarded=()):
        waits = 0
        for source in instruction.sources:
            if source not in forwarded:
                waits |= wait_kind.get(source, 0)
        return waits

    def execute_group(records, stage, prior=()):
        # BE6.1 / R2-P: only this lane's MEM occupancy backpressures EX.
        advanced, held = [], []
        for record in records:
            inst = record.instruction
            execute_here = ((record.late if stage == 'm' else not record.late) and
                            record.execution_tick is None)
            waiting = list(record.operand_waits)
            blocked = stage == 'e' and any(r.lane == record.lane for r in prior)
            if execute_here and not blocked:
                for index, producer in enumerate(record.operands):
                    if producer is None:
                        continue
                    if producer.instruction.kind == 'load':
                        response = producer.response_tick
                        if producer.asynchronous:
                            ready = producer.lsu_ready
                        elif response is None:
                            ready = float('inf')
                        else:
                            ready = response + (2 if waiting[index] else 1)
                        if ready is None or tick < ready:
                            blocked = True
                            waiting[index] = True
                    else:
                        latency = (latencies.get(producer.instruction.kind, 1)
                                   if producer.instruction.kind in {'mul', 'div', 'csr'} else 1)
                        ready = (producer.completion_entry[1] if
                                 producer.instruction.kind == 'div' else
                                 float('inf') if producer.execution_tick is None else
                                 producer.execution_tick + latency)
                        if waiting[index] and producer.execution_tick is not None:
                            # A late consumer whose early ALU source was held
                            # must capture MEMWB0, rather than reselect EXMEM.
                            ready = producer.execution_tick + 3
                        if tick < ready:
                            waiting[index] = True
                        blocked |= tick < ready
            if execute_here and inst.kind == 'div':
                blocked |= not divider.ready(tick)
            record.operand_waits = tuple(waiting)
            if blocked:
                held.append(record)
                if record.completion_entry is not None and record.execution_tick is None:
                    record.completion_entry[1] = float('inf')
                if timeline is not None:
                    timeline.append((tick, 'hold_' + stage, inst.pc))
                continue
            if execute_here:
                record.execution_tick = tick
                if timeline is not None:
                    timeline.append((tick, 'execute_' + stage, inst.pc))
                entry = record.completion_entry
                if entry is not None:
                    device, beats = memory_info(inst, record.address)
                    if inst.kind == 'load' and not device:
                        record.ordinary_request_tick = tick
                        stores.load(record, record.address, tick, entry, 0, active)
                    elif inst.kind == 'store' and not device:
                        record.ordinary_request_tick = tick
                        memory_system.submit(record, record.address, tick, entry, tick + 1)
                    elif inst.kind == 'div':
                        # Input schedule stores L-1; E0 is this execution edge.
                        latency = (division_cycles[record.trace_index] + 1 if
                                   division_cycles is not None and record.trace_index >= 0 else 19)
                        divider.accept(record, tick, latency)
                    else:
                        latency = latencies.get(inst.kind, 1)
                        if record.late:
                            latency = 1
                        entry[1] = tick + latency
            advanced.append(record)
        return advanced, held

    def memory_blocked(instruction, index):
        if divider is not None and instruction.kind == 'div':
            return not divider.id_ready(tick)
        if stores is None:
            return False
        if instruction.bits & 0x7f == 0x0f:
            return bool(stores.entries or tick < stores.buffer_until)
        if instruction.kind not in {'load', 'store'}:
            return False
        if memory_system is not None and len(memory_system.outstanding) >= 2:
            return True
        if stores.loads:
            return True
        if instruction.kind == 'store' and index < len(trace):
            device, beats = memory_info(instruction, completion_addresses[index])
            return not device and stores.credit < beats
        return False

    def id_early_load(instruction, issued):
        base = instruction.sources[-1] if instruction.sources else 0
        if window and base:
            # CPU5.2 / I04: a writer still in the CQ, or retiring on this edge
            # (WB readable only next tick), cannot supply the early address.
            producers = [r for r, _, _, _ in window.entries] + retirement
            if any(base in destinations(r.instruction) for r in producers):
                return False
        # D1 qualifies the next cycle's D2 address. Present D2/E/M then
        # occupy E/M/W; only the future RF/WB inputs may feed the early AGU.
        address_e, address_m, address_w = ((decode_pending, e, m) if decode_split else
                                          (e, m, w))
        return (not base or not any(
            base in destinations(r.instruction) for r in issued + address_e + address_m)) and (
            not base or not any(base in destinations(r.instruction) and
                (r.result_latency or latencies.get(r.instruction.kind, 1)) > 3
                for r in address_w))

    def early_read_conflict(index):
        if not read_banks or index < 0:
            return False
        # CPU v0.3 3.7: registered older EX reads win over ID.
        # With split decode, reserve the next D2/EX edge.
        # single_tag also reserves the shared tag array for store preparation.
        ordinary = [r for r in (decode_pending if decode_split else e)
                    if ((r.instruction.kind == 'load' and not r.early_load) or
                        (dcache_read_port == 'single_tag' and r.instruction.kind == 'store'))
                    and r.trace_index >= 0 and (memory_system is None or
                        r.ordinary_request_tick == tick)]
        ordinary += replay_reads if not decode_split else []
        retries = stores.read_addresses if stores and not decode_split else []
        if read_banks == 1:
            return bool(ordinary or retries)
        addresses = [completion_addresses[r.trace_index] for r in ordinary] + retries
        bank = (completion_addresses[index] >> 2) % read_banks
        return any((address >> 2) % read_banks == bank for address in addresses)

    def schedule(instruction, lane, older=None, older_late=False):
        # CPU2.3/5.3: DIV has no same-group RAW exception or late bypass.
        if older and older.kind == 'div' and older.rd and older.rd in instruction.sources:
            return False, False, False
        needs = []
        for source in instruction.sources:
            if older and older.rd and source == older.rd:
                latency = 2 if older_late and older.kind == 'alu' else latencies.get(
                    older.kind, 1)
                if late_pair and older.kind == 'load' and early_address == 'rf_wb' and (
                        id_early_load(older, []) and (memory_system is not None or
                            not early_read_conflict(cursor))):
                    latency = 1
                needs.append(0 if relax_raw else latency)
            else:
                needs.append(ready_in.get(source, 0))
        if not any(needs):
            return True, False, False
        if late_execute:
            # Round two hides prior loads; round three also registers same-group EX results.
            if not late_pair and older and older.rd and older.rd in instruction.sources:
                return False, False, False
            if any(wait_kind.get(s, 0) == 2 for s in instruction.sources
                   if not (older and s == older.rd) and
                   not (late_pair and producer_kind.get(s) == 'alu')):
                return False, False, False
            if instruction.kind == 'alu' and operation(instruction) not in {
                    'addi', 'add', 'sub', 'andi', 'ori', 'xori', 'and', 'or', 'xor',
                    'slt', 'sltu', 'slti', 'sltiu', 'sh1add', 'sh2add', 'sh3add'}:
                return False, False, False
        if (instruction.kind == 'alu' and (lane == 1 or late_both)) or (
                instruction.kind in late_controls and late_branch):
            if max(needs) <= 1:
                return True, True, False
        if instruction.kind == 'store' and late_store and lane == 0:
            # GNU numeric store operands are data first, then the address base.
            if needs[0] <= 1 and not any(needs[1:]):
                return True, False, True
        return False, False, False

    def request(pc, cross):
        nonlocal oracle_cursor, fetch_delay, instruction_ready
        if memory_system is not None:
            last = pc + group_bytes - 1 if unaligned_fetch else (
                pc & -group_bytes) + group_bytes - 1
            instruction_ready = memory_system.fetch(pc, tick, last)
        elif frontend_probe is not None:
            fetch_delay += frontend_probe.query(pc, active)
            if unaligned_fetch and pc // 32 != (pc + 7) // 32:
                fetch_delay += frontend_probe.query(pc + 4, active)
        query = None
        group_end = pc + group_bytes if unaligned_fetch else (pc & -group_bytes) + group_bytes
        if perfect_prediction and cross is None:
            query = (None, False, 0, predictor.history, predictor.snapshot())
            while oracle_cursor < len(trace) and trace[oracle_cursor] < group_end:
                instruction = program[trace[oracle_cursor]]
                next_pc = trace[oracle_cursor + 1] if oracle_cursor + 1 < len(trace) else end + 4
                oracle_cursor += 1
                if instruction.kind in {'jal', 'jalr'} or (
                        instruction.kind == 'branch' and
                        next_pc != instruction.pc + instruction.size):
                    query = ((instruction, next_pc), True, next_pc,
                             predictor.history, predictor.snapshot())
                    break
        return fetch_request(predictor, pc, cross, group_bytes, dual_query, query,
                             unaligned_fetch, btb_word_index=btb_word_index)

    def refill_ideal():
        nonlocal front_cursor, ideal_group, ideal_query, tail_pc
        while len(ib) < depth:
            if front_cursor < len(trace):
                pc = trace[front_cursor]
                next_pc = trace[front_cursor + 1] if front_cursor + 1 < len(trace) else end + 4
            else:
                # Only the known sequential stop_time tail is needed before the end retires.
                pc = tail_pc
                next_pc = pc + program[pc].size
                tail_pc = next_pc
            instruction = program[pc]
            if ideal_group != pc >> 3:
                ideal_group = pc >> 3
                ideal_query = predictor.query(pc)
                if ideal_query[1]:
                    predictor.action(ideal_query[0][0])
            entry, taken, target, history, checkpoint = ideal_query
            prediction_pc = (instruction.members[-1].pc if isinstance(instruction, Macro)
                             and instruction.kind in CONTROL else pc)
            hit = bool(entry and entry[0].pc == prediction_pc)
            if perfect_prediction and instruction.kind in CONTROL:
                hit = True
                taken = instruction.kind != 'branch' or next_pc != pc + instruction.size
                target = next_pc
            if fixed_predictions is not None and front_cursor < len(trace) and (
                    instruction.kind in CONTROL):
                hit, taken, target = fixed_predictions[front_cursor]
            ib.append(Record(instruction, hit, hit and taken, target,
                             ((prediction_pc >> gshare_pc_shift) ^ history) & (pht - 1),
                             checkpoint))
            saved = getattr(history, 'direction', None)
            if saved and saved[0] == prediction_pc:
                ib[-1].direction_meta = saved[1]
            ib[-1].ib_ready_tick = tick + 1
            front_cursor += 1
            if next_pc != pc + instruction.size or (hit and taken):
                ideal_group = None

    while True:
        # T2 FE option: reserve IB plus two fetch groups at cycle start, including
        # the outstanding response; D pops are not registered credits yet.
        frontend_margin = (depth + group_bytes // 2 - len(ib) -
                           (len(halfwords) + len(pending)) // 2)
        applied_redirect = registered_redirect
        registered_redirect = extra_redirect
        extra_redirect = None
        if memory_system is not None and applied_redirect:
            cutoff = applied_redirect[1].completion_order
            e = [r for r in e if r.completion_order <= cutoff]
            m = [r for r in m if r.completion_order <= cutoff]
        # Incremental registered miss/failure repair freezes all stages before retirement.
        memory_delay = 0
        replay_reads = []
        if memory_probe is not None:
            for record in (m1 if memory_capture else m):
                if not record.memory_checked and record.trace_index >= 0:
                    record.memory_checked = True
                    delay = memory_probe.query(record, active, e)
                    memory_delay += delay
                    if delay and record.instruction.kind == 'load':
                        replay_reads.append(record)
        if memory_delay:
            tick += memory_delay
            cycles += memory_delay * active
        if loop_cache:
            if replay is None and ib:
                # A loop head may be in the second half of a normal issue group.
                # Preserve older queued instructions; enter at any cached group start.
                starts = {group[0][0].pc: (groups, position)
                          for groups in cache.values() for position, group in enumerate(groups)}
                entry = next(((index, starts[record.instruction.pc])
                              for index, record in enumerate(ib)
                              if record.instruction.pc in starts), None)
                if entry is not None:
                    index, (replay, replay_position) = entry
                    prefix = list(ib)[:index]
                    ib.clear()
                    ib.extend(prefix)
                    halfwords, pending = [], []
                    if active:
                        experimental['cache_hits'] += 1
            if replay is not None and len(ib) <= depth - 2:
                group = replay[replay_position]
                cache_sequence += 1
                for instruction, next_pc in group:
                    query = predictor.query(instruction.pc)
                    _, _, _, history, checkpoint = query
                    taken = instruction.kind in CONTROL and (
                        instruction.kind != 'branch' or
                        next_pc != instruction.pc + instruction.size)
                    rec = Record(instruction, instruction.kind in CONTROL, taken, next_pc,
                                 ((instruction.pc >> gshare_pc_shift) ^ history) & (pht - 1),
                                 checkpoint, cache_group=cache_sequence)
                    saved = getattr(history, 'direction', None)
                    if saved and saved[0] == instruction.pc:
                        rec.direction_meta = saved[1]
                    rec.ib_ready_tick = tick + 1
                    ib.append(rec)
                    if taken:
                        predictor.action(instruction)
                replay_position = (replay_position + 1) % len(replay)
        ending = False
        retired_controls = 0
        retired_late = [0, 0, 0]
        if stores:
            stores.edge(tick, active)
        if divider is not None:
            divider.edge(tick)
        if memory_system is not None:
            memory_system.edge(tick, stores)
        retirement = window.edge(tick) if window else w2 if registered_control else w
        if stores:
            stores.commit(retirement)
        for record in retirement:
            pc = record.instruction.pc
            if prediction_capture is not None and record.trace_index >= 0 and (
                    record.instruction.kind in CONTROL):
                prediction_capture[record.trace_index] = (record.hit, record.taken, record.target)
            if frontend_probe is not None and record.instruction.bits == 0x0000100f:
                frontend_probe.invalidate()
            if memory_system is not None and record.instruction.bits == 0x0000100f:
                memory_system.invalidate()
            ending |= pc == end
            active |= pc == begin
            retired_controls += record.instruction.kind in CONTROL
            if active and pc != end:
                inst = record.instruction
                retired_instructions += len(inst.members) if isinstance(inst, Macro) else 1
                experimental['fused'] += isinstance(inst, Macro)
                if inst.kind == 'load':
                    early_failures += record.early_failed
                    experimental['loads'] += 1
                    store_load_waits += record.lsu_waited
                    experimental['early_loads'] += record.early_load
                    early_read_blocks += record.early_read_blocked
                    experimental['adjacent_load_base'] += record.adjacent_base
                experimental['serial_pairs'] += record.serial_pair
                experimental['lcb_branches'] += record.lcb
                taken = record.next_pc != pc + inst.size
                wrong = record.taken != taken or (taken and record.target != record.next_pc)
                experimental['control_misses'] += inst.kind in CONTROL and wrong
                branch_mispredicts += inst.kind == 'branch' and wrong
                jalr_mispredicts += inst.kind == 'jalr' and wrong
                experimental['lcb_misses'] += record.lcb and wrong
                if inst.kind == 'branch':
                    experimental['branches'] += 1
                    experimental['direction_misses'] += record.taken != taken
                if record.cache_group >= 0:
                    experimental['cache_instructions'] += 1
            if record.late:
                retired_late[0 if record.instruction.kind == 'alu' else 1] += 1
            retired_late[2] += record.late_store_data
        if ending:
            break
        if registered_control:
            w2 = w
        if timeline is not None:
            timeline.append((tick, 'stages', tuple(r.instruction.pc for r in e),
                             tuple(r.instruction.pc for r in m)))
        blocked_ideal = False
        if perfect_frontend:
            if ideal_wait:
                ideal_wait -= 1
                blocked_ideal = True
            else:
                refill_ideal()
        events = [0] * 17
        retire_event = 1 if len(retirement) == 2 else 2 if retirement else 3
        events[4] = retired_controls

        # A deferred M branch is older than every E record and resolves first.
        held_m, held_e = [], []
        if memory_system is not None:
            m, held_m = execute_group(m, 'm')
        m_redirect = None
        m_surviving = m
        if (late_branch or lcb or registered_control) and not applied_redirect:
            resolving_m = m1 if memory_capture and not system_capture else m
            for index, record in enumerate(resolving_m):
                instruction = record.instruction
                system_restart = registered_control and instruction.bits in {
                    0x30200073, 0x10500073, 0x0000100f}
                if system_restart or ((record.late and instruction.kind in late_controls) or
                                      record.deferred_control or record.lcb):
                    taken = (instruction.kind in {'jal', 'jalr'} or
                             record.next_pc != instruction.pc + instruction.size)
                    if system_restart or (not record.d_redirect and (
                            record.taken != taken or (taken and record.target != record.next_pc))):
                        m_redirect = record
                        m_surviving = m if resolving_m is m1 else m[:index + 1]
                        break
        m_training = [r for r in m_surviving if (
            r.late and r.instruction.kind in late_controls) or r.deferred_control or r.lcb]
        bounded_training = changes.get('training_capacity') == 1 or control_slots == 2
        m_stall = bounded_training and len(training_pending) + len(m_training) > 2
        if m_stall:
            m_redirect = None

        # E resolves before D can issue. A wrong younger member is squashed here.
        redirect = None
        surviving = []
        resolving_e = e
        if memory_system is not None and not (m_redirect or m_stall):
            resolving_e, held_e = execute_group(e, 'e', held_m)
        operand_hold = bool(held_m or held_e)
        hold_cycles += active and operand_hold
        hold_ex_cycles += active and bool(held_e)
        hold_mem_cycles += active and bool(held_m)
        if applied_redirect and memory_system is None:
            resolving_e = e[:e.index(applied_redirect[1]) + 1] if (
                applied_redirect[0] == 'd') else []
        for record in (() if m_redirect or m_stall else resolving_e):
            instruction = record.instruction
            surviving.append(record)
            if ((record.late and instruction.kind in late_controls) or
                    record.deferred_control or record.lcb or registered_control and
                    instruction.bits in {0x30200073, 0x10500073, 0x0000100f}):
                continue
            actual_taken = (instruction.kind in {'jal', 'jalr'} or
                            (instruction.kind == 'branch' and
                             record.next_pc != instruction.pc + instruction.size))
            wrong = (record.taken != actual_taken or
                     (record.taken and record.target != record.next_pc))
            if wrong and not record.d_redirect:
                redirect = record
                break
        e_training = [r for r in surviving if r.instruction.kind in CONTROL and not (
            (r.late and r.instruction.kind in late_controls) or r.deferred_control or r.lcb)]
        e_stall = m_stall or (bounded_training and
            len(training_pending) + len(m_training) + len(e_training) > 2)
        if e_stall:
            redirect = None
        if load_merge is not None and not (m_redirect or applied_redirect or e_stall):
            # EX has both addresses. A rejected pair occupies the single LSU for
            # one additional registered hold; no address compare feeds ID/RF.
            extra = load_merge.resolve(surviving, active)
            tick += extra
            cycles += extra * active
            slots['other_result'] += 2 * extra * active
        div_wait = bool(divider is None and not m_redirect and not e_stall and division_left and
                        any(r.instruction.kind == 'div' for r in surviving))
        events[10] = int(div_wait)
        if div_wait:
            division_left -= 1
            redirect = None
        events[16] = int(m_redirect is not None or redirect is not None)
        window_blocked = bool(window and window.credit < issue_width)
        window_stalls += active and window_blocked
        available = not (window_blocked or m_redirect or redirect or applied_redirect or div_wait or
                         blocked_ideal or e_stall or registered_redirect or operand_hold)
        # Normal F2 fill is at the end of the preceding iteration; registration
        # adds one ID eligibility edge to every appended item, including a pair tail.
        id_count = sum(r.ib_ready_tick <= tick for r in ib)
        events[12] = int(not id_count and available)
        if id_count and e:
            inst = ib[0].instruction
            events[9] = int(any(r.instruction.kind == 'load' and r.instruction.rd and
                               r.instruction.rd in inst.sources for r in e))

        if active and available and ib and not id_count:
            if recovery:
                ib_wait_redirect += 1
            else:
                ib_wait_empty += 1

        issued = []
        d_redirect = None
        reason = 0
        pair_event = 0
        pair_kinds = None
        one_kind = None
        # Build closest-producer readiness once, including younger WAW priority.
        wait_kind = {}
        ready_in = {}
        producer_kind = {}
        stages = (((4, w), (3, m), (2, m1), (1, e)) if memory_capture else
                  ((3, w), (2, m), (1, e)) if long_results else ((2, m), (1, e)))
        if decode_split:
            # D1 reserves operands for next-cycle D2. A pending D2 producer is
            # one E-entry interval older; E/M/W producers are two/three/four older.
            stages = tuple((age + 1, records) for age, records in stages) + (
                (1, decode_pending),)
        for age, records in stages:
            for record in records:
                producer = record.instruction
                for destination in destinations(producer):
                    if not destination:
                        continue
                    code = 1 if producer.kind == 'load' else 2
                    latency = (record.load_credit if memory_system is not None and
                               producer.kind == 'load' else record.result_latency)
                    latency = latency or (2 if record.late and producer.kind == 'alu'
                                          else latencies.get(producer.kind, 1))
                    if isinstance(producer, Macro) and destination != producer.rd:
                        latency = 1
                    producer_kind[destination] = producer.kind
                    wait_kind[destination] = code if latency > age else 0
                    if late_backend:
                        ready_in[destination] = max(0, latency - age)
        if stores:
            # Waiting loads may outlive E/M/W. Walk in order for WAW priority.
            youngest = {}
            producers = [r for r, _, _, _ in window.entries]
            if memory_system is not None:
                # A waiting operand can capture the async result after its load
                # has retired; retain that source until the capture edge.
                producers = sorted(
                    {r.completion_order: r for r in
                     producers + memory_system.outstanding}.values(),
                    key=lambda r: r.completion_order)
            for record in producers:
                for destination in destinations(record.instruction):
                    if destination:
                        youngest[destination] = record
            for destination, record in youngest.items():
                if memory_system is not None:
                    kind = record.instruction.kind
                    if kind not in {'load', 'div'}:
                        continue
                    in_pipe = any(record is r for r in e + m + held_e + held_m + w)
                    left = (max(0, record.issue_tick + record.load_credit - tick)
                            if kind == 'load' and in_pipe else
                            float('inf') if record.completion_entry[1] > tick + 1 else 0)
                    wait_kind[destination] = (1 if kind == 'load' else 2) if left else 0
                    ready_in[destination] = left
                    producer_kind[destination] = kind
                elif record.lsu_ready is not None:
                    left = max(0, record.lsu_ready - tick)
                    wait_kind[destination] = int(left > 0)
                    ready_in[destination] = left
                    producer_kind[destination] = 'load'
        front_empty = not id_count
        trace_exhausted = cursor >= len(trace)
        older_waits = hazard(ib[0].instruction) if id_count else 0
        older_late = older_store = False
        if id_count and late_backend:
            allowed, older_late, older_store = schedule(ib[0].instruction, 0)
            if allowed:
                older_waits = 0
        lcb_control_block = lcb == 'v017' and any(r.lcb for r in e)
        if id_count and lcb_control_block and ib[0].instruction.kind in CONTROL:
            older_waits |= 2
        older_lcb = False
        if lcb == 'v017' and id_count:
            older_lcb = not lcb_control_block and lcb_allowed(ib[0].instruction, e, wait_kind)
            if older_lcb:
                older_waits = 0
        if (lcb and lcb != 'v017' and id_count and
                ib[0].instruction.kind == 'branch' and previous_instruction):
            inst = ib[0].instruction
            preceding, issue_cycle = previous_instruction
            if (preceding.kind == 'load' and preceding.rd in inst.sources and preceding.rd
                    and inst.pc == preceding.pc + preceding.size):
                # M comparison can consume the previous cycle's load in M; other inputs
                # must already be available. Never pair a load and its branch in E.
                if issue_cycle == tick - 1 and not hazard(inst, (preceding.rd,)):
                    older_waits = 0
                    older_lcb = True
        csr_wait = bool(id_count and ib[0].instruction.kind == 'csr' and
                        (decode_pending or e or m1 or m))
        if id_count and memory_blocked(ib[0].instruction, cursor):
            csr_wait = True
            if stores and ib[0].instruction.kind == 'store' and not stores.loads:
                stores.full_cycles += active
        if divider is not None:
            head_div = bool(window.entries and
                            window.entries[0][0].instruction.kind == 'div' and
                            window.entries[0][1] > tick)
            id_div = bool(id_count and (
                (ib[0].instruction.kind == 'div' and not divider.id_ready(tick)) or
                any(producer_kind.get(s) == 'div' and wait_kind.get(s)
                    for s in ib[0].instruction.sources)))
            events[10] = int(head_div or id_div)
        if id_count and available and cursor < len(trace):
            older = ib[0].instruction
            if not older_waits and not csr_wait:
                count = 1
                reason = 8
                one_kind = ('taken_target' if previous_instruction and
                            previous_instruction[0].kind in CONTROL and
                            older.pc != previous_instruction[0].pc +
                            previous_instruction[0].size else 'sequential')
                younger_late = younger_store = younger_lcb = False
                if id_count >= 2 and issue_width == 2:
                    younger = ib[1].instruction
                    pair_kinds = older.kind + "+" + younger.kind
                    chain = serial_alu and older.kind == 'alu' and (
                        serial_alu == 'any' or operation(older) in {
                            'addi', 'lui', 'andi', 'ori', 'xori', 'and', 'or', 'xor',
                            'slli', 'srli', 'srai', 'sll', 'srl', 'sra'})
                    forward = relax_raw or chain
                    writes = destinations(older)
                    raw = not forward and any(rd and rd in younger.sources for rd in writes)
                    forwarded = writes if forward else ()
                    if lcb == 'v017':
                        younger_lcb = lcb_allowed(younger, e, wait_kind)
                    structural = older.kind in {'csr', 'serial'} or (
                        hazard(younger, forwarded) and not younger_lcb)
                    if late_backend:
                        allowed, younger_late, younger_store = schedule(
                            younger, 1, older, older_late)
                        if allowed:
                            raw = False
                            structural = older.kind in {'csr', 'serial'}
                    structural |= memory_blocked(younger, cursor + 1)
                    if (stores and older.kind == 'load' and older.rd in younger.sources and
                            stores.conflicts(completion_addresses[cursor])):
                        structural = True
                    if lcb_control_block and younger.kind in CONTROL:
                        structural = True
                    if all_slot1_types and younger.kind in {'csr', 'serial'}:
                        structural = True
                    supported = (younger.kind == 'alu' or
                                 (branch_lane and younger.kind in {'branch', 'jal'}) or
                                 (slot1_control and younger.kind in CONTROL))
                    if younger.kind in changes.get('lsu', ()) or (
                            (slot1_lsu or dual_lsu) and younger.kind in {'load', 'store'}):
                        supported = True
                        structural |= older.kind in {'load', 'store'}
                    if younger.kind == 'mul' and (changes.get('mul') or slot1_mul):
                        supported = True
                        structural |= older.kind == 'mul' and slot1_mul != 'dual'
                    if all_slot1_types:
                        supported = younger.kind != 'illegal'
                    if dual_lsu and older.kind in {'load', 'store'} and (
                            younger.kind in {'load', 'store'}):
                        from wide_model import fits
                        supported = fits([older, younger], 2, 2, 2, 1, False)
                        structural = bool(hazard(younger, forwarded))
                    if load_merge is not None and older.kind == younger.kind == 'load':
                        supported = True
                        structural = bool(hazard(younger, forwarded))
                    if control_slots == 2 and younger.kind in CONTROL:
                        supported = True
                    if single_control and older.kind in CONTROL and younger.kind in CONTROL:
                        supported = False
                    older_supported = older.kind == 'alu' or (
                        branch_lane and older.kind in {'branch', 'jal'}) or (
                            slot1_control and older.kind in CONTROL) or (
                            slot1_mul and older.kind == 'mul') or (
                            (slot1_lsu or dual_lsu) and older.kind in {'load', 'store'})
                    exchanged = swap and older_supported and not supported
                    exchanged = exchanged and younger.kind not in {'csr', 'serial', 'illegal'}
                    if single_control and older.kind in CONTROL and younger.kind in CONTROL:
                        exchanged = False
                    if chain and exchanged and not relax_raw:
                        raw = any(rd and rd in younger.sources for rd in writes)
                    if ((ib[0].cache_group >= 0 or ib[1].cache_group >= 0) and
                            ib[0].cache_group != ib[1].cache_group):
                        supported = exchanged = False
                    if ideal_pairing:
                        supported = True
                        structural = bool(hazard(younger, forwarded))
                    reason = 5 if raw else 6 if structural else 7 if not (
                        supported or exchanged) else 0
                    if not reason:
                        count = 2
                        if chain and any(rd and rd in younger.sources for rd in writes):
                            ib[1].serial_pair = True
                if older_lcb and lcb == 'v017' and count == 2:
                    count = 1 if lcb_split else 0
                    if count:
                        reason = 6
                    if not count:
                        older_waits = hazard(older)
                if count and older.kind == 'jal' and not ib[0].hit and not perfect_prediction:
                    count = 1
                    d_redirect = ib[0]
                    d_redirect.d_redirect = True
                    events[16] = 1
                elif (count == 2 and ib[1].instruction.kind == 'jal' and not ib[1].hit
                      and not perfect_prediction):
                    d_redirect = ib[1]
                    d_redirect.d_redirect = True
                    events[16] = 1
                if count == 1 and reason:
                    pair_event = reason
                for slot in range(count):
                    record = ib.popleft()
                    instruction = record.instruction
                    record.lcb = older_lcb if slot == 0 else younger_lcb
                    record.lane = (1 - slot if count == 2 and exchanged else slot)
                    record.trace_index = cursor
                    record.issue_tick = tick
                    record.counted_issue = active
                    record.late = older_late if slot == 0 else younger_late
                    record.late_store_data = older_store if slot == 0 else younger_store
                    record.deferred_control = bool(
                        changes.get('dual_control') and slot == 1 and older_late and
                        older.kind in CONTROL and instruction.kind in CONTROL)
                    record.next_pc = trace[cursor + 1] if cursor + 1 < len(trace) else end + 4
                    if cursor < len(trace) and instruction.pc == trace[cursor]:
                        cursor += 1
                    else:
                        speculative = bool(
                            applied_redirect or registered_redirect or registered_control and (
                            m_redirect or redirect or any(r.instruction.bits in {
                                0x30200073, 0x10500073, 0x0000100f} for r in e + m1 + m)))
                        speculative |= decode_split and any(
                            r.instruction.kind in CONTROL or r.instruction.bits in {
                                0x30200073, 0x10500073, 0x0000100f}
                            for r in decode_pending)
                        speculative |= bool(late_branch or lcb) and any(
                            (r.late and r.instruction.kind in late_controls) or
                            r.deferred_control or r.lcb for r in e)
                        if slot == 0 and not speculative:
                            raise ValueError(f'trace mismatch at commit {cursor}: '
                                             f'fetch PC {instruction.pc:08x}, '
                                             f'Spike PC {trace[cursor]:08x}')
                        # M-resolved branches also permit an entire younger E group to be wrong.
                        record.trace_index = -1
                        record.next_pc = instruction.pc + instruction.size
                    if instruction.kind == 'alu' and (alu_latency != 1 or
                            shift_latency is not None or compare_latency is not None):
                        shift = operation(instruction) in {
                            'slli', 'srli', 'srai', 'sll', 'srl', 'sra'}
                        compare = (instruction.bits & 127 in {0x13, 0x33} and
                                   (instruction.bits >> 12) & 7 in {2, 3})
                        latency = alu_latency
                        if shift and shift_latency is not None:
                            latency = shift_latency
                        if compare and compare_latency is not None:
                            latency = compare_latency
                        record.result_latency = max(2 if record.late else 1, latency)
                    if instruction.kind == 'load' and early_address:
                        base = instruction.sources[-1] if instruction.sources else 0
                        recent = last_writes.get(base)
                        if early_address == 'rf_wb':
                            early = id_early_load(instruction, issued)
                        elif early_address == 'v017':
                            if decode_split:
                                # Query is in D2 next cycle: present D2/E/M become E/M/W.
                                early = early_address_allowed(
                                    instruction, issued, decode_pending, e,
                                    m1 if memory_capture and capture_early == 'legacy' else m,
                                    mul_latency,
                                    m2=m1 if memory_capture and capture_early != 'legacy' else None,
                                    registered_early=capture_early == 'registered')
                            else:
                                early = early_address_allowed(
                                    instruction, issued, e, m1 if memory_capture else m, w,
                                    mul_latency,
                                    m2=m if memory_capture and capture_early != 'legacy' else None,
                                    registered_early=capture_early == 'registered')
                        else:
                            early = not base or recent is None or tick - recent > early_address
                        if isinstance(instruction, Macro):
                            # The fused ADD is itself writing the load's architectural base.
                            early = False
                        if early and early_read_conflict(record.trace_index):
                            if memory_system is None:
                                early = False
                            record.early_read_blocked = True
                        record.result_latency = 1 if early else load_latency
                        record.early_load = early
                        if memory_system is not None:
                            record.load_credit = record.result_latency
                        record.adjacent_base = isinstance(instruction, Macro) or bool(
                            record.trace_index > 0 and base and
                            base in destinations(program[trace[record.trace_index - 1]]))
                    for destination in destinations(instruction):
                        if destination:
                            last_writes[destination] = tick
                    previous_instruction = instruction, tick
                    issued.append(record)
                if load_merge is not None and len(issued) == 2 and all(
                        r.instruction.kind == 'load' for r in issued):
                    for lane, record in enumerate(issued):
                        if lane or not load_merge.preserve_early:
                            # The younger AGU is in EX. The optional older ID
                            # read may serve it only after EX confirms a match.
                            record.early_load = False
                            record.result_latency = load_latency
                if divider is None and any(r.instruction.kind == 'div' for r in issued):
                    record = next(r for r in issued if r.instruction.kind == 'div')
                    division_left = (division_cycles[record.trace_index] if
                                     division_cycles is not None and record.trace_index >= 0
                                     else 33)

        if window:
            for record in issued:
                inst = record.instruction
                latency = record.result_latency or latencies.get(inst.kind, 1)
                if record.late:
                    latency = max(latency, 2)
                if inst.kind == 'div':
                    latency = division_left + 1
                address = (completion_addresses[record.trace_index] if
                           completion_addresses is not None and record.trace_index >= 0 else 0)
                device, beats = memory_info(inst, address)
                device &= inst.kind in {'load', 'store'} and completion_addresses is not None
                if stores and not device and inst.kind in {'load', 'store'}:
                    latency += beats - 1
                side_effect = (device if stores else completion_head_authorization and (
                    inst.kind == 'store' or device or beats == 2))
                window.allocate(record, tick, latency + int(decode_split),
                                side_effect, beats)
                if memory_system is not None:
                    if inst.kind == 'load' and not record.load_credit:
                        record.load_credit = load_latency
                    record.completion_entry = window.entries[-1]
                    record.address = address
                    # Select producer tags at ID; never re-read architectural
                    # register names after cancellation or younger WAW.
                    sources = {}
                    for producer, done, _, _ in list(window.entries)[:-1]:
                        for destination in destinations(producer.instruction):
                            if destination:
                                sources[destination] = producer if done > tick + 1 else None
                    record.operands = tuple(sources.get(s) for s in inst.sources)
                    record.operand_waits = tuple(False for _ in inst.sources)
                    record.completion_entry[1] = float('inf')
                    if inst.kind == 'load' and record.early_load:
                        memory_system.probe(record, address, tick,
                                            record.early_read_blocked, stores)
                if stores and not device and record.trace_index >= 0:
                    if inst.kind == 'store':
                        stores.allocate(record, address, beats)
                    elif inst.kind == 'load' and memory_system is None:
                        stores.load(record, address, tick, window.entries[-1],
                                    int(decode_split), active)
        if memory_system is not None:
            memory_system.edge(tick, stores)

        # F2 can append the arriving hit and drain two instructions into IB in the same cycle.
        decision = m_redirect or redirect or d_redirect
        if window and (m_redirect or redirect or d_redirect or applied_redirect):
            window.cancel_after(applied_redirect[1] if applied_redirect else
                                m_redirect or redirect or d_redirect)
            if stores:
                stores.cancel_after(applied_redirect[1] if applied_redirect else
                                    m_redirect or redirect or d_redirect)
            if memory_system is not None:
                canceled = (applied_redirect[1] if applied_redirect else
                            m_redirect or redirect or d_redirect)
                memory_system.cancel_after(canceled)
                divider.cancel_after(canceled)
        decision_stage = 'm' if m_redirect else 'e' if redirect else 'd'
        if decode_split and decision_stage in {'e', 'm'} and decision:
            decode_pending = []
        if registered_control and decision:
            # An older E/M redirect cancels a younger D redirect still in its register.
            if decision_stage in {'e', 'm'} and registered_redirect and (
                    registered_redirect[0] == 'd'):
                registered_redirect = None
            if (branch_register and decision_stage == 'e' or
                    decode_split and decision_stage == 'd'):
                extra_redirect = (decision_stage, decision)
            else:
                registered_redirect = (decision_stage, decision)
            recovery = 'redirect_' + decision_stage
        flush = applied_redirect[1] if applied_redirect else (
            None if registered_control else decision)
        flush_stage = applied_redirect[0] if applied_redirect else decision_stage
        if timeline is not None:
            if decision:
                timeline.append((tick, 'resolve', decision.instruction.pc, decision_stage))
            if flush:
                timeline.append((tick, 'redirect', flush.instruction.pc, flush_stage))
        query = None
        if not flush and not perfect_frontend and replay is None and (
                memory_system is None or tick >= instruction_ready):
            correction = False
            if second_level and pending:
                pc = pending[0][0]
                meta = pending[0][1]
                if unaligned_fetch or btb_word_index:
                    meta = next((m for _, m in pending if m[0] and
                                 getattr(m[3], 'second', m[1]) != m[1]), meta)
                    banks = getattr(pending[0][1][3], 'banks', None)
                    if banks:
                        correction = any(q[0] and getattr(q[3], 'second', q[1]) != q[1]
                                         for q in banks)
                        if correction:
                            corrected_banks = tuple((q[0], getattr(q[3], 'second', q[1]),
                                                     *q[2:]) for q in banks)
                            pending, fetch_pc, cross_target, corrected_query = fetch_request(
                                predictor, pc, None, group_bytes,
                                unaligned=unaligned_fetch if btb_word_index else True,
                                bank_queries=corrected_banks, btb_word_index=btb_word_index)
                            # A first-word correction can expose or discard a
                            # second-word call/return. Replace its F1 RAS action.
                            predictor.restore_snapshot(banks[0][4])
                            if corrected_query[1]:
                                predictor.action(corrected_query[0][0])
                            if active:
                                experimental['f2_corrections'] += 1
                entry, taken, target, history, checkpoint = meta
                second = getattr(history, 'second', taken)
                if entry and second != taken and not correction:
                    corrected = (entry, second, target, history, checkpoint)
                    pending, fetch_pc, cross_target, _ = fetch_request(
                        predictor, pc, None, group_bytes, query_override=corrected,
                        unaligned=unaligned_fetch, btb_word_index=btb_word_index)
                    correction = True
                    if active:
                        experimental['f2_corrections'] += 1
            halfwords.extend(pending)
            pending = []
            previous_count = len(ib)
            fill_ib(program, ib, halfwords, depth, pht, gshare_pc_shift)
            for index in range(previous_count, len(ib)):
                ib[index].ib_ready_tick = tick + 2
            if correction:
                pass
            elif fetch_delay:
                fetch_delay -= 1
            elif len(halfwords) <= group_bytes // 2 and (
                    not frontend_registered_margin or frontend_margin >= 2):
                requested_pc = fetch_pc
                pending, fetch_pc, cross_target, query = request(fetch_pc, cross_target)
                if line_predictor:
                    lp = line_targets[(requested_pc >> 3) & 127]
                    predicted = lp[1] if lp and lp[0] == requested_pc >> 3 else (
                        requested_pc & -group_bytes) + group_bytes
                    # The registered full predictor corrects the line predictor in one cycle.
                    fetch_delay += int(predicted != fetch_pc)
                elif query[1]:
                    fetch_delay += taken_bubble

        # All predictor mutations occur at the edge, after the concurrent F1 query.
        m_updates = []
        if (late_branch or lcb) and not m_stall:
            for record in ([] if applied_redirect and flush_stage == 'm' else m_surviving):
                if (record.late and record.instruction.kind in late_controls) or (
                        record.deferred_control) or record.lcb:
                    m_updates.append(record)
        e_updates = []
        if not div_wait and not e_stall:
            for record in surviving:
                if record.instruction.kind in CONTROL and not (
                        (record.late and record.instruction.kind in late_controls) or
                        record.deferred_control or record.lcb):
                    e_updates.append(record)
        if lcb == 'v017':
            updates = m_updates + e_updates
        elif late_branch or lcb or control_slots == 2:
            training_pending.extend(m_updates)
            training_pending.extend(e_updates)
            updates = [training_pending.popleft()] if training_pending else []
        else:
            updates = e_updates
        if branch_register:
            updates, extra_training = extra_training, updates
        if line_predictor:
            for record in updates:
                inst = record.instruction
                target = (record.next_pc if record.next_pc != inst.pc + inst.size else
                          (inst.pc & -group_bytes) + group_bytes)
                line_targets[(inst.pc >> 3) & 127] = (inst.pc >> 3, target)
        predictor.edge(updates)
        if timeline is not None:
            for record in updates:
                timeline.append((tick, 'train_capture', record.instruction.pc, predictor.history))
        if loop_cache and not div_wait and not e_stall:
            if m_redirect:
                learned_groups.clear()
            elif surviving:
                learned_groups.append(tuple((r.instruction, r.next_pc) for r in surviving))
                history = list(learned_groups)
                for slot, last in enumerate(surviving):
                    head = last.next_pc
                    if last.instruction.kind not in CONTROL or head > last.instruction.pc:
                        continue
                    static = (bisect_right(static_pcs, last.instruction.pc) -
                              bisect_left(static_pcs, head))
                    if static > 16:
                        continue
                    # Trim both boundary groups at the architectural loop boundary.
                    # Use the latest head, so the entry describes one observed iteration.
                    groups = history[:-1] + [history[-1][:slot + 1]]
                    start = next(((i, j) for i in range(len(groups) - 1, -1, -1)
                                  for j in range(len(groups[i]) - 1, -1, -1)
                                  if groups[i][j][0].pc == head), None)
                    if start is not None:
                        i, j = start
                        groups = [groups[i][j:]] + groups[i + 1:]
                        cache.pop(head, None)
                        while cache and sum(map(len, cache.values())) + len(groups) > 32:
                            del cache[next(iter(cache))]
                        cache[head] = groups
        if flush:
            replay = None
            learned_groups.clear()
            predictor.restore(flush)
            fetch_pc = flush.next_pc
            ib.clear()
            halfwords = []
            pending = []
            cross_target = None
            recovery = 'redirect_' + flush_stage
            penalty = (e_penalty + int(decode_split) + int(branch_register)
                       if flush_stage != 'd' else d_penalty + int(decode_split))
            if flush_stage == 'm' and flush.lcb and lcb in {'registered', 'v017'}:
                penalty += 1
            if registered_control and flush_stage == 'm' and not flush.lcb:
                penalty = 5 + int(decode_split) + int(memory_capture and system_capture)
            # A JALR can target PC+4: a younger instruction can match the trace
            # before being squashed by its older redirect. Replay it as well.
            cursor = flush.trace_index + 1
            if perfect_frontend:
                front_cursor = cursor
                ideal_group = None
                tail_pc = end + program[end].size
                ideal_wait = penalty - 1 if flush_stage != 'd' else penalty
                if registered_control:
                    ideal_wait -= 1 + int(flush_stage == 'm')
            else:
                normal = (3 if flush_stage != 'd' else 2) + int(registered_control)
                # M comparison itself consumes one of the five lost cycles.
                normal += int(registered_control and flush_stage == 'm')
                normal += int(memory_capture and system_capture and flush_stage == 'm')
                normal += int(decode_split) + int(branch_register and flush_stage == 'e')
                fetch_delay = max(0, penalty - normal)
                if penalty < normal:
                    pending, fetch_pc, cross_target, query = request(fetch_pc, None)
                    if query[1]:
                        predictor.action(query[0][0])
        elif query and query[1]:
            predictor.action(query[0][0])
        if not flush and not decision and issued:
            recovery = None
        entering_e = decode_pending if decode_split else issued
        if decode_split:
            if flush:
                decode_pending = []
            elif not (div_wait or e_stall or m_stall):
                decode_pending = issued
        killed = 0
        if memory_system is not None and not (e_stall or m_stall):
            w = m_surviving
            m = sorted(held_m + surviving, key=lambda r: r.completion_order)
            e = sorted(held_e + entering_e, key=lambda r: r.completion_order)
            if flush:
                # A younger independent branch may resolve while the older
                # lane waits. Cancellation preserves every older held record.
                cutoff = flush.completion_order
                w = [r for r in w if r.completion_order <= cutoff]
                m = [r for r in m if r.completion_order <= cutoff]
                e = [r for r in e if r.completion_order <= cutoff]
        elif memory_capture:
            if applied_redirect:
                if flush_stage == 'd':
                    surviving = e[:e.index(flush) + 1]
                    w, m, m1, e = m, m1, surviving, []
                elif flush_stage == 'e':
                    kept = m1[:m1.index(flush) + 1] if flush in m1 else m1
                    w, m, m1, e = m, kept, [], []
                else:
                    w, m, m1, e = ([flush] if not system_capture else []), [], [], []
                division_left = 0
            elif m_stall:
                w = []
            elif e_stall:
                w, m, m1 = m_surviving, m1, []
            elif div_wait:
                w, m, m1 = m, m1, []
            else:
                killed = sum(r.counted_issue for r in e[len(surviving):]) if redirect else 0
                w, m, m1, e = m_surviving, m1, surviving, entering_e
        else:
            if applied_redirect:
                if flush_stage == 'd':
                    surviving = e[:e.index(flush) + 1]
                    w, m, e = m, surviving, []
                elif flush_stage == 'e':
                    w, m, e = m, [], []
                else:
                    w, m, e = [], [], []
                division_left = 0
            elif m_stall:
                w = []
            elif e_stall:
                w, m = m_surviving, []
            elif div_wait:
                w, m = m, []
            else:
                if m_redirect and not registered_control:
                    killed = sum(r.counted_issue for r in m[len(m_surviving):] + e)
                    w, m, e = m_surviving, [], []
                    division_left = 0
                else:
                    killed = sum(r.counted_issue for r in e[len(surviving):]) if redirect else 0
                    w, m, e = m_surviving, surviving, entering_e
        if active:
            cycles += 1
            killed = 0 if div_wait else killed
            slots['effective'] += len(issued) - killed
            slots['wrong_path'] += killed
            empty = 2 - len(issued)
            if empty:
                if e_stall:
                    cause = 'training_structural'
                elif operand_hold:
                    cause = 'load_use'
                elif window_blocked:
                    cause = 'other_result'
                elif recovery:
                    cause = recovery
                elif front_empty or trace_exhausted and not csr_wait:
                    cause = 'frontend'
                elif not issued and older_waits & 1:
                    cause = 'load_use'
                elif not issued and (older_waits or div_wait):
                    cause = 'other_result'
                elif not issued and csr_wait:
                    cause = 'csr_serial'
                else:
                    cause = PAIR_CAUSES[reason]
                slots[cause] += empty
                if cause in {'pair_type', 'pair_structural'} and pair_kinds:
                    detail = ('operand' if cause == 'pair_structural' and
                              hazard(younger, forwarded) else 'unit')
                    key = cause + ':' + pair_kinds + ':' + detail
                    pair_breakdown[key] = pair_breakdown.get(key, 0) + empty
                if cause == 'pair_one':
                    one_breakdown[one_kind] = one_breakdown.get(one_kind, 0) + empty
                if cause == 'load_use' and statistics is not None and ib:
                    consumer = ib[0].instruction
                    if consumer.kind in {'load', 'store'} and (
                            wait_kind.get(consumer.sources[-1], 0) & 1):
                        statistics[f'load_use_{consumer.kind}_address_cycles'] += 1
            counters[retire_event] += 1
            if pair_event:
                counters[pair_event] += 1
            for event in (4, 9, 10, 12, 16):
                counters[event] += events[event]
            for index, count in enumerate(retired_late):
                late_retired[index] += count
            training_conflicts += (len(m_updates) + len(e_updates) > 1)
            training_over_one += len(training_pending) > 1
            training_peak = max(training_peak, len(training_pending))
        tick += 1
    result = dict(cycles=cycles, instructions=2 * counters[1] + counters[2],
                  **{f'hpm{i}': counters[i] for i in range(1, 17)})
    if fusion or window:
        result['instructions'] = retired_instructions
    if window:
        result.update(completion_entries=completion_entries, completion_stall_cycles=window_stalls,
                      completion_same_cycle_credit=completion_same_cycle_credit,
                      completion_head_authorization=completion_head_authorization)
    if stores:
        result.update(store_queue_entries=store_queue_entries,
                      store_queue_load_waits=store_load_waits,
                      store_queue_load_wait_cycles=stores.wait_cycles,
                      store_queue_full_cycles=stores.full_cycles)
    result.update(experimental)
    if memory_system is not None:
        result.update(memory_system.statistics())
        result.update(load_hold_cycles=hold_cycles, load_hold_ex_cycles=hold_ex_cycles,
                      load_hold_mem_cycles=hold_mem_cycles, early_failures=early_failures,
                      branch_mispredicts=branch_mispredicts, jalr_mispredicts=jalr_mispredicts)
    if read_banks:
        result['early_read_blocks'] = early_read_blocks
    result.update(ib_wait_redirect=ib_wait_redirect, ib_wait_empty=ib_wait_empty)
    result['predictor_bits'] = predictor.direction.bits if predictor.direction else 2 * pht
    result['ipc'] = result['instructions'] / result['cycles']
    result.update({f'slots_{cause}': count for cause, count in slots.items()})
    result.update(late_alu=late_retired[0], late_branch=late_retired[1],
                  late_store_data=late_retired[2], late_instructions=sum(late_retired))
    result['late_share'] = result['late_instructions'] / result['instructions']
    result['pair_breakdown'] = pair_breakdown
    result['one_breakdown'] = one_breakdown
    result['training_conflicts'] = training_conflicts
    result['training_peak'] = training_peak
    result['training_over_one'] = training_over_one
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('directory', type=Path, help='directory with coremark.elf and spike.log')
    parser.add_argument('--variant', choices=VARIANTS, default='V0')
    parser.add_argument('--e-penalty', type=int, choices=(2, 3, 4), default=3)
    parser.add_argument('--d-penalty', type=int, choices=(1, 2, 3), default=2)
    parser.add_argument('--load-latency', type=int, choices=(1, 2, 3), default=2)
    parser.add_argument('--mul-latency', type=int, choices=(1, 2, 3, 4), default=3)
    parser.add_argument('--perfect-prediction', action='store_true')
    parser.add_argument('--perfect-frontend', action='store_true')
    parser.add_argument('--relax-raw', action='store_true')
    parser.add_argument('--all-slot1-types', action='store_true')
    parser.add_argument('--btb-entries', type=int, choices=(32, 64, 128, 256))
    parser.add_argument('--gshare-entries', type=int, choices=(512, 1024, 2048, 4096))
    parser.add_argument('--ras-entries', type=int, choices=(4, 8))
    parser.add_argument('--gshare-pc-shift', type=int, choices=(1, 2), default=1)
    parser.add_argument('--lcb', choices=('same-cycle', 'registered'))
    parser.add_argument('--fusion', nargs='+', choices=FUSIONS, default=())
    parser.add_argument('--loop-cache', action='store_true')
    parser.add_argument('--early-address', type=int, choices=(1, 2), default=0)
    parser.add_argument('--direction-predictor', choices=('loop', 'tournament', 'tage'))
    parser.add_argument('--serial-alu', choices=('any', 'simple'))
    args = parser.parse_args()
    program, symbols, trace = program_and_trace(args.directory)
    print(json.dumps(simulate(program, trace, symbols['start_time'], symbols['stop_time'],
                              args.variant, e_penalty=args.e_penalty, d_penalty=args.d_penalty,
                              load_latency=args.load_latency, mul_latency=args.mul_latency,
                              perfect_prediction=args.perfect_prediction,
                              perfect_frontend=args.perfect_frontend, relax_raw=args.relax_raw,
                              all_slot1_types=args.all_slot1_types,
                              btb_entries=args.btb_entries,
                              gshare_entries=args.gshare_entries,
                              ras_entries=args.ras_entries,
                              gshare_pc_shift=args.gshare_pc_shift, lcb=args.lcb,
                              fusion=args.fusion, loop_cache=args.loop_cache,
                              early_address=args.early_address,
                              direction_predictor=args.direction_predictor,
                              serial_alu=args.serial_alu), indent=2))


if __name__ == '__main__':
    main()
