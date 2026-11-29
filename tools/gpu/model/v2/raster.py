"""raster.py — GPU v2 §2.7 exact Q4 triangle coverage.
Integer pixel centers and half-open top-left edges; no clock domain.
"""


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
