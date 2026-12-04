// SPDX-License-Identifier: GPL-3.0-or-later
// The nn hooks' string and memory functions (libc_str) from A64 code
// (nnstrr.lisp): a program that exports 27 of them, each with a body
// that does nothing (it answers 0x77). The main thread calls each with
// our own strings and buffers, and writes each result to `res`, 8 bytes a
// call, in the order of nnstrr.lisp's list: a length as it is, a
// comparison as 32 bits, a pointer as its offset from the string or the
// buffer that it is in (-1 for NULL). The buffers (`bufs`) keep what the
// copies wrote. Then svc #0x7 (ExitProcess).
// Keep the order of the calls and nnstrr.lisp's list in step.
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
        adr     x0, s_hello
        bl      strlen
        str     x0, [x20, #0x0]
        adr     x0, s_hello
        mov     x1, #0x5
        bl      strnlen
        str     x0, [x20, #0x8]
        adr     x0, s_hello
        adr     x1, s_hellp
        bl      strcmp
        str     w0, [x20, #0x10]
        adr     x0, s_hi
        adr     x1, s_a
        bl      strcmp
        str     w0, [x20, #0x18]
        adr     x0, s_hello
        adr     x1, s_hellp
        bl      strcoll
        str     w0, [x20, #0x20]
        adr     x0, s_hello
        adr     x1, s_hellp
        mov     x2, #0x8
        bl      strncmp
        str     w0, [x20, #0x28]
        adr     x0, s_hello
        adr     x1, s_hellp
        mov     x2, #0x9
        bl      strncmp
        str     w0, [x20, #0x30]
        adr     x0, s_hello
        adr     x1, s_hellp
        mov     x2, #0x0
        bl      strncmp
        str     w0, [x20, #0x38]
        adr     x0, s_world
        adr     x1, s_worldu
        bl      strcasecmp
        str     w0, [x20, #0x40]
        adr     x0, s_hello
        adr     x1, s_hellp
        bl      strcasecmp
        str     w0, [x20, #0x48]
        adr     x0, s_world
        adr     x1, s_worlx
        mov     x2, #0x5
        bl      strncasecmp
        str     w0, [x20, #0x50]
        adr     x0, s_world
        adr     x1, s_worlx
        mov     x2, #0x4
        bl      strncasecmp
        str     w0, [x20, #0x58]
        adr     x0, s_world
        adr     x1, s_worlx
        mov     x2, #0x5
        mov     x3, #0x0
        bl      strncasecmp_l
        str     w0, [x20, #0x60]
        adr     x0, s_hello
        adr     x1, s_hellp
        mov     x2, #0x8
        bl      memcmp
        str     w0, [x20, #0x68]
        adr     x0, s_hello
        adr     x1, s_hellp
        mov     x2, #0x9
        bl      memcmp
        str     w0, [x20, #0x70]
        adr     x0, s_hi
        adr     x1, s_a
        mov     x2, #0x1
        bl      memcmp
        str     w0, [x20, #0x78]
        mov     x0, #0x0
        mov     x1, #0x0
        mov     x2, #0x0
        bl      memcmp
        str     w0, [x20, #0x80]
        adr     x0, s_hello
        mov     x1, #0x157
        mov     x2, #0xc
        adr     x19, s_hello
        bl      memchr
        PTR     0x88
        adr     x0, s_hello
        mov     x1, #0x57
        mov     x2, #0x7
        adr     x19, s_hello
        bl      memchr
        PTR     0x90
        adr     x0, s_hello
        mov     x1, #0x6f
        adr     x19, s_hello
        bl      strchr
        PTR     0x98
        adr     x0, s_hello
        mov     x1, #0x6f
        adr     x19, s_hello
        bl      strrchr
        PTR     0xa0
        adr     x0, s_hello
        mov     x1, #0x0
        adr     x19, s_hello
        bl      strchr
        PTR     0xa8
        adr     x0, s_hello
        mov     x1, #0x7a
        adr     x19, s_hello
        bl      strchr
        PTR     0xb0
        adr     x0, s_hello
        mov     x1, #0x0
        adr     x19, s_hello
        bl      strrchr
        PTR     0xb8
        adr     x0, s_hello
        adr     x1, s_world
        adr     x19, s_hello
        bl      strstr
        PTR     0xc0
        adr     x0, s_hello
        adr     x1, s_empty
        adr     x19, s_hello
        bl      strstr
        PTR     0xc8
        adr     x0, s_world
        adr     x1, s_hello
        adr     x19, s_world
        bl      strstr
        PTR     0xd0
        adr     x0, s_hello
        adr     x1, s_worldu
        adr     x19, s_hello
        bl      strcasestr
        PTR     0xd8
        adr     x0, s_hello
        adr     x1, s_set
        adr     x19, s_hello
        bl      strpbrk
        PTR     0xe0
        adr     x0, s_world
        adr     x1, s_set
        adr     x19, s_world
        bl      strpbrk
        PTR     0xe8
        adr     x0, s_hello
        adr     x1, s_hel
        bl      strspn
        str     x0, [x20, #0xf0]
        adr     x0, s_hello
        adr     x1, s_set
        bl      strcspn
        str     x0, [x20, #0xf8]
        add     x0, x21, #0x0
        adr     x1, s_hello
        add     x19, x21, #0x0
        bl      strcpy
        PTR     0x100
        add     x0, x21, #0x0
        adr     x1, s_world
        add     x19, x21, #0x0
        bl      stpcpy
        PTR     0x108
        add     x0, x21, #0x0
        adr     x1, s_bang
        add     x19, x21, #0x0
        bl      strcat
        PTR     0x110
        add     x0, x21, #0x0
        adr     x1, s_hello
        mov     x2, #0x3
        add     x19, x21, #0x0
        bl      strncat
        PTR     0x118
        add     x0, x21, #0x0
        bl      strlen
        str     x0, [x20, #0x120]
        add     x0, x21, #0x10
        adr     x1, s_world
        mov     x2, #0x8
        add     x19, x21, #0x10
        bl      strncpy
        PTR     0x128
        add     x0, x21, #0x18
        adr     x1, s_hello
        mov     x2, #0x3
        add     x19, x21, #0x10
        bl      strncpy
        PTR     0x130
        add     x0, x21, #0x20
        adr     x1, s_hello
        mov     x2, #0x6
        bl      strlcpy
        str     x0, [x20, #0x138]
        add     x0, x21, #0x20
        adr     x1, s_world
        mov     x2, #0x9
        bl      strlcat
        str     x0, [x20, #0x140]
        add     x0, x21, #0x20
        adr     x1, s_world
        mov     x2, #0x4
        bl      strlcat
        str     x0, [x20, #0x148]
        add     x0, x21, #0x30
        mov     x1, #0x4
        mov     x2, #0x7a
        mov     x3, #0x6
        bl      memset_s
        str     w0, [x20, #0x150]
        mov     x0, #0x0
        mov     x1, #0x1
        mov     x2, #0x1
        mov     x3, #0x1
        bl      memset_s
        str     w0, [x20, #0x158]
        add     x0, x21, #0x34
        mov     x1, #0x4
        mov     x2, #0x79
        mov     x3, #0x2
        bl      memset_s
        str     w0, [x20, #0x160]
        add     x0, x21, #0x38
        adr     x1, s_tok
        add     x19, x21, #0x38
        bl      strcpy
        PTR     0x168
        add     x0, x21, #0x38
        adr     x1, s_delim
        add     x2, x21, #0x50
        add     x19, x21, #0x38
        bl      strtok_r
        PTR     0x170
        mov     x0, #0x0
        adr     x1, s_delim
        add     x2, x21, #0x50
        add     x19, x21, #0x38
        bl      strtok_r
        PTR     0x178
        mov     x0, #0x0
        adr     x1, s_delim
        add     x2, x21, #0x50
        add     x19, x21, #0x38
        bl      strtok_r
        PTR     0x180
        mov     x0, #0x0
        adr     x1, s_delim
        add     x2, x21, #0x50
        add     x19, x21, #0x38
        bl      strtok_r
        PTR     0x188
        mov     x0, #0x0
        adr     x1, s_delim
        add     x2, x21, #0x50
        add     x19, x21, #0x38
        bl      strtok_r
        PTR     0x190
        add     x0, x21, #0x48
        adr     x1, s_ab
        add     x19, x21, #0x48
        bl      strcpy
        PTR     0x198
        add     x0, x21, #0x48
        adr     x1, s_sp
        add     x19, x21, #0x48
        bl      strtok
        PTR     0x1a0
        mov     x0, #0x0
        adr     x1, s_sp
        add     x19, x21, #0x48
        bl      strtok
        PTR     0x1a8
        mov     x0, #0x0
        adr     x1, s_sp
        add     x19, x21, #0x48
        bl      strtok
        PTR     0x1b0
        svc     #0x7
        b       .
s_hello: .asciz  "Hello, World"
s_hellp: .asciz  "Hello, Wp"
s_world: .asciz  "World"
s_worldu: .asciz  "wORLD"
s_worlx: .asciz  "WORLX"
s_empty: .asciz  ""
s_set: .asciz  ", "
s_hel: .asciz  "Hel"
s_hi: .asciz  "\351"
s_a: .asciz  "a"
s_bang: .asciz  "!!"
s_tok: .asciz  "  a,b,,c  "
s_delim: .asciz  " ,"
s_ab: .asciz  "a b"
s_sp: .asciz  " "
        .p2align 2

        .text
        .global memchr
        .type   memchr, %function
memchr:
        mov     w0, #0x77
        ret
        .global memcmp
        .type   memcmp, %function
memcmp:
        mov     w0, #0x77
        ret
        .global memset_s
        .type   memset_s, %function
memset_s:
        mov     w0, #0x77
        ret
        .global stpcpy
        .type   stpcpy, %function
stpcpy:
        mov     w0, #0x77
        ret
        .global strcasecmp
        .type   strcasecmp, %function
strcasecmp:
        mov     w0, #0x77
        ret
        .global strcasestr
        .type   strcasestr, %function
strcasestr:
        mov     w0, #0x77
        ret
        .global strcat
        .type   strcat, %function
strcat:
        mov     w0, #0x77
        ret
        .global strchr
        .type   strchr, %function
strchr:
        mov     w0, #0x77
        ret
        .global strcmp
        .type   strcmp, %function
strcmp:
        mov     w0, #0x77
        ret
        .global strcoll
        .type   strcoll, %function
strcoll:
        mov     w0, #0x77
        ret
        .global strcpy
        .type   strcpy, %function
strcpy:
        mov     w0, #0x77
        ret
        .global strcspn
        .type   strcspn, %function
strcspn:
        mov     w0, #0x77
        ret
        .global strlcat
        .type   strlcat, %function
strlcat:
        mov     w0, #0x77
        ret
        .global strlcpy
        .type   strlcpy, %function
strlcpy:
        mov     w0, #0x77
        ret
        .global strlen
        .type   strlen, %function
strlen:
        mov     w0, #0x77
        ret
        .global strncasecmp
        .type   strncasecmp, %function
strncasecmp:
        mov     w0, #0x77
        ret
        .global strncasecmp_l
        .type   strncasecmp_l, %function
strncasecmp_l:
        mov     w0, #0x77
        ret
        .global strncat
        .type   strncat, %function
strncat:
        mov     w0, #0x77
        ret
        .global strncmp
        .type   strncmp, %function
strncmp:
        mov     w0, #0x77
        ret
        .global strncpy
        .type   strncpy, %function
strncpy:
        mov     w0, #0x77
        ret
        .global strnlen
        .type   strnlen, %function
strnlen:
        mov     w0, #0x77
        ret
        .global strpbrk
        .type   strpbrk, %function
strpbrk:
        mov     w0, #0x77
        ret
        .global strrchr
        .type   strrchr, %function
strrchr:
        mov     w0, #0x77
        ret
        .global strspn
        .type   strspn, %function
strspn:
        mov     w0, #0x77
        ret
        .global strstr
        .type   strstr, %function
strstr:
        mov     w0, #0x77
        ret
        .global strtok
        .type   strtok, %function
strtok:
        mov     w0, #0x77
        ret
        .global strtok_r
        .type   strtok_r, %function
strtok_r:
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
res:    .space  0x1c0                  // the results
        .p2align 4
bufs:
        .space  16              // b1
        .ascii  "xxxxxxxxxxxxxxxx"      // b2
        .space  16              // b3
        .ascii  "xxxxxxxx"      // b4
        .space  16              // b5
        .space  8              // b6
        .space  8              // save
