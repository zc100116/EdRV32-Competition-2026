#!/usr/bin/env python3
# File: test_pipe_model.py; Spec: cpu-spec 2.3, 4.2-4.4, 4.10-4.11; Clock: host.
# Check pipeline latencies, exchange dependencies and prediction timing on directed streams.
"""Run with python3 tools/cpu/eval/test_pipe_model.py."""
from dataclasses import replace
import unittest

from ipc_structures import Direction, FUSIONS, Macro
from analyze import Instruction
from memory_system import MemorySystem
from pipe_model import (CompletionWindow, INORDER_VARIANTS, Predictor, Record, SLOT_CAUSES,
                        StoreQueue, fill_ib, fetch_request,
                        simulate, early_address_allowed, lcb_allowed)
from collections import deque
from v2_round4_structures import LoadMerge, QueuedOwners, RamTage, fold


def instruction(pc, kind='alu', rd=0, sources=(), size=4, target=0):
    return Instruction(pc, 0x13, size, kind, rd, sources, target, False, False)


def run(instructions, variant='V0', **options):
    end = instructions[-1].pc + instructions[-1].size
    program = {i.pc: i for i in instructions}
    program.update({pc: instruction(pc) for pc in range(end, end + 64, 4)})
    program[end] = instruction(end, 'serial')
    return simulate(program, [i.pc for i in instructions] + [end],
                    instructions[0].pc, end, variant, **options)


