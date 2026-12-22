@ SPDX-License-Identifier: GPL-3.0-or-later
@ firm.s - nds_cold_boot's firmware image (mkcold.cmake), 256 KiB: a word bios7.s reads and
@ the touch screen's calibration, nothing of a console's. The user settings' two copies: CRC0 and
@ CRC1 are the halfwords at their 72h, which mkcold.cmake works out. The second is newer and has
@ other points; NEWER=1 puts the good points in it and leaves the first erased.
        .text
        .ascii  "XSPE"
        .org    0x20
        .hword  0x3FE00 / 8             @ the user settings' place
        .macro  copy at, x1, y1, count, crc
        .org    \at + 0x58
        .hword  \x1, \y1               @ the calibration's points: a sample's X and Y, then the pixel's from 1
        .byte   0x20, 0x20
        .hword  0xE00, 0xF00
        .byte   0xE0, 0xA0
        .org    \at + 0x70
        .hword  \count, \crc
        .endm
        .if     NEWER
        .org    0x3FF00, 0xFF           @ erased
        copy    0x3FF00, 0x200, 0x100, 5, CRC1
        .else
        copy    0x3FE00, 0x200, 0x100, 4, CRC0
        copy    0x3FF00, 0x100, 0x080, 5, CRC1
        .endif
        .org    0x40000
