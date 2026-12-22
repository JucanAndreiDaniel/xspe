@ SPDX-License-Identifier: GPL-3.0-or-later
@ rtc7.s - nds_arm7_rtc's ARM7 program (mkcard.cmake), at 02380000h: our own code, no game content. It sets the RTC
@ chip's date (04000138h, bit-banged as card7.s's), waits for its interrupts (IF bit 7, RCNT 8100h letting them
@ through) and leaves at 02300000h:
@   00h  2027-02-28, day of the week 3 (it is a Sunday), 23:59:58, 24-hour, set and read back: 03280227h
@   04h  the time's three bytes read with command 6: 00585963h (the hour 23h with bit 6, the afternoon)
@   08h  alarm 1 at 0:00 and alarm 2 at 0:01 set: after the first interrupt, status 1: 12h (INT1, 24-hour)
@   0Ch  the date then: 2027-03-01, day of the week 4, 04010327h
@   10h  the time then: 0
@   14h  status 1 read again: 02h, a read clears the interrupt's bit
@   18h  INT1 at 16 Hz: 1 when 7 to 9 interrupts came in 30 display frames, half a second
@   1Ch  the day 31 written to April: 2027-05-01, 00010527h
@   20h  the chip reset: 2000-01-01, 00010100h
@   24h  RCNT 8000h: INT1 at 16 Hz sets status 1 and no interrupt comes: 00000010h
@   28h  600D600Dh: the program came to its end
@ A call is mov lr, pc and b: the program is not linked, and bl would wait for a linker.
        .syntax unified
        .arm
        .text
