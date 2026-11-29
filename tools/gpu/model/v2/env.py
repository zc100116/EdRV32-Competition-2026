"""env.py — gpu-v2-spec §2.9 complete texture environment arithmetic.
Host integer RGBA8 model, no clock domain; base format is explicit metadata.
Complete expressions including scale round once, with exact half constants.
"""
from dataclasses import dataclass


FUNCTIONS = ('REPLACE', 'MODULATE', 'ADD', 'ADD_SIGNED', 'INTERPOLATE', 'SUBTRACT',
             'DOT3_RGB', 'DOT3_RGBA')
SOURCES = ('TEXTURE', 'CONSTANT', 'PRIMARY_COLOR', 'PREVIOUS')
OPERANDS = ('SRC_COLOR', 'ONE_MINUS_SRC_COLOR', 'SRC_ALPHA', 'ONE_MINUS_SRC_ALPHA')


def rounded(n, denominator=255):
    value = (2 * abs(n) + denominator) // (2 * denominator)
    return min(255, max(0, -value if n < 0 else value))


@dataclass(frozen=True)
class Combine:
    rgb_func: str = 'MODULATE'
    alpha_func: str = 'MODULATE'
    rgb_sources: tuple = ('TEXTURE', 'PREVIOUS', 'CONSTANT')
    alpha_sources: tuple = ('TEXTURE', 'PREVIOUS', 'CONSTANT')
    rgb_operands: tuple = ('SRC_COLOR', 'SRC_COLOR', 'SRC_ALPHA')
    alpha_operands: tuple = ('SRC_ALPHA', 'SRC_ALPHA', 'SRC_ALPHA')
    rgb_scale: int = 1
    alpha_scale: int = 1


def expression(function, a, scale):
    x, y, z = a
    numerator, denominator = {
        'REPLACE': (x, 1), 'MODULATE': (x * y, 255), 'ADD': (x + y, 1),
        'ADD_SIGNED': (2 * (x + y) - 255, 2),
        'INTERPOLATE': (x * z + y * (255 - z), 255), 'SUBTRACT': (x - y, 1),
    }[function]
    return rounded(numerator * scale, denominator)


def combine(previous, texture, primary, constant, state):
    sources = dict(zip(SOURCES, (texture, constant, primary, previous)))

    def operand(source, operation, channel):
        value = sources[source][3 if 'ALPHA' in operation else channel]
        return 255 - value if operation.startswith('ONE_MINUS') else value

    args = [tuple(operand(src, op, c) for c in range(3))
            for src, op in zip(state.rgb_sources, state.rgb_operands)]
    if state.rgb_func.startswith('DOT3'):
        dot = rounded(sum((2 * a - 255) * (2 * b - 255)
                          for a, b in zip(args[0], args[1])) * state.rgb_scale, 255)
        rgb = (dot,) * 3
    else:
        rgb = tuple(expression(state.rgb_func, tuple(a[c] for a in args), state.rgb_scale)
                    for c in range(3))
    if state.rgb_func == 'DOT3_RGBA':
        alpha = dot
    else:
        args = tuple(operand(src, op, 3)
                     for src, op in zip(state.alpha_sources, state.alpha_operands))
        alpha = expression(state.alpha_func, args, state.alpha_scale)
    return (*rgb, alpha)


def d(product):
    """v0.6 tools/gpu/model/arithmetic.py:d, adopted by v2 §2.9.

    For two UNORM8 operands this is exact nearest(product/255), no half ties.
    """
    temp = product + 128
    return (temp + (temp >> 8)) >> 8


def apply(previous, texture, base_format, mode, constant=(0, 0, 0, 0),
          primary=None, state=None):
    """Texture is format-expanded; COMBINE receives the original PRIMARY."""
    if mode == 'COMBINE':
        return combine(previous, texture, primary, constant, state)
    if mode == 'DECAL':
        color = {'RGB': lambda: texture[:3],
                 'RGBA': lambda: tuple(rounded(a * (255 - texture[3]) + b * texture[3])
                                      for a, b in zip(previous[:3], texture[:3]))}[base_format]()
        return (*color, previous[3])
    rgb = base_format in ('L', 'LA', 'RGB', 'RGBA')
    alpha = base_format in ('A', 'LA', 'RGBA')
    operations = {'REPLACE': lambda a, b: b, 'MODULATE': lambda a, b: d(a * b),
                  'ADD': lambda a, b: min(255, a + b)}
    if mode == 'BLEND':
        color = tuple(rounded(a * (255 - b) + k * b) if rgb else a
                      for a, b, k in zip(previous[:3], texture[:3], constant[:3]))
        return (*color, d(previous[3] * texture[3]) if alpha else previous[3])
    operation = operations[mode]
    color = tuple(operation(a, b) if rgb else a
                  for a, b in zip(previous[:3], texture[:3]))
    a = previous[3]
    if alpha:
        a = texture[3] if mode == 'REPLACE' else d(a * texture[3])
    return (*color, a)
