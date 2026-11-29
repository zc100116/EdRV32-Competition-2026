"""env.py — gpu-v2-spec §2.9: the uniquely specified legacy env subset.
Host integer RGBA8 model, no clock domain; base format is explicit metadata.
Other env arithmetic remains G2-11 study material, not selectable model modes.
"""


def d(product):
    """v0.6 tools/gpu/model/arithmetic.py:d, adopted by v2 §2.9.

    For two UNORM8 operands this is exact nearest(product/255), no half ties.
    """
    temp = product + 128
    return (temp + (temp >> 8)) >> 8


def apply(previous, texture, base_format, mode):
    """REPLACE/MODULATE/ADD; input texture has already been format-expanded."""
    rgb = base_format in ('L', 'LA', 'RGB', 'RGBA')
    alpha = base_format in ('A', 'LA', 'RGBA')
    operations = {'REPLACE': lambda a, b: b, 'MODULATE': lambda a, b: d(a * b),
                  'ADD': lambda a, b: min(255, a + b)}
    operation = operations[mode]
    color = tuple(operation(a, b) if rgb else a
                  for a, b in zip(previous[:3], texture[:3]))
    a = previous[3]
    if alpha:
        a = texture[3] if mode == 'REPLACE' else d(a * texture[3])
    return (*color, a)
