"""Eight compares, six stencil operations/three paths, masks and sixteen logic ops."""
import random
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / 'tools'))
from gpu.model.v2 import pixel


def vectors(path):
    rng = random.Random(80061129)
    lines = []
    for af in range(8):
        for sf in range(8):
            for df in range(8):
                for operation in range(6):
                    for k in range(8):
                        a, ar = rng.choice(((0, 0), (0, 1), (127, 128), (255, 255)))
                        z, stored_z = rng.choice(((0, 0), (1, 2), (65535, 1), (0xffffff, 1)))
                        stored_s = (0, 1, 254, 255)[k & 3]
                        reference_s = rng.choice((0, 1, 254, 255))
                        read_mask = (0, 255, 0x55, 0xaa)[k & 3]
                        write_mask = (0, 255, 0xaa, 0x55)[(k >> 1) & 3]
                        ae, se, de, dm = (k != 0, k != 1, k != 2, k != 3)
                        logic = len(lines) & 15
                        flags = (ae << 11 | se << 14 | de << 12 | dm << 13 |
                                 af << 22 | df << 25 | logic << 28)
                        sw = (sf | reference_s << 3 | read_mask << 11 | write_mask << 19 |
                              operation << 27)
                        ops = operation | operation << 3
                        source = rng.getrandbits(32)
                        destination = rng.getrandbits(32)
                        state = pixel.State(alpha_enabled=ae, alpha_func=pixel.COMPARES[af],
                            alpha_ref=ar, stencil_enabled=se, stencil_func=pixel.COMPARES[sf],
                            stencil_ref=reference_s, stencil_read_mask=read_mask,
                            stencil_write_mask=write_mask, sfail=pixel.STENCIL_OPS[operation],
                            zfail=pixel.STENCIL_OPS[operation], zpass=pixel.STENCIL_OPS[operation],
                            depth_enabled=de, depth_func=pixel.COMPARES[df], depth_write=dm)
                        result = pixel.fragment(pixel.Pixel((0, 0, 0, 0), stored_z, stored_s),
                                                state, a, z, (1, 2, 3, 4), (1, 2, 3, 4))
                        passed = result.color == (1, 2, 3, 4)
                        logic_result = pixel.logic(pixel.LOGIC_OPS[logic], source,
                                                   destination, 32)
                        fields = (a, z, stored_z, stored_s, flags, ar, sw, ops, source,
                                  destination, passed, result.depth, result.stencil, logic_result)
                        lines.append(' '.join(f'{v:x}' for v in fields))
    path.write_text('\n'.join(lines) + '\n')
    return len(lines)