class Pipeline(unittest.TestCase):
    def test_aligned_word_indexed_btb(self):
        # CPU v2 v0.7: both words retain their own BTB entry and direction.
        predictor = Predictor(128, 4096, 4, 8, gshare_pc_shift=2)
        lower = instruction(0x100, 'branch', target=0x200)
        upper = instruction(0x104, 'branch', target=0x300)
        predictor.btb[64] = (lower, 0x200)
        predictor.btb[65] = (upper, 0x300)
        predictor.pht[64] = 1
        predictor.pht[65] = 3
        response, target, cross, _ = fetch_request(
            predictor, 0x100, None, btb_word_index=True)
        self.assertEqual([address for address, _ in response], [0x100, 0x102, 0x104, 0x106])
        self.assertEqual([query[0][0].pc for _, query in response],
                         [0x100, 0x100, 0x104, 0x104])
        self.assertEqual(target, 0x300)
        self.assertIsNone(cross)
        predictor.pht[64] = 3
        response, target, _, _ = fetch_request(predictor, 0x100, None, btb_word_index=True)
        self.assertEqual([address for address, _ in response], [0x100, 0x102])
        self.assertEqual(target, 0x200)
        # A recovery into the high word never extends the aligned group.
        response, target, _, _ = fetch_request(predictor, 0x104, None, btb_word_index=True)
        self.assertEqual([address for address, _ in response], [0x104, 0x106])
        self.assertEqual(target, 0x300)

    def test_memory_system_read_miss(self):
        memory = MemorySystem()
        record = Record(instruction(0, 'load', rd=1), False, False, 0, 0, ())
        record.completion_order = 0
        entry = [record, 2, False, 1]
        memory.submit(record, 0x80000000, 0, entry, 1)
        memory.edge(0, StoreQueue(4, 2))
        self.assertEqual(record.lsu_ready, 10)  # refill + async register + operand capture
        self.assertEqual(entry[1], 9)  # registered done -> next-edge retirement
        self.assertEqual(memory.statistics()['memory_dcache_misses'], 1)
        early_memory = MemorySystem()
        early = replace(record, early_load=True, lsu_ready=None)
        early_entry = [early, 2, False, 1]
        early_memory.submit(early, 0x80000000, 0, early_entry, 1)
        early_memory.edge(1, StoreQueue(4, 2))
        self.assertFalse(early.early_load)
        self.assertEqual(early.lsu_ready, 11)  # failed ID probe retries in EX

        stream = [instruction(0), instruction(4, 'load', rd=1),
                  instruction(8, sources=(1,)), instruction(12)]
        options = dict(issue_width=1, perfect_frontend=True, perfect_prediction=True,
                       completion_addresses=[0, 0x80000000, 0, 0, 0])
        cold = run(stream, memory_system=MemorySystem(), **options)
        warm_memory = MemorySystem()
        warm_memory.dcache.access(0x80000000)
        warm = run(stream, memory_system=warm_memory, **options)
        self.assertEqual(cold['cycles'] - warm['cycles'], 7)
        # W2's existing bank scheduler can grant an ordinary and early hit together.
        hit_memory = MemorySystem()
        hit_memory.dcache.access(0x80000000)
        ordinary = replace(record, issue_tick=0, completion_order=0)
        ordinary_entry = [ordinary, 3, False, 1]
        hit_memory.submit(ordinary, 0x80000000, 1, ordinary_entry, 2)
        hit_memory.edge(1, StoreQueue(4, 2))
        early = replace(record, issue_tick=1, completion_order=1, early_load=True)
        early_entry = [early, 3, False, 1]
        hit_memory.submit(early, 0x80000004, 1, early_entry, 2)
        hit_memory.edge(1, StoreQueue(4, 2))
        self.assertTrue(early.early_load)
        self.assertEqual((ordinary.lsu_ready, early.lsu_ready), (2, 2))
        delayed = replace(ordinary, completion_order=2, lsu_ready=None)
        delayed_entry = [delayed, 3, False, 1]
        hit_memory.submit(delayed, 0x80000008, 1, delayed_entry, 2)
        hit_memory.edge(3, StoreQueue(4, 2))
        # A hit returning after its MEM slot also uses S_COMPLETE/async.
        self.assertEqual((delayed.lsu_ready, delayed_entry[1]), (6, 5))
        double_memory = MemorySystem()
        double_memory.dcache.access(0x80000000)
        double = replace(record, instruction=replace(record.instruction, bits=0x00003007))
        double_entry = [double, 4, False, 2]
        double_memory.submit(double, 0x80000000, 1, double_entry, 3)
        double_memory.edge(1, StoreQueue(4, 2))
        # The second beat of an FD load misses the fixed MEM completion slot.
        self.assertEqual((double.lsu_ready, double_entry[1]), (5, 4))

    def test_memory_system_dirty_replacement(self):
        memory = MemorySystem()
        cache = memory.dcache
        self.assertEqual(cache.access(0x80000000), 7)
        cache.commit(0x80000000)
        self.assertEqual(cache.access(0x80004000), 7)
        cache.commit(0x80004000)
        self.assertEqual(cache.access(0x80000000), 0)  # way 1 is now the LRU victim
        record = Record(instruction(0, 'load', rd=1), False, False, 0, 0, ())
        record.completion_order = 0
        entry = [record, 2, False, 1]
        memory.submit(record, 0x80008000, 0, entry, 1)
        memory.edge(0, StoreQueue(4, 2))
        self.assertEqual(record.lsu_ready, 21)  # refill 8 + writeback 11 + async 2
        self.assertEqual(entry[1], 20)
        self.assertEqual(cache.writebacks, 1)
        self.assertEqual(cache.lookup(0x80004000)[1], None)
        self.assertEqual(cache.lookup(0x80000000)[1], 0)

    def test_memory_system_r1_dependent_misses(self):
        # R1 CASE39: identical warm-up, marker PCs and 64 ordinary lw/add pairs.
        # Keep this fixture independent of generated ELF/Spike files.
        from run_v2_round4 import BASES, EXPERIMENTS
        from run_frontend_t2_eval import IcacheProbe

        base = 0x80000000
        words = {offset: 0x13 for offset in range(0, 0x540, 4)}
        prefix = (0x00000417, 0x54040413, 0x12345a37, 0x678a0a13,
                  0x00700a93, 0x00100b13, 0x45000e6f, 0x03000e6f,
                  0x040000ef, 0x00040493, 0x00100513)
        words.update({4 * i: word for i, word in enumerate(prefix)})
        words.update({0x30: 0x030000ef, 0x4c: 0x00040493,
                      0x50: 0x00100513, 0x54: 0x000e0067,
                      0x460: 0x00008067, 0x4e8: 0x000e0067})
        body = (0x00040293, 0x0002a503, 0x014505b3, 0x40040413)
        for i in range(256):
            words[0x60 + i * 4] = body[i % 4]
        program = {}
        for offset, word in words.items():
            pc = base + offset
            opcode = word & 127
            rd, rs1, rs2 = (word >> 7) & 31, (word >> 15) & 31, (word >> 20) & 31
            kind = {0x6f: 'jal', 0x67: 'jalr', 3: 'load'}.get(opcode, 'alu')
            sources = (() if opcode in (0x17, 0x37, 0x6f) else
                       (rs1, rs2) if opcode == 0x33 else (rs1,))
            target = {0x18: 0x468, 0x1c: 0x4c, 0x20: 0x60, 0x30: 0x60}.get(offset, 0)
            program[pc] = Instruction(pc, word, 4, kind, rd, sources,
                                      base + target if kind == 'jal' else 0,
                                      kind == 'jalr' and rs1 in (1, 5),
                                      kind in ('jal', 'jalr') and rd in (1, 5))
        kernel = list(range(0x60, 0x464, 4))
        offsets = (list(range(0, 0x1c, 4)) + list(range(0x468, 0x4ec, 4)) +
                   [0x1c, 0x4c, 0x50, 0x54, 0x20] + kernel +
                   [0x24, 0x28, 0x2c, 0x30] + kernel + [0x34])
        trace = [base + pc for pc in offsets]
        addresses = []
        address = base + 0x540
        for pc in trace:
            addresses.append(address if program[pc].kind == 'load' else 0)
            address += 1024 * (program[pc].kind == 'load')
        for width, rtl in ((1, 898), (2, 770)):
            options = dict(BASES['small' if width == 1 else 'full'])
            if width == 2:
                changes = dict(EXPERIMENTS['combo4-zba'])
                tage = changes.pop('tage')
                changes.pop('rf')
                changes.pop('zba')
                options.update(changes, direction_predictor=RamTage(*tage), second_level=True)
            result = simulate(program, trace, base + 0x30, base + 0x34, 'V3s',
                              completion_addresses=addresses, memory_system=MemorySystem(),
                              dcache_read_port='single_tag' if width == 1 else 'banked4',
                              frontend_probe=IcacheProbe(1), frontend_registered_margin=True,
                              **options)
            self.assertEqual(result['early_loads'], 0)
            self.assertEqual(result['memory_dcache_misses'], 128)  # warm + timed 64 misses
            # R1 has a one-edge segment-boundary difference; compare against
            # the measured RTL expectations with that boundary tolerance.
            self.assertLessEqual(abs(result['cycles'] - rtl), 1)

    def test_memory_system_miss_without_consumer(self):
        memory = MemorySystem()
        window = CompletionWindow(8, 1)
        record = Record(instruction(0, 'load', rd=1), False, False, 0, 0, ())
        window.allocate(record, 0, 1)
        memory.submit(record, 0x80000000, 0, window.entries[0], 1)
        memory.edge(0, StoreQueue(4, 2))
        # Existing completion at 8, retirement at 9; operand capture at 10.
        # The waiting-operand capture edge never adds another retirement edge.
        self.assertEqual(window.edge(8), [])
        self.assertEqual(window.edge(9), [record])
        self.assertEqual(record.lsu_ready, 10)

    def test_ib_bypass_no_early(self):
        stream = [instruction(0, 'load', rd=1, sources=(2,)),
                  instruction(4, sources=(1,)),
                  instruction(8, 'load', rd=3, sources=(2,))]
        options = dict(perfect_frontend=True, perfect_prediction=True,
                       early_address='rf_wb', late_execute='alu_branch', late_pair=True)
        for width in (1, 2):
            for mode in (True, 'no-early', 'no-early-single'):
                timeline = []
                result = run(stream, 'V3s', issue_width=width, ib_bypass=mode,
                             timeline=timeline, **options)
                # The fresh head loses early; the queued load at PC 8 retains it.
                self.assertEqual(result['early_loads'], 2 if mode is True else 1)
                first = next(e for _, name, e, *_ in timeline if name == 'stages' and e)
                # Pair scheduling must use the ordinary load latency too.
                self.assertEqual(first, (0, 4) if width == 2 and mode is True else (0,))

    def test_ib_bypass_no_early_single(self):
        stream = [instruction(pc) for pc in range(0, 32, 4)]
        options = dict(perfect_frontend=True, perfect_prediction=True)
        for width in (1, 2):
            timelines = []
            for mode in ('no-early', 'no-early-single'):
                timeline = []
                run(stream, 'V3s', issue_width=width, ib_bypass=mode,
                    timeline=timeline, **options)
                timelines.append([e for _, name, e, *_ in timeline
                                  if name == 'stages' and e and 32 not in e])
            if width == 1:
                self.assertEqual(timelines[0], timelines[1])
            else:
                self.assertEqual(timelines[0][0], (0, 4))
                self.assertEqual(timelines[1][:2], [(0,), (4, 8)])
        # A queued older item cannot pair with a newly bypassed younger item.
        timeline = []
        run(stream, 'V3s', issue_width=2, queue_depth=2, ib_bypass='no-early-single',
            timeline=timeline, **options)
        groups = [e for _, name, e, *_ in timeline if name == 'stages' and e and 32 not in e]
        self.assertEqual(groups, [(pc,) for pc in range(0, 32, 4)])

    def test_ib_bypass_first_id_after_redirect(self):
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[0] = instruction(0, 'branch', target=32)
        program[36] = instruction(36, 'serial')
        baseline_timeline = []
        baseline = simulate(program, [0, 32, 36], 0, 36, 'V3s', issue_width=1,
                            timeline=baseline_timeline)
        delays = []
        for bypass in (True, False):
            timeline = []
            result = simulate(program, [0, 32, 36], 0, 36, 'V3s', issue_width=1,
                              ib_bypass=bypass, timeline=timeline)
            if bypass:
                self.assertEqual(result, baseline)
                self.assertEqual(timeline, baseline_timeline)
            redirect = next(t for t, name, *data in timeline if name == 'redirect')
            # E entry is the edge immediately after ID issue.
            entry = next(t for t, name, *data in timeline
                         if name == 'stages' and 32 in data[0])
            delays.append(entry - 1 - redirect)
        self.assertEqual(delays[1], delays[0] + 1)

    def test_dcache_read_port_age_and_word_banks(self):
        stream = [instruction(0, rd=10),
                  instruction(4, 'load', rd=11, sources=(10,)),
                  instruction(8, 'load', rd=12, sources=(2,)),
                  instruction(12, sources=(12,))]
        for width in (1, 2):
            for offset in (4, 16):
                options = dict(issue_width=width, late_pair=True,
                               late_execute='alu_branch' if width == 2 else None,
                               early_address='rf_wb',
                               perfect_frontend=True, perfect_prediction=True,
                               completion_addresses=[0, 0x80000000, 0x80000000 + offset, 0, 0])
                ideal = run(stream, 'V3s', **options)
                ordinary = run(stream, 'V3s', **dict(options, early_address=False))
                self.assertEqual(ideal['early_loads'], 1)
                for mode in ('single', 'banked2', 'banked4'):
                    with self.subTest(width=width, mode=mode, offset=offset):
                        result = run(stream, 'V3s', dcache_read_port=mode, **options)
                        blocked = mode == 'single' or offset == 16
                        self.assertEqual(result['early_read_blocks'], int(blocked))
                        self.assertEqual(result['early_loads'], int(not blocked))
                        self.assertEqual(result['cycles'],
                                         ordinary['cycles'] if blocked else ideal['cycles'])

    def test_dcache_store_tag_blocks_younger_early_load(self):
        stream = [instruction(0, 'store', sources=(1, 2)),
                  instruction(4, 'load', rd=3, sources=(4,)),
                  instruction(8, sources=(3,))]
        for split in (False, True):
            options = dict(issue_width=1, decode_split=split, early_address='rf_wb',
                           perfect_frontend=True, perfect_prediction=True)
            single = run(stream, 'V3s', dcache_read_port='single', **options)
            tag = run(stream, 'V3s', dcache_read_port='single_tag', **options)
            ordinary = run(stream, 'V3s', **dict(options, early_address=False))
            self.assertEqual(single['early_loads'], 1)
            self.assertEqual(single['early_read_blocks'], 0)
            self.assertEqual(tag['early_loads'], 0)
            self.assertEqual(tag['early_read_blocks'], 1)
            self.assertEqual(tag['cycles'], ordinary['cycles'])
            self.assertGreater(tag['cycles'], single['cycles'])

    def test_completion_done_retire_credit_edges(self):
        window = CompletionWindow(4, 2)
        records = [Record(instruction(pc), False, False, 0, 0, ()) for pc in range(4)]
        self.assertEqual(window.edge(0), [])
        for record in records[:2]:
            window.allocate(record, 0, 1)
        self.assertEqual(window.edge(1), [])
        for record in records[2:]:
            window.allocate(record, 1, 1)
        self.assertEqual(window.edge(2), records[:2])
        self.assertEqual(window.credit, 0)
        self.assertEqual(window.edge(3), records[2:])
        self.assertEqual(window.credit, 2)

    def test_completion_retirement_edge_credit(self):
        window = CompletionWindow(4, 2, same_cycle_credit=True)
        records = [Record(instruction(pc), False, False, 0, 0, ()) for pc in range(4)]
        for record in records[:2]:
            window.allocate(record, 0, 1)
        window.edge(1)
        for record in records[2:]:
            window.allocate(record, 1, 1)
        self.assertEqual(window.edge(2), records[:2])
        self.assertEqual(window.credit, 2)
        stream = [instruction(pc) for pc in range(0, 1200, 4)]
        options = dict(perfect_frontend=True, perfect_prediction=True)
        original = run(stream, 'V3s', **options)
        self.assertEqual(run(stream, 'V3s', completion_entries=0, **options), original)
        early = run(stream, 'V3s', completion_entries=4,
                    completion_same_cycle_credit=True, **options)
        self.assertAlmostEqual(early['ipc'], 2, delta=.02)

    def test_completion_unbounded_head_authorization_is_separate(self):
        stream = [instruction(pc, 'store') for pc in range(0, 80, 4)]
        options = dict(perfect_frontend=True, perfect_prediction=True)
        baseline = run(stream, 'V3s', **options)
        head_only = run(stream, 'V3s', completion_head_authorization=True, **options)
        self.assertEqual(baseline['cycles'], 20)
        self.assertEqual(head_only['instructions'], 20)
        self.assertEqual(head_only['cycles'], 57)
        self.assertEqual(head_only['completion_stall_cycles'], 0)

    def test_completion_retired_window_keeps_prefix_queue_phase(self):
        program = {pc: instruction(pc, 'store') if pc < 80 else
                   instruction(pc, rd=10, sources=(10,)) for pc in range(0, 560, 4)}
        program[480] = instruction(480, 'serial')
        trace = list(range(0, 484, 4))
        options = dict(perfect_frontend=True, perfect_prediction=True)
        baseline = simulate(program, trace, 80, 480, 'V3s', **options)
        head_only = simulate(program, trace, 80, 480, 'V3s',
                             completion_head_authorization=True, **options)
        # Prefix store backlog delays begin retirement; the retired ROI shortens.
        self.assertEqual(baseline['cycles'], 100)
        self.assertEqual(head_only['cycles'], 60)
        self.assertEqual(head_only['instructions'], 100)

    def test_completion_order_width_and_cancellation(self):
        window = CompletionWindow(8, 1)
        records = [Record(instruction(pc), False, False, 0, 0, ()) for pc in range(3)]
        for record, latency in zip(records, (4, 1, 1)):
            window.allocate(record, 0, latency)
        self.assertEqual(window.edge(2), [])
        window.cancel_after(records[1])
        self.assertEqual(window.edge(5), records[:1])
        self.assertEqual(window.edge(6), records[1:2])
        self.assertEqual(window.edge(7), [])

    def test_completion_head_authorization_done_and_beats(self):
        for beats in (1, 2):
            window = CompletionWindow(4, 2)
            older = Record(instruction(0, 'load'), False, False, 0, 0, ())
            store = Record(instruction(4, 'store'), False, False, 0, 0, ())
            window.allocate(older, 0, 3)
            window.allocate(store, 0, 1, True, beats)
            self.assertEqual(window.edge(2), [])
            self.assertEqual(window.edge(4), [older])
            # The store becomes head after the edge; authorization is at tick 5.
            self.assertEqual(window.edge(5), [])
            if beats == 2:
                self.assertEqual(window.edge(7), [])
            self.assertEqual(window.edge(6 + beats), [store])
            self.assertEqual(window.credit, 3)
            window.edge(7 + beats)
            self.assertEqual(window.credit, 4)

    def test_completion_dual_alu_four_thirds_limit(self):
        options = dict(perfect_frontend=True, perfect_prediction=True, completion_entries=4)
        stream = [instruction(pc) for pc in range(0, 1200, 4)]
        result = run(stream, 'V3s', **options)
        self.assertGreater(result['completion_stall_cycles'], 0)
        self.assertAlmostEqual(result['ipc'], 4 / 3, delta=.02)
        self.assertEqual(result['instructions'], 300)
        self.assertLess(run(stream, 'V3s', **dict(options, completion_entries=8))['cycles'],
                        result['cycles'])

    def test_round4_merge_can_reuse_older_registered_id_address(self):
        stream = [instruction(pc) for pc in range(0, 16, 4)] + [
                  replace(instruction(16, 'load', rd=4), bits=0x2003),
                  replace(instruction(20, 'load', rd=5), bits=0x2003),
                  instruction(24, sources=(4, 5))]
        addresses = [0] * 4 + [0x80000000, 0x80000004, 0, 0]
        ordinary = LoadMerge(addresses, 8)
        early = LoadMerge(addresses, 8, preserve_early=True)
        options = dict(perfect_frontend=True, perfect_prediction=True,
                       early_address='rf_wb')
        a = run(stream, 'V3s', load_merge=ordinary, **options)
        b = run(stream, 'V3s', load_merge=early, **options)
        self.assertEqual(early.early_merged, 1)
        self.assertEqual(b['early_loads'], 1)
        self.assertEqual(b['slots_load_use'], 0)
        self.assertEqual(b['cycles'], a['cycles'] - 1)

    def test_round4_queued_lvt_tracks_wb_while_head_waits(self):
        rf = QueuedOwners()
        rf.write([(0, 4, 10), (1, 5, 20)])
        head = rf.enqueue((4, 5, 0))
        for value in range(4):
            bank = value & 1
            writes = [(bank, 4, 30 + value), (1 - bank, 5, 40 + value)]
            self.assertEqual(rf.read(head, writes), [30 + value, 40 + value, 0])
            rf.write(writes)
            self.assertEqual(rf.read(head), [30 + value, 40 + value, 0])
        writes = [(0, 4, 100), (1, 4, 200)]
        self.assertEqual(rf.read(head, writes)[0], 200)
        rf.write(writes)
        incoming = rf.enqueue((4, 5))
        self.assertEqual(rf.read(head)[0], 200)
        self.assertEqual(rf.read(incoming), [200, 43])

    def test_round4_sync_rf_qualifies_early_address_at_d2(self):
        prefix = [instruction(pc) for pc in range(0, 24, 4)]
        producer = [instruction(24, rd=4), instruction(28)]
        options = dict(early_address='rf_wb', decode_split=True,
                       perfect_frontend=True, perfect_prediction=True)
        adjacent = prefix + producer + [instruction(32, 'load', rd=5, sources=(4,))]
        future_wb = prefix + producer + [instruction(pc) for pc in range(32, 48, 4)] + [
            instruction(48, 'load', rd=5, sources=(4,))]
        self.assertEqual(run(adjacent, 'V3s', **options)['early_loads'], 0)
        self.assertEqual(run(future_wb, 'V3s', **options)['early_loads'], 1)

    def test_round4_zba_constant_shift_add_can_execute_late(self):
        zba = replace(instruction(4, rd=5, sources=(4, 6)), bits=0x206222b3)
        stream = [instruction(0, 'load', rd=4), zba]
        result = run(stream, 'V3s', early_address='rf_wb', late_execute='alu',
                     late_pair=True, perfect_frontend=True, perfect_prediction=True)
        self.assertEqual(result['late_alu'], 1)
        self.assertEqual(result['hpm1'], 1)

    def test_round4_merge_checks_ex_and_serializes_different_chunks(self):
        stream = [instruction(pc) for pc in range(0, 16, 4)] + [
                  replace(instruction(16, 'load', rd=4), bits=0x2003),
                  replace(instruction(20, 'load', rd=5), bits=0x2003),
                  instruction(24, sources=(4, 5))]
        options = dict(perfect_frontend=True, perfect_prediction=True,
                       early_address='rf_wb')
        same = LoadMerge([0] * 4 + [0x80000000, 0x80000004, 0, 0], 8)
        different = LoadMerge([0] * 4 + [0x80000000, 0x80000008, 0, 0], 8)
        a = run(stream, 'V3s', load_merge=same, **options)
        b = run(stream, 'V3s', load_merge=different, **options)
        self.assertEqual((same.candidates, same.merged, same.replays), (1, 1, 0))
        self.assertEqual((different.merged, different.replays), (0, 1))
        self.assertEqual(b['cycles'], a['cycles'] + 1)
        self.assertEqual(a['early_loads'], 0)
        self.assertEqual(a['slots_load_use'], 2)

    def test_round4_merge_does_not_pair_raw_or_merge_mmio(self):
        stream = [instruction(0, 'load', rd=4), instruction(4, 'load', sources=(4,))]
        merge = LoadMerge([0x80000000, 0x80000000, 0], 8)
        run(stream, 'V3s', load_merge=merge, perfect_frontend=True, perfect_prediction=True)
        self.assertEqual(merge.candidates, 0)
        records = [Record(replace(instruction(i * 4, 'load'), bits=0x2003),
                          False, False, 0, 0, (), trace_index=i) for i in range(2)]
        self.assertEqual(LoadMerge([0x40000000, 0x40000004], 8).resolve(records, True), 1)
        self.assertEqual(LoadMerge([0x80000006, 0x80000004], 8).resolve(records, True), 1)

    def test_round4_unaligned_fetch_reads_across_64bit_boundary(self):
        from pipe_model import fetch_request
        predictor = Predictor(128, 4096, 4)
        response, next_pc, cross, _ = fetch_request(predictor, 4, None, unaligned=True)
        self.assertEqual([pc for pc, _ in response], [4, 6, 8, 10])
        self.assertEqual((next_pc, cross), (12, None))
        branch = instruction(8, 'branch', target=64)
        predictor.btb[2] = (branch, 64)
        predictor.pht[4] = 3
        response, next_pc, _, _ = fetch_request(predictor, 4, None, unaligned=True)
        self.assertEqual(next_pc, 64)
        self.assertEqual(response[-1][1][0][0].pc, 8)

    def test_round4_tage_saved_provider_and_full_history_fold(self):
        self.assertEqual(fold((1 << 130) | 1, 8), 5)
        tage = RamTage(5, 512)
        predicted, token = tage.predict(0x1000, False, 0)
        self.assertFalse(predicted)
        tage.update(0x1000, True, token)
        tage.history = 0
        predicted, token = tage.predict(0x1000, False, 0)
        self.assertTrue(predicted)
        self.assertEqual(token[1], 0)
        self.assertEqual(tage.bits, 8192 + 12 + 8192 + 5 * 512 * 16 + 144)

    def test_round4_bank_f2_keeps_truncated_second_query(self):
        from pipe_model import fetch_request

        class Opposite:
            def predict(self, pc, taken, index):
                return not taken, None

        predictor = Predictor(128, 4096, 4, gshare_pc_shift=2,
                              direction=Opposite(), second_level=True)
        predictor.btb[0] = (instruction(0, 'branch', target=64), 64)
        predictor.btb[1] = (instruction(4, 'branch', target=80), 80)
        predictor.pht[0] = 3
        response, target, _, _ = fetch_request(predictor, 0, None, unaligned=True)
        self.assertEqual((len(response), target), (2, 64))
        banks = response[0][1][3].banks
        corrected = tuple((q[0], q[3].second, *q[2:]) for q in banks)
        response, target, _, _ = fetch_request(predictor, 0, None, unaligned=True,
                                               bank_queries=corrected)
        self.assertEqual((len(response), target), (4, 80))

    def test_round4_f2_exposed_call_updates_ras(self):
        from unittest.mock import patch

        class Opposite:
            bits = 0

            def predict(self, pc, taken, index):
                return not taken, None

            def update(self, pc, taken, token):
                pass

        branch = instruction(0, 'branch', target=32)
        call = replace(instruction(4, 'jal', rd=1, target=16), push=True)
        ret = replace(instruction(16, 'jalr', sources=(1,)), pop=True)

        class WarmPredictor(Predictor):
            def __init__(self, *args):
                super().__init__(*args)
                self.btb[0], self.btb[1], self.btb[4] = (branch, 32), (call, 16), (ret, 64)
                self.pht[0] = 3

        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program.update({0: branch, 4: call, 16: ret, 8: instruction(8, 'serial')})
        with patch('pipe_model.Predictor', WarmPredictor):
            result = simulate(program, [0, 4, 16, 8], 0, 8, 'V3s', unaligned_fetch=True,
                              direction_predictor=Opposite(), second_level=True,
                              btb_entries=128, gshare_entries=4096, gshare_pc_shift=2)
        self.assertEqual(result['control_misses'], 0)

    def test_round3_ideal_supplier_keeps_baseline_predictions(self):
        program = {pc: instruction(pc) for pc in range(0, 64, 4)}
        program[0] = instruction(0, 'branch', target=16)
        program[20] = instruction(20, 'serial')
        captured = {}
        trace = [0, 16, 20]
        base = simulate(program, trace, 0, 20, 'V3s', prediction_capture=captured)
        ideal = simulate(program, trace, 0, 20, 'V3s', perfect_frontend=True,
                         fixed_predictions=captured)
        self.assertEqual(base['direction_misses'], 1)
        self.assertEqual(ideal['direction_misses'], base['direction_misses'])
        self.assertLessEqual(ideal['cycles'], base['cycles'])

    def test_round3_late_pair_uses_two_cycles_without_cascade(self):
        stream = [instruction(0, rd=4), instruction(4, rd=5, sources=(4,)),
                  instruction(8, 'load', rd=6, sources=(5,))]
        options = dict(perfect_frontend=True, perfect_prediction=True,
                       late_execute='alu', late_pair=True)
        result = run(stream, 'V3s', **options)
        self.assertEqual(result['late_alu'], 1)
        self.assertEqual(result['hpm1'], 1)
        self.assertEqual(result['cycles'], 3)

    def test_round3_same_group_load_needs_early_return(self):
        stream = [instruction(0, 'load', rd=4), instruction(4, sources=(4,))]
        options = dict(perfect_frontend=True, perfect_prediction=True,
                       late_execute='alu', late_pair=True)
        normal = run(stream, 'V3s', **options)
        early = run(stream, 'V3s', early_address='rf_wb', **options)
        self.assertEqual(normal['hpm1'], 0)
        self.assertEqual(early['hpm1'], 1)
        self.assertEqual(early['late_alu'], 1)

    def test_round3_mul_slots_keep_one_multiplier(self):
        options = dict(perfect_frontend=True, perfect_prediction=True, slot1_mul=True)
        for kinds in (('load', 'mul'), ('mul', 'load')):
            mixed = [instruction(0, kinds[0]), instruction(4, kinds[1])]
            self.assertEqual(run(mixed, 'V3s', **options)['hpm1'], 1)
            lsu_options = dict(options, slot1_mul=False, slot1_lsu=True)
            self.assertEqual(run(mixed, 'V3s', **lsu_options)['hpm1'], 1)
        both_memory = [instruction(0, 'load'), instruction(4, 'store')]
        self.assertEqual(run(both_memory, 'V3s', **lsu_options)['hpm1'], 0)
        both = [instruction(0, 'mul'), instruction(4, 'mul')]
        self.assertEqual(run(both, 'V3s', **options)['hpm1'], 0)
        options['slot1_mul'] = 'dual'
        self.assertEqual(run(both, 'V3s', **options)['hpm1'], 1)

    def test_round3_two_controls_serialize_training(self):
        stream = [instruction(pc, 'branch') for pc in range(0, 48, 4)]
        result = run(stream, 'V3s', control_slots=2, perfect_frontend=True,
                     perfect_prediction=True)
        self.assertEqual(result['instructions'], 12)
        self.assertLessEqual(result['training_peak'], 1)
        self.assertGreater(result['slots_training_structural'], 0)

    def test_round3_late_branch_resolves_in_mem(self):
        stream = [instruction(0, rd=4), instruction(4, 'branch', sources=(4,)),
                  instruction(8)]
        result = run(stream, 'V3s', late_execute='alu_branch', late_pair=True,
                     perfect_frontend=True, perfect_prediction=True)
        self.assertEqual(result['late_branch'], 1)
        self.assertEqual(result['hpm1'], 1)

    def test_round3_jalr_can_exchange_with_single_lsu(self):
        options = dict(perfect_frontend=True, perfect_prediction=True)
        for kinds in (('load', 'jalr'), ('jalr', 'load')):
            stream = [instruction(0, kinds[0]), instruction(4, kinds[1])]
            self.assertEqual(run(stream, 'V3s', **options)['hpm1'], 0)
            self.assertEqual(run(stream, 'V3s', slot1_control=True, **options)['hpm1'], 1)

    def test_round2_divider_operands_ignore_hex_memory_text(self):
        from pathlib import Path
        from tempfile import TemporaryDirectory
        from run_v2_round2 import divider_cycles
        program = {pc: instruction(pc) for pc in range(0, 16, 4)}
        program[12] = replace(instruction(12, 'div'), bits=0x02c5c533)
        log = ('core 0: 3 0x00000000 (0x00000013) x11 0x00000100\n'
               'core 0: 3 0x00000004 (0x00000013) x12 0x00000004\n'
               'core 0: 3 0x00000008 (0x00000013) mem 0x80000000 0x12345678\n'
               'core 0: 3 0x0000000c (0x02c5c533) x10 0x00000040\n')
        with TemporaryDirectory() as directory:
            root = Path(directory)
            (root / 'spike.log').write_text(log)
            self.assertEqual(divider_cycles(root, program, list(program), 'radix4'), {3: 17})
            self.assertEqual(divider_cycles(root, program, list(program), 'early-div'), {3: 8})
            self.assertEqual(divider_cycles(root, program, list(program), 'radix4-early'),
                             {3: 5})
            self.assertEqual(divider_cycles(root, program, list(program), 'early-div',
                                            complete_schedule=True), {3: 9})
            self.assertEqual(divider_cycles(root, program, list(program), 'radix4-early',
                                            complete_schedule=True), {3: 6})
            (root / 'spike.log').write_text(log.replace('0x00000004\n', '0x00000000\n'))
            self.assertEqual(divider_cycles(root, program, list(program), 'early-div',
                                            complete_schedule=True), {3: 1})
            (root / 'spike.log').write_text(log.replace('0x00000100', '0x80000000').replace(
                '0x00000004\n', '0xffffffff\n'))
            self.assertEqual(divider_cycles(root, program, list(program), 'radix4-early',
                                            complete_schedule=True), {3: 1})

    def test_round2_rf_wb_address_rejects_live_ex_base(self):
        stream = [instruction(0, rd=4), instruction(4, 'load', rd=5, sources=(4,)),
                  instruction(8, 'load', rd=6, sources=(0,)),
                  instruction(12, sources=(5, 6))]
        result = run(stream, 'V3s', early_address='rf_wb', perfect_frontend=True,
                     perfect_prediction=True)
        self.assertEqual(result['early_loads'], 1)
        self.assertEqual(result['loads'], 2)

    def test_round2_late_alu_hides_load_but_not_multiply(self):
        for kind, expected in (('load', 1), ('mul', 0)):
            stream = [instruction(0, kind, rd=4), instruction(4, rd=5, sources=(4,)),
                      instruction(8, sources=(5,))]
            result = run(stream, 'V3s', late_execute='alu', perfect_frontend=True,
                         perfect_prediction=True, mul_latency=2)
            self.assertEqual(result['late_alu'], expected)

    def test_round2_division_latency_reduces_real_serial_wait(self):
        stream = [instruction(pc) for pc in range(0, 32, 4)] + [
            instruction(32, 'div', rd=4), instruction(36, sources=(4,))]
        baseline = run(stream, 'V3s', perfect_frontend=True, perfect_prediction=True)
        fast = run(stream, 'V3s', perfect_frontend=True, perfect_prediction=True,
                   division_cycles={8: 17})
        self.assertEqual(baseline['cycles'] - fast['cycles'], 16)
        self.assertEqual(baseline['instructions'], fast['instructions'])

    def test_control_fusion_preserves_prediction_when_entering_second_member(self):
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[0] = replace(instruction(0, rd=3, sources=(1, 2)), bits=0x0020a1b3)
        program[4] = replace(instruction(4, 'branch', sources=(3,), target=16),
                             bits=0x18663)
        program[16] = instruction(16, 'jalr', sources=(5,))
        program[20] = instruction(20, 'serial')
        trace = [0, 4, 8, 12, 16, 4, 8, 12, 16, 0, 4, 16, 4, 16, 20]
        for predictor in (None, 'tournament'):
            result = simulate(program, trace, 0, 20, 'V3s', e_penalty=2, d_penalty=1,
                              fusion=('compare-branch',), direction_predictor=predictor,
                              second_level=bool(predictor))
            self.assertEqual(result['instructions'], len(trace) - 1)
            self.assertEqual(result['fused'], 2)

    def test_control_fusion_requires_one_fetch_query_group(self):
        from ipc_structures import fuse_program
        first = replace(instruction(4, rd=3, sources=(1, 2)), bits=0x0020a1b3)
        branch = replace(instruction(8, 'branch', sources=(3,), target=32), bits=0x18663)
        program, trace = fuse_program({4: first, 8: branch}, [4, 8],
                                      ('compare-branch',), 0, 36)
        self.assertEqual(trace, [4, 8])
        self.assertEqual(program[4].size, 4)

    def test_compare_fusion_does_not_match_multiply_high_encoding(self):
        from ipc_structures import fuse_program
        multiply = replace(instruction(0, 'mul', rd=3, sources=(1, 2)), bits=0x0220a1b3)
        branch = replace(instruction(4, 'branch', sources=(3,), target=32), bits=0x18663)
        program, trace = fuse_program({0: multiply, 4: branch}, [0, 4],
                                      ('compare-branch',), -4, 36)
        self.assertEqual(trace, [0, 4])
        self.assertEqual(program[0].kind, 'mul')

    def test_compare_branch_fusion_has_two_external_sources(self):
        from ipc_structures import fuse_program
        compare = replace(instruction(0, rd=3, sources=(1, 2)), bits=0x0020a1b3)
        branch = replace(instruction(4, 'branch', sources=(3, 4), target=32), bits=0x18663)
        program, trace = fuse_program({0: compare, 4: branch}, [0, 4],
                                      ('compare-branch',), -4, 36)
        self.assertEqual(trace, [0, 4])
        self.assertEqual(program[0].kind, 'alu')

    def test_single_issue_keeps_retirement_and_serializes_independent_alu(self):
        stream = [instruction(pc, rd=1 + pc // 4) for pc in range(0, 64, 4)]
        dual = run(stream, 'V3s', perfect_frontend=True, perfect_prediction=True)
        single = run(stream, 'V3s', perfect_frontend=True, perfect_prediction=True,
                     issue_width=1)
        self.assertEqual(single['instructions'], dual['instructions'])
        self.assertEqual(single['hpm1'], 0)
        self.assertGreater(single['cycles'], dual['cycles'])

    def test_compare_branch_fusion_keeps_architectural_destinations_and_target(self):
        from ipc_structures import destinations, fuse_program
        compare = replace(instruction(0, rd=3, sources=(1, 2)), bits=0x0020a1b3)
        branch = replace(instruction(4, 'branch', sources=(3,), target=16), bits=0x18663)
        program, trace = fuse_program({0: compare, 4: branch}, [0, 4],
                                      ('compare-branch',), -4, 20)
        self.assertEqual(trace, [0])
        self.assertEqual(program[0].sources, (1, 2))
        self.assertEqual(destinations(program[0]), (3,))
        self.assertEqual(program[0].target, 16)
        self.assertEqual(program[0].kind, 'branch')
        predictor = Predictor(32, 512, 8)
        predictor.btb[0] = branch, branch.target
        predictor.pht[2] = 3
        query = predictor.query(0)
        ib = deque()
        fill_ib(program, ib, [(pc, query) for pc in range(0, 8, 2)], pht_size=512)
        self.assertTrue(ib[0].hit)
        self.assertTrue(ib[0].taken)
        self.assertEqual(ib[0].index, 2)
        ib[0].next_pc = branch.target
        predictor.update(ib[0])
        self.assertEqual(predictor.btb[0][0].pc, branch.pc)

    def test_m2_early_source_is_an_already_registered_result(self):
        consumer = instruction(8, 'load', rd=3, sources=(2,))
        producer = Record(instruction(0, 'load', rd=2), False, False, 0, 0, (0, 0, 0))
        self.assertFalse(early_address_allowed(consumer, [], [], [], [], 4, m2=[producer]))
        producer.early_load = True
        self.assertTrue(early_address_allowed(consumer, [], [], [], [], 4, m2=[producer]))
        self.assertFalse(early_address_allowed(consumer, [], [], [], [], 4,
                                              m2=[producer], registered_early=False))
        producer.instruction = instruction(0, 'csr', rd=2)
        self.assertFalse(early_address_allowed(consumer, [], [], [], [], 4, m2=[producer]))

    def test_way_prediction_counts_repairs_on_ordinary_hits(self):
        from run_v021_analysis import WayProbe
        probe = WayProbe([0x10000000, 0x10004000])
        a = Record(instruction(0, 'load', rd=2), False, False, 0, 0, (0, 0, 0), trace_index=0)
        b = Record(instruction(4, 'load', rd=3), False, False, 0, 0, (0, 0, 0), trace_index=1)
        self.assertEqual(probe.query(a, True), 0)
        self.assertEqual(probe.query(b, True), 0)
        self.assertEqual(probe.query(a, True), 1)
        self.assertEqual(probe.query(b, True), 1)
        a.early_load = True
        self.assertEqual(probe.query(a, True), 0)
        self.assertEqual((probe.way_hits, probe.way_errors), (2, 2))

    def test_way_prediction_early_miss_still_repairs_in_m2(self):
        from run_v021_analysis import WayProbe
        probe = WayProbe([0x10000000])
        load = Record(instruction(0, 'load', rd=2), False, False, 0, 0, (0, 0, 0),
                      trace_index=0, early_load=True)
        consumer = Record(instruction(4, sources=(2,)), False, False, 0, 0, (0, 0, 0))
        self.assertEqual(probe.query(load, True, [consumer]), 1)
        self.assertEqual(probe.repairs, 1)

    def test_way_m2_early_repair_adds_recorded_global_holds(self):
        from run_pipeline_cut_eval import BASE
        from run_v021_analysis import WayProbe
        stream = [instruction(0)]
        addresses = [0]
        for index in range(8):
            stream.extend((instruction(4 + index*8, 'load', rd=1, sources=(2,)),
                           instruction(8 + index*8, sources=(1,))))
            addresses.extend((0x10000000 + index*32, 0))
        addresses.append(0)
        results = []
        for repair in (0, 1):
            probe = WayProbe(addresses)
            probe.repair = repair
            result = run(stream, 'V3s', **BASE, memory_capture=True, memory_probe=probe)
            results.append((result, probe.repairs))
        self.assertGreater(results[1][1], 0)
        self.assertEqual(results[1][0]['cycles'] - results[0][0]['cycles'], results[1][1])
        self.assertEqual(results[1][0]['instructions'], results[0][0]['instructions'])
        self.assertEqual(results[1][0]['early_loads'], results[0][0]['early_loads'])

    def test_m2_load_and_csr_dependencies(self):
        from run_pipeline_cut_eval import BASE
        for kind in ('load', 'csr'):
            stream = [instruction(0, kind, rd=1, sources=(2,)),
                      instruction(4, rd=3, sources=(1,))]
            timeline = []
            result = run(stream, **dict(BASE, early_address=0), load_latency=3,
                         decode_split=True, memory_capture=True, timeline=timeline)
            entries = {pc: tick for tick, name, *data in timeline if name == 'stages'
                       for pc in data[0]}
            self.assertEqual(entries[4] - entries[0], 3)
            self.assertEqual(result['instructions'], 2)

    def test_m2_system_restart_is_one_cycle_later(self):
        from run_pipeline_cut_eval import BASE
        for bits in (0x30200073, 0x10500073, 0x0000100f):
            program = {pc: instruction(pc) for pc in range(0, 128, 4)}
            program[0] = replace(instruction(0, 'serial'), bits=bits)
            program[36] = instruction(36, 'serial')
            trace = [0, 32, 36] if bits == 0x30200073 else list(range(0, 40, 4))
            resolves = []
            for capture in (False, True):
                timeline = []
                result = simulate(program, trace, 0, 36, 'V3s', **BASE,
                                  decode_split=True, memory_capture=capture, timeline=timeline)
                resolves.append(next(t for t, event, pc, meta in timeline if event == 'resolve'))
                self.assertEqual(result['instructions'], len(trace) - 1)
            self.assertEqual(resolves[1], resolves[0] + 1)

    def test_pipeline_cut_redirect_and_training_edges(self):
        from run_pipeline_cut_eval import BASE
        for kind in ('branch', 'jal'):
            program = {pc: instruction(pc) for pc in range(0, 128, 4)}
            program[0] = instruction(0, kind, target=16)
            program[32] = instruction(32, 'serial')
            values = {}
            for split, branch in ((False, False), (True, False),
                                  (False, True), (True, True)):
                timeline = []
                result = simulate(program, [0, 16, 20, 24, 28, 32], 0, 32, 'V3s',
                                  **BASE, decode_split=split, branch_register=branch,
                                  timeline=timeline)
                edge = {name: tick for tick, name, *rest in timeline if name != 'stages'}
                values[split, branch] = result['cycles'], edge
            base_cycles, base = values[False, False]
            for (split, branch), (cycles, edge) in values.items():
                self.assertEqual(cycles, base_cycles + split + (branch and kind == 'branch'))
                self.assertEqual(edge['redirect'], base['redirect'] + split +
                                 (branch and kind == 'branch'))
                self.assertEqual(edge['train_capture'], base['train_capture'] + split + branch)

    def test_older_e_redirect_cancels_pending_wrong_path_d_redirect(self):
        from run_pipeline_cut_eval import BASE
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[0] = instruction(0, 'branch', target=16)
        program[32] = instruction(32, 'serial')
        options = dict(BASE, decode_split=True, branch_register=True)
        trace = [0, 16, 20, 24, 28, 32]
        base = simulate(program, trace, 0, 32, 'V3s', **options)
        program[8] = instruction(8, 'jal', target=48)
        timeline = []
        result = simulate(program, trace, 0, 32, 'V3s', **options, timeline=timeline)
        self.assertEqual(result['cycles'], base['cycles'])
        self.assertEqual(result['instructions'], base['instructions'])
        self.assertFalse(any(name == 'redirect' and pc == 8
                             for tick, name, pc, *rest in timeline))

    def test_split_decode_projected_load_use(self):
        from run_pipeline_cut_eval import BASE
        for latency, stalls in ((2, 1), (3, 2)):
            stream = [instruction(0, 'load', rd=1, sources=(2,)),
                      instruction(4, rd=3, sources=(1,))]
            for split in (False, True):
                timeline = []
                run(stream, **dict(BASE, early_address=0), load_latency=latency,
                    decode_split=split, timeline=timeline)
                entries = {pc: tick for tick, name, *data in timeline if name == 'stages'
                           for pc in data[0]}
                self.assertEqual(entries[4] - entries[0], stalls + 1)

    def test_shift_and_compare_class_selection(self):
        stream = [replace(instruction(0, rd=1), bits=0x00002033),
                  instruction(4, rd=2, sources=(1,))]
        options = dict(perfect_frontend=True, perfect_prediction=True)
        base = run(stream, **options)['cycles']
        self.assertEqual(run(stream, shift_latency=2, **options)['cycles'], base)
        self.assertEqual(run(stream, compare_latency=2, **options)['cycles'], base + 1)

    def test_registered_line_predictor_recovers_taken_bubbles(self):
        from run_pipeline_cut_eval import BASE
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[4] = instruction(4, 'branch', target=0)
        program[8] = instruction(8, 'serial')
        trace = [0, 4] * 32 + [8]
        bubble = simulate(program, trace, 0, 8, 'V3s', **BASE, taken_bubble=1)
        line = simulate(program, trace, 0, 8, 'V3s', **BASE, taken_bubble=1,
                        line_predictor=True)
        self.assertLess(line['cycles'], bubble['cycles'])
        self.assertEqual(line['instructions'], bubble['instructions'])

    def test_memory_cut_increment_and_early_repair(self):
        from run_pipeline_cut_eval import MemoryProbe
        load = Record(instruction(0, 'load', rd=1), False, False, 0, 0, (0, 0, 0),
                      trace_index=0, early_load=True)
        for registered, repair, expected in ((False, 0, 0), (True, 0, 1),
                                             (False, 1, 1), (True, 1, 2)):
            probe = MemoryProbe([0x10000000], registered, repair)
            self.assertEqual(probe.query(load, True, [Record(
                instruction(4, sources=(1,)), False, False, 0, 0, (0, 0, 0))]), expected)
            self.assertEqual(probe.query(load, True), 0)
            self.assertEqual(probe.misses, 1)
            probe.addresses = [0x40000000]
            self.assertEqual(probe.query(load, True, [Record(
                instruction(4, sources=(1,)), False, False, 0, 0, (0, 0, 0))]), expected)
            self.assertEqual(probe.devices, 1)
        # The global registered freeze contributes precisely one cycle in the ROI.
        stream = [instruction(pc) for pc in range(0, 40, 4)]
        stream[8] = instruction(32, 'load', rd=1)
        base = run(stream)['cycles']
        probe = MemoryProbe([0] * 8 + [0x10000000, 0, 0], True)
        self.assertEqual(run(stream, memory_probe=probe)['cycles'], base + 1)

    def test_two_cycle_alu_and_shift_results(self):
        producer = instruction(0, rd=1, sources=(2,))
        consumer = instruction(4, rd=3, sources=(1,))
        options = dict(perfect_frontend=True, perfect_prediction=True)
        base = run([producer, consumer], **options)['cycles']
        self.assertEqual(run([producer, consumer], alu_latency=2, **options)['cycles'],
                         base + 1)
        self.assertEqual(run([producer, consumer], shift_latency=2, **options)['cycles'],
                         base)
        shift = replace(producer, bits=0x1013)
        self.assertEqual(run([shift, consumer], shift_latency=2, **options)['cycles'],
                         base + 1)
        independent = replace(consumer, sources=(4,))
        self.assertEqual(run([shift, independent], shift_latency=2, **options)['cycles'],
                         run([shift, independent], **options)['cycles'])

    def test_v017_early_address_exclusion_list(self):
        load = instruction(0, 'load', rd=11, sources=(10,))
        def producer(kind, rd=10, latency=0):
            return Record(instruction(4, kind, rd=rd), False, False, 0, 0, (0, 0, 0),
                          result_latency=latency)
        for kind in ('alu', 'load', 'csr', 'mul', 'div', 'jal', 'jalr'):
            record = producer(kind)
            self.assertFalse(early_address_allowed(load, [record], [], [], [], 4), kind)
            self.assertFalse(early_address_allowed(load, [], [record], [], [], 4), kind)
        for kind in ('load', 'csr', 'mul'):
            self.assertFalse(early_address_allowed(load, [], [], [producer(kind)], [], 4))
        # Even an early load in M is excluded: do not replace the list with readiness.
        self.assertFalse(early_address_allowed(load, [], [], [producer('load', latency=1)],
                                              [], 4))
        self.assertFalse(early_address_allowed(load, [], [], [], [producer('mul')], 4))
        self.assertTrue(early_address_allowed(load, [], [], [], [producer('mul')], 3))
        self.assertTrue(early_address_allowed(load, [], [], [producer('alu')], [], 4))
        self.assertTrue(early_address_allowed(load, [], [], [], [producer('load')], 4))
        # A fused ADD+load has an ALU destination as well as the load destination.
        first = instruction(4, rd=10)
        second = instruction(8, 'load', rd=12, sources=(10,))
        macro = Macro(4, second.bits, 8, 'load', 12, (), 0, False, False,
                      (first, second), 'add-load')
        record = replace(producer('load'), instruction=macro)
        self.assertTrue(early_address_allowed(load, [], [], [record], [], 4))
        self.assertFalse(early_address_allowed(replace(load, sources=(12,)), [], [],
                                              [record], [], 4))
        self.assertTrue(early_address_allowed(load, [], [producer('alu', 12)], [], [], 4))
        self.assertTrue(early_address_allowed(replace(load, sources=(0,)), [], [], [], [], 4))
        stream = [instruction(0, 'load', rd=10, sources=(2,)),
                  instruction(4, sources=(10,))]
        self.assertEqual(run(stream, early_address='v017')['cycles'], 2)
        self.assertEqual(run(stream, early_address='v017')['early_loads'], 1)

    def test_v017_lcb_sources_and_youngest(self):
        branch = instruction(12, 'branch', sources=(10, 11), target=16)
        def producer(kind, rd, latency):
            return Record(instruction(0, kind, rd=rd), False, False, 0, 0, (0, 0, 0),
                          result_latency=latency)
        loads = [producer('load', 10, 2), producer('load', 11, 2)]
        self.assertTrue(lcb_allowed(branch, loads, {10: 1, 11: 1}))
        self.assertTrue(lcb_allowed(branch, loads[:1], {10: 1, 11: 0}))
        self.assertFalse(lcb_allowed(branch, loads[:1], {10: 1, 11: 2}))
        self.assertFalse(lcb_allowed(branch, [producer('mul', 10, 4)], {10: 2}))
        self.assertFalse(lcb_allowed(branch, [producer('load', 10, 1)], {}))
        self.assertFalse(lcb_allowed(branch, [producer('load', 10, 3)], {10: 1}))
        self.assertFalse(lcb_allowed(replace(branch, kind='jalr'), loads, {10: 1}))
        options = dict(perfect_frontend=True, perfect_prediction=True, lcb='v017')
        # Slot one may consume an E load even without static adjacency.
        stream = [instruction(0, 'load', rd=10), instruction(4), instruction(8),
                  instruction(12, 'branch', sources=(10,), target=16)]
        self.assertEqual(run(stream, 'V3s', **options)['lcb_branches'], 1)
        # A slot-zero branch paired with an independent younger ALU must wait.
        stream = [instruction(0, 'load', rd=10), instruction(4),
                  instruction(8, 'branch', sources=(10,), target=12), instruction(12)]
        self.assertEqual(run(stream, 'V3s', **options)['lcb_branches'], 0)
        # A same-group producer cannot use LCB.
        stream = [instruction(0, 'load', rd=10),
                  instruction(4, 'branch', sources=(10,), target=8)]
        self.assertEqual(run(stream, 'V3s', **options)['hpm1'], 0)
        self.assertEqual(run(stream, 'V3s', **options)['lcb_branches'], 1)

    def test_v017_registered_training_visibility(self):
        predictor = Predictor(128, 4096, 8, gshare_pc_shift=2, registered=True,
                              direction='tournament', second_level=True)
        branch = instruction(0, 'branch', target=0)
        record = Record(branch, False, False, 0, 0, (0, 0, 0), next_pc=0)
        _, token = predictor.direction.predict(0, False, 0)
        record.direction_meta = token
        predictor.edge([record])
        self.assertIsNone(predictor.query(0)[0])
        self.assertEqual((predictor.pht[0], predictor.history), (1, 0))
        self.assertEqual(predictor.direction.local_history[0], 0)
        predictor.edge([])
        self.assertIsNotNone(predictor.query(0)[0])
        self.assertEqual((predictor.pht[0], predictor.history), (2, 1))
        self.assertEqual(predictor.direction.local_history[0], 1)
        # A concurrent query sees the state before the training edge.
        self.assertFalse(predictor.query(0)[1])  # history=1 selects untouched counter 1.

    def test_v017_registered_redirect_costs_and_w2(self):
        from run_v017_eval import S1, S3
        for kind, expected in (('branch', 6), ('jal', 5)):
            program = {pc: instruction(pc) for pc in range(0, 128, 4)}
            program[0] = instruction(0, kind, target=32)
            program[36] = instruction(36, 'serial')
            timeline = []
            result = simulate(program, [0, 32, 36], 0, 36, 'V3s', timeline=timeline, **S1)
            self.assertEqual(result['cycles'], expected)
            resolved = next(e[0] for e in timeline if e[1] == 'resolve')
            applied = next(e[0] for e in timeline if e[1] == 'redirect')
            self.assertEqual(applied, resolved + 1)
        program[0] = instruction(0, 'load', rd=10)
        program[4] = instruction(4, 'branch', sources=(10,), target=32)
        program[8] = instruction(8, 'serial')
        timeline = []
        result = simulate(program, [0, 4, 32, 36], 4, 36, 'V3s', timeline=timeline,
                          **dict(S3, early_address=0))
        self.assertEqual(result['lcb_misses'], 1)
        self.assertEqual(result['cycles'], 7)  # branch + five lost cycles + successor.
        resolved = next(e[0] for e in timeline if e[1:2] == ('resolve',) and e[2] == 4)
        applied = next(e[0] for e in timeline if e[1:2] == ('redirect',) and e[2] == 4)
        self.assertEqual(applied, resolved + 1)
        stream = [instruction(0, 'mul', rd=10), instruction(4, sources=(10,))]
        self.assertEqual(run(stream, 'V3s', **S1)['cycles'], 5)
        self.assertEqual(run([instruction(0), instruction(4)], 'V3s', **S1)['cycles'], 1)

    def test_v017_lcb_control_issue_restriction_and_split(self):
        from run_v017_eval import S3
        stream = [instruction(0, 'load', rd=10), instruction(4),
                  instruction(8, 'branch', sources=(10,), target=12), instruction(12)]
        options = dict(S3, early_address=0, perfect_frontend=True, perfect_prediction=True)
        self.assertEqual(run(stream, 'V3s', **options)['lcb_branches'], 0)
        self.assertEqual(run(stream, 'V3s', lcb_split=True, **options)['lcb_branches'], 1)
        warm = [instruction(pc) for pc in range(0, 32, 4)]
        warm += [replace(inst, pc=inst.pc + 32,
                         target=inst.target + 32 if inst.kind == 'branch' else 0)
                 for inst in stream]
        self.assertEqual(run(warm, 'V3s', lcb_split=True, **options)['lcb_branches'], 1)
        for kind in ('branch', 'jal', 'jalr'):
            stream = [instruction(0, 'load', rd=10), instruction(4), instruction(8),
                      instruction(12, 'branch', sources=(10,), target=16),
                      instruction(16, kind, target=20), instruction(20)]
            timeline = []
            result = run(stream, 'V3s', timeline=timeline, **options)
            self.assertEqual(result['lcb_branches'], 1)
            trains = [(t, pc) for t, event, pc, meta in timeline if event == 'train_capture']
            first = next(t for t, pc in trains if pc == 12)
            second = next(t for t, pc in trains if pc == 16)
            self.assertGreater(second, first)
            self.assertEqual(result['training_conflicts'], 0)

    def test_v017_f2_correction_bubble(self):
        from unittest.mock import patch
        from pipe_model import Predictor as BasePredictor
        class FixedPredictor(BasePredictor):
            def __init__(self, *args):
                super().__init__(*args)
                branch = instruction(4, 'branch', target=0)
                self.btb[0] = branch, 0
                self.direction.chooser = [3] * len(self.direction.chooser)
                self.direction.local = [3] * len(self.direction.local)
            def update(self, record):
                pass  # Hold the directed F1=false / F2=true conflict constant.
        program = {pc: instruction(pc) for pc in range(0, 96, 4)}
        program[4] = instruction(4, 'branch', target=0)
        program[12] = instruction(12, 'serial')
        trace = [0, 4] * 10 + [8, 12]
        options = dict(direction_predictor='tournament', registered_control=True,
                       e_penalty=4, d_penalty=3)
        with patch('pipe_model.Predictor', FixedPredictor):
            ideal = simulate(program, trace, 0, 12, 'V3s', **options)
            real = simulate(program, trace, 0, 12, 'V3s', second_level=True, **options)
        self.assertEqual(real['instructions'], 21)
        self.assertGreater(real['f2_corrections'], 0)
        # Nine measured loop intervals each pay one F2-to-F1 correction bubble.
        self.assertEqual(real['cycles'] - ideal['cycles'], 9)
        self.assertEqual(real['hpm16'], ideal['hpm16'])
        class FallthroughPredictor(FixedPredictor):
            def __init__(self, *args):
                super().__init__(*args)
                self.btb[0] = instruction(0, 'branch', target=32), 32
                self.pht = [3] * len(self.pht)
                self.direction.local = [0] * len(self.direction.local)
        program[0] = instruction(0, 'branch', target=32)
        program[4] = instruction(4)
        with patch('pipe_model.Predictor', FallthroughPredictor):
            real = simulate(program, [0, 4, 8, 12], 0, 12, 'V3s', second_level=True,
                            **options)
        self.assertEqual(real['instructions'], 3)
        self.assertEqual(real['hpm16'], 0)  # F2 restores the fall-through group tail.

    def test_v017_registered_system_restart(self):
        from run_v017_eval import S1
        for bits in (0x30200073, 0x10500073, 0x0000100f):
            program = {pc: instruction(pc) for pc in range(0, 96, 4)}
            program[0] = replace(instruction(0, 'serial'), bits=bits)
            program[36] = instruction(36, 'serial')
            timeline = []
            trace = [0, 32, 36] if bits == 0x30200073 else list(range(0, 40, 4))
            result = simulate(program, trace, 0, 36, 'V3s', timeline=timeline, **S1)
            resolve = next(t for t, event, pc, meta in timeline if event == 'resolve')
            redirect = next(t for t, event, pc, meta in timeline if event == 'redirect')
            self.assertEqual(redirect, resolve + 1)
            self.assertEqual(result['instructions'], len(trace) - 1)

    def test_v017_cold_slot_zero_jal_during_active_window(self):
        from run_v017_eval import S1
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[32] = instruction(32, 'jal', target=64)
        program[68] = instruction(68, 'serial')
        trace = list(range(0, 36, 4)) + [64, 68]
        result = simulate(program, trace, 0, 68, 'V3s', **S1)
        self.assertEqual(result['instructions'], 10)
        self.assertEqual(result['hpm16'], 1)

    def test_v017_dual_lsu_program_order_pairing(self):
        from run_v017_eval import S3
        options = dict(S3, perfect_frontend=True, perfect_prediction=True)
        for older in ('load', 'store'):
            for younger in ('load', 'store'):
                stream = [instruction(0, older, rd=10 if older == 'load' else 0,
                                      sources=(2,)),
                          instruction(4, younger, sources=(3,))]
                self.assertEqual(run(stream, 'V3s', **options)['hpm1'], 0)
                self.assertEqual(run(stream, 'V3s', dual_lsu=True, **options)['hpm1'], 1)
        stream = [instruction(0, 'load', rd=10, sources=(2,)),
                  instruction(4, 'store', sources=(10, 2))]
        self.assertEqual(run(stream, 'V3s', dual_lsu=True, **options)['hpm1'], 0)

    def test_v017_tournament_confidence(self):
        for kind, confident in (('tournament', False), ('tournament-confident', True)):
            predictor = Predictor(128, 4096, 8, direction=kind, second_level=True)
            branch = instruction(0, 'branch', target=32)
            predictor.btb[0] = branch, 32
            predictor.direction.chooser[0] = 2
            predictor.direction.local[0] = 3
            query = predictor.query(0)
            self.assertFalse(query[1])  # F1 remains gshare.
            self.assertEqual(query[3].second, not confident)
            predictor.direction.chooser[0] = 3
            self.assertTrue(predictor.query(0)[3].second)
            predictor.direction.local[0] = 2
            self.assertEqual(predictor.query(0)[3].second, not confident)

    def test_lcb_m_compare_and_registered_redirect(self):
        stream = [instruction(0, 'load', rd=10),
                  instruction(4, 'branch', sources=(10,), target=8), instruction(8)]
        base = run(stream, 'V3s')
        result = run(stream, 'V3s', lcb='same-cycle')
        self.assertEqual(result['cycles'], base['cycles'] - 1)
        self.assertEqual(result['lcb_branches'], 1)
        self.assertEqual(result['lcb_misses'], 0)
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[0], program[4] = stream[:2]
        program[4] = replace(program[4], target=32)
        program[36] = instruction(36, 'serial')
        same = simulate(program, [0, 4, 32, 36], 0, 36, 'V3s', lcb='same-cycle')
        registered = simulate(program, [0, 4, 32, 36], 0, 36, 'V3s', lcb='registered')
        self.assertEqual(same['lcb_misses'], 1)
        self.assertEqual(registered['cycles'], same['cycles'] + 1)
        # An intervening instruction makes this an ordinary branch.
        stream = [instruction(0, 'load', rd=10), instruction(4),
                  instruction(8, 'branch', sources=(10,), target=12), instruction(12)]
        self.assertEqual(run(stream, 'V3s', lcb='same-cycle')['lcb_branches'], 0)

    def test_all_fusion_templates_and_dual_retirement(self):
        encodings = ((0x13, 0x7013), (0x5013, 0x6033), (0x37, 0x13),
                     (0x1013, 0x33), (0x33, 0x2003), (0x17, 0x67))
        for template, (a, b) in zip(FUSIONS, encodings):
            first = replace(instruction(0, rd=10, sources=(2,)), bits=a)
            second = replace(instruction(4, rd=11, sources=(10, 3)), bits=b)
            if template == 'add-load':
                second = replace(second, kind='load', sources=(10,))
            if template == 'auipc-jalr':
                second = replace(second, kind='jalr', sources=(10,))
            result = run([first, second], 'V3s', fusion=(template,),
                         perfect_frontend=True, perfect_prediction=True)
            self.assertEqual(result['instructions'], 2, template)
            self.assertEqual(result['fused'], 1, template)
            self.assertEqual(result['cycles'], 1, template)
            # A fused unit occupies one slot and can pair with a third instruction.
            third = instruction(8, sources=(4,))
            result = run([first, second, third], 'V3s', fusion=(template,),
                         perfect_frontend=True, perfect_prediction=True)
            self.assertEqual(result['cycles'], 1, template)
            self.assertEqual(result['instructions'], 3, template)
        first = replace(instruction(0, rd=10), bits=0x37)
        second = instruction(4, rd=11, sources=(10,))
        for rd in (10, 11):
            result = run([first, second, instruction(8, sources=(rd,))],
                         fusion=('lui-addi',))
            self.assertEqual(result['cycles'], 2)
        second = replace(second, sources=(3,))
        self.assertEqual(run([first, second], fusion=('lui-addi',))['fused'], 0)

    def test_early_address_history_and_same_group_base(self):
        for gap, expected in ((0, 0), (1, 1), (2, 1)):
            stream = [instruction(0, rd=10)]
            stream += [instruction(4 + i * 4, 'load', rd=20 + i, sources=(2,))
                       for i in range(gap)]
            pc = 4 + gap * 4
            stream += [instruction(pc, 'load', rd=11, sources=(10,)),
                       instruction(pc + 4, sources=(11,))]
            one = run(stream, early_address=1)
            two = run(stream, early_address=2)
            self.assertEqual(one['early_loads'] - gap, expected)
            self.assertEqual(two['early_loads'] - gap, int(gap == 2))
            self.assertEqual(one['adjacent_load_base'], int(gap == 0))
        stream = [instruction(0, 'load', rd=10, sources=(2,)),
                  instruction(4, sources=(10,))]
        self.assertEqual(run(stream, early_address=1)['cycles'], 2)

    def test_fused_address_is_not_an_early_load(self):
        first = replace(instruction(0, rd=10, sources=(2, 3)), bits=0x33)
        second = replace(instruction(4, 'load', rd=11, sources=(10,)), bits=0x2003)
        result = run([first, second, instruction(8, sources=(11,))], 'V3s',
                     fusion=('add-load',), early_address=1)
        self.assertEqual(result['instructions'], 3)
        self.assertEqual(result['early_loads'], 0)
        self.assertEqual(result['adjacent_load_base'], 1)

    def test_serial_alu_producer_restriction(self):
        for bits, simple in ((0x13, True), (0x37, True), (0x7013, True),
                             (0x1013, True), (0x33, False), (0x40000033, False)):
            first = replace(instruction(0, rd=10), bits=bits)
            stream = [first, instruction(4, sources=(10,))]
            self.assertEqual(run(stream, serial_alu='any')['cycles'], 1)
            self.assertEqual(run(stream, serial_alu='simple')['cycles'], 1 if simple else 2)
        stream[0] = instruction(0, 'load', rd=10)
        self.assertEqual(run(stream, serial_alu='any')['cycles'], 3)
        # V3s exchanges a younger LSU into lane 0: it cannot consume lane 1.
        stream = [instruction(0, rd=10), instruction(4, 'load', sources=(10,))]
        self.assertEqual(run(stream, 'V3s', serial_alu='any')['hpm1'], 0)

    def test_loop_cache_replays_groups_and_exits(self):
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[12] = instruction(12, 'branch', target=0)
        program[20] = instruction(20, 'serial')
        trace = [0, 4, 8, 12] * 30 + [16, 20]
        base = simulate(program, trace, 0, 20, 'V3s', taken_bubble=1)
        result = simulate(program, trace, 0, 20, 'V3s', loop_cache=True, taken_bubble=1)
        self.assertEqual(result['instructions'], 121)
        self.assertGreater(result['cache_hits'], 0)
        self.assertGreater(result['cache_instructions'], 100)
        self.assertLess(result['cycles'], base['cycles'])
        # A head inside an existing normal pair is still cacheable on re-entry.
        program[0] = instruction(0)
        program[12] = instruction(12, 'branch', target=4)
        trace = [0] + [4, 8, 12] * 30 + [16, 20]
        result = simulate(program, trace, 0, 20, 'V3s', loop_cache=True)
        self.assertEqual(result['instructions'], 92)
        self.assertGreater(result['cache_hits'], 0)
        self.assertGreater(result['cache_instructions'], 60)
        # The 17-instruction static interval exceeds the cache's loop-length limit.
        program[12] = instruction(12)
        program[64] = instruction(64, 'branch', target=0)
        program[72] = instruction(72, 'serial')
        trace = list(range(0, 68, 4)) * 5 + [68, 72]
        result = simulate(program, trace, 0, 72, 'V3s', loop_cache=True)
        self.assertEqual(result['cache_hits'], 0)

    def test_second_level_predictors_train_saved_metadata(self):
        branch = instruction(0, 'branch', target=0)
        for kind in ('loop', 'tournament', 'tage'):
            predictor = Predictor(128, 4096, 8, direction=kind)
            predictor.btb[0] = branch, 0
            for taken in ([True] * 7 + [False]) * 16:
                query = predictor.query(0)
                ib = deque()
                fill_ib({0: branch}, ib, [(0, query), (2, query)], pht_size=4096)
                record = ib[0]
                self.assertIsNotNone(record.direction_meta)
                record.next_pc = 0 if taken else 4
                predictor.update(record)
            self.assertLessEqual(predictor.direction.bits, 32768)
            self.assertEqual(predictor.history & 255, 254)
        direction = Direction('loop')
        for taken in ([True] * 3 + [False]) * 8:
            prediction, token = direction.predict(0, False, 0)
            direction.update(0, taken, token)
        self.assertTrue(direction.predict(0, False, 0)[0])

    def test_gshare_pc_index_shift(self):
        branch = instruction(1024, 'branch', target=16)
        for shift, index in ((1, 7), (2, 263)):
            predictor = Predictor(32, 512, 8, gshare_pc_shift=shift)
            predictor.history = 7
            predictor.btb[0] = branch, 16
            predictor.pht[index] = 3
            query = predictor.query(1024)
            self.assertTrue(query[1])
            ib = deque()
            fill_ib({1024: branch}, ib, [(1024, query), (1026, query)],
                    pht_size=512, gshare_pc_shift=shift)
            self.assertEqual(ib[0].index, index)
            predictor.history = 123
            ib[0].next_pc = 1028
            predictor.update(ib[0])
            self.assertEqual(predictor.pht[index], 2)
            self.assertEqual(predictor.pht[123], 1)

    def test_predictor_scan_sizes(self):
        for btb in (32, 64, 128, 256):
            for pht in (512, 1024, 2048, 4096):
                for ras in (4, 8):
                    predictor = Predictor(btb, pht, 8, ras)
                    first = instruction(0, 'branch', target=16)
                    other = instruction(btb * 4, 'branch', target=16)
                    collision = instruction(btb * 8, 'branch', target=16)
                    for inst in (first, other):
                        predictor.update(Record(inst, False, False, 0, pht - 1,
                                                predictor.snapshot(), next_pc=16))
                    self.assertIsNotNone(predictor.query(0)[0])
                    self.assertIsNotNone(predictor.query(other.pc)[0])
                    self.assertEqual(predictor.pht[-1], 3)
                    self.assertEqual(predictor.pht[pht // 2 - 1], 1)
                    predictor.update(Record(collision, False, False, 0, 0,
                                            predictor.snapshot(), next_pc=16))
                    self.assertIsNone(predictor.query(0)[0])
                    predictor.history = pht - 1
                    predictor.update(Record(first, False, False, 0, 0,
                                            predictor.snapshot(), next_pc=4))
                    self.assertEqual(predictor.history, pht - 2)
                    for pc in range(0, (ras + 2) * 4, 4):
                        predictor.action(replace(instruction(pc, 'jal'), push=True))
                    self.assertEqual(predictor.count, ras)
                    returns = []
                    for _ in range(ras):
                        returns.append(predictor.snapshot()[2])
                        predictor.action(replace(instruction(64, 'jalr'), pop=True))
                    self.assertEqual(returns, list(range((ras + 2) * 4, 8, -4)))

    def test_predictor_parameter_defaults_and_v3s(self):
        stream = [instruction(0), instruction(4, 'branch', target=8),
                  instruction(8, 'branch', target=12), instruction(12, 'load')]
        for variant, sizes in (('V0', (32, 512, 4)), ('V5', (64, 1024, 4)),
                               ('B6', (128, 2048, 8))):
            options = dict(zip(('btb_entries', 'gshare_entries', 'ras_entries'), sizes))
            self.assertEqual(run(stream, variant), run(stream, variant, **options))
        options = dict(perfect_frontend=True, perfect_prediction=True)
        for older in ('branch', 'jal', 'jalr'):
            for younger in ('branch', 'jal'):
                stream = [instruction(0, older, target=4),
                          instruction(4, younger, target=8)]
                self.assertEqual(run(stream, 'V3', **options)['hpm1'], 1)
                self.assertEqual(run(stream, 'V3s', **options)['hpm1'], 0)
        stream = [instruction(0), instruction(4, 'load')]
        self.assertEqual(run(stream, 'V3s', **options)['hpm1'], 1)

    def test_v3s_older_branch_exchange(self):
        options = dict(perfect_frontend=True, perfect_prediction=True)
        for younger in ('load', 'store', 'mul', 'jalr'):
            stream = [instruction(0, 'branch', target=4), instruction(4, younger)]
            expected = 0 if younger == 'jalr' else 1
            self.assertEqual(run(stream, 'V3s', **options)['hpm1'], expected)
            self.assertEqual(run(stream, 'V2s', **options)['hpm1'], 0)

    def test_taken_fetch_bubble(self):
        stream = [instruction(0, 'alu'), instruction(4, 'branch', target=0)]
        program = {i.pc: i for i in stream}
        program.update({pc: instruction(pc) for pc in range(8, 80, 4)})
        program[8] = instruction(8, 'serial')
        trace = [0, 4] * 20 + [8]
        base = simulate(program, trace, 0, 8, 'V3s')
        delayed = simulate(program, trace, 0, 8, 'V3s', taken_bubble=1)
        self.assertGreater(delayed['cycles'], base['cycles'])
        self.assertEqual(delayed['instructions'], base['instructions'])

    def test_b1_exchange_capability_and_single_control(self):
        for older in ('alu', 'branch', 'jal'):
            for younger in ('load', 'store', 'mul', 'div', 'jalr'):
                stream = [instruction(0, older, target=4),
                          instruction(4, younger, target=8)]
                options = dict(perfect_frontend=True, perfect_prediction=True)
                result = run(stream, 'B1', **options)
                expected = 0 if older in {'branch', 'jal'} and younger == 'jalr' else 1
                self.assertEqual(result['hpm1'], expected, (older, younger))
        stream = [instruction(0, rd=10), instruction(4, 'load', sources=(10,))]
        self.assertEqual(run(stream, 'B1')['hpm1'], 0)
        stream[1] = instruction(4, 'load', rd=10)
        stream.append(instruction(8, sources=(10,)))
        self.assertEqual(run(stream, 'B1')['cycles'], 2)
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[0] = instruction(0, 'branch', target=32)
        program[4] = instruction(4, 'div')
        program[36] = instruction(36, 'serial')
        result = simulate(program, [0, 32, 36], 0, 36, 'B1')
        self.assertEqual(result['cycles'], 5)
        self.assertEqual(result['hpm10'], 0)

    def test_b2_unique_lsu_and_load_only(self):
        options = dict(perfect_frontend=True, perfect_prediction=True)
        for variant in ('B2-load', 'B2'):
            for older in ('alu', 'branch', 'mul', 'load', 'store'):
                for younger in ('load', 'store'):
                    stream = [instruction(0, older, target=4), instruction(4, younger)]
                    result = run(stream, variant, **options)
                    expected = older not in {'load', 'store'} and (
                        younger == 'load' or variant == 'B2')
                    self.assertEqual(result['hpm1'], int(expected),
                                     (variant, older, younger))
        for sources in ((10, 2), (2, 10)):
            stream = [instruction(0, rd=10), instruction(4, 'store', sources=sources)]
            self.assertEqual(run(stream, 'B2')['hpm1'], 0)
        stream = [instruction(pc) for pc in range(0, 32, 4)]
        stream += [instruction(32, 'store'), instruction(36, 'load')]
        self.assertGreater(run(stream, 'B2', **options)['slots_pair_structural'], 0)

    def test_b3_unique_pipelined_multiplier(self):
        options = dict(perfect_frontend=True, perfect_prediction=True)
        for older in ('alu', 'load', 'store', 'branch', 'mul'):
            stream = [instruction(0, older, target=4), instruction(4, 'mul')]
            result = run(stream, 'B3', **options)
            self.assertEqual(result['hpm1'], int(older != 'mul'))
        stream = [instruction(0, rd=10), instruction(4, 'mul', sources=(10,))]
        self.assertEqual(run(stream, 'B3')['hpm1'], 0)
        stream = [instruction(0, 'mul', rd=10), instruction(4, 'mul', rd=11),
                  instruction(8, 'load', sources=(11,))]
        result = run(stream, 'B3', **options)
        self.assertEqual(result['cycles'], 5)

    def test_b5_multiplier_latency_two(self):
        stream = [instruction(0, 'mul', rd=10), instruction(4, sources=(10,))]
        self.assertEqual(run(stream, 'B0')['cycles'], 3)
        self.assertEqual(run(stream, 'B5')['cycles'], 2)
        self.assertEqual(run(stream, 'B5')['late_alu'], 1)
        stream[1] = instruction(4, 'load', sources=(10,))
        self.assertEqual(run(stream, 'B5')['cycles'], 3)

    def test_b4_two_controls_and_deferred_younger(self):
        options = dict(perfect_frontend=True, perfect_prediction=True)
        stream = [instruction(0, 'branch', target=4), instruction(4, 'branch', target=8)]
        self.assertEqual(run(stream, 'B0', **options)['hpm1'], 0)
        self.assertEqual(run(stream, 'B4', **options)['hpm1'], 1)
        program = {pc: instruction(pc) for pc in range(0, 192, 4)}
        program[32] = instruction(32, 'load', rd=10)
        program[36] = instruction(36, 'branch', sources=(10,), target=96)
        program[40] = instruction(40, 'branch', target=128)
        program[44] = instruction(44, 'serial')
        result = simulate(program, list(range(0, 48, 4)), 0, 44, 'B4')
        self.assertEqual(result['late_branch'], 1)
        self.assertEqual(result['training_conflicts'], 1)
        self.assertEqual(result['training_peak'], 1)
        self.assertEqual(result['hpm4'], 2)
        program[100] = instruction(100, 'serial')
        result = simulate(program, list(range(0, 40, 4)) + [96, 100], 0, 100, 'B4')
        self.assertEqual(result['hpm4'], 1)
        self.assertEqual(result['training_conflicts'], 0)
        self.assertGreater(result['slots_wrong_path'], 0)

    def test_deferred_cold_jal_redirects_once(self):
        program = {pc: instruction(pc) for pc in range(0, 256, 4)}
        program[32] = instruction(32, 'load', rd=10)
        program[36] = instruction(36, 'branch', sources=(10,), target=96)
        program[40] = instruction(40, 'jal', target=128)
        program[132] = instruction(132, 'serial')
        trace = list(range(0, 44, 4)) + [128, 132]
        result = simulate(program, trace, 0, 132, 'B4')
        self.assertEqual(result['cycles'], 9)
        self.assertEqual(result['hpm16'], 1)
        self.assertEqual(result['hpm4'], 2)
        self.assertEqual(result['slots_redirect_m'], 0)
        self.assertGreater(result['slots_redirect_d'], 0)
        self.assertEqual(result['training_conflicts'], 1)
        program[100] = instruction(100, 'serial')
        trace = list(range(0, 40, 4)) + [96, 100]
        result = simulate(program, trace, 0, 100, 'B4')
        self.assertEqual(result['hpm4'], 1)
        self.assertEqual(result['training_conflicts'], 0)
        self.assertGreater(result['slots_redirect_m'], 0)
        self.assertGreater(result['slots_wrong_path'], 0)

    def test_single_training_buffer_backpressure(self):
        INORDER_VARIANTS['B4-1buf'] = INORDER_VARIANTS['B4'] | {'training_capacity': 1}
        self.addCleanup(INORDER_VARIANTS.pop, 'B4-1buf')
        options = dict(perfect_frontend=True, perfect_prediction=True)
        stream = [instruction(pc, 'branch', target=pc + 4) for pc in range(0, 80, 4)]
        unlimited = run(stream, 'B4', **options)
        limited = run(stream, 'B4-1buf', **options)
        self.assertEqual(unlimited['training_peak'], 10)
        self.assertEqual(limited['training_peak'], 1)
        self.assertEqual(limited['training_over_one'], 0)
        self.assertEqual(limited['cycles'], 19)
        self.assertEqual(limited['hpm4'], 20)
        self.assertEqual(limited['instructions'], 20)
        self.assertGreater(limited['slots_training_structural'], 0)
        self.assertEqual(sum(limited['slots_' + key] for key in SLOT_CAUSES),
                         2 * limited['cycles'])
        # A prior pair occupies the buffer when two M controls arrive together.
        stream = [instruction(pc) for pc in range(0, 32, 4)]
        for pc in range(32, 96, 16):
            stream += [instruction(pc, 'load', rd=10),
                       instruction(pc + 4, 'branch', sources=(10,), target=pc + 8),
                       instruction(pc + 8, 'branch', target=pc + 12),
                       instruction(pc + 12, 'branch', target=pc + 16)]
        limited = run(stream, 'B4-1buf', **options)
        self.assertEqual(limited['cycles'], 20)
        self.assertEqual(limited['slots_training_structural'], 8)
        self.assertEqual(limited['training_peak'], 1)
        self.assertEqual(limited['hpm4'], 12)
        self.assertEqual(limited['instructions'], 24)
        self.assertEqual(sum(limited['slots_' + key] for key in SLOT_CAUSES),
                         2 * limited['cycles'])

    def test_b6_predictor_capacity_and_ras_eight(self):
        self.assertEqual(INORDER_VARIANTS['B6']['predictor'], (128, 2048, 8))
        self.assertEqual(INORDER_VARIANTS['B6-ras']['predictor'], (64, 1024, 8))
        predictor = Predictor(128, 2048, 8, 8)
        call = replace(instruction(0, 'jal'), push=True)
        ret = replace(instruction(64, 'jalr'), pop=True)
        for pc in range(0, 24, 4):
            predictor.action(replace(call, pc=pc))
        predictor.btb[8] = (ret, 100)
        self.assertEqual(predictor.count, 6)
        self.assertEqual(predictor.query(64)[2], 24)
        checkpoint = predictor.snapshot()
        predictor.action(ret)
        predictor.restore(Record(ret, True, True, 24, 0, checkpoint))
        self.assertEqual(predictor.count, 5)
        self.assertEqual(predictor.query(64)[2], 20)
        a, b = instruction(0, 'branch', target=16), instruction(512, 'branch', target=528)
        for inst in (a, b):
            predictor.update(Record(inst, False, False, 0, 1536, predictor.snapshot(),
                                    next_pc=inst.target))
        self.assertIsNotNone(predictor.query(0)[0])
        self.assertIsNotNone(predictor.query(512)[0])
        self.assertEqual(predictor.pht[1536], 3)
        self.assertEqual(predictor.pht[512], 1)

    def test_b7_late_jalr_return_and_link_latency(self):
        program = {pc: instruction(pc) for pc in range(0, 160, 4)}
        program[0] = instruction(0, 'load', rd=10)
        program[4] = replace(instruction(4, 'jalr', rd=1, sources=(10,)), pop=True)
        program[36] = instruction(36, 'serial')
        trace = [0, 4, 32, 36]
        baseline = simulate(program, trace, 4, 36, 'B0')
        result = simulate(program, trace, 4, 36, 'B7')
        self.assertEqual(baseline['cycles'], 5)
        self.assertEqual(result['cycles'], 6)
        self.assertEqual(result['late_branch'], 1)
        self.assertGreater(result['slots_redirect_m'], 0)
        self.assertEqual(sum(result['slots_' + key] for key in SLOT_CAUSES),
                         2 * result['cycles'])
        stream = [instruction(0, rd=10), instruction(4, 'jalr', rd=1, sources=(10,)),
                  instruction(8, sources=(1,))]
        result = run(stream, 'B7', perfect_frontend=True, perfect_prediction=True)
        self.assertEqual(result['hpm1'], 1)  # JALR pairs with its younger late ALU.
        self.assertEqual(result['cycles'], 2)
        self.assertEqual(result['late_branch'], 0)
        self.assertEqual(run(stream[:2], 'B7')['hpm1'], 0)  # JALR stays lane 0 only.

    def test_b8_composition_and_positive_selection(self):
        from run_inorder_max import select
        from run_pipeline_analysis import CONFIGS
        cycles = {'B0': 100, 'B1': 90, 'B2-load': 95, 'B2': 85, 'B3': 110,
                  'B4': 99, 'B5': 50, 'B6': 102, 'B6-ras': 100, 'B7': 100}
        rows = [dict(rvc=rvc, option=option, variant=variant, cycles=cycles[variant])
                for rvc, option in CONFIGS for variant in cycles]
        changes, components = select(rows)
        self.assertEqual(components, 'B1+B2+B4')
        self.assertEqual(changes, {'swap': True, 'lsu': ('load', 'store'),
                                   'dual_control': True})
        # Exercise simultaneous routing/late-control features and unique resources.
        changes = {}
        for variant in ('B1', 'B2', 'B3', 'B4', 'B6', 'B7'):
            changes.update(INORDER_VARIANTS[variant])
        INORDER_VARIANTS['B8-directed'] = changes
        self.addCleanup(INORDER_VARIANTS.pop, 'B8-directed')
        options = dict(perfect_frontend=True, perfect_prediction=True)
        for older, younger, pairs in (('load', 'mul', 1), ('mul', 'load', 1),
                                       ('load', 'store', 0), ('mul', 'mul', 0),
                                       ('branch', 'branch', 1)):
            stream = [instruction(0, older, target=4), instruction(4, younger, target=8)]
            self.assertEqual(run(stream, 'B8-directed', **options)['hpm1'], pairs)
        stream = [instruction(0, rd=10), instruction(4, 'jalr', rd=1, sources=(10,)),
                  instruction(8, sources=(1,))]
        result = run(stream, 'B8-directed', **options)
        self.assertEqual(result['instructions'], 3)
        self.assertEqual(result['cycles'], 2)
        self.assertEqual(result['late_branch'], 1)

    def test_backend_redirect_and_result_limits(self):
        changes = {}
        for variant in ('B1', 'B2', 'B3', 'B4', 'B6', 'B7'):
            changes.update(INORDER_VARIANTS[variant])
        INORDER_VARIANTS['B8-directed'] = changes
        self.addCleanup(INORDER_VARIANTS.pop, 'B8-directed')
        for variant in ('B0', 'B8-directed'):
            for kind, parameter, expected in (('branch', 'e_penalty', 4),
                                               ('jal', 'd_penalty', 3)):
                program = {pc: instruction(pc) for pc in range(0, 128, 4)}
                program[0] = instruction(0, kind, target=32)
                program[36] = instruction(36, 'serial')
                timing = {parameter: 2 if kind == 'branch' else 1}
                result = simulate(program, [0, 32, 36], 0, 36, variant, **timing)
                self.assertEqual(result['cycles'], expected)
            program[0] = instruction(0, 'load', rd=10)
            program[4] = instruction(4, 'branch', sources=(10,), target=32)
            result = simulate(program, [0, 4, 32, 36], 4, 36, variant, e_penalty=2)
            self.assertEqual(result['cycles'], 5)  # M recovery falls from four to three.
            for latency in (1, 2):
                stream = [instruction(0, 'mul', rd=10), instruction(4, sources=(10,))]
                result = run(stream, variant, mul_latency=latency)
                self.assertEqual(result['cycles'], latency)
            stream = [instruction(0, 'load', rd=10),
                      instruction(4, 'load', sources=(10,))]
            self.assertEqual(run(stream, variant, load_latency=1)['cycles'], 2)

    def test_load_use_address_consumer_statistics(self):
        for kind, sources, load_address, store_address in (
                ('load', (10,), 1, 0), ('store', (2, 10), 0, 1),
                ('store', (10, 2), 0, 0), ('store', (10, 10), 0, 1),
                ('mul', (10,), 0, 0)):
            stream = [instruction(pc) for pc in range(0, 32, 4)]
            stream += [instruction(32, 'load', rd=10), instruction(36, kind, sources=sources)]
            statistics = {}
            result = run(stream, 'B0', statistics=statistics)
            self.assertEqual(result['slots_load_use'], 2, (kind, sources))
            self.assertEqual(statistics['load_use_load_address_cycles'], load_address)
            self.assertEqual(statistics['load_use_store_address_cycles'], store_address)

    def test_late_same_group_alu(self):
        stream = [instruction(0, rd=10), instruction(4, rd=11, sources=(10,))]
        for variant in ('L1', 'L2'):
            result = run(stream, variant)
            self.assertEqual(result['cycles'], 1)
            self.assertEqual(result['hpm1'], 1)
            self.assertEqual(result['late_alu'], 1)

    def test_load_to_late_alu_and_chains(self):
        stream = [instruction(0, 'load', rd=10), instruction(4, rd=11, sources=(10,))]
        result = run(stream, 'L2')
        self.assertEqual(result['cycles'], 2)
        self.assertEqual(result['hpm1'], 0)
        self.assertEqual(result['late_alu'], 1)
        self.assertEqual(result['slots_load_use'], 0)
        self.assertEqual(run(stream, 'L1')['cycles'], 3)
        # A previous-group late ALU can feed another late ALU, but not in the same M.
        stream.append(instruction(8, rd=12, sources=(11,)))
        result = run(stream, 'L2')
        self.assertEqual(result['cycles'], 3)
        self.assertEqual(result['hpm1'], 0)
        self.assertEqual(result['late_alu'], 2)
        stream[2] = instruction(8, 'load', rd=12, sources=(11,))
        self.assertEqual(run(stream, 'L2')['cycles'], 4)

    def test_late_multiply_and_waw(self):
        stream = [instruction(0, 'mul', rd=10), instruction(4, sources=(10,))]
        self.assertEqual(run(stream, 'L2')['cycles'], 3)
        self.assertEqual(run(stream, 'L2')['late_alu'], 1)
        stream = [instruction(0, 'load', rd=10), instruction(4, rd=11, sources=(10,)),
                  instruction(8, rd=11, sources=(12,)),
                  instruction(12, 'load', rd=13, sources=(11,))]
        result = run(stream, 'L2')
        self.assertEqual(result['cycles'], 3)
        self.assertEqual(result['late_alu'], 1)

    def test_late_store_data_only(self):
        for sources, cycles, count in (((10, 2), 2, 1), ((2, 10), 3, 0), ((10, 10), 3, 0)):
            stream = [instruction(0, 'load', rd=10), instruction(4, 'store', sources=sources)]
            result = run(stream, 'L2s')
            self.assertEqual(result['cycles'], cycles)
            self.assertEqual(result['late_store_data'], count)
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[32] = instruction(32, rd=10)
        program[36] = instruction(36, 'store', sources=(10, 2))
        program[40] = instruction(40, 'serial')
        result = simulate(program, list(range(0, 44, 4)), 0, 40, 'L2s')
        self.assertGreaterEqual(result['hpm5'], 1)
        self.assertEqual(result['late_store_data'], 0)

    def test_late_branch_redirect_penalty(self):
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[0] = instruction(0, 'load', rd=10)
        program[4] = instruction(4, 'branch', sources=(10,), target=32)
        program[36] = instruction(36, 'serial')
        for variant, cycles in (('L2', 5), ('L2b', 6)):
            result = simulate(program, [0, 4, 32, 36], 4, 36, variant)
            self.assertEqual(result['cycles'], cycles)
            self.assertEqual(result['late_branch'], int(variant == 'L2b'))

    def test_late_branch_training_and_flush_priority(self):
        program = {pc: instruction(pc) for pc in range(0, 160, 4)}
        program[32] = instruction(32, 'load', rd=10)
        program[36] = instruction(36, 'branch', sources=(10,), target=64)
        program[40] = instruction(40, 'branch', sources=(12,), target=64)
        program[48] = instruction(48, 'serial')
        result = simulate(program, list(range(0, 52, 4)), 0, 48, 'L2b')
        self.assertEqual(result['training_conflicts'], 1)
        self.assertEqual(result['hpm4'], 2)
        self.assertEqual(result['cycles'], 7)
        program[68] = instruction(68, 'serial')
        trace = list(range(0, 40, 4)) + [64, 68]
        result = simulate(program, trace, 0, 68, 'L2b')
        self.assertEqual(result['training_conflicts'], 0)
        self.assertEqual(result['hpm4'], 1)
        self.assertGreater(result['slots_wrong_path'], 0)
        self.assertEqual(sum(result['slots_' + key] for key in SLOT_CAUSES),
                         2 * result['cycles'])

    def test_restricted_branch_lane(self):
        for older in ('branch', 'jal'):
            for younger in ('branch', 'jal'):
                with self.subTest(older=older, younger=younger):
                    program = {pc: instruction(pc) for pc in range(0, 128, 4)}
                    program[32] = instruction(32, older, target=36)
                    program[36] = instruction(36, younger, target=40)
                    program[40] = instruction(40, 'serial')
                    trace = list(range(0, 44, 4))
                    # Remove fetch/redirect availability so only the two-control rule differs.
                    options = dict(perfect_frontend=True, perfect_prediction=True)
                    unrestricted = simulate(program, trace, 0, 40, 'V2', **options)
                    result = simulate(program, trace, 0, 40, 'V2s', **options)
                    self.assertEqual(unrestricted['hpm1'], 5)
                    self.assertEqual(result['hpm1'], 4)
                    self.assertEqual(result['hpm7'], 2)
                    self.assertEqual(result['hpm4'], 2)

    def test_latency_parameters(self):
        for kind, parameter, values in (('load', 'load_latency', (1, 2, 3)),
                                        ('mul', 'mul_latency', (1, 2, 3, 4))):
            for latency in values:
                result = run([instruction(0, kind, rd=10), instruction(4, sources=(10,))],
                             **{parameter: latency})
                self.assertEqual(result['cycles'], latency + 1)

    def test_redirect_parameters(self):
        for kind, parameter, values in (('branch', 'e_penalty', (2, 3, 4)),
                                        ('jal', 'd_penalty', (1, 2, 3))):
            program = {pc: instruction(pc) for pc in range(0, 128, 4)}
            program[0] = instruction(0, kind, target=16)
            program[20] = instruction(20, 'serial')
            for penalty in values:
                result = simulate(program, [0, 16, 20], 0, 20, **{parameter: penalty})
                self.assertEqual(result['cycles'], penalty + 2)

    def test_idealized_limits(self):
        dependent = [instruction(0, rd=10), instruction(4, sources=(10,))]
        self.assertEqual(run(dependent, relax_raw=True)['cycles'], 1)
        mixed = [instruction(0), instruction(4, 'load')]
        self.assertEqual(run(mixed, all_slot1_types=True)['cycles'], 1)
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[0] = instruction(0, 'branch', target=16)
        program[20] = instruction(20, 'serial')
        result = simulate(program, [0, 16, 20], 0, 20, perfect_prediction=True)
        self.assertEqual(result['hpm16'], 0)
        self.assertEqual(result['instructions'], 2)
        self.assertLessEqual(result['cycles'], 2)
        result = simulate(program, [0, 16, 20], 0, 20, perfect_frontend=True)
        self.assertEqual(result['instructions'], 2)
        self.assertEqual(result['cycles'], 5)

    def test_mutually_exclusive_slots_and_squash(self):
        program = {pc: instruction(pc) for pc in range(0, 160, 4)}
        program[32] = instruction(32, 'branch', target=64)
        program[68] = instruction(68, 'serial')
        trace = list(range(0, 36, 4)) + [64, 68]
        result = simulate(program, trace, 0, 68)
        self.assertEqual(result['slots_wrong_path'], 1)
        self.assertGreater(result['slots_redirect_e'], 0)
        self.assertEqual(sum(result['slots_' + key] for key in SLOT_CAUSES),
                         2 * result['cycles'])

    def test_result_latency(self):
        for kind, expected in (('alu', 0), ('load', 1), ('mul', 2), ('csr', 1)):
            with self.subTest(kind=kind):
                stream = [instruction(0, kind, rd=10), instruction(4, sources=(10,))]
                result = run(stream)
                self.assertEqual(result['instructions'], 2)
                self.assertEqual(result['cycles'], 2 + expected)

    def test_exchange_and_raw(self):
        stream = [instruction(0, rd=10), instruction(4, 'load', rd=11, sources=(12,))]
        self.assertEqual(run(stream)['hpm1'], 0)
        self.assertEqual(run(stream, 'V1')['hpm1'], 1)
        stream[1] = replace(stream[1], sources=(10,))
        self.assertEqual(run(stream, 'V1')['hpm1'], 0)
        stream[1] = replace(stream[1], rd=10, sources=(12,))
        stream.append(instruction(8, sources=(10,)))
        result = run(stream, 'V1')
        self.assertEqual(result['hpm1'], 1)
        self.assertEqual(result['cycles'], 3)

    def test_branch_lane_and_redirect(self):
        stream = [instruction(0), instruction(4, 'branch', target=8), instruction(8, 'load')]
        self.assertGreater(run(stream, 'V2')['hpm1'], run(stream)['hpm1'])
        # Cold taken branch: three lost cycles beyond its own execution cycle.
        stream = [instruction(0, 'branch', target=16), instruction(16)]
        program = {pc: instruction(pc) for pc in range(0, 80, 4)}
        program[0] = stream[0]
        program[20] = instruction(20, 'serial')
        result = simulate(program, [0, 16, 20], 0, 20)
        self.assertEqual(result['cycles'], 5)

    def test_saved_gshare_index(self):
        predictor = Predictor(32, 512, 8)
        branch = instruction(0, 'branch', target=0)
        record = Record(branch, False, False, 0, 0, (0, 0, 0), next_pc=0)
        predictor.history = 7
        predictor.update(record)
        self.assertEqual(predictor.pht[0], 2)
        self.assertEqual(predictor.pht[7], 1)

    def test_jal_decode_redirect_penalty(self):
        program = {pc: instruction(pc) for pc in range(0, 80, 4)}
        program[0] = instruction(0, 'jal', target=16)
        program[20] = instruction(20, 'serial')
        result = simulate(program, [0, 16, 20], 0, 20)
        self.assertEqual(result['cycles'], 4)
        program[0] = instruction(0)
        program[4] = instruction(4, 'jal', target=16)
        for variant in ('V1', 'V2', 'V3'):
            result = simulate(program, [0, 4, 16, 20], 0, 20, variant)
            self.assertEqual(result['instructions'], 3)
            self.assertEqual(result['cycles'], 4)

    def test_jalr_to_fallthrough_replays_squashed_trace_match(self):
        stream = [instruction(pc) for pc in range(0, 40, 4)]
        stream[0] = instruction(0, 'load', rd=11)
        stream[1] = instruction(4, 'jalr', sources=(11,))
        for variant in ('V0', 'V3s'):
            result = run(stream, variant)
            self.assertEqual(result['instructions'], len(stream))
            self.assertEqual(result['hpm4'], 1)
            self.assertEqual(result['hpm16'], 1)

    def test_hpm_raw_priority_and_load_use(self):
        stream = [instruction(pc) for pc in range(0, 32, 4)]
        stream += [instruction(32, rd=10), instruction(36, 'load', rd=11, sources=(10,)),
                   instruction(40, sources=(11,)), instruction(44, 'serial')]
        result = run(stream)
        self.assertGreaterEqual(result['hpm5'], 1)
        self.assertEqual(result['hpm9'], 1)

    def test_compressed_cross_group(self):
        stream = [instruction(0, size=2), instruction(2), instruction(6), instruction(10)]
        self.assertEqual(run(stream)['instructions'], 4)

    def test_wide_fetch_independent_half_group_predictions(self):
        program = {pc: instruction(pc) for pc in range(0, 128, 4)}
        program[0] = instruction(0, 'branch', target=16)
        program[8] = instruction(8, 'branch', target=0)
        program[12] = instruction(12, 'serial')
        trace = [0, 4, 8] * 40 + [12]
        narrow_btb = simulate(program, trace, 0, 12, 'V4a')
        split_btb = simulate(program, trace, 0, 12, 'V4b')
        self.assertEqual(split_btb['instructions'], 120)
        self.assertEqual(split_btb['hpm4'], 80)
        self.assertLess(split_btb['hpm16'], narrow_btb['hpm16'])


if __name__ == '__main__':
    unittest.main()
