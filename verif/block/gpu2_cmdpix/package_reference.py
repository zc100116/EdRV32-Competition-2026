"""Compose the target-stream oracle with the read-only Gpu APB/list model.
The G/T service substitutes supply pixels independently; the register model uses
its own DDR image and the exact accepted command headers. AXI faults interrupt
that functional model through this adapter because it has no cycle/bus interface.
"""
import struct
import sys
from pathlib import Path
from backend_reference import vectors as backend_vectors

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools/gpu/model'))
from v2.ddr import Ddr
from v2.gpu import Gpu

OFFSETS = (0, 4, 8, 12, 16, 20, 24, 28, 32, 36, 40, 44,
           0x30, 0x34, 0x38, 0x3c, 0x100, 0x104, 0x108, 0x10c, 0x110, 0x114)
G_OPS = {1, 2, 3, 0x10, 0x11, 0x20, 0x21, 0x41}


def vectors(path):
    base = path.with_name('backend_packets.txt')
    summary = backend_vectors(base)
    image = Ddr()
    gold = Gpu(image)
    cursor = 0x800000
    sequence = 0
    current_commands = []
    last_descriptor = 0
    active_descriptor = 0
    with path.open('w') as f:
        def write(offset, value):
            f.write(f'WR {offset:x} {value:x}\n')
            gold.write(offset, value)

        def snapshot():
            for offset in OFFSETS:
                f.write(f'RD {offset:x} {gold.read(offset):x}\n')
            f.write(f'IRQ {int(bool(gold.irq_en & gold.irq_stat)):x}\nSTATS\n')

        def memory(address, data):
            image.write(address, data)
            for off in range(0, len(data), 32):
                f.write(f'M {address+off:x} {int.from_bytes(data[off:off+32], "little"):064x}\n')

        def command(op, seq=0, address=0, arg=0, slot=0, word4=0, word5=0):
            return (op | slot << 8, seq, address, arg, word4, word5, 0, 0)

        def submit(commands, pair_empty=False):
            nonlocal cursor, current_commands
            address = cursor
            cursor += max(1, len(commands)) * 32
            for k, item in enumerate(commands):
                data = struct.pack('<8I', *item)
                memory(address + k*32, data)
                if item[0] & 255 in G_OPS:
                    f.write(f'G {int.from_bytes(data, "little"):064x}\n')
            write(0x10, 7)
            f.write(f'BELL {address:x} {len(commands):x}\n')
            gold.write(0x20, address); gold.write(0x24, len(commands)); gold.write(0x28, 0)
            current_commands = commands
            if pair_empty:
                empty = cursor
                cursor += 32
                f.write(f'EMPTY {empty:x}\nFULL\n')
                gold.write(0x20, empty); gold.write(0x24, 0); gold.write(0x28, 0)
                write(0x20, 0xdead0020)
                write(0x24, 0xf001)
                write(0x28, 0)
            return address

        def abort_snapshot():
            f.write('ABORT\n')
            gold.write(4, 5)
            snapshot()

        def bus_error(slot=None):
            gold.error = True
            gold.err_code = 2
            gold.irq_stat |= 2
            if slot is not None:
                gold.slots[slot] = 3

        snapshot()
        write(4, 1); write(12, 7)
        f.write('EVENTS\nSTATS\n')
        for line in base.read_text().splitlines():
            op, *fields = line.split()
            if op == 'M':
                address, value = (int(v, 16) for v in fields)
                image.write(address, value.to_bytes(32, 'little'))
                f.write(line+'\n')
            elif op == 'W':
                kind, descriptor, rect = (int(v, 16) for v in fields)
                active_descriptor = descriptor
                if kind:
                    submit([command(0x43)], True)
                else:
                    sequence += 1
                    last_descriptor = descriptor
                    submit([command(0x10, sequence, descriptor, 0x700000, sequence & 1),
                            command(0x41, sequence, arg=rect)], True)
            elif op == 'J':
                f.write(f'J {fields[0]} {fields[1]} {active_descriptor:x}\n')
            elif op == 'D':
                gold.run()
                f.write(f'D {gold.done_count:x}\n')
                snapshot()
            elif op == 'A':
                mode, descriptor, state_address = (int(v, 16) for v in fields)
                sequence += 1
                address = cursor
                cursor += 64
                cmds = [command(0x10, sequence, descriptor, 0x700000, sequence & 1),
                        command(0x41, sequence)]
                for k,item in enumerate(cmds):
                    data = struct.pack('<8I', *item)
                    memory(address+k*32, data)
                # Abort timing may cancel before both headers are forwarded. Its G check
                # is disabled for this bounded phase; normal lists compare every word.
                f.write(f'A {mode:x} {address:x} {state_address:x}\n')
                gold.write(0x20, address); gold.write(0x24, 2); gold.write(0x28, 0)
                gold.write(4, 5)
                snapshot()
            elif op == 'Q':
                pass
            else:
                f.write(line+'\n')

        # Two real frames own both slots concurrently. A retires before B's tile ends.
        batch_descriptors = []
        original = list(struct.unpack('<8I', image.read(last_descriptor, 32)))
        for k in range(2):
            address = 0x390000 + k*32
            words = list(original)
            words[6] = 0x620000 + k*0x10000
            words[7] = 0x310000 + k*0x4000
            memory(address, struct.pack('<8I', *words))
            batch_descriptors.append(address)
        seq_a, seq_b = sequence+1, sequence+2
        sequence += 2
        submit([command(0x10, seq_a, batch_descriptors[0], 0x730000, 0), command(0x41, seq_a)])
        submit([command(0x10, seq_b, batch_descriptors[1], 0x740000, 1), command(0x41, seq_b)])
        f.write('FULL\n')
        f.write(f'J 0 0 {batch_descriptors[0]:x}\nF 3 0 0 0 0 0 0 0 0 0\n'
                f'J 0 0 {batch_descriptors[1]:x}\nRD 104 {seq_a:x}\n'
                f'RD 2c {gold.done_count+1:x}\nRD 100 c\nRD 8 1\n'
                'F 3 0 0 0 0 0 0 0 0 0\n')
        gold.run(); f.write(f'D {gold.done_count:x}\n'); snapshot()

        # A repeated FRAME_BEGIN of the same slot must stall decoding while A drains.
        seq_a, seq_b = sequence+1, sequence+2
        sequence += 2
        submit([command(0x10, seq_a, batch_descriptors[0], 0x730000, 0), command(0x41, seq_a),
                command(0x10, seq_b, batch_descriptors[1], 0x740000, 0), command(0x41, seq_b)])
        f.write(f'J 0 0 {batch_descriptors[0]:x}\nRD 110 0\n'
                'F 3 0 0 0 0 0 0 0 0 0\n'
                f'J 0 0 {batch_descriptors[1]:x}\nRD 104 {seq_a:x}\n'
                'F 3 0 0 0 0 0 0 0 0 0\n')
        gold.run(); f.write(f'D {gold.done_count:x}\n'); snapshot()

        # FENCE cannot publish while geometry is still busy.
        f.write('HOLDG 1\n')
        submit([command(0x42, 0x12345678)])
        f.write(f'BLOCKF {gold.fence_seq:x}\nHOLDG 0\n')
        gold.run(); f.write(f'D {gold.done_count:x}\n'); snapshot()

        # Invalidate precedes FENCE in the same list.
        submit([command(0x43), command(0x42, 0x87654321)])
        f.write(f'J 0 0 0\nBLOCKF {gold.fence_seq:x}\nV\n')
        gold.run(); f.write(f'D {gold.done_count:x}\n'); snapshot()

        # All remaining defined G opcodes pass through byte-for-byte.
        geom_state = 0x700000
        pixel_state = 0x700080
        clear = 0x700100
        memory(geom_state, bytes(128)); memory(pixel_state, bytes(128)); memory(clear, bytes(32))
        memory(0x700120, bytes(32))
        sequence += 1
        submit([command(0x10, sequence, last_descriptor, 0x710000, 0),
                command(1, address=geom_state, arg=pixel_state),
                command(2, address=0x700120, arg=1 << 10), command(3), command(0x11, address=clear),
                command(0x20), command(0x21), command(0x41, sequence)])
        f.write(f'J 0 0 {last_descriptor:x}\nF 1 0 0 0 0 {pixel_state:x} 0 0 0 0\n'
                f'F 2 0 0 0 0 {clear:x} 0 0 0 0\nF 3 0 0 0 0 0 0 0 0 0\n')
        gold.run(); f.write(f'D {gold.done_count:x}\n'); snapshot()

        # More than four pixel tokens force decode to wait while accepted work progresses.
        submit([command(0x43)]*6 + [command(0x42, 0x55dd)])
        for _ in range(6):
            f.write('J 0 0 0\nV\n')
        gold.run(); f.write(f'D {gold.done_count:x}\n'); snapshot()

        # Unknown opcode keeps the failed list and rejects new doorbells until ABORT.
        submit([command(0xfe)])
        gold.run(); f.write('FAULT 1\n'); snapshot()
        write(0x20, 0xdead0020); write(0x24, 0x100); write(0x28, 0)
        snapshot(); write(0x10, 2); snapshot(); abort_snapshot()
        # Config-closed DRAW_QUAD reports the same error.
        submit([command(0x22)])
        gold.run(); f.write('FAULT 1\n'); snapshot(); abort_snapshot()
        write(0x10, 7)

        # Every non-OKAY command read response must suppress the valid-looking FENCE.
        for response in (1, 2, 3):
            bad = cursor
            f.write(f'BADR {bad:x} {response:x}\n')
            submit([command(0x42, 0xeeeeeeee)])
            bus_error(); f.write('FAULT 2\n'); snapshot(); abort_snapshot(); write(0x10, 7)

        # Every non-OKAY target B holds the failed list/slot until ABORT.
        for response in (1, 2, 3):
            sequence += 1
            f.write(f'BADB {response:x}\n')
            submit([command(0x10, sequence, last_descriptor, 0x710000, 0), command(0x41, sequence)])
            gold.command(current_commands[0])
            f.write(f'J 0 0 {last_descriptor:x}\nF 3 0 0 0 0 0 0 0 0 0\nFAULT 2\n')
            bus_error(0); snapshot(); abort_snapshot()

        # Software reset is P-only, clears every register and event pipeline.
        write(4, 9)
        f.write('SETTLE\n'); snapshot()
        write(4, 1); write(12, 7)
        submit([command(0x42, 77)])
        gold.run(); f.write(f'D {gold.done_count:x}\n'); snapshot()
        f.write('Q\n')
    return summary
