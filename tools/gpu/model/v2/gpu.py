"""gpu.py — GPU v2 §§2.2, 2.4, 4–6 command/register functional model.
DOORBELL abstracts instantaneous acceptance/decoding; LIST_READY counts <2
unfinished lists. run() executes them serially; no clock/cycle scheduling.
CAPS describes all target formats, 256 textures; cache bits have no effect.
"""
import struct
from . import geometry, tile, vertex


class Gpu:
    def __init__(self, ddr):
        self.ddr = ddr
        self.ctrl = 0
        self.irq_en = 0
        self.irq_stat = 0
        self.err_code = 0
        self.error = False
        self.desc_base = 0
        self.desc_count = 0
        self.done_count = 0
        self.retired_frame = 0
        self.fence_seq = 0
        self.pending = []
        self.slots = [0, 0]
        self.frames = [None, None]
        self.program = [None] * 1024
        self.constants = {}
        self.state = None

    def read(self, offset):
        return {0x000: 0x00060200,
                0x004: self.ctrl,
                0x008: (1 if self.pending else 2) | (4 if self.error else 0),
                0x00c: self.irq_en, 0x010: self.irq_stat, 0x014: self.err_code,
                0x020: self.desc_base, 0x024: self.desc_count, 0x02c: self.done_count,
                0x100: self.slots[0] | self.slots[1] << 2,
                0x104: self.retired_frame, 0x108: self.fence_seq,
                0x10c: 0x23, 0x110: int(len(self.pending) < 2 and not self.error)}.get(offset, 0)

    def write(self, offset, value):
        value &= 0xffffffff
        if offset == 0x004 and value & 8:
            # Spec 4: SOFT_RST in IDLE resets all registers and control state;
            # data RAM (program, constants, loaded state words) keeps contents.
            keep = self.program, self.constants, self.state
            self.__init__(self.ddr)
            self.program, self.constants, self.state = keep
        elif offset == 0x004:
            self.ctrl = value & 1
            if value & 4:
                self.pending.clear()
                self.slots[:] = [0, 0]
                self.frames[:] = [None, None]
                self.error = False
        elif offset == 0x00c:
            self.irq_en = value
        elif offset == 0x010:
            self.irq_stat &= ~value
            if value & 2:
                self.err_code = 0
        elif offset == 0x020:
            self.desc_base = value
        elif offset == 0x024:
            self.desc_count = value
        elif offset == 0x028 and self.read(0x110):
            self.pending.append((self.desc_base, self.desc_count))

    def run(self):
        """Complete accepted lists in submission order, stopping on opcode error."""
        while self.pending and not self.error:
            base, count = self.pending[0]
            for index in range(count):
                w = geometry.words(self.ddr, base + index * 32, 8)
                if not self.command(w):
                    return
            self.pending.pop(0)
            self.done_count = (self.done_count + 1) & 0xffffffff
            self.irq_stat |= 1

    def command(self, w):
        op = w[0] & 255
        if op == 0x01:
            self.state = geometry.State(geometry.words(self.ddr, w[2], 32), w[3])
        elif op == 0x02:
            first, count = w[3] & 1023, w[3] >> 10 & 2047
            for i in range(count):
                body = int.from_bytes(self.ddr.read(w[2] + 32 * i, 8), 'little')
                self.program[first + i] = vertex.decode(body)
        elif op == 0x03:
            first, count = w[3] & 127, w[3] >> 7 & 255
            for i in range(count):
                self.constants[first + i] = list(geometry.words(self.ddr, w[2] + 16 * i, 4))
        elif op == 0x10:
            self.slot = w[0] >> 8 & 1
            self.target_address = w[2]
            self.frames[self.slot] = geometry.begin_frame(self.ddr, w[2], w[3])
            self.slots[self.slot] = 1
        elif op == 0x11:
            geometry.clear(self.frames[self.slot], w[2])
        elif op in (0x20, 0x21):
            frame = self.frames[self.slot]
            frame.state = self.state
            indices = (range(w[4], w[4] + w[5]) if op == 0x20 else
                       struct.unpack('<' + 'H' * w[5], self.ddr.read(w[2], 2 * w[5])))
            geometry.draw(frame, w[3] & 7, indices, self.program, self.constants)
        elif op == 0x41:
            geometry.end_frame(self.frames[self.slot])
            self.slots[self.slot] = 2
            tile_range = tuple(w[3] >> shift & 31 for shift in (0, 5, 10, 15))
            self.slots[self.slot] = 3
            tile.render_frame(self.ddr, self.target_address, tile_range)
            self.retired_frame = w[1]
            self.irq_stat |= 4
            self.slots[self.slot] = 0
        elif op == 0x42:
            self.fence_seq = w[1]
        elif op == 0x43:
            pass  # §2.8: no cache in the functional model.
        else:
            self.error = True
            self.err_code = 1
            self.irq_stat |= 2
            return False
        return True
