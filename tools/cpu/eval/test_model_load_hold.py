# File: test_model_load_hold.py; Spec: cpu-v2 5.1-5.4, backend 6.3/7.1; Clock: host.
# Check local operand waits, independent lane progress and registered DIV completion.
"""Directed checks of the confirmed M-CONF timing derivation."""
from dataclasses import replace
import unittest
from unittest.mock import patch

from memory_system import MemorySystem
from pipe_model import CompletionWindow, Divider, Record, StoreQueue
from test_pipe_model import instruction, run


class ObservedMemory(MemorySystem):
    def __init__(self):
        super().__init__()
        self.served = []
        self.probes = []

    def probe(self, record, address, tick, blocked, stores):
        super().probe(record, address, tick, blocked, stores)
        self.probes.append((tick, record.instruction.pc, record.early_failed))

    def submit(self, record, address, request, entry, ready):
        self.served.append((request, record))
        super().submit(record, address, request, entry, ready)


class Directed(unittest.TestCase):
    def test_div_special_and_k0_registered_completion(self):
        # W2-GAP PC: normal k=0 is L=3, ID->CQ/retire=5/6; special L=2 is 4/5.
        pc = 0x80001e44
        retired = []
        original = CompletionWindow.edge

        def edge(window, tick):
            rows = original(window, tick)
            retired.extend((tick, r) for r in rows if r.instruction.pc in (pc, pc + 4))
            return rows

        for width, latency in ((1, 2), (2, 2), (1, 3), (2, 3)):
            retired.clear()
            body = [instruction(p) for p in range(pc - 32, pc, 4)] + [
                instruction(pc, 'div', 4), instruction(pc + 4, sources=(4,))]
            with patch.object(CompletionWindow, 'edge', edge):
                result = run(body, 'V3s', memory_system=MemorySystem(), issue_width=width,
                    division_cycles={8: latency - 1}, completion_addresses=[0] * 11,
                    late_execute='alu_branch' if width == 2 else None, late_pair=width == 2,
                    perfect_frontend=True, perfect_prediction=True)
            self.assertGreater(result['hpm10'], 0)
            tick, record = retired[0]
            self.assertEqual(record.execution_tick, record.issue_tick + 1)
            self.assertEqual(record.async_tick, record.issue_tick + latency + 2)
            self.assertEqual(record.completion_tick, record.async_tick)
            self.assertEqual(tick, record.issue_tick + latency + 3)
            consumer = retired[1][1]
            self.assertGreaterEqual(consumer.issue_tick, record.completion_tick)
            self.assertGreaterEqual(consumer.execution_tick, record.completion_tick + 1)

    def test_div_credit_and_ii(self):
        from memory_system import AsyncWritePort
        for latency in (2, 3, 4, 19):
            port = AsyncWritePort()
            divider = Divider(port)
            record = Record(instruction(0, 'div'), False, False, 0, 0, (),
                            completion_entry=[None, float('inf'), False, 1])
            divider.accept(record, 0, latency)
            for tick in range(1, latency):
                self.assertEqual(divider.id_ready(tick), tick == latency - 1)
            divider.edge(latency)
            self.assertTrue(divider.ready(latency))
            self.assertIs(divider.result, record)
            self.assertIsNone(record.async_tick)
            port.edge(latency + 1)
            self.assertEqual(record.completion_tick, latency + 1)
            self.assertEqual(record.completion_entry[1], latency + 2)

    def test_async_age_arbitration(self):
        from memory_system import AsyncWritePort
        port = AsyncWritePort()
        records = [Record(instruction(i * 4, 'div'), False, False, 0, 0, (),
                          completion_order=i) for i in range(2)]
        for record in reversed(records):
            port.submit(record, 5, [record, float('inf'), False, 1])
        port.edge(5)
        port.edge(5)
        self.assertEqual(records[0].async_tick, 5)
        self.assertIsNone(records[1].async_tick)
        port.edge(6)
        self.assertEqual(records[1].async_tick, 6)

    def test_redirect_preserves_older_held_lane(self):
        retired = []
        original = CompletionWindow.edge

        def edge(window, tick):
            rows = original(window, tick)
            retired.extend((tick, r) for r in rows)
            return rows

        prefix = [instruction(pc) for pc in range(0, 32, 4)]
        body = [instruction(32, 'load', 1),
                replace(instruction(36, rd=5, sources=(1,)), bits=0x00109293),
                instruction(40, 'branch', target=48), instruction(48)]
        timeline = []
        with patch.object(CompletionWindow, 'edge', edge):
            result = run(prefix + body, 'V3s', memory_system=MemorySystem(),
                         issue_width=2, late_execute='alu_branch', late_pair=True,
                         completion_addresses=[0] * 8 + [0x80000000, 0, 0, 0, 0],
                         perfect_frontend=True, timeline=timeline)
        old = next(r for _, r in retired if r.instruction.pc == 36)
        branch = next(r for _, r in retired if r.instruction.pc == 40)
        self.assertLess(branch.execution_tick, old.execution_tick)
        self.assertLess([r.instruction.pc for _, r in retired].index(36),
                        [r.instruction.pc for _, r in retired].index(40))
        self.assertEqual(sum(r.instruction.pc == 36 for _, r in retired), 1)
        self.assertGreater(result['load_hold_ex_cycles'], 0)
        self.assertTrue(any(event == 'redirect' and row[0] == 40
                            for _, event, *row in timeline))

    def fixture(self, body, addresses, early=False, width=1, warm=True, **options):
        memory = ObservedMemory()
        if warm:
            memory.dcache.access(0x80000000)
        timeline = []
        prefix = [instruction(pc) for pc in range(0, 32, 4)]
        result = run(prefix + body, 'V3s', memory_system=memory,
                     completion_addresses=[0] * 8 + addresses + [0],
                     issue_width=width, early_address='rf_wb' if early else 0,
                     perfect_frontend=True, perfect_prediction=True,
                     late_execute='alu_branch' if width == 2 else None,
                     late_pair=width == 2, dcache_read_port='banked4' if width == 2 else 'single',
                     timeline=timeline, **options)
        return memory, timeline, result

    def executed(self, timeline, pc):
        return next(t for t, event, *row in timeline
                    if event.startswith('execute_') and row[0] == pc)

    def test_ordinary_hit(self):
        memory, timeline, _ = self.fixture(
            [instruction(32, 'load', 1), instruction(36, sources=(1,))],
            [0x80000000, 0])
        producer = memory.served[0][1]
        self.assertEqual(self.executed(timeline, 36), producer.execution_tick + 2)
        self.assertFalse(any(e.startswith('hold_') for _, e, *_ in timeline))

    def test_early_hit(self):
        memory, timeline, _ = self.fixture(
            [instruction(32, 'load', 1), instruction(36, sources=(1,))],
            [0x80000000, 0], early=True)
        self.assertEqual(len(memory.probes), 1)
        self.assertFalse(memory.probes[0][2])
        self.assertEqual(self.executed(timeline, 36), self.executed(timeline, 32) + 1)

    def test_bank_failure_and_memwb_capture(self):
        # First load's address depends on the preceding ALU, so its ordinary
        # request owns the port when the next eligible load queries the bank.
        memory, timeline, _ = self.fixture(
            [instruction(32, rd=3), instruction(36, 'load', 1, (3,)),
             instruction(40, 'load', 2), instruction(44, sources=(2,))],
            [0, 0x80000000, 0x80000000, 0], early=True)
        producer = next(r for _, r in memory.served if r.instruction.pc == 40)
        self.assertTrue(producer.early_read_blocked)
        self.assertTrue(producer.early_failed)
        self.assertEqual(producer.load_credit, 1)
        self.assertFalse(producer.asynchronous)
        self.assertEqual(self.executed(timeline, 44), producer.response_tick + 2)

    def test_miss_capture_does_not_add_async_edges_twice(self):
        memory, timeline, result = self.fixture(
            [instruction(32, 'load', 1), instruction(36, sources=(1,))],
            [0x80000000, 0], early=True, warm=False)
        producer = memory.served[0][1]
        self.assertTrue(producer.asynchronous)
        self.assertEqual(self.executed(timeline, 36), producer.response_tick + 2)
        self.assertGreater(result['load_hold_cycles'], 0)

    def test_late_consumer(self):
        memory, timeline, result = self.fixture(
            [instruction(32, 'load', 1), instruction(36, sources=(1,))],
            [0x80000000, 0], early=True, width=2, warm=False)
        self.assertGreater(result['load_hold_mem_cycles'], 0)
        self.assertTrue(any(event == 'execute_m' and row[0] == 36
                            for _, event, *row in timeline))
        self.assertEqual(self.executed(timeline, 36), memory.served[0][1].response_tick + 2)

    def test_same_group_younger_load_independent(self):
        memory, timeline, _ = self.fixture(
            [instruction(32, 'load', 1), instruction(36, 'branch', sources=(1,)),
             instruction(40, 'load', 2), instruction(44)],
            [0x80000000, 0, 0x80000020, 0], early=True, width=2, warm=False)
        young = next((t, r) for t, r in memory.served if r.instruction.pc == 40)
        held = [t for t, e, *row in timeline if e.startswith('hold_') and row[0] == 36]
        self.assertTrue(held)
        self.assertLess(young[0], max(held))
        self.assertEqual(sum(pc == 40 for _, pc, _ in memory.probes), 1)

    def test_cancel_during_hold(self):
        # Cancellation uses the existing age API; a held consumer keeps a tag
        # reference, and the canceled younger query/request must disappear.
        memory = ObservedMemory()
        old = Record(instruction(0), False, False, 0, 0, (), completion_order=0)
        load = Record(instruction(4, 'load', 1), False, False, 0, 0, (),
                      completion_order=1, load_credit=1)
        consumer = Record(instruction(8, sources=(1,)), False, False, 0, 0, (),
                          completion_order=2, operands=(load,), operand_waits=(True,))
        stores = StoreQueue(4, 2, memory)
        memory.probe(load, 0x80000000, 0, False, stores)
        memory.submit(load, 0x80000000, 1, [load, 2, False, 1], 2)
        memory.cancel_after(old)
        self.assertEqual(memory.requests, __import__('collections').deque())
        self.assertEqual(memory.outstanding, [])
        self.assertIsNone(memory.early_result)
        self.assertIs(consumer.operands[0], load)

    def test_retained_result_lifetime(self):
        memory = ObservedMemory()
        memory.dcache.access(0x80000000)
        stores = StoreQueue(4, 2, memory)
        def load(pc):
            return Record(instruction(pc, 'load', pc), False, False, 0, 0, (),
                          completion_order=pc, load_credit=1)
        first = load(1)
        memory.probe(first, 0x80000000, 0, False, stores)
        memory.submit(first, 0x80000000, 10, [first, 11, False, 1], 11)
        self.assertTrue(first.early_load)  # held successful query may be reused
        overwritten = load(2)
        memory.probe(overwritten, 0x80000000, 11, False, stores)
        memory.probe(load(3), 0x80000004, 12, False, stores)
        memory.submit(overwritten, 0x80000000, 13, [overwritten, 14, False, 1], 14)
        self.assertFalse(overwritten.early_load)
        invalidated = load(4)
        memory.probe(invalidated, 0x80000000, 14, False, stores)
        memory.array_write(0x80004000)  # different way tag, same set
        memory.submit(invalidated, 0x80000000, 15, [invalidated, 16, False, 1], 16)
        self.assertFalse(invalidated.early_load)


if __name__ == '__main__':
    unittest.main(verbosity=2)