start:
        ldr     r10, =0x04000138        @ RTC
        ldr     r11, =0x04000214        @ IF
        ldr     r9, =0x02300000         @ the results
        ldr     r12, =0x04000006        @ VCOUNT
        ldr     r0, =0x8100
        strh    r0, [r10, #-4]          @ RCNT: the RTC's interrupt let through
        adr     r6, set24               @ 24-hour
        mov     lr, pc
        b       send
        adr     r6, date1
        mov     lr, pc
        b       send
        mov     r0, #0x65
        mov     lr, pc
        b       get4
        str     r0, [r9]
        mov     r0, #0x67
        mov     lr, pc
        b       get4
        bic     r0, r0, #0xFF000000
        str     r0, [r9, #4]
        adr     r6, both                @ status 2 first: alarm 1's three bytes are there with its bit 2
        mov     lr, pc
        b       send
        adr     r6, alarm1
        mov     lr, pc
        b       send
        adr     r6, alarm2
        mov     lr, pc
        b       send
        mvn     r0, #0
        str     r0, [r11]
        mov     lr, pc
        b       wait
        mov     r0, #0x61
        mov     lr, pc
        b       get4
        and     r0, r0, #0xFF
        str     r0, [r9, #8]
        mov     r0, #0x65
        mov     lr, pc
        b       get4
        str     r0, [r9, #0x0C]
        mov     r0, #0x67
        mov     lr, pc
        b       get4
        bic     r0, r0, #0xFF000000
        str     r0, [r9, #0x10]
        mov     r0, #0x61
        mov     lr, pc
        b       get4
        and     r0, r0, #0xFF
        str     r0, [r9, #0x14]
        @ 16 Hz, over 30 vertical blanks
        adr     r6, freq
        mov     lr, pc
        b       send
        adr     r6, freq16
        mov     lr, pc
        b       send
        mov     lr, pc
        b       frames
        cmp     r4, #7
        movlt   r0, #0
        movge   r0, #1
        cmp     r4, #9
        movgt   r0, #0
        str     r0, [r9, #0x18]
        @ a day past its month's end
        adr     r6, date2
        mov     lr, pc
        b       send
        mov     r0, #0x65
        mov     lr, pc
        b       get4
        str     r0, [r9, #0x1C]
        @ the chip's reset
        adr     r6, reset
        mov     lr, pc
        b       send
        mov     r0, #0x65
        mov     lr, pc
        b       get4
        bic     r0, r0, #0xFF000000     @ its day of the week, a Saturday
        str     r0, [r9, #0x20]
        @ RCNT without the interrupt
        mov     r0, #0x8000
        strh    r0, [r10, #-4]
        adr     r6, freq
        mov     lr, pc
        b       send
        adr     r6, freq16
        mov     lr, pc
        b       send
        mov     lr, pc
        b       frames
        mov     r0, #0x61
        mov     lr, pc
        b       get4
        and     r0, r0, #0xFF
        add     r0, r0, r4, lsl #8
        str     r0, [r9, #0x24]
        ldr     r0, =0x600D600D
        str     r0, [r9, #0x28]
3:      b       3b

wait:   ldr     r0, [r11]               @ the RTC's interrupt, waited for and cleared
        tst     r0, #0x80
        beq     wait
        mov     r0, #0x80
        str     r0, [r11]
        bx      lr

frames: mov     r4, #0                  @ the RTC's interrupts in 30 frames into r4
        mov     r5, #30
        mov     r0, #0x80
        str     r0, [r11]
4:      ldrh    r0, [r12]               @ VCOUNT
        cmp     r0, #192
        bne     5f
        subs    r5, r5, #1
        bxeq    lr
6:      ldrh    r0, [r12]
        cmp     r0, #192
        beq     6b
5:      ldr     r0, [r11]
        tst     r0, #0x80
        movne   r0, #0x80
        strne   r0, [r11]
        addne   r4, r4, #1
        b       4b

send:   mov     r7, lr                  @ the bytes at r6 to the chip: their count, then they
        ldrb    r5, [r6], #1
        mov     lr, pc
        b       select
7:      ldrb    r0, [r6], #1
        mov     lr, pc
        b       put
        subs    r5, r5, #1
        bne     7b
        mov     r0, #0
        strh    r0, [r10]
        bx      r7

get4:   mov     r7, lr                  @ the command r0's first four bytes into r0
        mov     r8, r0
        mov     lr, pc
        b       select
        mov     r0, r8
        mov     lr, pc
        b       put
        mov     r0, #0
        mov     r2, #0
8:      mov     r1, #0x04               @ read, select, the clock low: the chip puts its bit
        strh    r1, [r10]
        ldrh    r3, [r10]
        and     r3, r3, #1
        orr     r0, r0, r3, lsl r2
        mov     r1, #0x06               @ the clock high
        strh    r1, [r10]
        add     r2, r2, #1
        cmp     r2, #32
        bne     8b
        mov     r1, #0
        strh    r1, [r10]
        bx      r7

select: mov     r1, #0
        strh    r1, [r10]
        mov     r1, #0x04
        strh    r1, [r10]
        bx      lr

put:    mov     r2, #8                  @ the byte r0 to the chip, bit 0 first, each at a low clock
9:      and     r1, r0, #1
        orr     r1, r1, #0x14
        strh    r1, [r10]
        orr     r1, r1, #0x02
        strh    r1, [r10]
        lsr     r0, r0, #1
        subs    r2, r2, #1
        bne     9b
        bx      lr

@ a write: its count, the command (0110, its 3 bits from the high one, 0), its bytes; at words' addresses, which adr reaches
        .balign 4
set24:  .byte   2, 0x60, 0x02
        .balign 4
reset:  .byte   2, 0x60, 0x01
        .balign 4
both:   .byte   2, 0x62, 0x44           @ status 2: alarm 1, alarm 2
        .balign 4
freq:   .byte   2, 0x62, 0x01           @ status 2: INT1's frequency
        .balign 4
freq16: .byte   2, 0x68, 0x10           @ alarm 1's byte: 16 Hz
        .balign 4
alarm1: .byte   4, 0x68, 0x00, 0x80, 0x80       @ any day, 0:00
        .balign 4
alarm2: .byte   4, 0x6A, 0x00, 0x80, 0x81       @ any day, 0:01
        .balign 4
date1:  .byte   8, 0x64, 0x27, 0x02, 0x28, 0x03, 0x23, 0x59, 0x58
        .balign 4
date2:  .byte   8, 0x64, 0x27, 0x04, 0x31, 0x00, 0x12, 0x00, 0x00
        .balign 4
        .ltorg
