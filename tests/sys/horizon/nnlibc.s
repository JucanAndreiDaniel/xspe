// SPDX-License-Identifier: GPL-3.0-or-later
// The nn hooks' memory functions from A64 code (nnlibcr.lisp): a program
// that exports memcpy, memmove and memset, each with a body that does nothing (it
// answers 0x77). The main thread writes to `res`:
//   0x00 memcpy(buf, text, 16)'s result less buf (0)
//   0x08 memmove(buf + 2, buf, 8)'s result less buf (2): the ranges
//        overlap, the destination after the source
//   0x10 memmove(buf, buf + 3, 6)'s result less buf (0): the ranges
//        overlap, the destination before the source
//   0x18 memcpy(0, 0, 0)'s result (0): a size of 0 touches nothing
//   0x20 memset(buf + 4, 0x141, 5)'s result less buf (4): the value's low
//        8 bits, 'A'
//   0x28 memset(0, 0, 0)'s result (0)
// and buf holds the 16 bytes after the three copies and the set. Then svc #0x7
// (ExitProcess).
        .section .text.crt0, "ax"
        .global _start
_start: b       start
        .word   __mod0 - _start         // MOD0's offset
        .space  0x78                    // room for the NRO header
start:  adrp    x20, res
        add     x20, x20, :lo12:res
        add     x21, x20, #0x40         // buf
        mov     x0, x21
        adr     x1, text
        mov     x2, #16
        bl      memcpy
        sub     x0, x0, x21
        str     x0, [x20, #0]
        add     x0, x21, #2
        mov     x1, x21
        mov     x2, #8
        bl      memmove
        sub     x0, x0, x21
        str     x0, [x20, #8]
        mov     x0, x21
        add     x1, x21, #3
        mov     x2, #6
        bl      memmove
        sub     x0, x0, x21
        str     x0, [x20, #0x10]
        mov     x0, #0
        mov     x1, #0
        mov     x2, #0
        bl      memcpy
        str     x0, [x20, #0x18]
        add     x0, x21, #4
        mov     w1, #0x141
        mov     x2, #5
        bl      memset
        sub     x0, x0, x21
        str     x0, [x20, #0x20]
        mov     x0, #0
        mov     w1, #0
        mov     x2, #0
        bl      memset
        str     x0, [x20, #0x28]
        svc     #0x7
        b       .
text:   .ascii  "0123456789abcdef"
        .p2align 2

        .text
        .global memcpy
        .type   memcpy, %function
        .global memmove
        .type   memmove, %function
        .global memset
        .type   memset, %function
memcpy: mov     w0, #0x77
        ret
memmove: mov    w0, #0x77
        ret
memset: mov     w0, #0x77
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
        .p2align 4
res:    .space  0x60                    // the results, then buf at 0x40
