// SPDX-License-Identifier: GPL-3.0-or-later
// The main module of a two-module ExeFS for the loader's tests (nxpack.c
// makes it an NSO): it imports helper_fn (a call through the PLT, a
// JUMP_SLOT) and helper_value (GLOB_DAT) from the subsdk0 module (sub.s),
// and points at its own data (RELATIVE). It leaves what it got in x0-x4
// and ends with svc #0x7 (ExitProcess).
        .section .text.crt0, "ax"
        .global _start
_start: b       start
        .word   __mod0 - _start
start:  mov     x0, #5
        bl      helper_fn               // x0 = x0 * 3 + helper_value
        mov     x19, x0
        adrp    x1, :got:helper_value
        ldr     x1, [x1, :got_lo12:helper_value]
        ldr     x1, [x1]
        adrp    x2, mine
        ldr     x2, [x2, :lo12:mine]    // &own, RELATIVE
        ldr     x2, [x2]
        mov     x0, x19
        svc     #0x7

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
        .p2align 3
own:    .quad   0x3333333333333333
mine:   .quad   own
