// SPDX-License-Identifier: GPL-3.0-or-later
// A one-module program for the loader's tests (nxpack.c makes it an NRO):
// its own symbols reached through the GOT (GLOB_DAT) and a pointer table
// (ABS64 to an exported symbol, RELATIVE or RELR to local data). It leaves
// what it read in x0-x5 and ends with svc #0x7 (ExitProcess).
        .section .text.crt0, "ax"
        .global _start
_start: b       start
        .word   __mod0 - _start         // MOD0's offset (Switchbrew "NSO", "MOD")
        .space  0x78                    // room for the NRO header, 0x10-0x7F
start:  adrp    x0, :got:counter
        ldr     x0, [x0, :got_lo12:counter]
        ldr     x1, [x0]                // counter's value, through GLOB_DAT
        adrp    x2, table
        add     x2, x2, :lo12:table
        ldr     x3, [x2]                // &local_a, RELATIVE or RELR
        ldr     x3, [x3]
        ldr     x4, [x2, #8]            // &local_b
        ldr     x4, [x4]
        ldr     x5, [x2, #16]           // &counter, ABS64
        sub     x5, x5, x0              // 0 when ABS64 and GLOB_DAT agree
        adrp    x6, zeroed
        ldr     x6, [x6, :lo12:zeroed]  // BSS reads zero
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
        .global counter
counter: .quad  0x0123456789ABCDEF
local_a: .quad  0x1111111111111111
local_b: .quad  0x2222222222222222
table:  .quad   local_a
        .quad   local_b
        .quad   counter

        .bss
        .p2align 3
zeroed: .quad   0
