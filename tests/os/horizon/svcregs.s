// SPDX-License-Identifier: GPL-3.0-or-later
// What an SVC leaves of the registers (svcregs.lisp in the evaluator, kit_nx_svc_regs recompiled): each case fills
// x8 to x17, x18, x21 to x28 and every vector register with a pattern, makes one call, and writes four words to
// `res`, the first bytes of .data:
//   +0   w0, the call's answer
//   +4   which of x8 to x17 are not 0 (bit 0 is x8): none may be
//   +8   which of v0 to v31 are 0: v0 to v7 and v16 to v31 (FFFF00FF) when the thread was switched in the call
//   +12  which of the others changed (bits 0 to 8: x18, x21 to x28; bits 16 to 23: v8 to v15): none may
// Then it says whether words 1 to 3 of each case are those of `want`, and ends with svc #0x7 (ExitProcess).
        .equ    PLANT, 0x3c3c3c3c3c3c3c3c

        .section .text.crt0, "ax"
        .global _start
_start: b       start
        .word   __mod0 - _start         // MOD0's offset
        .space  0x78                    // room for the NRO header

        .macro  vset r
        dup     v\r\().2d, x8
        .endm
        .macro  vget r                  // both halves of v\r in x4 and x5
        mov     x4, v\r\().d[0]
        mov     x5, v\r\().d[1]
        .endm

        .macro  plant
        .irp    r, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 21, 22, 23, 24, 25, 26, 27, 28
        mov     x\r, #PLANT
        .endr
        .irp    r, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31
        vset    \r
        .endr
        .endm

        // bit \b of w1 when x\r is not x2
        .macro  differs r, b
        cmp     x\r, x2
        cset    w3, ne
        orr     w1, w1, w3, lsl #\b
        .endm

        // the call \n, then its four words: x0 to x7 are free after it, x19 is where they go
        .macro  call n
        svc     #\n
        stp     w0, wzr, [x19]
        mov     w1, #0
        mov     x2, #0
        .irp    r, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17
        differs \r, (\r - 8)
        .endr
        str     w1, [x19, #4]
        mov     w1, #0
        .irp    r, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 29, 30, 31
        vget    \r
        orr     x4, x4, x5
        cmp     x4, #0
        cset    w3, eq
        orr     w1, w1, w3, lsl #\r
        .endr
        str     w1, [x19, #8]
        mov     w1, #0
        mov     x2, #PLANT
        differs 18, 0
        .irp    r, 21, 22, 23, 24, 25, 26, 27, 28
        differs \r, (\r - 20)
        .endr
        .irp    r, 8, 9, 10, 11, 12, 13, 14, 15
        vget    \r
        cmp     x4, x2
        ccmp    x5, x2, #0, eq
        cset    w3, ne
        orr     w1, w1, w3, lsl #(\r + 8)
        .endr
        str     w1, [x19, #12]
        add     x19, x19, #16
        .endm

start:  adrp    x19, res
        add     x19, x19, :lo12:res

        plant                           // GetSystemTick: no switch
        call    0x1e
        plant                           // GetCurrentProcessorNumber: no switch, and no machine lock in the host mode
        call    0x10
        plant                           // SleepThread(1 ms)
        mov     x0, #0x4240
        movk    x0, #0xf, lsl #16
        call    0x0b
        plant                           // SleepThread(0): a yield
        mov     x0, #0
        call    0x0b
        plant                           // CloseHandle(0): refused, no switch
        mov     w0, #0
        call    0x16

        adr     x1, sm_name             // ConnectToNamedPort("sm:"), not one of the cases
        svc     #0x1f
        mov     w20, w1
        mrs     x3, tpidrro_el0         // the message: sm's GetServiceHandle("set")
        adr     x1, m_get_svc
        mov     x2, #5
1:      ldr     x4, [x1], #8
        str     x4, [x3], #8
        subs    x2, x2, #1
        b.ne    1b
        plant                           // SendSyncRequest: the server's thread runs meanwhile
        mov     w0, w20
        call    0x21

        adrp    x0, res                 // words 1 to 3 of each case against `want`
        add     x0, x0, :lo12:res
        adr     x1, want
        mov     w2, #6
2:      ldp     w3, w4, [x0, #4]
        ldr     w5, [x0, #12]
        ldr     w6, [x1], #4
        orr     w3, w3, w5
        eor     w4, w4, w6
        orr     w3, w3, w4
        cbnz    w3, 3f
        add     x0, x0, #16
        subs    w2, w2, #1
        b.ne    2b
        adr     x0, says_ok
        mov     x1, #(says_wrong - says_ok)
        b       4f
3:      adr     x0, says_wrong
        mov     x1, #(says_end - says_wrong)
4:      svc     #0x27                   // OutputDebugString
        mov     x0, #0
        svc     #0x7

        .p2align 3
// type 4; 10 data words from 8, the CmifInHeader at 0x10: command 1, the
// name "set", 8 bytes
m_get_svc:
        .word   4, 10, 0, 0, 0x49434653, 0, 1, 0
        .asciz  "set\0\0\0\0"
want:   .word   0, 0, 0xffff00ff, 0xffff00ff, 0, 0xffff00ff     // word 2 of each case; words 1 and 3 are 0
sm_name: .asciz "sm:"
says_ok: .ascii "svcregs: each call left the registers as the console does"
says_wrong: .ascii "svcregs: a call left the registers in another way"
says_end:

        .section .rodata
        .p2align 2
        .hidden __bss_start
        .hidden _end
__mod0: .ascii  "MOD0"
        .word   _DYNAMIC - __mod0
        .word   __bss_start - __mod0
        .word   _end - __mod0
        .word   0, 0, 0

        .data
        .p2align 4
res:    .space  16 * 6
