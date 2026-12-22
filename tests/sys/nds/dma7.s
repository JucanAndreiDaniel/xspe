@ SPDX-License-Identifier: GPL-3.0-or-later
@ dma7.s - nds_arm7_dma's ARM7 program (mkcard.cmake), at 02380000h: our own code, no game content. It copies with
@ its DMA channels from its own work RAM (03801000h: the words 11111111h, 22222222h, 33333333h) and leaves at
@ 02300000h:
@   00h-0Ch  channel 0 at once, 3 words up: the three words, then one it must not reach (0)
@   10h      channel 0's control after it: off (bit 31 clear), the rest kept
@   14h      IF: channel 0's interrupt (bit 8)
@   18h      channel 1 at once, 2 halfwords, the source up from 03801002h, the destination down from 0230001Ah:
@            1111h, then 2222h below it
@   1Ch-20h  channel 2, a count of 4001h: its 14 bits count, so 1 word, then 0
@   24h      channel 3, a count of 4001h: its 16 bits count: 4001h halfwords, the source held, the last one's word
@            (the halfword 2222h at 02318000h, a 1111h written above it before)
@   28h      channel 0 at the vertical blank, 1 word, repeated, the destination from its start each time: the
@            second blank's word; 2Ch its control, still on
@   30h      channel 1 at the vertical blank to the ARM7's own IE: what the ARM7 reads there
@   34h      channel 2 at a wireless interrupt: still on, nothing copied (said once)
@   38h      600D600Dh: the program came to its end
        .syntax unified
        .arm
        .text
start:
        ldr     r8, =0x040000B0         @ the channels' registers, 0Ch apart
        ldr     r9, =0x02300000         @ the results
        ldr     r10, =0x03801000        @ the source
        ldr     r11, =0x04000214        @ IF
        ldr     r0, =0x11111111
        str     r0, [r10]
        ldr     r1, =0x22222222
        str     r1, [r10, #4]
        ldr     r2, =0x33333333
        str     r2, [r10, #8]
        mvn     r0, #0
        str     r0, [r11]
        @ channel 0: 3 words at once, an interrupt at the end
        str     r10, [r8]
        str     r9, [r8, #4]
        ldr     r0, =0xC4000003
        str     r0, [r8, #8]
        ldr     r0, [r8, #8]
        str     r0, [r9, #0x10]
        ldr     r0, [r11]
        str     r0, [r9, #0x14]
        str     r0, [r11]
        @ channel 1: 2 halfwords at once, down, its control written by halfwords
        add     r0, r10, #2
        str     r0, [r8, #0x0C]
        add     r0, r9, #0x1A
        str     r0, [r8, #0x10]
        mov     r0, #2
        strh    r0, [r8, #0x14]
        ldr     r0, =0x8020
        strh    r0, [r8, #0x16]
        @ channel 2: the count's 14 bits
        str     r10, [r8, #0x18]
        add     r0, r9, #0x1C
        str     r0, [r8, #0x1C]
        ldr     r0, =0x84004001
        str     r0, [r8, #0x20]
        @ channel 3: the count's 16 bits, the source held
        ldr     r4, =0x02318000
        ldr     r0, =0x11110000
        str     r0, [r4]
        add     r0, r10, #4
        str     r0, [r8, #0x24]
        ldr     r0, =0x02310000
        str     r0, [r8, #0x28]
        ldr     r0, =0x81004001
        str     r0, [r8, #0x2C]
        ldr     r0, [r4]
        str     r0, [r9, #0x24]
        @ channel 0 at the vertical blank, repeated, the destination from its start: two blanks
        str     r10, [r8]
        add     r0, r9, #0x28
        str     r0, [r8, #4]
        ldr     r0, =0xD6600001
        str     r0, [r8, #8]
        mov     r5, #2
1:      ldr     r0, [r11]
        tst     r0, #0x100
        beq     1b
        mov     r0, #0x100
        str     r0, [r11]
        subs    r5, r5, #1
        bne     1b
        ldr     r0, [r8, #8]
        bic     r0, r0, #0x40000000     @ its interrupt bit, not the test's
        str     r0, [r9, #0x2C]
        mov     r0, #0
        str     r0, [r8, #8]
        @ channel 1 at the vertical blank, into the ARM7's IE (04000210h), IME off
        mov     r0, #0x40000
        str     r0, [r10, #0x10]
        add     r0, r10, #0x10
        str     r0, [r8, #0x0C]
        sub     r0, r11, #4
        str     r0, [r8, #0x10]
        ldr     r0, =0xD4000001
        str     r0, [r8, #0x14]
2:      ldr     r0, [r11]
        tst     r0, #0x200
        beq     2b
        ldr     r0, [r11, #-4]
        str     r0, [r9, #0x30]
        @ channel 2 at a wireless interrupt: it stays on
        add     r0, r9, #0x3C
        str     r0, [r8, #0x1C]
        ldr     r0, =0xB4000001
        str     r0, [r8, #0x20]
        ldr     r0, [r8, #0x20]
        str     r0, [r9, #0x34]
        ldr     r0, =0x600D600D
        str     r0, [r9, #0x38]
3:      b       3b
        .ltorg
