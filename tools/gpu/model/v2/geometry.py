"""geometry.py — GPU v2 §2.2–2.5 geometry/frame model; no clock domain.
G2-06 model interface before instruction encoding: vertex outputs are position,
color, back_color, tex0, tex1, fog (x), clip (x); input keys are position,
normal, color, tex0, tex1, point_size. Missing optional outputs mean disabled.
"""
import struct
from collections import OrderedDict
from dataclasses import dataclass, replace
from . import fp32 as f, vertex
from .sfu import sfu
from .binner import Binner, entry

ONE = 0x3f800000
HALF = 0x3f000000
ATTRIBUTES = ('position', 'normal', 'color', 'tex0', 'tex1', 'point_size')


def words(ddr, address, count):
    return struct.unpack('<' + 'I' * count, ddr.read(address, 4 * count))


def nonnegative(word):
    return word & 0x7fffffff == 0 or word >> 31 == 0


def positive(word):
    return word >> 31 == 0 and word & 0x7fffffff != 0


def q4_integer(word):
    """The projection FMA already includes 16; round its FP32 result to integer."""
    mantissa, exponent = f.finite(word)
    if exponent >= 0:
        rounded = abs(mantissa) << exponent
    else:
        rounded, remainder = divmod(abs(mantissa), 1 << -exponent)
        halfway = 1 << (-exponent - 1)
        rounded += remainder > halfway or (remainder == halfway and rounded & 1)
    return -rounded if mantissa < 0 else rounded


def signed16(number):
    return (number & 0x7fff) - (number & 0x8000)


@dataclass
class State:
    packet: tuple
    pixel_address: int

    @property
    def flags(self):
        return self.packet[12]

    @property
    def extended(self):
        return bool(self.flags & (1 << 10))

    @property
    def flat(self):
        return bool(self.flags & (1 << 11))

    @property
    def planes(self):
        return range(7 if self.flags & (1 << 12) else 6)

    @property
    def scissor(self):
        a, b = self.packet[17:19]
        return (a & 4095, (a >> 12) & 4095, b & 4095, (b >> 12) & 4095)


@dataclass
class Vertex:
    outputs: dict
    address: object = None
    screen: object = None


class Frame:
    def __init__(self, ddr, target_address, clip_base):
        self.ddr = ddr
        self.target = words(ddr, target_address, 8)
        self.width = self.target[5] & 4095
        self.height = (self.target[5] >> 12) & 4095
        self.vertex_address = self.target[6]
        self.clip_address = clip_base
        self.cache = OrderedDict()
        self.binner = Binner(ddr, self.target[7], self.width, self.height)


def begin_frame(ddr, target_address, clip_base):
    return Frame(ddr, target_address, clip_base)


def set_state(frame, geometry_address, pixel_address):
    frame.state = State(words(frame.ddr, geometry_address, 32), pixel_address)


