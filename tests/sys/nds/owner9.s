@ SPDX-License-Identifier: GPL-3.0-or-later
@ owner9.s - nds_card_owner's ARM9 program (mkcard.cmake), at 02000000h: our own code, no game content. Each CPU asks
@ the card for its chip ID (command B8h, 4 bytes, with the interrupt at its end) while EXMEMCNT's bit 11 gives the
@ slot to the ARM7, as the boot leaves it, then the ARM9 with the slot its own. Left at 02300000h:
@   00h  the ARM7's, the slot its own (owner7.s): the chip ID, 000100C2h
@   04h  the ARM7's IF bit 19 after it: 00080000h
@   08h  the ARM7's EXMEMCNT once it wrote FFFFh there: the ARM9's bits, its own low 7, E8FFh
@   0Ch  08000010h as the ARM7 reads it at its own wait time 3: FFFFFFFFh
@   10h  the ARM9's, the slot the ARM7's: 0
@   14h  the ARM9's IF bit 19 after it: 0
@   18h  the ARM9's EXMEMCNT after the ARM7's write: E880h
@   1Ch  the ARM9's, the slot its own: 000100C2h
@   20h  the ARM9's IF bit 19 after it: 00080000h
@   28h  the ARM9's DMA 0 on the card, repeat on, turned on while a word of the ARM7's waits there: still on, and
@        nothing came, AF400001h (its destination fixed), then at 2Ch what its destination held, 12345678h
@   30h  the same channel, the slot the ARM9's and a word of its own waiting there, from main memory: it came once,
@        87654321h, and the channel ends its round with the word still there
@   38h  the ARM7's, first of all: the status (05h) of the card's save memory, written over 5A5A5A5Ah: 0, not busy
@   24h  600D600Dh: both came to their ends
        .syntax unified
        .arm
        .text
start:
        ldr     r9, =0x02300000
        ldr     r3, =0x02300100         @ 1: the ARM7 is done
1:      ldr     r0, [r3]
        cmp     r0, #1
        bne     1b
        ldr     r2, =0x040000B0         @ DMA 0
        ldr     r0, =0x04100010
        str     r0, [r2]
        ldr     r0, =0x12345678
        str     r0, [r9, #0x2C]
        add     r0, r9, #0x2C
        str     r0, [r2, #4]
        ldr     r0, =0xAF400001
        str     r0, [r2, #8]
        ldr     r0, [r2, #8]
        str     r0, [r9, #0x28]
        mov     r0, #0
        str     r0, [r2, #8]
        ldr     r8, =0x040001A0
        mov     lr, pc
        b       chip
        str     r0, [r9, #0x10]
        str     r1, [r9, #0x14]
        ldr     r2, =0x04000204         @ EXMEMCNT
        ldrh    r0, [r2]
        str     r0, [r9, #0x18]
        bic     r0, r0, #0x800
        strh    r0, [r2]
        mov     lr, pc
        b       chip
        str     r0, [r9, #0x1C]
        str     r1, [r9, #0x20]
        ldr     r0, =0xA7000000         @ the chip ID once more, left unread
        str     r0, [r8, #4]
        ldr     r2, =0x040000B0
        add     r0, r9, #0x34
        str     r0, [r2]
        ldr     r1, =0x87654321
        str     r1, [r0]
        sub     r0, r0, #4
        str     r0, [r2, #4]
        ldr     r0, =0xAF400001
        str     r0, [r2, #8]
        mov     r0, #0
        str     r0, [r2, #8]
        ldr     r0, =0x600D600D
        str     r0, [r9, #0x24]
2:      b       2b

chip:   mov     r0, #0xC000             @ AUXSPICNT: the slot on, the interrupt at a block's end
        strh    r0, [r8]
        mov     r0, #0xB8
        str     r0, [r8, #8]
        mov     r0, #0
        str     r0, [r8, #0x0C]
        ldr     r0, =0xA7000000         @ ROMCTRL: start, 4 bytes
        str     r0, [r8, #4]
        ldr     r0, =0x04100010
        ldr     r0, [r0]
        ldr     r1, =0x04000214         @ IF
        ldr     r1, [r1]
        and     r1, r1, #0x80000
        mov     pc, lr
        .ltorg
