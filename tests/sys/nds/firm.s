@ SPDX-License-Identifier: GPL-3.0-or-later
@ firm.s - nds_cold_boot's firmware image (mkcold.cmake), 256 KiB: a word bios7.s reads, nothing of a console's.
        .text
        .ascii  "XSPE"
        .org    0x40000
