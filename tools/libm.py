#!/usr/bin/env python3
"""libm.py - what the C library of this computer gives for tests/libm_unittest.pas.

    tools/libm.py              prints the numbers of kExpected

Each is the CRC-32 of 20,000 results. They are for glibc 2.39, with which the
pictures of the other tests are made; a later one rounds some of them better.
Copyright (c) 2026 telperion2025. BSD licence, see LICENSE.
"""
import ctypes, struct, zlib

NAMES = 'sinf cosf tanf acosf atanf atan2f logf powf cbrtf log2f'.split()
library = ctypes.CDLL('libm.so.6')


def arguments():
    """as in the test: half of them any bits, half of a common size"""
    state = 88172645463325252
    for i in range(20000):
        pair = []
        for low, size in ((0x38000000, 0x0C000000), (0x3A000000, 0x08000000)):
            state ^= state << 13 & 2 ** 64 - 1
            state ^= state >> 7
            state ^= state << 17 & 2 ** 64 - 1
            bits = state >> 20 & 0xFFFFFFFF
            pair.append(bits if i % 2 == 0 else (low + bits % size) | (bits >> 31) << 31)
        yield [struct.unpack('<f', struct.pack('<I', bits))[0] for bits in pair]


for name in NAMES:
    count = 2 if name in ('atan2f', 'powf') else 1
    function = getattr(library, name)
    function.restype, function.argtypes = ctypes.c_float, [ctypes.c_float] * count
    crc = 0
    for pair in arguments():
        result = function(*pair[:count])
        crc = zlib.crc32(struct.pack('<f', 0 if result != result else result), crc)
    print(name, '%08X' % crc)
