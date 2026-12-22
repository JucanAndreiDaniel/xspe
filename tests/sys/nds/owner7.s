@ SPDX-License-Identifier: GPL-3.0-or-later
@ owner7.s - nds_card_owner's ARM7 program (mkcard.cmake), at 02380000h: our own code, no game content. It runs its
@ half first, the card slot its own (owner9.s's header says what is left where).
        .syntax unified
        .arm
        .text
start:
        ldr     r9, =0x02300000
        ldr     r8, =0x040001A0
        ldr     r0, =0x5A5A5A5A
        str     r0, [r9, #0x38]
        ldr     r1, =0xA040             @ AUXSPICNT: the serial bus, the chip select held
        strh    r1, [r8]
        mov     r0, #0x05
        strh    r0, [r8, #2]
2:      ldrh    r0, [r8]
        tst     r0, #0x80               @ a byte under way
        bne     2b
        mov     r1, #0xA000
        strh    r1, [r8]
        mov     r0, #0
        strh    r0, [r8, #2]
3:      ldrh    r0, [r8]
        tst     r0, #0x80
        bne     3b
        ldrh    r0, [r8, #2]
        str     r0, [r9, #0x38]
        mov     r0, #0xC000             @ AUXSPICNT, then the command and ROMCTRL, as owner9.s's
        strh    r0, [r8]
        mov     r0, #0xB8
        str     r0, [r8, #8]
        mov     r0, #0
        str     r0, [r8, #0x0C]
        ldr     r0, =0xA7000000
        str     r0, [r8, #4]
        ldr     r0, =0x04100010
        ldr     r0, [r0]
        str     r0, [r9]
        ldr     r1, =0x04000214         @ IF
        ldr     r1, [r1]
        and     r1, r1, #0x80000
        str     r1, [r9, #4]
        ldr     r2, =0x04000204         @ EXMEMCNT
        ldr     r0, =0xFFFF
        strh    r0, [r2]
        ldrh    r0, [r2]
        str     r0, [r9, #8]
        ldr     r0, =0x08000010
        ldr     r0, [r0]
        str     r0, [r9, #0x0C]
        ldr     r0, =0xA7000000         @ the chip ID once more, left unread
        str     r0, [r8, #4]
        ldr     r3, =0x02300100
        mov     r0, #1
        str     r0, [r3]
1:      b       1b
        .ltorg
