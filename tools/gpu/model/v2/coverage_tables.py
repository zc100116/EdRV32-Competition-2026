"""coverage_tables.py — GPU v2 §2.7 width-one angular-mean coverage tables.
Standard-library midpoint integration and polygon clipping; no clock domain.
Run this file to print the two 64-entry UNORM8 constant tables.
"""
import math


def disk_area(x, y):
    lo, hi = max(-0.5, x - 0.5), min(0.5, x + 0.5)
    step = (hi - lo) / 1024
    total = 0.0
    for i in range(1024):
        xx = lo + (i + 0.5) * step
        half = math.sqrt(0.25 - (xx - x) ** 2)
        total += max(0.0, min(0.5, y + half) - max(-0.5, y - half))
    return total * step


def strip_area(nx, ny, distance):
    points = [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)]
    for sign, bound in ((1, distance + 0.5), (-1, 0.5 - distance)):
        result = []
        a = points[-1]
        da = bound - sign * (nx * a[0] + ny * a[1])
        for b in points:
            db = bound - sign * (nx * b[0] + ny * b[1])
            if (da >= 0) != (db >= 0):
                t = da / (da - db)
                result.append((a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1])))
            if db >= 0:
                result.append(b)
            a, da = b, db
        points = result
    return abs(sum(a[0] * b[1] - a[1] * b[0]
                   for a, b in zip(points, points[1:] + points[:1]))) * 0.5


def generate():
    angles = [(math.cos((i + 0.5) * math.pi / 4096),
               math.sin((i + 0.5) * math.pi / 4096)) for i in range(1024)]
    tables = []
    for area in (lambda x, y, r: disk_area(r * x, r * y), strip_area):
        values = []
        for k in range(64):
            radius = math.sqrt(k) / 8
            average = sum(area(x, y, radius) for x, y in angles) / 1024
            values.append(math.floor(255 * average + 0.5))
        tables.append(tuple(values))
    return tuple(tables)


TP = (
    200, 184, 173, 164, 156, 149, 142, 136, 131, 125, 120, 116, 111, 107, 103, 99,
    95, 92, 88, 85, 82, 78, 75, 73, 70, 67, 64, 62, 59, 57, 54, 52,
    50, 48, 46, 44, 42, 40, 38, 36, 34, 32, 31, 29, 27, 26, 24, 23,
    21, 20, 19, 18, 16, 15, 14, 13, 12, 11, 10, 9, 8, 7, 6, 6,
)
TL = (
    240, 225, 214, 205, 197, 189, 182, 175, 169, 163, 157, 152, 147, 142, 137, 132,
    128, 123, 119, 115, 111, 107, 103, 99, 96, 92, 89, 85, 82, 79, 76, 73,
    70, 67, 64, 61, 58, 56, 53, 51, 48, 46, 44, 41, 39, 37, 35, 33,
    31, 29, 27, 25, 24, 22, 20, 19, 17, 16, 14, 13, 12, 11, 9, 8,
)


if __name__ == '__main__':
    for name, values in zip(('TP', 'TL'), generate()):
        print(name + ' = (')
        for i in range(0, 64, 16):
            print('    ' + ', '.join(map(str, values[i:i + 16])) + ',')
        print(')')
