"""check_vectors.py — gpu-v2 v0.44 §2.11, RC06–RC08; host, no clock domain.
Check generated fixture counts and selected hand-calculated external pixel fields.
This does not instantiate or execute RTL.
"""
from rect_vectors import ROOT, generate


def main():
    output = ROOT / 'build/grt/rect_package'
    generate(output)
    lines = iter((output / 'vectors.txt').read_text().splitlines())
    jobs, count = map(int, next(lines).split())
    assert (jobs, count) == (15, 62)
    tasks = [tuple(int(v, 16) for v in next(lines).split()) for _ in range(jobs)]
    assert [j[7] for j in tasks[-2:]] == [1, 2]
    groups = []
    for _ in range(count):
        kind, address, size = (int(v, 16) for v in next(lines).split())
        pixels = [tuple(int(v, 16) for v in next(lines).split()) for _ in range(size)]
        assert len({p[:2] for p in pixels}) == size
        for p in pixels:
            assert len(p) == 8
            assert 0 <= p[0] < 64 and 0 <= p[1] < 64
            assert 0 <= p[2] < 1 << 24
            assert all(0 <= v < 1 << 32 for v in p[3:6])
            assert 0 <= p[6] <= 4096 and p[7] == 255
        groups.append((kind, address, pixels))
    assert list(lines) == []
    assert sum(len(g[2]) for g in groups) == 8880
    assert sum(g[0] == 3 for g in groups) == 14
    # 5x5 odd-start rectangle: D16/D24 half ties, PRIMARY already quantized, fog=1.
    for index, z in ((1, 32768), (6, 8388608)):
        assert {p[:2] for p in groups[index][2]} == {
            (x, y) for y in range(3, 8) for x in range(1, 6)}
        assert all(p[2:] == (z, 0x7f39a6e1, 0, 0, 4096, 255) for p in groups[index][2])
    assert groups[2][2] == [(0, 0, 0, 0x10203040, 0, 0, 0, 255)]
    assert groups[7][2] == groups[2][2]
    for index, z in ((3, 65535), (8, 16777215)):
        assert {p[:2] for p in groups[index][2]} == {(1, 0), (2, 0), (1, 1), (2, 1)}
        assert all(p[2:] == (z, 0xfedcba98, 0, 0, 1234, 255) for p in groups[index][2])
    assert [len(groups[i][2]) for i in (11, 14, 17, 20)] == [1, 6, 2, 12]
    # At (1,1), s=-1/4, t=2+3/4: nearest repeat selects image texel (7,2).
    assert groups[23][2][0] == (1, 1, 32768, 0x7f39a6e1, 0x32c6acea, 0, 0, 255)
    # Discard removes negative s/t before filtering. At (2,3), s=t=0;
    # bilinear repeat averages (7,7),(0,7),(7,0),(0,0), with equal weights.
    assert groups[26][2][0] == (2, 3, 8388608, 0x7f39a6e1, 0x524b4648, 0, 3073, 255)
    assert len(groups[26][2]) == 158
    assert all(p[4] != 0 and p[5] != 0 for p in groups[29][2])
    # Exact ordering is controls/primitive boundaries; the bench permits legal lane splitting.
    mixed_kinds = [1, 0, 0, 2, 1, 0, 1, 0, 1, 0, 3]
    assert [g[0] for g in groups[31:42]] == mixed_kinds
    assert [g[0] for g in groups[42:53]] == mixed_kinds
    assert [p[4] for p in groups[33][2]] != [p[4] for p in groups[44][2]]
    for index in (57, 60):
        assert {p[:2] for p in groups[index][2]} == {
            (x, y) for y in range(64) for x in range(64)}
    assert len((output / 'memory.hex').read_text().splitlines()) == 32768
    print('PASS fixture checks: 15 jobs, 62 groups, 8880 pixels; constants/filter/order/full-tile')


if __name__ == '__main__':
    main()
