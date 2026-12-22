@ SPDX-License-Identifier: GPL-3.0-or-later
@ slot7.s - nds_gba_slot's ARM7 program (mkcard.cmake), at 02380000h: our own code, no game content. It reads the
@ GBA slot when slot9.s says so, the slot the ARM9's and then its own (slot9.s's header says what is left where).
        .syntax unified
        .arm
        .text
start:
        ldr     r9, =0x02300000
        ldr     r3, =0x02300100
        ldr     r7, =0x08000010
1:      ldr     r0, [r3]
        cmp     r0, #1
        bne     1b
        ldr     r0, [r7]
        str     r0, [r9, #0x14]
        mov     r0, #2
        str     r0, [r3]
2:      ldr     r0, [r3]
        cmp     r0, #3
        bne     2b
        ldr     r0, [r7]
        str     r0, [r9, #0x18]
        mov     r0, #4
        str     r0, [r3]
3:      b       3b
        .ltorg
