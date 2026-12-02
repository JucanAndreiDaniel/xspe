// SPDX-License-Identifier: GPL-3.0-or-later
// The subsdk0 module of the loader's ExeFS test (main.s): it exports
// helper_fn and helper_value.
        .section .text.crt0, "ax"
        .global _start
_start: b       .
        .word   __mod0 - _start
        .text
        .global helper_fn
        .type   helper_fn, %function
helper_fn:
        adrp    x9, :got:helper_value
        ldr     x9, [x9, :got_lo12:helper_value]
        ldr     x9, [x9]
        add     x10, x0, x0, lsl #1
        add     x0, x10, x9
        ret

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
        .global helper_value
        .type   helper_value, %object
helper_value: .quad 0x40
