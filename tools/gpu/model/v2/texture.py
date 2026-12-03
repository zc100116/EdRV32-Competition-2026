"""texture.py — gpu-v2-spec §2.8, §2.11: decoded, unpremultiplied texture sampling.
Host integer model, no clock domain. Coordinates are per-level Q8 texel units.
MIN/MAG c and mip-nearest tie follow the provisional G2-10 initial values.
DDR images use the §2.2 64-byte block layout or the §2.11 linear layout, with
little-endian texel fields; swap selects the §2.11 R/B order of 32-bit formats.
"""

FORMATS = ('RGBA8', 'RGB8', 'LA88', 'L8', 'A8', 'RGB565', 'RGBA4444', 'RGBA5551')
BYTES = (4, 4, 2, 1, 1, 2, 2, 2)


def texel_address(base, width, height, format, level, x, y):
    b = BYTES[FORMATS.index(format)]
    bw, bh = {1: (8, 8), 2: (8, 4), 4: (4, 4)}[b]
    for k in range(level):
        w, h = max(1, width >> k), max(1, height >> k)
        base += ((w + bw - 1) // bw) * ((h + bh - 1) // bh) * 64
    w = max(1, width >> level)
    block = (y // bh) * ((w + bw - 1) // bw) + x // bw
    return base + block * 64 + ((y % bh) * bw + x % bw) * b


def texel_address_linear(base, pitch, format, x, y):
    return base + y * pitch + x * BYTES[FORMATS.index(format)]


def texel_value(ddr, address, format, swap=False):
    data = ddr.read(address, BYTES[FORMATS.index(format)])
    if swap and format in ('RGBA8', 'RGB8'):
        data = bytes((data[2], data[1], data[0], data[3]))
    value = (tuple(data[:3]) if format == 'RGB8' else tuple(data) if format == 'RGBA8'
             else int.from_bytes(data, 'little'))
    return decode(format, value)


def read_texel(ddr, base, width, height, format, level, x, y, swap=False):
    address = texel_address(base, width, height, format, level, x, y)
    return texel_value(ddr, address, format, swap)


def read_levels(ddr, base, width, height, format, count, swap=False):
    return tuple(tuple(tuple(read_texel(ddr, base, width, height, format, k, x, y, swap)
                             for x in range(max(1, width >> k)))
                       for y in range(max(1, height >> k))) for k in range(count))


def read_linear(ddr, base, pitch, width, height, format, swap=False):
    """One-level image of a §2.11 linear-layout texture (any size up to 1024)."""
    return (tuple(tuple(texel_value(ddr, texel_address_linear(base, pitch, format, x, y),
                                    format, swap)
                        for x in range(width)) for y in range(height)),)


def decode(format, value):
    """Packed values name fields MSB first; base format remains caller state."""
    if format == 'A8':
        return (0, 0, 0, value)
    if format == 'L8':
        return (value, value, value, 255)
    if format == 'LA88':
        return (value >> 8, value >> 8, value >> 8, value & 255)
    if format == 'RGB565':
        r, g, b = value >> 11, (value >> 5) & 63, value & 31
        return ((r << 3) | (r >> 2), (g << 2) | (g >> 4),
                (b << 3) | (b >> 2), 255)
    if format == 'RGBA4444':
        return tuple(((value >> shift) & 15) * 17 for shift in (12, 8, 4, 0))
    if format == 'RGBA5551':
        rgb = tuple((value >> shift) & 31 for shift in (11, 6, 1))
        return (*(v << 3 | v >> 2 for v in rgb), (value & 1) * 255)
    return {'RGB8': lambda: (*value, 255), 'RGBA8': lambda: tuple(value)}[format]()


def mip_dimensions(width, height):
    """Complete POT chain including both endpoints, §2.8."""
    return tuple((max(1, width >> level), max(1, height >> level))
                 for level in range(max(width, height).bit_length()))


def address(index, size, wrap):
    if wrap == 'MIRRORED_REPEAT':
        index %= 2 * size
        return index if index < size else 2 * size - 1 - index
    return {'REPEAT': lambda: index % size,
            'CLAMP_TO_EDGE': lambda: min(size - 1, max(0, index))}[wrap]()


def filter_level(image, u, v, filtering, wrap_s, wrap_t):
    """image[y][x] contains decoded RGBA8 tuples; R is §2.6 half-away."""
    def tap(x, y):
        return image[address(y, len(image), wrap_t)][address(x, len(image[0]), wrap_s)]

    if filtering == 'NEAREST':
        return tap(u // 256, v // 256)
    x, fx = divmod(u - 128, 256)
    y, fy = divmod(v - 128, 256)
    colors = (tap(x, y), tap(x + 1, y), tap(x, y + 1), tap(x + 1, y + 1))
    weights = ((256 - fx) * (256 - fy), fx * (256 - fy), (256 - fx) * fy, fx * fy)
    return tuple((sum(c[channel] * w for c, w in zip(colors, weights)) + 32768) // 65536
                 for channel in range(4))


def sample(levels, coordinates, lod, min_filter, mag_filter, wrap_s, wrap_t):
    """Sample decoded mip images with independently supplied (u,v) Q8 per level.

    lod is signed Q8 lambda before nonnegative clamp. This function deliberately
    does not derive coordinates or lambda, and does not model cache or storage.
    """
    c = 128 if (mag_filter == 'LINEAR' and min_filter in
                ('NEAREST_MIPMAP_NEAREST', 'NEAREST_MIPMAP_LINEAR')) else 0

    def at(level, filtering):
        return filter_level(levels[level], *coordinates[level], filtering, wrap_s, wrap_t)

    if lod <= c:
        return at(0, mag_filter)
    filtering = min_filter.split('_')[0]
    if '_MIPMAP_' not in min_filter:
        return at(0, filtering)
    lod = min((len(levels) - 1) * 256, max(0, lod))
    if min_filter.endswith('_NEAREST'):
        # ceil(lambda+1/2)-1: exact midpoint selects the lower level.
        return at(max(0, (lod + 127) // 256), filtering)
    level, fraction = divmod(lod, 256)
    a = at(level, filtering)
    b = at(min(len(levels) - 1, level + 1), filtering)
    return tuple((x * (256 - fraction) + y * fraction + 128) // 256
                 for x, y in zip(a, b))
