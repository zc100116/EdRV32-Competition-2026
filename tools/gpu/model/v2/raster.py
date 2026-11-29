"""raster.py — GPU v2 §2.7 exact Q4 triangle/diamond/point coverage.
Symbolic ES endpoint perturbation and squared-distance lookup; no clock domain.
"""
from . import fp32
from .sfu import sfu
from .coverage_tables import TP, TL


def edge(a, b, p):
    return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])


def top_left(a, b):
    return b[1] < a[1] or (b[1] == a[1] and b[0] > a[0])


def positive(vertices):
    a, b, c = vertices
    return (a, c, b) if edge(a, b, c) < 0 else (a, b, c)


def covered(vertices, x, y):
    a, b, c = positive(vertices)
    if edge(a, b, c) == 0:
        return False
    p = (16 * x + 8, 16 * y + 8)
    for v, w in ((a, b), (b, c), (c, a)):
        q = edge(v, w, p)
        if q < 0 or (q == 0 and not top_left(v, w)):
            return False
    return True


def parameter_compare(a, b):
    for x, y in zip(a[0], b[0]):
        d = x * b[1] - y * a[1]
        if d:
            return 1 if d > 0 else -1
    return 0


def diamond(a, b, x, y):
    """Slab intersection in R(epsilon), internal perturbation (-e,+e²)."""
    lo, hi = ((0, 0, 0), 1), ((1, 0, 0), 1)
    end_inside = True
    for sign in (1, -1):
        start, end = a[0] + sign * a[1], b[0] + sign * b[1]
        center = 16 * x + 8 + sign * (16 * y + 8)
        lower, upper = (center - 8, 1, -sign), (center + 8, 1, -sign)
        end_inside &= lower < (end, 0, 0) < upper
        delta = end - start
        if delta == 0:
            if not lower < (start, 0, 0) < upper:
                return False
            continue
        p = ((lower[0] - start, 1, -sign), delta)
        q = ((upper[0] - start, 1, -sign), delta)
        if delta < 0:
            p, q = ((tuple(-v for v in q[0]), -delta),
                    (tuple(-v for v in p[0]), -delta))
        if parameter_compare(p, lo) > 0:
            lo = p
        if parameter_compare(q, hi) < 0:
            hi = q
    return not end_inside and parameter_compare(lo, hi) < 0


def major_positions(vertices):
    a, b = vertices
    delta = (b[0] - a[0], b[1] - a[1])
    axis = 0 if abs(delta[0]) >= abs(delta[1]) else 1
    positions = set()
    if delta == (0, 0):
        return axis, positions
    other = 1 - axis
    for m in range(min(a[axis], b[axis]) // 16 - 1,
                   max(a[axis], b[axis]) // 16 + 2):
        n = (a[other] * delta[axis] + (16 * m + 8 - a[axis]) * delta[other])
        minor = (n // delta[axis]) // 16
        for k in range(minor - 2, minor + 3):
            x, y = (m, k) if axis == 0 else (k, m)
            if diamond(a, b, x, y):
                positions.add(m)
    return axis, positions


def coverage(vertices, flags):
    if len(vertices) == 3:
        return lambda x, y: 255 if covered(vertices, x, y) else 0
    a = vertices[0]
    if len(vertices) == 1:
        def point(x, y):
            if not flags & 2:
                return 255 if (x, y) == (a[0] // 16, a[1] // 16) else 0
            q = (16 * x + 8 - a[0]) ** 2 + (16 * y + 8 - a[1]) ** 2
            return TP[q >> 2] if q < 256 else 0
        return point
    b = vertices[1]
    axis, positions = major_positions(vertices)
    squared = (b[0] - a[0]) ** 2 + (b[1] - a[1]) ** 2
    reciprocal = sfu('RCP', fp32.pack(squared, -8)) if squared and flags & 4 else 0

    def line(x, y):
        if (x, y)[axis] not in positions:
            return 0
        if not flags & 4:
            return 255 if diamond(a, b, x, y) else 0
        e = fp32.pack(edge(a, b, (16 * x + 8, 16 * y + 8)), -8)
        d2 = fp32.mul(fp32.mul(e, e), reciprocal)
        if d2 >= 0x3f800000:
            return 0
        m, power = fp32.finite(d2)
        j = m << (power + 6) if power + 6 >= 0 else m >> (-power - 6)
        return TL[j]
    return line
