@ SPDX-License-Identifier: GPL-3.0-or-later
@ firm.s - nds_cold_boot's firmware image (mkcold.cmake), 256 KiB: a word bios7.s reads and
@ the touch screen's calibration, nothing of a console's.
        .text
        .ascii  "XSPE"
        .org    0x20
        .hword  0x3FE00 / 8             @ the user settings' place
        .org    0x3FE58
        .hword  0x200, 0x100            @ the calibration's points: a sample's X and Y, then the pixel's from 1
        .byte   0x20, 0x20
        .hword  0xE00, 0xF00
        .byte   0xE0, 0xA0
        .org    0x40000
