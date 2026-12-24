#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-3.0-or-later
"""Generate a minimal CAVE multi-ROM bundle for the cave_kit CTest."""
import struct
import sys
from pathlib import Path

PROG_68K = [
    0x33FC, 0x7C00, 0x0050, 0x0002,
    0x33FC, 0x03E0, 0x0050, 0x0004,
    0x33FC, 0x001F, 0x0050, 0x0006,
    0x33FC, 0x0000, 0x0030, 0x0000,
    0x33FC, 0x0001, 0x0030, 0x0002,
    0x33FC, 0x0000, 0x0020, 0x0000,
    0x33FC, 0x0001, 0x0020, 0x0002,
    0x33FC, 0x0030, 0x0020, 0x0004,
    0x33FC, 0x0018, 0x0020, 0x0006,
    0x13FC, 0x0081, 0x0080, 0x0001,
    0x13FC, 0x0010, 0x0080, 0x0001,
    0x33FC, 0xCA7E, 0x0010, 0x0000,
    0x33FC, 0x0000, 0x0010, 0x0002,
    0x46FC, 0x2000, 0x4E72, 0x2000, 0x60FA,
]

def main():
    out = Path(sys.argv[1])
    out.parent.mkdir(parents=True, exist_ok=True)
    m68k = bytearray(512)
    struct.pack_into('>II', m68k, 0x00, 0x0010F000, 0x00000100)
    struct.pack_into('>I', m68k, 0x64, 0x000001C0)
    for i, w in enumerate(PROG_68K):
        struct.pack_into('>H', m68k, 0x100 + i * 2, w)
    struct.pack_into('>HHHH', m68k, 0x1C0, 0x5279, 0x0010, 0x0002, 0x4E73)
    tchr = bytes(32) + bytes([0x11] * 32)
    schr = bytes(128) + bytes([0x22] * 128)
    # phrase 1 (header at 8): 000010h to 00003Fh, two samples a byte, eight up and eight down
    adpcm = bytes(8) + bytes([0, 0, 0x10, 0, 0, 0x3F]) + bytes(2) + bytes([0x77] * 4 + [0xFF] * 4) * 6
    hdr = struct.pack('<4sIIII', b'CAVE', len(m68k), len(tchr), len(schr), len(adpcm))
    out.write_bytes(hdr + bytes(m68k) + tchr + schr + adpcm)

if __name__ == '__main__':
    main()
