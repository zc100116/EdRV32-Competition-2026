"""selftest_points_lines.py — GPU v2 §2.7 point/line acceptance.
Independent rational diamond clipping, hand coverage and texture expectations.
Standard library only; no clock domain.
"""
from fractions import Fraction as F
from itertools import product
from . import raster
from .selftest_tile import Scene


LINE_CASES = (
    ('horizontal', (8, 8), (120, 8)),
    ('vertical', (8, 8), (8, 120)),
    ('diagonal', (8, 8), (120, 120)),
    ('negative_diagonal', (8, 120), (120, 8)),
    ('near_horizontal', (8, 8), (120, 9)),
    ('near_vertical', (8, 8), (9, 120)),
    ('diamond_boundary', (0, 0), (128, 0)),
    ('boundary_end', (8, 8), (64, 8)),
    ('short', (15, 15), (17, 17)),
    ('target_edge', (-16, 24), (160, 40)),
    ('degenerate', (8, 8), (8, 8)),
)


def reference_diamond(a, b, x, y):
    # Explicit rational perturbation, independent four-half-plane clipping.
    epsilon = F(1, 1 << 40)
    a = (a[0] - epsilon, a[1] + epsilon ** 2)
    b = (b[0] - epsilon, b[1] + epsilon ** 2)
    center = (16 * x + 8, 16 * y + 8)
    if abs(b[0] - center[0]) + abs(b[1] - center[1]) < 8:
        return False
    low, high = F(0), F(1)
    for nx, ny in product((-1, 1), repeat=2):
        da = 8 - nx * (a[0] - center[0]) - ny * (a[1] - center[1])
        db = 8 - nx * (b[0] - center[0]) - ny * (b[1] - center[1])
        if da <= 0 and db <= 0:
            return False
        if da <= 0:
            low = max(low, da / (da - db))
        if db <= 0:
            high = min(high, da / (da - db))
    return low < high


def test_diamonds():
    count = 0
    for name, a, b in LINE_CASES:
        for reverse in (False, True):
            aa, bb = (b, a) if reverse else (a, b)
            covered = raster.coverage((aa, bb), 0)
            for y, x in product(range(-2, 11), repeat=2):
                expected = 255 if reference_diamond(aa, bb, x, y) else 0
                assert covered(x, y) == expected, (name, reverse, x, y)
            count += 1
    hand = (((8, 8), (56, 8), {(0, 0), (1, 0), (2, 0)}),
            ((8, 8), (8, 56), {(0, 0), (0, 1), (0, 2)}),
            ((8, 8), (56, 56), {(0, 0), (1, 1), (2, 2)}),
            ((0, 0), (64, 0), {(x, 0) for x in range(4)}))
    for a, b, expected in hand:
        actual = {(x, y) for y, x in product(range(-1, 5), repeat=2)
                  if raster.diamond(a, b, x, y)}
        assert actual == expected, (a, b, actual)
        count += 1
    # d²=.25 -> TL[16]=128; exactly |d|=1 is excluded before lookup.
    smooth = raster.coverage(((8, 16), (136, 16)), 4)
    assert [smooth(2, y) for y in (-1, 0, 1, 2)] == [0, 128, 128, 0]
    smooth = raster.coverage(((8, 8), (136, 8)), 4)
    assert [smooth(2, y) for y in (-1, 0, 1)] == [0, 240, 0]
    assert smooth(8, 0) == 0  # terminal diamond's entire major position is omitted
    count += 2
    return count


