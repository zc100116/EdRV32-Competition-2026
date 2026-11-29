"""binner.py — GPU v2 §2.3/2.5 tile lists; no clock domain.
Each frame owns its tail blocks and most recent pixel state per tile.
Full blocks are written once, after allocating their successor.
"""
import struct
from dataclasses import dataclass, field


def entry(kind, addresses, provoking=0):
    words = [address // 32 for address in addresses] + [0] * (3 - len(addresses))
    words[0] |= kind << 27 | provoking << 30
    return tuple(words)


@dataclass
class Tile:
    address: int
    items: list = field(default_factory=list)
    pixel_address: object = None


class Binner:
    def __init__(self, ddr, base, width, height):
        self.ddr = ddr
        self.columns = (width + 63) // 64
        count = self.columns * ((height + 63) // 64)
        self.tiles = [Tile(base + 64 * i) for i in range(count)]
        self.next_address = base + 64 * count

    def _write(self, tile, successor):
        words = [word for item in tile.items for word in item]
        words += [0] * (15 - len(words))
        words.append(successor // 64 | len(tile.items) << 26)
        self.ddr.write(tile.address, struct.pack('<16I', *words))

    def append(self, index, item):
        tile = self.tiles[index]
        if len(tile.items) == 5:
            successor = self.next_address
            self.next_address += 64
            self._write(tile, successor)
            tile.address = successor
            tile.items = []
        tile.items.append(item)

    def primitive(self, index, pixel_address, item):
        tile = self.tiles[index]
        if tile.pixel_address != pixel_address:
            self.append(index, entry(3, [pixel_address]))
            tile.pixel_address = pixel_address
        self.append(index, item)

    def seal(self):
        for tile in self.tiles:
            self._write(tile, 0)
