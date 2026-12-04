// SPDX-License-Identifier: GPL-3.0-or-later
// The nn hooks' allocator from A64 code (nnallocr.lisp): a program that
// exports the C library's allocators and operator delete, each with a body
// that does nothing (it answers 0x77), except free, whose own code writes 1
// to res+0x50 (its first instruction moves to the trampoline). The main
// thread writes to `res`:
//   0x00 malloc(100), which it fills with 0..99
//   0x08 realloc of it to 5000 (a page or more: on a page), 0x10 its byte 3
//   0x18 calloc(10, 8), 0x20 its first 8 bytes
//   0x28 posix_memalign(64, 100)'s block, 0x30 its result
//   0x38 strdup("hook"), 0x40 its byte 3
//   0x48 malloc(80) after free of the calloc block: the same block
//   0x50 1 when free's own code ran: free of res, which is not the allocator's
// then operator delete of the malloc(80) block, and free of it again (a
// second free, refused), and svc #0x7 (ExitProcess).
        .section .text.crt0, "ax"
        .global _start
_start: b       start
        .word   __mod0 - _start         // MOD0's offset
        .space  0x78                    // room for the NRO header
start:  adrp    x20, res
        add     x20, x20, :lo12:res
        mov     x0, #100
        bl      malloc
        str     x0, [x20, #0]
        mov     x9, #0
fill:   strb    w9, [x0, x9]
        add     x9, x9, #1
        cmp     x9, #100
        b.ne    fill
        mov     x1, #5000
        bl      realloc
        str     x0, [x20, #8]
        ldrb    w9, [x0, #3]
        str     x9, [x20, #0x10]
        mov     x0, #10
        mov     x1, #8
        bl      calloc
        str     x0, [x20, #0x18]
        mov     x21, x0
        ldr     x9, [x0]
        str     x9, [x20, #0x20]
        add     x0, x20, #0x28
        mov     x1, #64
        mov     x2, #100
        bl      posix_memalign
        str     x0, [x20, #0x30]
        adr     x0, word
        bl      strdup
        str     x0, [x20, #0x38]
        ldrb    w9, [x0, #3]
        str     x9, [x20, #0x40]
        mov     x0, x21
        bl      free
        mov     x0, #80
        bl      malloc
        str     x0, [x20, #0x48]
        mov     x21, x0
        mov     x0, x20
        bl      free
        mov     x0, x21
        bl      _ZdlPv
        mov     x0, x21
        bl      free
        svc     #0x7
        b       .
word:   .asciz  "hook"
        .p2align 2

        .text
        .global malloc
        .type   malloc, %function
        .global calloc
        .type   calloc, %function
        .global realloc
        .type   realloc, %function
        .global posix_memalign
        .type   posix_memalign, %function
        .global strdup
        .type   strdup, %function
        .global _ZdlPv
        .type   _ZdlPv, %function
malloc: mov     w0, #0x77
        ret
calloc: mov     w0, #0x77
        ret
realloc: mov    w0, #0x77
        ret
posix_memalign: mov w0, #0x77
        ret
strdup: mov     w0, #0x77
        ret
_ZdlPv: mov     w0, #0x77
        ret
        .global free
        .type   free, %function
free:   mov     w9, #1
        adrp    x10, res
        add     x10, x10, :lo12:res
        str     w9, [x10, #0x50]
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
res:    .space  0x60                    // the results
