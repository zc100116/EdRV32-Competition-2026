#!/usr/bin/env python3
"""Check mapped carry dependencies against exhaustive primitive behavior."""
import itertools
import unittest

from measure_backend import carry_dependencies, mapped_graph


class CarryDependencies(unittest.TestCase):
    def test_all_constant_select_patterns(self):
        for selectors in itertools.product(('0', '1', 'variable'), repeat=4):
            select_bits = [16+i if value == 'variable' else value
                           for i, value in enumerate(selectors)]
            conn = dict(CI=[14], CYINIT=[15], DI=list(range(10, 14)), S=select_bits)
            variables = list(range(10, 16)) + [b for b in select_bits if isinstance(b, int)]
            tables = []
            for pattern in range(1 << len(variables)):
                values = {bit: bool(pattern & (1 << index))
                          for index, bit in enumerate(variables)}
                carry = values[14] or values[15]
                outputs = {}
                for index, bit in enumerate(select_bits):
                    select = values[bit] if isinstance(bit, int) else bit == '1'
                    outputs['O', index] = select != carry
                    carry = carry if select else values[10+index]
                    outputs['CO', index] = carry
                tables.append(outputs)
            declared = carry_dependencies(conn)
            for output in declared:
                support = {bit for index, bit in enumerate(variables)
                           if any(table[output] != tables[pattern ^ (1 << index)][output]
                                  for pattern, table in enumerate(tables))}
                self.assertEqual(declared[output], support, (selectors, output))

    def test_graph_keeps_reset_bit_sum_but_cuts_later_carry(self):
        connections = dict(CI=[14], CYINIT=[15], DI=list(range(10, 14)),
                           S=[16, 17, '0', 18], O=list(range(100, 104)),
                           CO=list(range(104, 108)))
        design = {'modules': {'top': {'attributes': {'top': '1'}, 'netnames': {},
            'ports': {'inputs': {'direction': 'input', 'bits': list(range(10, 19))},
                      'outputs': {'direction': 'output', 'bits': list(range(100, 108))}},
            'cells': {'u_carry': {'type': 'CARRY4', 'attributes': {},
                'port_directions': {p: ('output' if p in ('O', 'CO') else 'input')
                                    for p in connections}, 'connections': connections}}}}}
        graph, *_ = mapped_graph(design)
        self.assertEqual(graph[106], {12})  # CO[2]: S[2]=0 seeds DI[2].
        self.assertEqual(graph[102], {10, 11, 14, 15, 16, 17})  # O[2] sees carry[2].
        self.assertNotIn(14, graph[107])
        # opt_clean omits disconnected output ports from mapped cells.
        del connections['O']
        del design['modules']['top']['cells']['u_carry']['port_directions']['O']
        design['modules']['top']['ports']['outputs']['bits'] = list(range(104, 108))
        graph, *_ = mapped_graph(design)
        self.assertEqual(graph[106], {12})


if __name__ == '__main__':
    unittest.main()