def distance(point, plane):
    if plane == 6:
        return point.outputs['clip'][0]
    position = point.outputs['position']
    component = position[plane // 2]
    return f.add(position[3], component ^ (0x80000000 if plane & 1 else 0))


def inside(point, state):
    return all(nonnegative(distance(point, p)) for p in state.planes)


def intersection(a, b, da, db):
    reciprocal = sfu('RCP', f.add(db, da ^ 0x80000000))
    outputs = {}
    for key in a.outputs:
        outputs[key] = [f.mul(f.add(f.mul(x, db), f.mul(y, da) ^ 0x80000000),
                              reciprocal) for x, y in zip(a.outputs[key], b.outputs[key])]
        # Spec v0.23 §2.5: canonical zero also makes reversed edges bit-identical.
        outputs[key] = [0 if word & 0x7fffffff == 0 else word for word in outputs[key]]
    return Vertex(outputs)


def clip_polygon(points, state):
    for plane in state.planes:
        if not points:
            break
        output = []
        a = points[-1]
        da = distance(a, plane)
        for b in points:
            db = distance(b, plane)
            if nonnegative(da) != nonnegative(db):
                output.append(intersection(a, b, da, db))
            if nonnegative(db):
                output.append(b)
            a, da = b, db
        points = output
    return points


def clip_line(points, state):
    a, b = points
    for plane in state.planes:
        da, db = distance(a, plane), distance(b, plane)
        ia, ib = nonnegative(da), nonnegative(db)
        if not ia and not ib:
            return []
        if ia != ib:
            point = intersection(a, b, da, db)
            if ia:
                b = point
            else:
                a = point
    return [a, b]


def project(point, state):
    x, y, z, w = point.outputs['position']
    reciprocal = sfu('RCP', w)
    x, y, z = [f.mul(c, reciprocal) for c in (x, y, z)]
    vp, size = state.packet[13:15]
    vx, vy = signed16(vp), signed16(vp >> 16)
    width, height = size & 65535, size >> 16
    sx = q4_integer(f.fma(x, f.pack(8 * width, 0), f.pack(16 * vx + 8 * width, 0)))
    sy = q4_integer(f.fma(y, f.pack(-8 * height, 0), f.pack(16 * vy + 8 * height, 0)))
    near, far = state.packet[15:17]
    scale = f.mul(f.add(far, near ^ 0x80000000), HALF)
    offset = f.mul(f.add(far, near), HALF)
    depth = f.fma(z, scale, offset)
    point.screen = (sx, sy)
    return sx, sy, depth, reciprocal


def write_record(frame, point, clipped=False):
    state = frame.state
    sx, sy, depth, reciprocal = project(point, state)
    fields = [depth, reciprocal]
    for key in ('tex0', 'tex1'):
        fields += ([f.mul(point.outputs[key][i], reciprocal) for i in (0, 1, 3)]
                   if key in point.outputs else [0] * 3)
    fields += point.outputs['color'] if 'color' in point.outputs else [0] * 4
    fields += [point.outputs['fog'][0] if 'fog' in point.outputs else 0, 0]
    name = 'clip_address' if clipped else 'vertex_address'
    address = getattr(frame, name)
    if state.extended:
        address = (address + 127) // 128 * 128
    setattr(frame, name, address + (128 if state.extended else 64))
    frame.ddr.write(address, struct.pack('<ii14I', sx, sy, *fields))
    if state.extended:
        frame.ddr.write(address + 64, struct.pack('<8I', *point.outputs['back_color'],
                                                 0, 0, 0, 0))
    point.address = address


def assemble(primitive, count):
    """Input positions, in final winding order, and local provoking index."""
    if primitive == 0:
        return [((i,), 0) for i in range(count)]
    if primitive == 1:
        return [((i, i + 1), 1) for i in range(0, count - 1, 2)]
    if primitive in (2, 3):
        result = [((i, i + 1), 1) for i in range(count - 1)]
        if primitive == 2 and count >= 2:
            result.append(((count - 1, 0), 1))
        return result
    if primitive == 4:
        return [((i, i + 1, i + 2), 2) for i in range(0, count - 2, 3)]
    if primitive == 5:
        return [((i + (i & 1), i + 1 - (i & 1), i + 2), 2)
                for i in range(count - 2)]
    if primitive == 6:
        return [((0, i, i + 1), 2) for i in range(1, count - 1)]


def tile_indices(frame, bounds, scissor):
    x0, y0, x1, y1 = bounds
    x0, y0 = max(0, x0), max(0, y0)
    x1, y1 = min(frame.width - 1, x1), min(frame.height - 1, y1)
    if scissor is not None:
        x, y, width, height = scissor
        x0, y0 = max(x0, x), max(y0, y)
        x1, y1 = min(x1, x + width - 1), min(y1, y + height - 1)
    if x0 > x1 or y0 > y1:
        return
    for ty in range(y0 // 64, y1 // 64 + 1):
        for tx in range(x0 // 64, x1 // 64 + 1):
            yield ty * frame.binner.columns + tx


def emit(frame, points, provoking):
    if len(points) == 3:
        a, b, c = [p.screen for p in points]
        area = (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        if area == 0:
            return
        flags = frame.state.flags
        # Viewport flips y; public CCW is negative internal signed area.
        front = (area > 0) if flags & (1 << 16) else (area < 0)
        if flags & (1 << 13) and ((flags >> 14) & (1 if front else 2)):
            return
    xs, ys = zip(*(p.screen for p in points))
    if len(points) == 1:
        bounds = (xs[0] // 16, ys[0] // 16, xs[0] // 16, ys[0] // 16)
    else:
        bounds = (-((8 - min(xs)) // 16), -((8 - min(ys)) // 16),
                  (max(xs) - 8) // 16, (max(ys) - 8) // 16)
    scissor = frame.state.scissor if frame.state.packet[17] & (1 << 24) else None
    kind = {3: 0, 2: 1, 1: 2}[len(points)]
    item = entry(kind, [p.address for p in points], provoking if kind == 0 else 0)
    for index in tile_indices(frame, bounds, scissor):
        frame.binner.primitive(index, frame.state.pixel_address, item)


def draw(frame, primitive, indices, program, constants):
    state = frame.state
    frame.cache.clear()
    if state.extended:
        frame.vertex_address = (frame.vertex_address + 127) // 128 * 128
        frame.clip_address = (frame.clip_address + 127) // 128 * 128
    # Entry rows count expanded instructions. Clear inline bodies after expansion
    # so execute's flatten pass does not expand those LOOP objects a second time.
    code = [replace(ins, body=()) for ins in vertex.flatten(program)][state.flags & 1023:]
    used = {ins.key for ins in code[:next((i + 1 for i, ins in enumerate(code)
                                         if ins.op == 'END'), len(code))]
            if ins.op == 'LOAD_ATTR'}

    def fetch(index):
        if index in frame.cache:
            return frame.cache[index]
        attributes = {}
        for k, key in enumerate(ATTRIBUTES):
            if key in used:
                base, layout = state.packet[2 * k:2 * k + 2]
                count = ((layout >> 8) & 3) + 1
                values = [0, 0, 0, ONE]
                values[:count] = words(frame.ddr, base + index * (layout & 255), count)
                attributes[key] = values
        point = Vertex(vertex.execute(code, attributes, constants))
        if inside(point, state) and positive(point.outputs['position'][3]):
            write_record(frame, point)
        if len(frame.cache) == 64:
            frame.cache.popitem(last=False)
        frame.cache[index] = point
        return point

    for positions, provoking in assemble(primitive, len(indices)):
        points = [fetch(indices[i]) for i in positions]
        if all(inside(p, state) and positive(p.outputs['position'][3]) for p in points):
            emit(frame, points, provoking)
            continue
        if len(points) == 1:
            continue
        original_color = {k: points[provoking].outputs[k] for k in ('color', 'back_color')
                          if k in points[provoking].outputs}
        clipped = clip_polygon(points, state) if len(points) == 3 else clip_line(points, state)
        if not clipped or any(not positive(p.outputs['position'][3]) for p in clipped):
            continue
        output = []
        for p in clipped:
            if state.flat:
                p = Vertex(dict(p.outputs, **original_color))
            if p.address is None:
                write_record(frame, p, clipped=True)
            output.append(p)
        if len(points) == 2:
            emit(frame, output, 1)
        else:
            for i in range(1, len(output) - 1):
                emit(frame, [output[0], output[i], output[i + 1]], 2)


def clear(frame, record_address):
    record = words(frame.ddr, record_address, 8)
    a, b = record[3:5]
    scissor = ((a & 4095, (a >> 12) & 4095, b & 4095, (b >> 12) & 4095)
               if record[2] & (1 << 16) else None)
    for index in tile_indices(frame, (0, 0, frame.width - 1, frame.height - 1), scissor):
        frame.binner.append(index, entry(4, [record_address]))


def end_frame(frame):
    frame.binner.seal()
