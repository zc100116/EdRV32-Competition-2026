"""Mathematical four-way set/tag division, not a copy of the reciprocal implementation."""


def generate(path):
    addresses = [(high << 14) | (((high*37+19) & 255) << 6) | (high & 63)
                 for high in range(1 << 18)]
    addresses += [0, 63, 64, 16383, 16384, 32767, 32768, 49151, 49152,
                  0xffffffc0, 0xffffffff]
    with path.open('w') as output:
        output.write(f'{len(addresses)}\n')
        for address in addresses:
            expected = []
            for kib in (64, 128, 192):
                sets = kib*1024 // (64*4)
                tag, index = divmod(address // 64, sets)
                expected.append((tag << 10) | index)
            output.write(f'{address:x} '+' '.join(f'{word:x}' for word in expected)+'\n')
