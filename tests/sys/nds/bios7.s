@ SPDX-License-Identifier: GPL-3.0-or-later
@ bios7.s - nds_cold_boot's ARM7 BIOS (mkcold.cmake), 16 KiB at 0: our own code, nothing of a console's. The ARM7
@ starts at its reset vector, takes an SVC through the vector at 08h, reads the firmware's first word over SPI
@ (device 1, 03h, a 24-bit address) and leaves at 02000000h:
@   00h  the firmware's first word (firm.s): 45505358h, "XSPE"
@   04h  the SVC's answer, 70h + 2: 72h
@   08h  the BIOS's word at 20h as code outside the BIOS reads it: FFFFFFFFh
@   0Ch  600D600Dh, once they are there
@ and, once the pen is down (nds_cold_touch), the touch screen's samples as firm.s's calibration has them, 40h X, 44h Y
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
        .word   0xB1057B10
svc:    add     r0, r0, #2
        movs    pc, lr
reset:  mov     r9, #0x02000000
        ldr     r11, =0x040001C0        @ SPICNT, +2 SPIDATA
        mov     r0, #0x70
        svc     #0
        str     r0, [r9, #4]
        ldr     r0, =0x8900             @ on, the firmware, held
        strh    r0, [r11]
        mov     r0, #0x03
        mov     lr, pc
        b       spi
        mov     r5, #3                  @ the address, 0
1:      mov     r0, #0
        mov     lr, pc
        b       spi
        subs    r5, r5, #1
        bne     1b
        mov     r4, #0
2:      mov     r0, #0
        mov     lr, pc
        b       spi
        orr     r4, r4, r0, lsl r5
        add     r5, r5, #8
        cmp     r5, #32
        bne     2b
        str     r4, [r9]
        adr     r1, outside             @ the code to main memory, run there
        add     r2, r9, #0x100
        adr     r10, pen
        mov     r3, #6
3:      ldr     r0, [r1], #4
        str     r0, [r2], #4
        subs    r3, r3, #1
        bne     3b
        ldr     r1, =0x600D600D
        add     pc, r9, #0x100
outside:
        mov     r0, #0x20
        ldr     r0, [r0]
        str     r0, [r9, #8]
        str     r1, [r9, #0x0C]
        mov     pc, r10
        nop

pen:    ldr     r1, =0x04000136         @ EXTKEYIN: bit 6 clear, the pen is down
        ldrh    r0, [r1]
        tst     r0, #0x40
        bne     pen
        mov     r6, #0xD0               @ the channel X, then Y
        mov     lr, pc
        b       sample
        str     r4, [r9, #0x40]
        mov     r6, #0x90
        mov     lr, pc
        b       sample
        str     r4, [r9, #0x44]
4:      b       4b

sample: mov     r7, lr                  @ the touch screen's channel r6, 12 bits into r4
        ldr     r0, =0x8A00             @ on, the touch screen, held
        strh    r0, [r11]
        mov     r0, r6
        mov     lr, pc
        b       spi
        mov     r0, #0
        mov     lr, pc
        b       spi
        mov     r4, r0, lsl #8
        mov     r0, #0
        mov     lr, pc
        b       spi
        orr     r4, r4, r0
        mov     r4, r4, lsr #3
        mov     r0, #0
        strh    r0, [r11]
        mov     pc, r7

spi:    strh    r0, [r11, #2]           @ the byte r0 to the device, its answer into r0
5:      ldrh    r0, [r11]
        tst     r0, #0x80               @ busy
        bne     5b
        ldrh    r0, [r11, #2]
        and     r0, r0, #0xFF
        mov     pc, lr
        .ltorg
        .org    0x4000
