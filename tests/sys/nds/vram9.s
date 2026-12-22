@ SPDX-License-Identifier: GPL-3.0-or-later
@ vram9.s - nds_arm7_vram's ARM9 program (mkcard.cmake), at 02000000h: our own code, no game content. It gives the
@ ARM7 the VRAM banks C (its 06000000h) and D (06020000h), waits for vram7.s, then takes C into the LCDC space.
@ Left at 02300000h:
@   00h  the ARM7's VRAMSTAT and WRAMSTAT before the banks are its: 00000300h
@   04h  with both: 00000303h
@   08h  the ARM7's word at 06020004h, bank D: 0D0D0D0Dh
@   0Ch  the same at 06060004h, the mirror
@   10h  what the ARM7's routine in bank C gives, its code copied there: 00000042h
@   14h  the ARM9's word at 06000004h, no BG bank there: 0
@   18h  the ARM9's word at 06840100h, bank C in the LCDC space: the ARM7's, 0C0C0C0Ch
@   1Ch  the ARM7's word at 06000100h then, the bank no more its: 0
@   20h  VRAMSTAT and WRAMSTAT then: 00000302h
@   24h  600D600Dh: both came to their ends
        .syntax unified
        .arm
        .text
start:
        ldr     r9, =0x02300000
        ldr     r8, =0x04000242         @ VRAMCNT_C, _D
        mov     r1, #1
        mov     lr, pc
        b       until                   @ 1: the ARM7 read VRAMSTAT without the banks
        mov     r0, #0x82
        strb    r0, [r8]
        mov     r0, #0x8A
        strb    r0, [r8, #1]
        mov     r1, #2
        mov     lr, pc
        b       pass                    @ 2: they are its; 3: it is done with them
        ldr     r2, =0x06000004
        ldr     r0, [r2]
        str     r0, [r9, #0x14]
        mov     r0, #0x80
        strb    r0, [r8]
        ldr     r2, =0x06840100
        ldr     r0, [r2]
        str     r0, [r9, #0x18]
        mov     r1, #4
        mov     lr, pc
        b       pass                    @ 4: C is the ARM9's; 5: it looked again
        ldr     r0, =0x600D600D
        str     r0, [r9, #0x24]
1:      b       1b

pass:   str     r1, [r9, #0x100]        @ the step r1, then until the ARM7's next
        add     r1, r1, #1
until:  ldr     r0, [r9, #0x100]
        cmp     r0, r1
        bne     until
        mov     pc, lr
        .ltorg
