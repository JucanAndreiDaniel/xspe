@ SPDX-License-Identifier: GPL-3.0-or-later
@ vram7.s - nds_arm7_vram's ARM7 program (mkcard.cmake), at 02380000h: our own code, no game content (vram9.s's
@ header says what is left where, and the steps at 02300100h).
        .syntax unified
        .arm
        .text
start:
        ldr     r9, =0x02300000
        ldr     r8, =0x04000240         @ VRAMSTAT, WRAMSTAT
        ldrh    r0, [r8]
        str     r0, [r9]
        mov     r1, #1
        mov     lr, pc
        b       pass
        ldrh    r0, [r8]
        str     r0, [r9, #4]
        ldr     r2, =0x06020004
        ldr     r0, =0x0D0D0D0D
        str     r0, [r2]
        ldr     r0, [r2]
        str     r0, [r9, #8]
        add     r2, r2, #0x40000
        ldr     r0, [r2]
        str     r0, [r9, #0x0C]
        mov     r2, #0x06000000         @ the routine into bank C, and run there
        ldr     r0, code
        str     r0, [r2]
        ldr     r0, code + 4
        str     r0, [r2, #4]
        mov     lr, pc
        mov     pc, r2
        str     r0, [r9, #0x10]
        ldr     r0, =0x0C0C0C0C
        str     r0, [r2, #0x100]
        mov     r1, #3
        mov     lr, pc
        b       pass
        ldr     r0, [r2, #0x100]
        str     r0, [r9, #0x1C]
        ldrh    r0, [r8]
        str     r0, [r9, #0x20]
        mov     r1, #5
        str     r1, [r9, #0x100]
1:      b       1b

code:   mov     r0, #0x42
        mov     pc, lr

pass:   str     r1, [r9, #0x100]        @ the step r1, then until the ARM9's next
        add     r1, r1, #1
2:      ldr     r3, [r9, #0x100]
        cmp     r3, r1
        bne     2b
        mov     pc, lr
        .ltorg
