@ SPDX-License-Identifier: GPL-3.0-or-later
@ bios9.s - nds_cold_boot's ARM9 BIOS (mkcold.cmake), 4 KiB at FFFF0000h: our own code, nothing of a console's. The
@ ARM9 starts at its reset vector, takes an SVC through the vector at 08h (its handler adds 1 to r0), waits for the
@ ARM7's word at 02000000h (bios7.s) and leaves at 02000000h:
@   10h  the SVC's answer, 41h + 1: 42h
@   14h  this BIOS's own word at FFFF0020h, read as data: B1059B10h
@   18h  WRAMCNT at the reset, 0
@   1Ch  600D600Dh: both came to their ends
@ A call is mov lr, pc and b: the program is not linked.
        .syntax unified
        .arm
        .text
        b       reset                   @ 00h reset
        b       .                       @ 04h undefined
        b       svc                     @ 08h SVC
        b       .                       @ 0Ch prefetch abort
        b       .                       @ 10h data abort
        b       .
        b       .                       @ 18h IRQ
        b       .                       @ 1Ch FIQ
        .word   0xB1059B10
svc:    add     r0, r0, #1
        movs    pc, lr
reset:  mov     r9, #0x02000000
        mov     r0, #0x41
        svc     #0
        str     r0, [r9, #0x10]
        ldr     r1, =0xFFFF0020
        ldr     r0, [r1]
        str     r0, [r9, #0x14]
        ldr     r1, =0x04000247
        ldrb    r0, [r1]
        str     r0, [r9, #0x18]
        ldr     r2, =0x600D600D
1:      ldr     r0, [r9, #0x0C]
        cmp     r0, r2
        bne     1b
        str     r2, [r9, #0x1C]
2:      b       2b
        .ltorg
        .org    0x1000
