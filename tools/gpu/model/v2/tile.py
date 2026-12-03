"""tile.py — GPU v2 §§2.2–2.3, 2.6–2.10 and 5 tile consumption.
Read immutable DDR records and ordered bin blocks; render C/D/S and write targets.
Exact source48 setup, integer perspective and serial pixel RMW; no clock domain.
"""
from dataclasses import dataclass
import struct

from . import env, fp32, persp, pixel, raster, setup, texture


MIN_FILTERS = ('NEAREST', 'LINEAR', 'NEAREST_MIPMAP_NEAREST', 'LINEAR_MIPMAP_NEAREST',
               'NEAREST_MIPMAP_LINEAR', 'LINEAR_MIPMAP_LINEAR')
ENV_MODES = ('MODULATE', 'DECAL', 'BLEND', 'REPLACE', 'ADD', 'COMBINE')
BASE_FORMATS = ('A', 'L', 'LA', 'RGB', 'RGBA')


def words(ddr, address, count):
    return struct.unpack('<' + 'I' * count, ddr.read(address, count * 4))


def rgba(word):
    return tuple(word >> (8 * c) & 255 for c in range(4))


def rectangle(a, b):
    return (a & 4095, a >> 12 & 4095, b & 4095, b >> 12 & 4095)


def inside(rect, x, y):
    a, b, w, h = rect
    return a <= x < a + w and b <= y < b + h


def fp_exact(word):
    return pixel.exact(setup.BF(*fp32.finite(word)))


@dataclass(frozen=True)
class TextureState:
    enabled: bool
    format: str
    base_format: str
    width: int
    height: int
    count: int
    minimum: str
    maximum: str
    wrap_s: str
    wrap_t: str
    mode: str
    base: int
    constant: tuple
    combine: env.Combine


def texture_state(t):
    a, base, constant, c = t
    combine = env.Combine(
        env.FUNCTIONS[c & 7], env.FUNCTIONS[c >> 3 & 7],
        tuple(env.SOURCES[c >> s & 3] for s in (6, 8, 10)),
        tuple(env.SOURCES[c >> s & 3] for s in (12, 14, 16)),
        tuple(env.OPERANDS[c >> s & 3] for s in (18, 20, 22)),
        tuple(env.OPERANDS[2 + (c >> s & 1)] for s in (24, 25, 26)),
        1 << (c >> 27 & 3), 1 << (c >> 29 & 3))
    return TextureState(bool(a & 1), texture.FORMATS[a >> 1 & 7],
                        BASE_FORMATS[a >> 4 & 7], 1 << (a >> 7 & 15),
                        1 << (a >> 11 & 15), (a >> 15 & 15) + 1,
                        MIN_FILTERS[a >> 19 & 7], ('NEAREST', 'LINEAR')[a >> 22 & 1],
                        ('REPEAT', 'CLAMP_TO_EDGE')[a >> 23 & 1],
                        ('REPEAT', 'CLAMP_TO_EDGE')[a >> 24 & 1],
                        ENV_MODES[a >> 25 & 7], base, rgba(constant), combine)


@dataclass(frozen=True)
class State:
    flags: int
    scissor: tuple
    factor: object
    units: object
    fog_rgb: tuple
    source_factor: str
    destination_factor: str
    textures: tuple
    pixel: pixel.State


def read_state(ddr, address, target):
    w = words(ddr, address, 32)
    f, st, ops = w[0], w[6], w[7]
    p = pixel.State(
        target=target, alpha_enabled=bool(f & (1 << 11)),
        alpha_func=pixel.COMPARES[f >> 22 & 7], alpha_ref=w[5] & 255,
        stencil_enabled=bool(f & (1 << 14)), stencil_func=pixel.COMPARES[st & 7],
        stencil_ref=st >> 3 & 255, stencil_read_mask=st >> 11 & 255,
        stencil_write_mask=st >> 19 & 255, sfail=pixel.STENCIL_OPS[st >> 27 & 7],
        zfail=pixel.STENCIL_OPS[ops & 7], zpass=pixel.STENCIL_OPS[ops >> 3 & 7],
        depth_enabled=bool(f & (1 << 12)), depth_func=pixel.COMPARES[f >> 25 & 7],
        depth_write=bool(f & (1 << 13)), logic_enabled=bool(f & (1 << 16)),
        logic_op=pixel.LOGIC_OPS[f >> 28 & 15],
        color_mask=tuple(bool(f & (1 << (18 + c))) for c in range(4)))
    return State(f, rectangle(w[1], w[2]), fp_exact(w[3]), fp_exact(w[4]),
                 rgba(w[5])[1:], pixel.FACTORS[ops >> 6 & 15],
                 pixel.FACTORS[ops >> 10 & 15],
                 (texture_state(w[8:12]), texture_state(w[12:16])), p)


