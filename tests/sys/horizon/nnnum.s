// SPDX-License-Identifier: GPL-3.0-or-later
// The nn hooks' character classes, number conversions and integer
// arithmetic (libc_str) from A64 code (nnnumr.lisp): a program that
// exports 35 of them, each with a body that does nothing (it answers
// 0x77). The main thread calls each with our own values and strings, and
// writes the results to `res` in the order of nnnumr.lisp's list: a
// class's results for 10 values as bytes ('0', 'G', 'f', ' ', '\t', '!',
// 0x7F, EOF, 0xE9, 0x141), an int as 32 bits, a long as 64, strtol's
// value and then its end as an offset in the string (-1 for NULL), ldiv's
// two words. Then svc #0x7 (ExitProcess).
// Keep the order of the calls and nnnumr.lisp's list in step.
        .macro  PTR off                 // x0 as its offset from x19, -1 for NULL
        cbz     x0, 1f
        sub     x0, x0, x19
        b       2f
1:      mov     x0, #-1
2:      str     x0, [x20, #\off]
        .endm

        .section .text.crt0, "ax"
        .global _start
_start: b       start
        .word   __mod0 - _start         // MOD0's offset
        .space  0x78                    // room for the NRO header
start:  adrp    x20, res
        add     x20, x20, :lo12:res
        adrp    x21, bufs
        add     x21, x21, :lo12:bufs
        mov     x0, #0x30
        bl      isalnum
        strb    w0, [x20, #0x0]
        mov     x0, #0x47
        bl      isalnum
        strb    w0, [x20, #0x1]
        mov     x0, #0x66
        bl      isalnum
        strb    w0, [x20, #0x2]
        mov     x0, #0x20
        bl      isalnum
        strb    w0, [x20, #0x3]
        mov     x0, #0x9
        bl      isalnum
        strb    w0, [x20, #0x4]
        mov     x0, #0x21
        bl      isalnum
        strb    w0, [x20, #0x5]
        mov     x0, #0x7f
        bl      isalnum
        strb    w0, [x20, #0x6]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      isalnum
        strb    w0, [x20, #0x7]
        mov     x0, #0xe9
        bl      isalnum
        strb    w0, [x20, #0x8]
        mov     x0, #0x141
        bl      isalnum
        strb    w0, [x20, #0x9]
        mov     x0, #0x30
        bl      isalpha
        strb    w0, [x20, #0x10]
        mov     x0, #0x47
        bl      isalpha
        strb    w0, [x20, #0x11]
        mov     x0, #0x66
        bl      isalpha
        strb    w0, [x20, #0x12]
        mov     x0, #0x20
        bl      isalpha
        strb    w0, [x20, #0x13]
        mov     x0, #0x9
        bl      isalpha
        strb    w0, [x20, #0x14]
        mov     x0, #0x21
        bl      isalpha
        strb    w0, [x20, #0x15]
        mov     x0, #0x7f
        bl      isalpha
        strb    w0, [x20, #0x16]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      isalpha
        strb    w0, [x20, #0x17]
        mov     x0, #0xe9
        bl      isalpha
        strb    w0, [x20, #0x18]
        mov     x0, #0x141
        bl      isalpha
        strb    w0, [x20, #0x19]
        mov     x0, #0x30
        bl      isblank
        strb    w0, [x20, #0x20]
        mov     x0, #0x47
        bl      isblank
        strb    w0, [x20, #0x21]
        mov     x0, #0x66
        bl      isblank
        strb    w0, [x20, #0x22]
        mov     x0, #0x20
        bl      isblank
        strb    w0, [x20, #0x23]
        mov     x0, #0x9
        bl      isblank
        strb    w0, [x20, #0x24]
        mov     x0, #0x21
        bl      isblank
        strb    w0, [x20, #0x25]
        mov     x0, #0x7f
        bl      isblank
        strb    w0, [x20, #0x26]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      isblank
        strb    w0, [x20, #0x27]
        mov     x0, #0xe9
        bl      isblank
        strb    w0, [x20, #0x28]
        mov     x0, #0x141
        bl      isblank
        strb    w0, [x20, #0x29]
        mov     x0, #0x30
        bl      iscntrl
        strb    w0, [x20, #0x30]
        mov     x0, #0x47
        bl      iscntrl
        strb    w0, [x20, #0x31]
        mov     x0, #0x66
        bl      iscntrl
        strb    w0, [x20, #0x32]
        mov     x0, #0x20
        bl      iscntrl
        strb    w0, [x20, #0x33]
        mov     x0, #0x9
        bl      iscntrl
        strb    w0, [x20, #0x34]
        mov     x0, #0x21
        bl      iscntrl
        strb    w0, [x20, #0x35]
        mov     x0, #0x7f
        bl      iscntrl
        strb    w0, [x20, #0x36]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      iscntrl
        strb    w0, [x20, #0x37]
        mov     x0, #0xe9
        bl      iscntrl
        strb    w0, [x20, #0x38]
        mov     x0, #0x141
        bl      iscntrl
        strb    w0, [x20, #0x39]
        mov     x0, #0x30
        bl      isdigit
        strb    w0, [x20, #0x40]
        mov     x0, #0x47
        bl      isdigit
        strb    w0, [x20, #0x41]
        mov     x0, #0x66
        bl      isdigit
        strb    w0, [x20, #0x42]
        mov     x0, #0x20
        bl      isdigit
        strb    w0, [x20, #0x43]
        mov     x0, #0x9
        bl      isdigit
        strb    w0, [x20, #0x44]
        mov     x0, #0x21
        bl      isdigit
        strb    w0, [x20, #0x45]
        mov     x0, #0x7f
        bl      isdigit
        strb    w0, [x20, #0x46]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      isdigit
        strb    w0, [x20, #0x47]
        mov     x0, #0xe9
        bl      isdigit
        strb    w0, [x20, #0x48]
        mov     x0, #0x141
        bl      isdigit
        strb    w0, [x20, #0x49]
        mov     x0, #0x30
        bl      isgraph
        strb    w0, [x20, #0x50]
        mov     x0, #0x47
        bl      isgraph
        strb    w0, [x20, #0x51]
        mov     x0, #0x66
        bl      isgraph
        strb    w0, [x20, #0x52]
        mov     x0, #0x20
        bl      isgraph
        strb    w0, [x20, #0x53]
        mov     x0, #0x9
        bl      isgraph
        strb    w0, [x20, #0x54]
        mov     x0, #0x21
        bl      isgraph
        strb    w0, [x20, #0x55]
        mov     x0, #0x7f
        bl      isgraph
        strb    w0, [x20, #0x56]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      isgraph
        strb    w0, [x20, #0x57]
        mov     x0, #0xe9
        bl      isgraph
        strb    w0, [x20, #0x58]
        mov     x0, #0x141
        bl      isgraph
        strb    w0, [x20, #0x59]
        mov     x0, #0x30
        bl      islower
        strb    w0, [x20, #0x60]
        mov     x0, #0x47
        bl      islower
        strb    w0, [x20, #0x61]
        mov     x0, #0x66
        bl      islower
        strb    w0, [x20, #0x62]
        mov     x0, #0x20
        bl      islower
        strb    w0, [x20, #0x63]
        mov     x0, #0x9
        bl      islower
        strb    w0, [x20, #0x64]
        mov     x0, #0x21
        bl      islower
        strb    w0, [x20, #0x65]
        mov     x0, #0x7f
        bl      islower
        strb    w0, [x20, #0x66]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      islower
        strb    w0, [x20, #0x67]
        mov     x0, #0xe9
        bl      islower
        strb    w0, [x20, #0x68]
        mov     x0, #0x141
        bl      islower
        strb    w0, [x20, #0x69]
        mov     x0, #0x30
        bl      isprint
        strb    w0, [x20, #0x70]
        mov     x0, #0x47
        bl      isprint
        strb    w0, [x20, #0x71]
        mov     x0, #0x66
        bl      isprint
        strb    w0, [x20, #0x72]
        mov     x0, #0x20
        bl      isprint
        strb    w0, [x20, #0x73]
        mov     x0, #0x9
        bl      isprint
        strb    w0, [x20, #0x74]
        mov     x0, #0x21
        bl      isprint
        strb    w0, [x20, #0x75]
        mov     x0, #0x7f
        bl      isprint
        strb    w0, [x20, #0x76]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      isprint
        strb    w0, [x20, #0x77]
        mov     x0, #0xe9
        bl      isprint
        strb    w0, [x20, #0x78]
        mov     x0, #0x141
        bl      isprint
        strb    w0, [x20, #0x79]
        mov     x0, #0x30
        bl      ispunct
        strb    w0, [x20, #0x80]
        mov     x0, #0x47
        bl      ispunct
        strb    w0, [x20, #0x81]
        mov     x0, #0x66
        bl      ispunct
        strb    w0, [x20, #0x82]
        mov     x0, #0x20
        bl      ispunct
        strb    w0, [x20, #0x83]
        mov     x0, #0x9
        bl      ispunct
        strb    w0, [x20, #0x84]
        mov     x0, #0x21
        bl      ispunct
        strb    w0, [x20, #0x85]
        mov     x0, #0x7f
        bl      ispunct
        strb    w0, [x20, #0x86]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      ispunct
        strb    w0, [x20, #0x87]
        mov     x0, #0xe9
        bl      ispunct
        strb    w0, [x20, #0x88]
        mov     x0, #0x141
        bl      ispunct
        strb    w0, [x20, #0x89]
        mov     x0, #0x30
        bl      isspace
        strb    w0, [x20, #0x90]
        mov     x0, #0x47
        bl      isspace
        strb    w0, [x20, #0x91]
        mov     x0, #0x66
        bl      isspace
        strb    w0, [x20, #0x92]
        mov     x0, #0x20
        bl      isspace
        strb    w0, [x20, #0x93]
        mov     x0, #0x9
        bl      isspace
        strb    w0, [x20, #0x94]
        mov     x0, #0x21
        bl      isspace
        strb    w0, [x20, #0x95]
        mov     x0, #0x7f
        bl      isspace
        strb    w0, [x20, #0x96]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      isspace
        strb    w0, [x20, #0x97]
        mov     x0, #0xe9
        bl      isspace
        strb    w0, [x20, #0x98]
        mov     x0, #0x141
        bl      isspace
        strb    w0, [x20, #0x99]
        mov     x0, #0x30
        bl      isupper
        strb    w0, [x20, #0xa0]
        mov     x0, #0x47
        bl      isupper
        strb    w0, [x20, #0xa1]
        mov     x0, #0x66
        bl      isupper
        strb    w0, [x20, #0xa2]
        mov     x0, #0x20
        bl      isupper
        strb    w0, [x20, #0xa3]
        mov     x0, #0x9
        bl      isupper
        strb    w0, [x20, #0xa4]
        mov     x0, #0x21
        bl      isupper
        strb    w0, [x20, #0xa5]
        mov     x0, #0x7f
        bl      isupper
        strb    w0, [x20, #0xa6]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      isupper
        strb    w0, [x20, #0xa7]
        mov     x0, #0xe9
        bl      isupper
        strb    w0, [x20, #0xa8]
        mov     x0, #0x141
        bl      isupper
        strb    w0, [x20, #0xa9]
        mov     x0, #0x30
        bl      isxdigit
        strb    w0, [x20, #0xb0]
        mov     x0, #0x47
        bl      isxdigit
        strb    w0, [x20, #0xb1]
        mov     x0, #0x66
        bl      isxdigit
        strb    w0, [x20, #0xb2]
        mov     x0, #0x20
        bl      isxdigit
        strb    w0, [x20, #0xb3]
        mov     x0, #0x9
        bl      isxdigit
        strb    w0, [x20, #0xb4]
        mov     x0, #0x21
        bl      isxdigit
        strb    w0, [x20, #0xb5]
        mov     x0, #0x7f
        bl      isxdigit
        strb    w0, [x20, #0xb6]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      isxdigit
        strb    w0, [x20, #0xb7]
        mov     x0, #0xe9
        bl      isxdigit
        strb    w0, [x20, #0xb8]
        mov     x0, #0x141
        bl      isxdigit
        strb    w0, [x20, #0xb9]
        mov     x0, #0x47
        bl      tolower
        str     w0, [x20, #0xc0]
        movz    x0, #0xffff
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      tolower
        str     w0, [x20, #0xc8]
        mov     x0, #0x5b
        bl      tolower
        str     w0, [x20, #0xd0]
        mov     x0, #0x66
        bl      toupper
        str     w0, [x20, #0xd8]
        mov     x0, #0x141
        bl      toupper
        str     w0, [x20, #0xe0]
        adr     x0, s_a1
        bl      atoi
        str     w0, [x20, #0xe8]
        adr     x0, s_a2
        bl      atoi
        str     w0, [x20, #0xf0]
        adr     x0, s_a3
        bl      atoi
        str     w0, [x20, #0xf8]
        adr     x0, s_a4
        bl      atol
        str     x0, [x20, #0x100]
        adr     x0, s_a5
        bl      atoll
        str     x0, [x20, #0x108]
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_x1
        add     x1, x21, #0x0
        mov     x2, #0x0
        adr     x19, s_x1
        bl      strtol
        str     x0, [x20, #0x110]
        ldr     x0, [x21]
        PTR     0x118
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_x2
        add     x1, x21, #0x0
        mov     x2, #0x0
        adr     x19, s_x2
        bl      strtol
        str     x0, [x20, #0x120]
        ldr     x0, [x21]
        PTR     0x128
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_x2
        add     x1, x21, #0x0
        mov     x2, #0x10
        adr     x19, s_x2
        bl      strtol
        str     x0, [x20, #0x130]
        ldr     x0, [x21]
        PTR     0x138
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_x3
        add     x1, x21, #0x0
        mov     x2, #0x0
        adr     x19, s_x3
        bl      strtol
        str     x0, [x20, #0x140]
        ldr     x0, [x21]
        PTR     0x148
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_x4
        add     x1, x21, #0x0
        mov     x2, #0x24
        adr     x19, s_x4
        bl      strtol
        str     x0, [x20, #0x150]
        ldr     x0, [x21]
        PTR     0x158
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_x5
        add     x1, x21, #0x0
        mov     x2, #0xa
        adr     x19, s_x5
        bl      strtol
        str     x0, [x20, #0x160]
        ldr     x0, [x21]
        PTR     0x168
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_x6
        add     x1, x21, #0x0
        mov     x2, #0xa
        adr     x19, s_x6
        bl      strtol
        str     x0, [x20, #0x170]
        ldr     x0, [x21]
        PTR     0x178
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_x7
        add     x1, x21, #0x0
        mov     x2, #0xa
        adr     x19, s_x7
        bl      strtol
        str     x0, [x20, #0x180]
        ldr     x0, [x21]
        PTR     0x188
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_x8
        add     x1, x21, #0x0
        mov     x2, #0xa
        adr     x19, s_x8
        bl      strtol
        str     x0, [x20, #0x190]
        ldr     x0, [x21]
        PTR     0x198
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_x9
        add     x1, x21, #0x0
        mov     x2, #0x1
        adr     x19, s_x9
        bl      strtol
        str     x0, [x20, #0x1a0]
        ldr     x0, [x21]
        PTR     0x1a8
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_u2
        add     x1, x21, #0x0
        mov     x2, #0xa
        adr     x19, s_u2
        bl      strtoul
        str     x0, [x20, #0x1b0]
        ldr     x0, [x21]
        PTR     0x1b8
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_u3
        add     x1, x21, #0x0
        mov     x2, #0xa
        adr     x19, s_u3
        bl      strtoul
        str     x0, [x20, #0x1c0]
        ldr     x0, [x21]
        PTR     0x1c8
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_l1
        add     x1, x21, #0x0
        mov     x2, #0xa
        adr     x19, s_l1
        bl      strtoll
        str     x0, [x20, #0x1d0]
        ldr     x0, [x21]
        PTR     0x1d8
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_q1
        add     x1, x21, #0x0
        mov     x2, #0x10
        adr     x19, s_q1
        bl      strtoull
        str     x0, [x20, #0x1e0]
        ldr     x0, [x21]
        PTR     0x1e8
        str     xzr, [x21]                 // end: NULL until a call writes it
        adr     x0, s_q2
        add     x1, x21, #0x0
        mov     x2, #0x10
        adr     x19, s_q2
        bl      strtoull
        str     x0, [x20, #0x1f0]
        ldr     x0, [x21]
        PTR     0x1f8
        adr     x0, s_u1
        mov     x1, #0x0
        mov     x2, #0xa
        bl      strtoul
        str     x0, [x20, #0x200]
        mov     x0, #0x7
        movz    x1, #0xfffe
        movk    x1, #0xffff, lsl #16
        movk    x1, #0xffff, lsl #32
        movk    x1, #0xffff, lsl #48
        bl      div
        str     x0, [x20, #0x208]
        mov     x0, #0x5
        mov     x1, #0x0
        bl      div
        str     x0, [x20, #0x210]
        movz    x0, #0x0
        movk    x0, #0x8000, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        movz    x1, #0xffff
        movk    x1, #0xffff, lsl #16
        movk    x1, #0xffff, lsl #32
        movk    x1, #0xffff, lsl #48
        bl      div
        str     x0, [x20, #0x218]
        movz    x0, #0xfff9
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        mov     x1, #0x2
        bl      ldiv
        str     x0, [x20, #0x220]
        str     x1, [x20, #0x228]
        movz    x0, #0x0
        movk    x0, #0x8000, lsl #48
        movz    x1, #0xffff
        movk    x1, #0xffff, lsl #16
        movk    x1, #0xffff, lsl #32
        movk    x1, #0xffff, lsl #48
        bl      ldiv
        str     x0, [x20, #0x230]
        str     x1, [x20, #0x238]
        movz    x0, #0xfffb
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      abs
        str     w0, [x20, #0x240]
        movz    x0, #0x0
        movk    x0, #0x8000, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      abs
        str     w0, [x20, #0x248]
        movz    x0, #0xfff9
        movk    x0, #0xffff, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      labs
        str     x0, [x20, #0x250]
        movz    x0, #0x0
        movk    x0, #0x8000, lsl #48
        bl      llabs
        str     x0, [x20, #0x258]
        mov     x0, #0x0
        bl      ffs
        str     w0, [x20, #0x260]
        mov     x0, #0x80
        bl      ffs
        str     w0, [x20, #0x268]
        movz    x0, #0x0
        movk    x0, #0x8000, lsl #16
        movk    x0, #0xffff, lsl #32
        movk    x0, #0xffff, lsl #48
        bl      ffs
        str     w0, [x20, #0x270]
        movz    x0, #0x0
        movk    x0, #0x100, lsl #32
        bl      ffsl
        str     w0, [x20, #0x278]
        movz    x0, #0x5678
        movk    x0, #0x1234, lsl #16
        bl      htonl
        str     x0, [x20, #0x280]
        movz    x0, #0x5678
        movk    x0, #0x1234, lsl #16
        bl      ntohl
        str     x0, [x20, #0x288]
        movz    x0, #0x1234
        movk    x0, #0xabcd, lsl #16
        bl      htons
        str     x0, [x20, #0x290]
        mov     x0, #0x1234
        bl      ntohs
        str     x0, [x20, #0x298]
        bl      rand
        str     w0, [x20, #0x2a0]
        bl      rand
        str     w0, [x20, #0x2a8]
        mov     x0, #0x1
        bl      srand
        bl      rand
        str     w0, [x20, #0x2b0]
        mov     x0, #0x0
        bl      srand
        bl      rand
        str     w0, [x20, #0x2b8]
        add     x0, x21, #0x8
        bl      rand_r
        str     w0, [x20, #0x2c0]
        add     x0, x21, #0x8
        bl      rand_r
        str     w0, [x20, #0x2c8]
        svc     #0x7
        b       .
s_a1: .asciz  "  -123abc"
s_a2: .asciz  "+42"
s_a3: .asciz  "2147483648"
s_a4: .asciz  "-9223372036854775808"
s_a5: .asciz  "\t\n 77"
s_x1: .asciz  " -0x1A"
s_x2: .asciz  "0x"
s_x3: .asciz  "0778"
s_x4: .asciz  "zz"
s_x5: .asciz  "  +"
s_x6: .asciz  "9223372036854775807"
s_x7: .asciz  "-9223372036854775808"
s_x8: .asciz  "9223372036854775808"
s_x9: .asciz  "1"
s_u1: .asciz  "-1"
s_u2: .asciz  "18446744073709551615"
s_u3: .asciz  "18446744073709551616"
s_l1: .asciz  "-12"
s_q1: .asciz  "FFFFFFFFFFFFFFFF"
s_q2: .asciz  "0X10"
        .p2align 2

        .text
        .global abs
        .type   abs, %function
abs:
        mov     w0, #0x77
        ret
        .global atoi
        .type   atoi, %function
atoi:
        mov     w0, #0x77
        ret
        .global atol
        .type   atol, %function
atol:
        mov     w0, #0x77
        ret
        .global atoll
        .type   atoll, %function
atoll:
        mov     w0, #0x77
        ret
        .global div
        .type   div, %function
div:
        mov     w0, #0x77
        ret
        .global ffs
        .type   ffs, %function
ffs:
        mov     w0, #0x77
        ret
        .global ffsl
        .type   ffsl, %function
ffsl:
        mov     w0, #0x77
        ret
        .global htonl
        .type   htonl, %function
htonl:
        mov     w0, #0x77
        ret
        .global htons
        .type   htons, %function
htons:
        mov     w0, #0x77
        ret
        .global isalnum
        .type   isalnum, %function
isalnum:
        mov     w0, #0x77
        ret
        .global isalpha
        .type   isalpha, %function
isalpha:
        mov     w0, #0x77
        ret
        .global isblank
        .type   isblank, %function
isblank:
        mov     w0, #0x77
        ret
        .global iscntrl
        .type   iscntrl, %function
iscntrl:
        mov     w0, #0x77
        ret
        .global isdigit
        .type   isdigit, %function
isdigit:
        mov     w0, #0x77
        ret
        .global isgraph
        .type   isgraph, %function
isgraph:
        mov     w0, #0x77
        ret
        .global islower
        .type   islower, %function
islower:
        mov     w0, #0x77
        ret
        .global isprint
        .type   isprint, %function
isprint:
        mov     w0, #0x77
        ret
        .global ispunct
        .type   ispunct, %function
ispunct:
        mov     w0, #0x77
        ret
        .global isspace
        .type   isspace, %function
isspace:
        mov     w0, #0x77
        ret
        .global isupper
        .type   isupper, %function
isupper:
        mov     w0, #0x77
        ret
        .global isxdigit
        .type   isxdigit, %function
isxdigit:
        mov     w0, #0x77
        ret
        .global labs
        .type   labs, %function
labs:
        mov     w0, #0x77
        ret
        .global ldiv
        .type   ldiv, %function
ldiv:
        mov     w0, #0x77
        ret
        .global llabs
        .type   llabs, %function
llabs:
        mov     w0, #0x77
        ret
        .global ntohl
        .type   ntohl, %function
ntohl:
        mov     w0, #0x77
        ret
        .global ntohs
        .type   ntohs, %function
ntohs:
        mov     w0, #0x77
        ret
        .global rand
        .type   rand, %function
rand:
        mov     w0, #0x77
        ret
        .global rand_r
        .type   rand_r, %function
rand_r:
        mov     w0, #0x77
        ret
        .global srand
        .type   srand, %function
srand:
        mov     w0, #0x77
        ret
        .global strtol
        .type   strtol, %function
strtol:
        mov     w0, #0x77
        ret
        .global strtoll
        .type   strtoll, %function
strtoll:
        mov     w0, #0x77
        ret
        .global strtoul
        .type   strtoul, %function
strtoul:
        mov     w0, #0x77
        ret
        .global strtoull
        .type   strtoull, %function
strtoull:
        mov     w0, #0x77
        ret
        .global tolower
        .type   tolower, %function
tolower:
        mov     w0, #0x77
        ret
        .global toupper
        .type   toupper, %function
toupper:
        mov     w0, #0x77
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
res:    .space  0x2d0                  // the results
bufs:   .quad   0                       // end
        .quad   1                       // seed
