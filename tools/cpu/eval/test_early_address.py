# Spec: cpu-v2 5.2, interface I04; Clock: host.
# Exercise the actual nested predicate with ordered completion-window states.
import ast
from pathlib import Path
import sys
import unittest

import pipe_model
from ipc_structures import destinations
from pipe_model import CompletionWindow, Record
from test_pipe_model import instruction, run


def predicate(window, retirement):
    tree = ast.parse(Path(pipe_model.__file__).read_text())
    simulate = next(n for n in tree.body if isinstance(n, ast.FunctionDef)
                    and n.name == 'simulate')
    function = next(n for n in simulate.body if isinstance(n, ast.FunctionDef)
                    and n.name == 'id_early_load')
    namespace = dict(window=window, retirement=retirement, destinations=destinations,
                     decode_split=False, decode_pending=[], e=[], m=[], w=[],
                     latencies={'load': 2, 'mul': 4})
    exec(compile(ast.Module(body=[function], type_ignores=[]), str(pipe_model.__file__),
                 'exec'), namespace)
    return namespace['id_early_load']


def writer(pc, rd, latency=1, kind='alu'):
    return Record(instruction(pc, kind, rd=rd), False, False, 0, 0, (), result_latency=latency)


class EarlyAddress(unittest.TestCase):
    def test_done_behind_long_head_and_wb_boundary(self):
        for width in (1, 2):
            with self.subTest(width=width):
                window = CompletionWindow(8 if width == 1 else 16, width)
                head, source = writer(0, 3, 8, 'mul'), writer(4, 5)
                window.allocate(head, 0, 8)    # ready 9
                window.allocate(source, 1, 1)  # done before tick 4, blocked by head
                load = instruction(8, 'load', rd=10, sources=(5,))
                self.assertEqual(window.edge(4), [])
                self.assertFalse(predicate(window, [])(load, []))
                # W1 cannot retire the second entry until the next edge; W2 can pair.
                retirement = window.edge(9)
                if width == 1:
                    self.assertFalse(predicate(window, retirement)(load, []))
                    retirement = window.edge(10)
                self.assertIn(source, retirement)
                self.assertFalse(predicate(window, retirement)(load, []))  # I04: same tick
                retirement = window.edge(11 if width == 1 else 10)
                self.assertTrue(predicate(window, retirement)(load, []))   # first WB tick
                self.assertTrue(predicate(window, window.edge(20))(load, []))  # RF

    def test_waw_uses_youngest_and_cannot_retire_past_older(self):
        for width in (1, 2):
            with self.subTest(width=width):
                window = CompletionWindow(8 if width == 1 else 16, width)
                old, young = writer(0, 5, 8, 'mul'), writer(4, 5)
                window.allocate(old, 0, 8)
                window.allocate(young, 1, 1)
                load = instruction(8, 'load', rd=10, sources=(5,))
                self.assertEqual(window.edge(4), [])
                self.assertFalse(predicate(window, [])(load, []))
                window.edge(9)
                if width == 1:
                    # Old writer's WB is readable at 10, young writer retires at 10.
                    retired = window.edge(10)
                    self.assertEqual(retired, [young])
                    self.assertFalse(predicate(window, retired)(load, []))
                # Young writer readable with an older same-rd CQ entry is impossible:
                # CompletionWindow.edge removes all older entries first.
                self.assertFalse(window.entries)
                self.assertTrue(predicate(window, window.edge(11))(load, []))

    def test_x0_no_writer_and_cancelled_young_writer(self):
        for width in (1, 2):
            with self.subTest(width=width):
                window = CompletionWindow(8 if width == 1 else 16, width)
                branch, wrong = writer(0, 0, kind='branch'), writer(4, 5)
                window.allocate(branch, 0, 1)
                window.allocate(wrong, 1, 1)
                self.assertTrue(predicate(window, [])(
                    instruction(8, 'load', rd=10, sources=(0,)), []))
                self.assertTrue(predicate(window, [])(
                    instruction(8, 'load', rd=10, sources=(6,)), []))
                window.cancel_after(branch)
                self.assertTrue(predicate(window, [])(
                    instruction(8, 'load', rd=10, sources=(5,)), []))

    def test_late_pair_uses_the_same_predicate(self):
        calls = []

        def observe(frame, event, result):
            if (event == 'return' and frame.f_code.co_name == 'id_early_load'
                    and frame.f_back.f_code.co_name == 'schedule'):
                calls.append((frame.f_locals['instruction'].pc, result))

        stream = [instruction(0, 'mul', rd=3), instruction(4, rd=5)]
        stream += [instruction(pc) for pc in range(8, 32, 4)]
        stream += [instruction(32, 'load', rd=10, sources=(5,)),
                   instruction(36, sources=(10,)), instruction(40)]
        sys.setprofile(observe)
        try:
            result = run(stream, 'V3s', issue_width=2, completion_entries=16,
                         early_address='rf_wb', late_execute='alu_branch', late_pair=True,
                         mul_latency=32, perfect_frontend=True, perfect_prediction=True)
        finally:
            sys.setprofile(None)
        self.assertIn((32, False), calls)
        self.assertEqual(result['early_loads'], 0)  # source cannot retire before long MUL


if __name__ == '__main__':
    unittest.main()
