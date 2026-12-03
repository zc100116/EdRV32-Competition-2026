"""RC09: affine coordinates before texture addressing, plus ordered pair payloads."""
MASK33 = (1 << 33) - 1


def generate(path):
    cases = []
    for units in range(4):
        for scenario in range(5):
            x0, y0, x1, y1 = [(0, 0, 7, 2), (3, 5, 8, 7), (63, 63, 63, 63),
                              (1, 1, 6, 3), (0, 2, 5, 4)][scenario]
            start = [(1 << 16, 2 << 16), (-(1 << 16), 3 << 16),
                     ((1 << 32) - 100000, -(1 << 32) + 100000),
                     (-(1 << 16), -(1 << 16)), (20 << 16, 20 << 16)][scenario]
            deriv = [(65536, -8192, 16384, 32768), (-32768, 65536, 8192, -16384)]
            coords = [start, (start[1], start[0])]
            discard = scenario >= 3
            fog = 0xabc if scenario & 1 else 0
            primary, z = 0x87654321, 0x123456
            head = 6 | x0 << 3 | y0 << 9 | x1 << 15 | y1 << 21
            head |= z << 27 | primary << 51 | 0xabc << 83 | int(discard) << 96
            jobs = []
            for u in range(2):
                fields = (*coords[u], *deriv[u], 0x100 + u)
                word = head if u == 0 else 7
                for val, shift, width in zip(fields, (97, 130, 163, 195, 227, 259, 291),
                                             (33, 33, 32, 32, 32, 32, 13)):
                    word |= (val & ((1 << width) - 1)) << shift
                jobs.append(word)
            requests, payloads = [], []
            xa = x0 & ~1
            for y in range(y0, y1 + 1):
                for x in range(xa, x1 + 1, 2):
                    pair = []
                    for u in range(2):
                        s, t = coords[u]
                        dxs, dxt, dys, dyt = deriv[u]
                        pair.append([(s + (px - xa) * dxs + (y - y0) * dys,
                                      t + (px - xa) * dxt + (y - y0) * dyt)
                                     for px in (x, x + 1)])
                    mask = sum((1 << lane) for lane in range(2)
                               if x0 <= x + lane <= x1 and
                               (not discard or all(0 <= q < 8 << 16 for q in pair[0][lane])))
                    if not mask:
                        continue
                    pix = z | primary << 24 | fog << 56
                    payloads.append((1 << 294) | (y & 1) << 295 | pix << 18 | pix << 87 |
                                    units << 16 | mask << 12 | (y >> 1) << 7 | (x >> 1) << 2)
                    for u in range(2):
                        if units & (1 << u):
                            s0, t0 = pair[u][0]
                            s1, t1 = pair[u][1]
                            requests.append((s0 & MASK33) | (t0 & MASK33) << 33 |
                                            (s1 & MASK33) << 66 | (t1 & MASK33) << 99 |
                                            (0x100 + u) << 132 | u << 145)
            cases.append([units, scenario & 1, len(requests), len(payloads), *jobs,
                          *requests, *payloads])
    path.write_text(str(len(cases)) + '\n' + '\n'.join(
        ' '.join(f'{v:x}' for v in case) for case in cases) + '\n')
    return len(cases)
