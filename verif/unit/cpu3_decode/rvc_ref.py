#!/usr/bin/env python3
# File: rvc_ref.py
# Spec: cpu-v3-testplan CW01; RISC-V unprivileged ISA, chapter "C".
# Description: Writes the expected RV32C expansion of every 16-bit encoding, as
# "<illegal> <instruction>" lines in encoding order 0x0000 to 0xffff.
# Clock domain: host tool.
"""Independent RV32C reference, written from the RISC-V C extension tables."""
import sys


def bits(value, high, low=None):
    low = high if low is None else low
    return value >> low & (1 << (high - low + 1)) - 1


def place(c, fields):
    """Assemble an immediate from (c_high, c_low, imm_low) source fields."""
    return sum(bits(c, high, low) << to for high, low, to in fields)


def sext(value, width):
    return value - (1 << width) if value >> (width - 1) & 1 else value


def itype(op, f3, rd, rs1, imm):
    return (imm & 0xfff) << 20 | rs1 << 15 | f3 << 12 | rd << 7 | op


def rtype(f7, f3, rd, rs1, rs2):
    return f7 << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | rd << 7 | 0x33


def stype(f3, rs1, rs2, imm):
    return bits(imm, 11, 5) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 | bits(imm, 4, 0) << 7 | 0x23


def jtype(rd, imm):
    return (bits(imm, 20) << 31 | bits(imm, 10, 1) << 21 | bits(imm, 11) << 20 |
            bits(imm, 19, 12) << 12 | rd << 7 | 0x6f)


def btype(f3, rs1, rs2, imm):
    return (bits(imm, 12) << 31 | bits(imm, 10, 5) << 25 | rs2 << 20 | rs1 << 15 | f3 << 12 |
            bits(imm, 4, 1) << 8 | bits(imm, 11) << 7 | 0x63)


def expand(c):
    """Return the 32-bit instruction, or None for a reserved or FP encoding."""
    op, f3 = bits(c, 1, 0), bits(c, 15, 13)
    rd, rs2 = bits(c, 11, 7), bits(c, 6, 2)
    rdq, rs1q = 8 + bits(c, 4, 2), 8 + bits(c, 9, 7)
    imm6 = sext(place(c, [(12, 12, 5), (6, 2, 0)]), 6)
    if op == 0:
        word = place(c, [(12, 10, 3), (6, 6, 2), (5, 5, 6)])
        if f3 == 0:
            imm = place(c, [(12, 11, 4), (10, 7, 6), (6, 6, 2), (5, 5, 3)])
            return itype(0x13, 0, rdq, 2, imm) if imm else None
        if f3 == 2:
            return itype(0x03, 2, rdq, rs1q, word)
        if f3 == 6:
            return stype(2, rs1q, rdq, word)
        return None
    if op == 1:
        jump = sext(place(c, [(12, 12, 11), (11, 11, 4), (10, 9, 8), (8, 8, 10), (7, 7, 6),
                              (6, 6, 7), (5, 3, 1), (2, 2, 5)]), 12)
        branch = sext(place(c, [(12, 12, 8), (11, 10, 3), (6, 5, 6), (4, 3, 1), (2, 2, 5)]), 9)
        if f3 == 0:
            return itype(0x13, 0, rd, rd, imm6)
        if f3 == 1:
            return jtype(1, jump)
        if f3 == 2:
            return itype(0x13, 0, rd, 0, imm6)
        if f3 == 3:
            if imm6 == 0:
                return None
            if rd == 2:
                imm = sext(place(c, [(12, 12, 9), (6, 6, 4), (5, 5, 6), (4, 3, 7), (2, 2, 5)]), 10)
                return itype(0x13, 0, 2, 2, imm)
            return (imm6 & 0xfffff) << 12 | rd << 7 | 0x37
        if f3 == 4:
            kind, shamt5 = bits(c, 11, 10), bits(c, 12)
            if kind < 2:
                # RV32 reserves shamt[5] = 1.
                return None if shamt5 else itype(0x13, 5, rs1q, rs1q, rs2 | kind << 10)
            if kind == 2:
                return itype(0x13, 7, rs1q, rs1q, imm6)
            if shamt5:
                return None
            f7, funct3 = [(0x20, 0), (0, 4), (0, 6), (0, 7)][bits(c, 6, 5)]
            return rtype(f7, funct3, rs1q, rs1q, rdq)
        if f3 == 5:
            return jtype(0, jump)
        return btype(f3 - 6, rs1q, 0, branch)
    if f3 == 0:
        return None if bits(c, 12) else itype(0x13, 1, rd, rd, rs2)
    if f3 == 2:
        imm = place(c, [(12, 12, 5), (6, 4, 2), (3, 2, 6)])
        return itype(0x03, 2, rd, 2, imm) if rd else None
    if f3 == 4:
        if rs2:
            return rtype(0, 0, rd, rd if bits(c, 12) else 0, rs2)
        if rd == 0:
            return 0x00100073 if bits(c, 12) else None
        return itype(0x67, 0, bits(c, 12), rd, 0)
    if f3 == 6:
        return stype(2, 2, rs2, place(c, [(12, 9, 2), (8, 7, 6)]))
    return None


def main():
    with open(sys.argv[1], 'w') as out:
        for c in range(1 << 16):
            word = expand(c) if c & 3 != 3 else 0
            out.write(f'{int(word is None)} {word or 0:08x}\n')


if __name__ == '__main__':
    main()