def test_render():
    count = 0
    for (name, a, b), smooth, reverse, scissor in product(
            LINE_CASES, (False, True), (False, True), (False, True)):
        a, b = (b, a) if reverse else (a, b)
        s = Scene(10, 10)
        v = [s.vertex(i, *p) for i, p in enumerate((a, b))]
        s.set_state(int(smooth) << 2 | int(scissor),
                    modify={1: 2 | 1 << 12, 2: 4 | 5 << 12})
        s.list(0, [s.item(3, s.state), s.item(1, *v)])
        s.render()
        # Aliased expected masks come from four rational half planes.
        if not smooth:
            for y, x in product(range(10), repeat=2):
                active = reference_diamond(a, b, x, y)
                active &= not scissor or 2 <= x < 6 and 1 <= y < 6
                assert s.read(x, y)[0] == ((255, 0, 0, 255) if active else (0,) * 4)
        count += 1
    # Point center/boundary and smooth q=0, q=128 hand values.
    for p, smooth in product(((8, 8), (16, 16), (0, 0), (-1, 8)), (False, True)):
        s = Scene(3, 3)
        v = s.vertex(0, *p)
        s.set_state(int(smooth) << 1)
        s.list(0, [s.item(3, s.state), s.item(2, v)])
        s.render()
        for y, x in product(range(3), repeat=2):
            if smooth:
                q = (16*x+8-p[0])**2 + (16*y+8-p[1])**2
                alpha = 200 if q == 0 else 50 if q == 128 else None
                if alpha is None:
                    continue
            else:
                alpha = 255 if (x, y) == (p[0]//16, p[1]//16) else 0
            assert s.read(x, y)[0] == ((255, 0, 0, alpha) if alpha else (0,) * 4)
        count += 1
    # Half-open strip and closed loop: stencil increments once on shared vertices.
    for closed, smooth in product((False, True), repeat=2):
        s = Scene()
        points = ((8, 8), (56, 8), (56, 56), (8, 56))
        vertices = [s.vertex(i, *p) for i, p in enumerate(points)]
        pairs = list(zip(vertices, vertices[1:] + vertices[:1]))[:4 if closed else 3]
        s.set_state(1 << 14 | int(smooth) << 2, modify={7: 3 << 3})
        s.list(0, [s.item(3, s.state)] + [s.item(1, *pair) for pair in pairs])
        s.render()
        for x, y in ((3, 0), (3, 3), (0, 3))[:3 if closed else 2]:
            assert s.read(x, y)[2] == 1
        count += 1
    # Both tile axes, target edge, and scissor exercise exact source relocation.
    for point, smooth, scissor in product((False, True), repeat=3):
        s = Scene(66, 66)
        positions = ((1024, 1024),) if point else ((1000, 1000), (1064, 1048))
        vertices = [s.vertex(i, *p) for i, p in enumerate(positions)]
        s.set_state(int(smooth) << (1 if point else 2) | int(scissor),
                    modify={1: 63 | 63 << 12, 2: 2 | 2 << 12})
        for i in range(4):
            s.list(i, [s.item(3, s.state), s.item(2 if point else 1, *vertices)])
        s.render()
        if point and smooth:
            assert s.read(63, 63)[0][3] == 50
            assert s.read(64, 64)[0][3] == 50
        count += 1
    return count


def test_interpolation_texture():
    count = 0
    for flat, smooth in product((False, True), repeat=2):
        s = Scene(10, 3)
        a = s.vertex(0, 8, 24, color=(F(1, 16), 0, 0, 1), z=F(1, 16))
        b = s.vertex(1, 136, 24, color=(F(13, 16), 0, 0, 1), z=F(13, 16))
        s.set_state(int(flat) << 7 | int(smooth) << 2 | 1 << 12 | 1 << 13 | 7 << 25)
        s.list(0, [s.item(3, s.state), s.item(1, a, b)])
        s.render()
        for x in range(8):
            assert s.read(x, 1)[0][0] == (207 if flat else (255*(2+3*x)+16)//32)
            assert s.read(x, 1)[1] == (65535*(2+3*x)+16)//32
            assert s.read(x, 1)[0][3] == (240 if smooth else 255)
        count += 1
    for point, replacements in product((False, True), range(4)):
        s = Scene(10, 3)
        colors = ((11, 22, 33, 255), (44, 55, 66, 255),
                  (77, 88, 99, 255), (111, 122, 133, 255))
        for x, color in enumerate(colors):
            s.ddr.write(0x40000+4*x, bytes(color))
        a = s.vertex(0, 8, 24, stq=((0, 0, 1), (F(3, 4), 0, 1)))
        b = s.vertex(1, 136, 24, stq=((1, 0, 2), (F(3, 4), 0, 1)))
        flags = 8 | replacements << 4 if point else 0
        tex = 1 | 4 << 4 | 2 << 7 | 3 << 25
        # Unit 1 is MODULATE, so its independent COORD_REPLACE is observable.
        s.set_state(flags, modify={8: tex, 9: 0x40000,
                                   12: tex & ~(7 << 25), 13: 0x40000})
        s.list(0, [s.item(3, s.state), s.item(2, a) if point else s.item(1, a, b)])
        s.render()
        for x in range(1 if point else 8):
            i0 = 2 if point and replacements & 1 else 0 if point else (4*x)//(8+x)
            i1 = 2 if point and replacements & 2 else 3
            expected = tuple((a*b+127)//255 for a, b in zip(colors[i0], colors[i1]))
            assert s.read(x, 1)[0] == expected, (point, replacements, x, s.read(x, 1), expected)
        count += 1
    return count


def main():
    counts = {'diamond_hand_rational': test_diamonds(), 'render': test_render(),
              'interpolation_texture': test_interpolation_texture()}
    print('PASS points/lines', counts)
    return counts


if __name__ == '__main__':
    main()
