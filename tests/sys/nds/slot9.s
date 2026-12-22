@ SPDX-License-Identifier: GPL-3.0-or-later
@ slot9.s - nds_gba_slot's ARM9 program (mkcard.cmake), at 02000000h: our own code, no game content. It reads the
@ empty GBA slot, given to it and to the ARM7 (EXMEMCNT's bit 7; slot7.s reads there too), and leaves at 02300000h:
@   00h  08000010h, the slot the ARM7's: 0
@   04h  08000010h, the slot its own at the ROM's wait time 0 (EXMEMCNT's bits 2-3): each halfword its address's
@        half ORed with FE08h, FE09FE08h
@   08h  the byte at 08001235h at the wait time 1, which ORs nothing: the high one of 091Ah, 09h
@   0Ch  the save memory's word at 0A000000h: FFFFFFFFh
@   10h  08000010h by DMA channel 3 at the wait time 3: FFFFFFFFh
@   14h  the ARM7's read of 08000010h, the slot the ARM9's: 0
@   18h  the ARM7's, the slot its own, at the wait time 0: FE09FE08h
@   1Ch  600D600Dh: both came to their ends
        .syntax unified
        .arm
        .text
start:
        ldr     r9, =0x02300000
        ldr     r8, =0x04000204         @ EXMEMCNT
        ldr     r7, =0x08000010
        ldrh    r6, [r8]
        bic     r6, r6, #0x0C
        orr     r0, r6, #0x80
        strh    r0, [r8]
        ldr     r0, [r7]
        str     r0, [r9]
        bic     r0, r6, #0x80
        strh    r0, [r8]
        ldr     r0, [r7]
        str     r0, [r9, #4]
        bic     r0, r6, #0x80           @ the wait time 1
        orr     r0, r0, #0x04
        strh    r0, [r8]
        ldr     r1, =0x08001235
        ldrb    r0, [r1]
        str     r0, [r9, #8]
        mov     r1, #0x0A000000
        ldr     r0, [r1]
        str     r0, [r9, #0x0C]
        bic     r0, r6, #0x80           @ the wait time 3
        orr     r0, r0, #0x0C
        strh    r0, [r8]
        ldr     r1, =0x040000D4         @ DMA channel 3: one word at once
        str     r7, [r1]
        add     r0, r9, #0x10
        str     r0, [r1, #4]
        ldr     r0, =0x84000001
        str     r0, [r1, #8]
        ldr     r3, =0x02300100         @ the word both wait on: 1 the ARM7 reads, 2 it has, 3 again, 4 it has
        mov     r0, #1
        str     r0, [r3]
1:      ldr     r0, [r3]
        cmp     r0, #2
        bne     1b
        orr     r0, r6, #0x80
        strh    r0, [r8]
        mov     r0, #3
        str     r0, [r3]
2:      ldr     r0, [r3]
        cmp     r0, #4
        bne     2b
        ldr     r0, =0x600D600D
        str     r0, [r9, #0x1C]
3:      b       3b
        .ltorg
