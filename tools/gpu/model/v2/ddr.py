# Spec: gpu-v2 2.2, 2.3; Clock: none (functional model).
# Sparse little-endian DDR image shared by the geometry and pixel models.
# Unwritten bytes read as 0; addresses are 32-bit physical byte addresses.

PAGE = 4096


class Ddr:
    def __init__(self):
        self.pages = {}

    def read(self, address, size):
        data = bytearray()
        while size:
            page, offset = divmod(address, PAGE)
            count = min(size, PAGE - offset)
            block = self.pages.get(page)
            data += block[offset:offset + count] if block else bytes(count)
            address += count
            size -= count
        return bytes(data)

    def write(self, address, data):
        data = bytes(data)
        while data:
            page, offset = divmod(address, PAGE)
            count = min(len(data), PAGE - offset)
            block = self.pages.setdefault(page, bytearray(PAGE))
            block[offset:offset + count] = data[:count]
            address += count
            data = data[count:]

    def read32(self, address):
        return int.from_bytes(self.read(address, 4), 'little')

    def write32(self, address, value):
        self.write(address, value.to_bytes(4, 'little'))
