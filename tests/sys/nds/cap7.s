@ SPDX-License-Identifier: GPL-3.0-or-later
@ cap7.s - nds_arm7_capture's ARM7 program (mkcard.cmake), at 02380000h: our own code, no game content. It plays
@ samples of its own and captures the mixer with both units (04000508h on), every timer a sample of the mixer
@ (512 cycles), and leaves at 02300000h:
@   00h  channel 4 loops a ramp of 16 samples (0200h, 0400h .. 2000h) in the middle, so half of each reaches a side.
@        Unit 0 captures 16 samples of the left, PCM16, once, into the ARM7's own work RAM: the 15 steps between
@        them that are the ramp's (0100h, or back from 1000h to 0100h): 0Fh
@   04h  unit 1 the right, PCM8, once, into main memory: the same count, its steps 1 or 10h to 1: 0Fh
@   08h  both controls after it: off (bit 7 clear), the rest kept: 0C04h
@   0Ch  the word after unit 0's buffer, 10h the one after unit 1's: untouched, 5AFE5AFEh
@   14h  channel 4 plays 0400h alone, unit 0 captures the left again and again into 16 samples of main memory, channel 1 plays them
@        meanwhile (half of each a side), unit 1 captures 48 samples of the right: its sample 10, 0200h
@   18h  its sample 26: 0200h and half of what unit 0 took a buffer before, 0300h; 1Ch its sample 42: 0380h
@   20h  600D600Dh: the program came to its end
@ A call is mov lr, pc and b: the program is not linked, and bl would wait for a linker.
        .syntax unified
        .arm
        .text
start:
        ldr     r8, =0x04000400         @ the sound registers
        ldr     r7, =0x04000508         @ the units' controls
        ldr     r9, =0x02300000         @ the results
        ldr     r10, =0x02310000        @ the samples and unit 1's buffer (+100h)
        ldr     r11, =0x03802000        @ unit 0's buffer
        ldr     r0, =0x807F
        str     r0, [r8, #0x100]        @ SOUNDCNT: on, the whole volume
        mov     r1, #0
        mov     r2, #0
1:      add     r2, r2, #0x200
        strh    r2, [r10, r1]
        add     r1, r1, #2
        cmp     r1, #32
        bne     1b
        ldr     r0, =0x5AFE5AFE
        str     r0, [r11, #32]
        str     r0, [r10, #0x110]
        ldr     r0, =0xFE00             @ the timers: channel 4's, channel 1's and 3's (the units')
        str     r0, [r8, #0x48]
        str     r0, [r8, #0x18]
        str     r0, [r8, #0x38]
        str     r10, [r8, #0x44]
        mov     r0, #8
        str     r0, [r8, #0x4C]
        ldr     r0, =0xA840007F         @ PCM16, looped, the middle, the whole volume
        str     r0, [r8, #0x40]
        ldr     r5, =20000              @ it plays its ramp first
2:      subs    r5, r5, #1
        bne     2b
        str     r11, [r8, #0x110]
        mov     r0, #8
        str     r0, [r8, #0x114]
        add     r0, r10, #0x100
        str     r0, [r8, #0x118]
        mov     r0, #4
        str     r0, [r8, #0x11C]
        ldr     r0, =0x8C84             @ unit 1 PCM8 once, unit 0 PCM16 once
        strh    r0, [r7]
        mov     lr, pc
        b       units
        ldrh    r0, [r7]
        str     r0, [r9, #8]
        ldr     r0, [r11, #32]
        str     r0, [r9, #0x0C]
        ldr     r0, [r10, #0x110]
        str     r0, [r9, #0x10]
        @ the ramp's steps
        mov     r4, #0
        mov     r1, #0
3:      add     r2, r11, r1
        ldrh    r3, [r2], #2
        ldrh    r2, [r2]
        sub     r2, r2, r3
        cmp     r2, #0x100
        cmnne   r2, #0xF00
        addeq   r4, r4, #1
        add     r1, r1, #2
        cmp     r1, #30
        bne     3b
        str     r4, [r9]
        mov     r4, #0
        add     r1, r10, #0x100
        mov     r5, #15
4:      ldrb    r3, [r1], #1
        ldrb    r2, [r1]
        sub     r2, r2, r3
        cmp     r2, #1
        cmnne   r2, #15
        addeq   r4, r4, #1
        subs    r5, r5, #1
        bne     4b
        str     r4, [r9, #4]
        @ a buffer played while it is captured: channel 4 constant, unit 0's buffer empty
        mov     r0, #0
        str     r0, [r8, #0x40]
        add     r11, r10, #0x200        @ in main memory, where the channels read
        str     r11, [r8, #0x110]
        mov     r1, #0
        ldr     r2, =0x04000400
        mov     r3, #0
5:      str     r2, [r10, r1]
        str     r3, [r11, r1]
        add     r1, r1, #4
        cmp     r1, #32
        bne     5b
        ldr     r0, =0xA840007F
        str     r0, [r8, #0x40]
        ldr     r5, =20000
6:      subs    r5, r5, #1
        bne     6b
        str     r11, [r8, #0x14]        @ channel 1: unit 0's buffer
        mov     r0, #8
        str     r0, [r8, #0x1C]
        mov     r0, #24
        str     r0, [r8, #0x11C]
        ldr     r1, =0xA840007F
        ldr     r0, =0x8480             @ unit 1 PCM16 once, unit 0 PCM16 again and again
        strh    r0, [r7]
        str     r1, [r8, #0x10]
7:      ldrh    r0, [r7]
        tst     r0, #0x8000
        bne     7b
        add     r1, r10, #0x100
        ldrh    r0, [r1, #20]
        str     r0, [r9, #0x14]
        ldrh    r0, [r1, #52]
        str     r0, [r9, #0x18]
        ldrh    r0, [r1, #84]
        str     r0, [r9, #0x1C]
        ldr     r0, =0x600D600D
        str     r0, [r9, #0x20]
8:      b       8b

units:  ldrh    r0, [r7]                @ both units waited for
        tst     r0, #0x8000
        tsteq   r0, #0x0080
        bne     units
        bx      lr
        .ltorg