class Target:
    def __init__(self, ddr, address):
        w = words(ddr, address, 8)
        self.color_base, self.depth_base, self.stencil_base = w[:3]
        self.color_pitch = w[3] & 65535
        self.depth_pitch, self.stencil_pitch = w[4] & 65535, w[4] >> 16
        self.width, self.height = w[5] & 4095, w[5] >> 12 & 4095
        self.color_format = 'RGBA8' if w[5] & (1 << 24) else 'RGB565'
        self.packed = bool(w[5] & (1 << 25))
        self.depth_bits = 24 if self.packed else 16
        self.load = tuple(bool(w[5] & (1 << k)) for k in (26, 27, 28))
        self.store = tuple(bool(w[5] & (1 << k)) for k in (29, 30, 31))
        self.bin_base = w[7]

    def addresses(self, x, y):
        c = self.color_base + y * self.color_pitch + x * (4 if self.color_format == 'RGBA8' else 2)
        d = self.depth_base + y * self.depth_pitch + x * (4 if self.packed else 2)
        s = d + 3 if self.packed else self.stencil_base + y * self.stencil_pitch + x
        return c, d, s

    def read(self, ddr, x, y):
        c, d, s = self.addresses(x, y)
        if self.color_format == 'RGBA8':
            color = tuple(ddr.read(c, 4)) if self.load[0] else (0, 0, 0, 0)
        else:
            word = int.from_bytes(ddr.read(c, 2), 'little') if self.load[0] else 0
            color = (word >> 11, word >> 5 & 63, word & 31)
        depth = int.from_bytes(ddr.read(d, self.depth_bits // 8), 'little') if self.load[1] else 0
        stencil = ddr.read(s, 1)[0] if self.load[2] else 0
        return pixel.Pixel(color, depth, stencil)

    def write(self, ddr, x, y, value):
        c, d, s = self.addresses(x, y)
        if self.store[0]:
            if self.color_format == 'RGBA8':
                data = bytes(value.color)
            else:
                r, g, b = value.color
                data = ((r << 11) | (g << 5) | b).to_bytes(2, 'little')
            ddr.write(c, data)
        if self.store[1]:
            ddr.write(d, value.depth.to_bytes(self.depth_bits // 8, 'little'))
        if self.store[2]:
            ddr.write(s, bytes((value.stencil,)))


def clear(ddr, address, target, buffer):
    w = words(ddr, address, 8)
    flags = w[2]
    color = pixel.output(rgba(w[0]), target.color_format)
    rect = rectangle(w[3], w[4])
    mask = flags >> 8 & 255
    for (x, y), old in buffer.items():
        if flags & (1 << 16) and not inside(rect, x, y):
            continue
        c = tuple(v if flags & 1 and flags & (1 << (3 + i)) else old.color[i]
                  for i, v in enumerate(color))
        d = w[1] & ((1 << target.depth_bits) - 1) if flags & 2 and flags & 128 else old.depth
        s = ((old.stencil & (255 ^ mask)) | ((w[1] >> 24) & mask)
             if flags & 4 else old.stencil)
        buffer[x, y] = pixel.Pixel(c, d, s)


def primitive(ddr, addresses, provoking, state, target, origin, buffer):
    records = [words(ddr, address, 16) for address in addresses]
    vertices = tuple(tuple(v - (1 << 32) if v & (1 << 31) else v for v in r[:2])
                     for r in records)
    area = raster.edge(*vertices) if len(vertices) == 3 else 1
    if not area or len(vertices) == 2 and vertices[0] == vertices[1]:
        return
    back = len(vertices) == 3 and (area > 0) != bool(state.flags & (1 << 9))
    if len(vertices) == 3 and state.flags & (1 << 8):
        backs = [words(ddr, a + 64, 8)[:4] for a in addresses]
        colors = backs if back else [r[10:14] for r in records]
    else:
        colors = [r[10:14] for r in records]
    if state.flags & 128:
        colors = [colors[provoking]] * len(vertices)
    attributes = {'z': [r[2] for r in records]}
    attributes.update({f'c{c}': [v[c] for v in colors] for c in range(4)})
    if state.flags & (1 << 10):
        attributes['fog'] = [r[14] for r in records]
    images = {}
    for unit, t in enumerate(state.textures):
        if t.enabled:
            for c, name in enumerate(('s', 't', 'q')):
                attributes[f'{unit}{name}'] = [r[4 + unit * 3 + c] for r in records]
            images[unit] = texture.read_levels(ddr, t.base, t.width, t.height, t.format, t.count)
    anchor = setup.anchor(vertices)
    planes = {k: setup.relocate(setup.source48(vertices, [setup.from_fp32(v) for v in values]),
                                anchor, origin) for k, values in attributes.items()}

    def evaluate(name, x, y):
        return setup.evaluate(planes[name], origin, x, y)

    def uv(unit, x, y):
        if len(vertices) == 1 and state.flags & 8 and state.flags & (1 << (4 + unit)):
            return (setup.BF(16 * x + 16 - vertices[0][0], -4),
                    setup.BF(16 * y + 16 - vertices[0][1], -4))
        return persp.coordinates(*(evaluate(f'{unit}{c}', x, y) for c in ('s', 't', 'q')))

    lods = {}
    # §2.6.11: Z, RGBA and fog leave the block-float path as Q16 fixed planes.
    z = planes['z']
    depth_max = (1 << target.depth_bits) - 1
    offset = 0
    if len(vertices) == 3 and state.flags & 64:
        gx, gy = (pixel.exact(setup.BF(v, z[3])) for v in z[1:3])
        offset = (pixel.nearest(max(abs(gx), abs(gy)) * state.factor * depth_max
                                * (1 << setup.FIXED_BITS))
                  + pixel.nearest(state.units * (1 << setup.FIXED_BITS)))
    fixed = {'z': setup.fixed_plane(z, depth_max, 42, offset)}
    fixed.update({f'c{c}': setup.fixed_plane(planes[f'c{c}'], 255, 26) for c in range(4)})
    if 'fog' in planes:
        fixed['fog'] = setup.fixed_plane(planes['fog'], 4096, 31)
    coverage = raster.coverage(vertices, state.flags)
    for y in range(origin[1], origin[1] + 64):
        for x in range(origin[0], origin[0] + 64):
            c = coverage(x, y)
            if not c:
                continue
            if (x, y) not in buffer or (state.flags & 1 and not inside(state.scissor, x, y)):
                continue
            primary = tuple(setup.fixed_output(fixed[f'c{c}'], origin, x, y, 255)
                            for c in range(4))
            texels = []
            for unit, t in enumerate(state.textures):
                if not t.enabled:
                    continue
                key = unit, x & ~1, y & ~1
                if key not in lods:
                    quad = [uv(unit, xx, yy) for yy in (y & ~1, (y & ~1) + 1)
                            for xx in (x & ~1, (x & ~1) + 1)]
                    lods[key] = persp.lod(quad, t.width, t.height)
                coords = [persp.texel_q8(uv(unit, x, y), max(1, t.width >> k),
                                        max(1, t.height >> k)) for k in range(t.count)]
                texels.append(texture.sample(images[unit], coords, lods[key], t.minimum,
                                             t.maximum, t.wrap_s, t.wrap_t))
            fog = (setup.fixed_output(fixed['fog'], origin, x, y, 4096)
                   if state.flags & (1 << 10) else None)
            depth = setup.fixed_output(fixed['z'], origin, x, y, depth_max)
            fragment(buffer, x, y, state, target, primary, texels, fog, c, depth)


def fragment(buffer, x, y, state, target, primary, texels, fog, coverage, depth):
    """§2.9 serial pixel order from PRIMARY, the enabled units' filtered texels in unit
    order, the Q12 fog factor (None when fog is off), smooth coverage and depth."""
    color = primary
    for t, texel in zip((t for t in state.textures if t.enabled), texels):
        color = env.apply(color, texel, t.base_format, t.mode, t.constant, primary, t.combine)
    if fog is not None:
        color = pixel.fog_q12(color, fog, state.fog_rgb)
    color = color[:3] + (pixel.nearest(pixel.Fraction(color[3] * coverage, 255)),)
    old = buffer[x, y]
    source = pixel.output(color, target.color_format)
    blended = (pixel.blend(color, pixel.destination_rgba8(old.color, target.color_format),
                           state.source_factor, state.destination_factor, target.color_format)
               if state.flags & (1 << 15) and not state.pixel.logic_enabled else source)
    buffer[x, y] = pixel.fragment(old, state.pixel, color[3], depth, source, blended)


def signed32(value):
    return value - (1 << 32) if value & (1 << 31) else value


def rect(ddr, address, state, target, origin, buffer):
    """§2.11 DRAW_RECT record: half-open Q4 pixel-center box, constant Z/PRIMARY/fog,
    affine Q16.16 texel coordinates from the first covered pixel, one LOD per rectangle."""
    w = words(ddr, address, 24)
    x0, y0, x1, y1 = (signed32(v) for v in w[:4])
    depth_max = (1 << target.depth_bits) - 1
    depth = min(depth_max, max(0, pixel.nearest(fp_exact(w[4]) * depth_max)))
    primary = rgba(w[5])
    fog = (w[6] & 8191) if state.flags & (1 << 10) else None
    discard = bool(w[6] & (1 << 13))
    xs = -((8 - x0) // 16)
    ys = -((8 - y0) // 16)
    # The discard test uses texture unit 0's record coordinates and level-0 size, whether
    # or not unit 0 is enabled.
    d_s0, d_t0, d_sx, d_tx, d_sy, d_ty = (signed32(v) for v in w[8:14])
    d_w, d_h = state.textures[0].width, state.textures[0].height
    units = []
    for unit, t in enumerate(state.textures):
        if not t.enabled:
            continue
        s0, t0, dsdx, dtdx, dsdy, dtdy = (signed32(v) for v in w[8 + 8 * unit:14 + 8 * unit])
        lod = persp.lod_span(max(abs(dsdx), abs(dtdx), abs(dsdy), abs(dtdy)))
        images = texture.read_levels(ddr, t.base, t.width, t.height, t.format, t.count)
        units.append((t, images, s0, t0, dsdx, dtdx, dsdy, dtdy, lod))
    for y in range(origin[1], origin[1] + 64):
        if not y0 <= 16 * y + 8 < y1:
            continue
        for x in range(origin[0], origin[0] + 64):
            if not x0 <= 16 * x + 8 < x1:
                continue
            if (x, y) not in buffer or (state.flags & 1 and not inside(state.scissor, x, y)):
                continue
            if discard:
                s = d_s0 + (x - xs) * d_sx + (y - ys) * d_sy
                tt = d_t0 + (x - xs) * d_tx + (y - ys) * d_ty
                if not (0 <= s < d_w << 16 and 0 <= tt < d_h << 16):
                    continue
            texels = []
            for t, images, s0, t0, dsdx, dtdx, dsdy, dtdy, lod in units:
                s = s0 + (x - xs) * dsdx + (y - ys) * dsdy
                tt = t0 + (x - xs) * dtdx + (y - ys) * dtdy
                coords = [(s >> (8 + k), tt >> (8 + k)) for k in range(t.count)]
                texels.append(texture.sample(images, coords, lod, t.minimum, t.maximum,
                                             t.wrap_s, t.wrap_t))
            fragment(buffer, x, y, state, target, primary, texels, fog, 255, depth)


def render_frame(ddr, target_address, tile_range):
    """Consume inclusive FRAME_END tile range in row order; completion is synchronous."""
    target = Target(ddr, target_address)
    x0, y0, x1, y1 = tile_range
    for ty in range(y0, y1 + 1):
        for tx in range(x0, x1 + 1):
            origin = tx * 64, ty * 64
            buffer = {(x, y): target.read(ddr, x, y)
                      for y in range(origin[1], min(origin[1] + 64, target.height))
                      for x in range(origin[0], min(origin[0] + 64, target.width))}
            block = target.bin_base + 64 * (ty * ((target.width + 63) // 64) + tx)
            while block:
                w = words(ddr, block, 16)
                for i in range(w[15] >> 26 & 7):
                    entry = w[i * 3:i * 3 + 3]
                    kind = entry[0] >> 27 & 7
                    addresses = tuple((a & ((1 << 27) - 1)) * 32 for a in entry)
                    if kind == 3:
                        state = read_state(ddr, addresses[0], target.color_format)
                    elif kind == 4:
                        clear(ddr, addresses[0], target, buffer)
                    elif kind == 0:
                        primitive(ddr, addresses, entry[0] >> 30, state, target, origin, buffer)
                    elif kind in (1, 2):
                        primitive(ddr, addresses[:3 - kind], 2 - kind,
                                  state, target, origin, buffer)
                    elif kind == 5:
                        rect(ddr, addresses[0], state, target, origin, buffer)
                block = (w[15] & ((1 << 26) - 1)) * 64
            for (x, y), value in buffer.items():
                target.write(ddr, x, y, value)
