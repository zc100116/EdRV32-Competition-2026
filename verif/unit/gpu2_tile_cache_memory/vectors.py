"""Bitwise cache storage image oracle; line-layout classes are independent of tag identity."""
import random


def generate(path, kib):
    rng = random.Random(0x4ca4e+kib)
    sets = kib*1024 // (64*4)
    fills = [(index, way) for way in range(4) for index in range(sets)]
    fills += [(rng.randrange(sets), rng.randrange(4)) for _ in range(512)]
    image = {}
    tags = [[0]*4 for _ in range(sets)]
    pointers = [0]*sets

    def queries(output, count):
        for index in range(count):
            read_set = read_way = read_word = expected_data = 0
            for port in range(8):
                bank, half = divmod(port, 2)
                if half == 0:
                    target = (index+bank*41) % sets
                    way = (index // sets+bank) % 4
                    word = (index // (4*sets)+bank) % 4
                else:
                    target, way, word = rng.randrange(sets), rng.randrange(4), rng.randrange(4)
                layout, words = image[target, way]
                # Reconstruct the original DDR word addressed by this physical bank/word.
                if layout:
                    ddr_word = ((word >> 1) << 3) | ((word & 1) << 2) | bank
                else:
                    ddr_word = ((word >> 1) << 3) | ((bank >> 1) << 2) | ((word & 1) << 1) | (bank & 1)
                read_set |= target << (port*10)
                read_way |= way << (port*2)
                read_word |= word << (port*2)
                expected_data |= words[ddr_word] << (port*32)
            a, b = index % sets, (index*37+13) % sets
            lookup_set = a | (b << 10)
            lookup_data = sum(word << (20*(copy*4+way))
                              for copy, target in enumerate((a, b))
                              for way, word in enumerate(tags[target]))
            fifo_set = (index*13+19) % sets
            output.write(' '.join(f'{value:x}' for value in
                                  (read_set, read_way, read_word, expected_data,
                                   lookup_set, lookup_data, fifo_set, pointers[fifo_set]))+'\n')

    with path.open('w') as output:
        output.write(f'{len(fills)} {sets*16} 512\n')
        for target, way in fills:
            layout = rng.randrange(2)
            words = [rng.getrandbits(32) for _ in range(16)]
            image[target, way] = layout, words
            tag = (1 << 19) | (layout << 18) | rng.getrandbits(18)
            tags[target][way] = tag
            pointers[target] = (way+1) % 4
            beats = [sum(word << (32*i) for i, word in enumerate(words[8*beat:8*beat+8]))
                     for beat in range(2)]
            output.write(f'{target:x} {way:x} {layout:x} {beats[0]:x} {beats[1]:x} {tag:x}\n')
        queries(output, sets*16)
        tags = [[0]*4 for _ in range(sets)]
        pointers = [0]*sets
        queries(output, 512)
