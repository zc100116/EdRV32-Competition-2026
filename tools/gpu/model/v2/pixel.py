"""pixel.py — gpu-v2-spec §§2.9–2.10: quantized serial pixel RMW.
Host integer/rational model, no clock domain. The RMW entry accepts target codes;
the arithmetic helpers implement the specified UNORM8 pipeline and final output.
"""
from dataclasses import dataclass
from fractions import Fraction


COMPARES = ('NEVER', 'LESS', 'EQUAL', 'LEQUAL', 'GREATER', 'NOTEQUAL', 'GEQUAL', 'ALWAYS')
STENCIL_OPS = ('KEEP', 'ZERO', 'REPLACE', 'INCR', 'DECR', 'INVERT')
LOGIC_OPS = ('CLEAR', 'AND', 'AND_REVERSE', 'COPY', 'AND_INVERTED', 'NOOP', 'XOR', 'OR',
             'NOR', 'EQUIV', 'INVERT', 'OR_REVERSE', 'COPY_INVERTED', 'OR_INVERTED',
             'NAND', 'SET')
FACTORS = ('ZERO', 'ONE', 'SRC_COLOR', 'ONE_MINUS_SRC_COLOR', 'DST_COLOR',
           'ONE_MINUS_DST_COLOR', 'SRC_ALPHA', 'ONE_MINUS_SRC_ALPHA', 'DST_ALPHA',
           'ONE_MINUS_DST_ALPHA', 'SRC_ALPHA_SATURATE')


def exact(value):
    """Exact physical value of source48/perspective BF, using integer ratios."""
    return Fraction(value.m << value.e) if value.e >= 0 else Fraction(value.m, 1 << -value.e)


def nearest(value):
    value = Fraction(value)
    magnitude = (2 * abs(value.numerator) + value.denominator) // (2 * value.denominator)
    return -magnitude if value < 0 else magnitude


def quantize(value, bits):
    maximum = (1 << bits) - 1
    return min(maximum, max(0, nearest(value * maximum)))


def output(color, target):
    widths = (8, 8, 8, 8) if target == 'RGBA8' else (5, 6, 5)
    return tuple(quantize(Fraction(c, 255), bits) for c, bits in zip(color, widths))


def blend(source, destination, source_factor, destination_factor, target):
    """UNORM8 inputs, exact two-product sum, one rounding to target codes."""
    def factor(name, c):
        values = (0, 255, source[c], 255 - source[c], destination[c],
                  255 - destination[c], source[3], 255 - source[3], destination[3],
                  255 - destination[3], 255 if c == 3 else min(source[3], 255 - destination[3]))
        return values[FACTORS.index(name)]

    widths = (8, 8, 8, 8) if target == 'RGBA8' else (5, 6, 5)
    return tuple(quantize(Fraction(source[c] * factor(source_factor, c)
                                   + destination[c] * factor(destination_factor, c), 255 * 255),
                          bits) for c, bits in enumerate(widths))


def fog(color, value, fog_rgb):
    return fog_q12(color, nearest(min(Fraction(1), max(Fraction(0), value)) * 4096), fog_rgb)


def fog_q12(color, f, fog_rgb):
    """Q12 fog factor f in [0,4096]."""
    return (*(nearest(Fraction(f * c + (4096 - f) * k, 4096))
              for c, k in zip(color[:3], fog_rgb)), color[3])


def coverage_alpha(alpha, coverage):
    return nearest(alpha * coverage)


def depth(value, gx, gy, factor, units, bits):
    """PolygonOffset joins normalized Z before the sole depth rounding."""
    return quantize(value + max(abs(gx), abs(gy)) * factor
                    + Fraction(units) / ((1 << bits) - 1), bits)


def compare(function, source, destination):
    return (False, source < destination, source == destination, source <= destination,
            source > destination, source != destination, source >= destination,
            True)[COMPARES.index(function)]


def stencil(operation, stored, reference, mask):
    value = (stored, 0, reference, min(255, stored + 1), max(0, stored - 1),
             stored ^ 255)[STENCIL_OPS.index(operation)]
    return (stored & (mask ^ 255)) | (value & mask)


def logic(operation, source, destination, bits):
    values = (0, source & destination, source & ~destination, source,
              ~source & destination, destination, source ^ destination, source | destination,
              ~(source | destination), ~(source ^ destination), ~destination,
              source | ~destination, ~source, ~source | destination,
              ~(source & destination), (1 << bits) - 1)
    return values[LOGIC_OPS.index(operation)] & ((1 << bits) - 1)


def rgb565_to_rgba8(value):
    r, g, b = value >> 11, (value >> 5) & 63, value & 31
    return ((r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2), 255)


def destination_rgba8(color, target):
    """Missing framebuffer alpha is one (Da=1), including BlendFunc inputs."""
    if target == 'RGB565':
        r, g, b = color
        return ((r << 3) | (r >> 2), (g << 2) | (g >> 4), (b << 3) | (b >> 2), 255)
    return tuple(color)


@dataclass(frozen=True)
class Pixel:
    color: tuple
    depth: int
    stencil: int


@dataclass(frozen=True)
class State:
    target: str = 'RGBA8'
    alpha_enabled: bool = False
    alpha_func: str = 'ALWAYS'
    alpha_ref: int = 0
    stencil_enabled: bool = False
    stencil_func: str = 'ALWAYS'
    stencil_ref: int = 0
    stencil_read_mask: int = 255
    stencil_write_mask: int = 255
    sfail: str = 'KEEP'
    zfail: str = 'KEEP'
    zpass: str = 'KEEP'
    depth_enabled: bool = False
    depth_func: str = 'LESS'
    depth_write: bool = True
    logic_enabled: bool = False
    logic_op: str = 'COPY'
    color_mask: tuple = (True, True, True, True)


def fragment(stored, state, alpha, depth, source_color, blended_color):
    """One RMW; feed the returned Pixel into the next fragment for serial order.

    alpha is the post-coverage UNORM8 input, before alpha test. blended_color is
    the externally evaluated/quantized blend output; logic bypasses it entirely.
    """
    if state.alpha_enabled and not compare(state.alpha_func, alpha, state.alpha_ref):
        return stored

    def updated(operation):
        return (stencil(operation, stored.stencil, state.stencil_ref, state.stencil_write_mask)
                if state.stencil_enabled else stored.stencil)

    if state.stencil_enabled and not compare(
            state.stencil_func, state.stencil_ref & state.stencil_read_mask,
            stored.stencil & state.stencil_read_mask):
        return Pixel(stored.color, stored.depth, updated(state.sfail))
    if state.depth_enabled and not compare(state.depth_func, depth, stored.depth):
        return Pixel(stored.color, stored.depth, updated(state.zfail))
    widths = {'RGBA8': (8, 8, 8, 8), 'RGB565': (5, 6, 5)}[state.target]
    color = (tuple(logic(state.logic_op, s, d, bits)
                   for s, d, bits in zip(source_color, stored.color, widths))
             if state.logic_enabled else blended_color)
    color = tuple(new if write else old
                  for new, old, write in zip(color, stored.color, state.color_mask))
    return Pixel(color, depth if state.depth_enabled and state.depth_write else stored.depth,
                 updated(state.zpass))
