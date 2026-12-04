// SPDX-License-Identifier: GPL-3.0-or-later
// fsp-srv from A64 code (fsrun.lisp): the main thread opens sm through
// svcConnectToNamedPort, gets fsp-srv from it, opens the game's RomFS with
// OpenDataStorageByCurrentProcess (200) and reads it with IStorage's Read
// (0): the image's header, the first entry of its file table (the header's
// u64 at 0x38), then that file's data (the header's data offset at 0x48 plus
// the entry's offset at 8, the entry's size at 0x10). Each request is in its
// TLS (TPIDRRO_EL0) as libnx's cmifMakeRequest lays it out, with a B
// buffer for the bytes read. It closes the three sessions and ends with
// svc #0x7 (ExitProcess). The results go to `res`, the bytes read after them.
        .section .text.crt0, "ax"
        .global _start
_start: b       start
        .word   __mod0 - _start         // MOD0's offset
        .space  0x78                    // room for the NRO header
start:  adrp    x20, res
        add     x20, x20, :lo12:res
        mrs     x21, tpidrro_el0        // the message buffer

        adr     x1, sm_name             // ConnectToNamedPort("sm:")
        svc     #0x1f
        str     w0, [x20, #0]
        mov     w19, w1

        adr     x1, m_get_fsp           // sm GetServiceHandle("fsp-srv")
        mov     x2, #5
        bl      copy
        mov     w0, w19
        svc     #0x21
        str     w0, [x20, #4]
        ldr     w1, [x21, #24]          // the CmifOutHeader's result
        str     w1, [x20, #8]
        ldr     w22, [x21, #12]         // the moved handle

        adr     x1, m_open              // fsp-srv OpenDataStorageByCurrentProcess
        mov     x2, #4
        bl      copy
        mov     w0, w22
        svc     #0x21
        str     w0, [x20, #12]
        ldr     w1, [x21, #24]
        str     w1, [x20, #16]
        ldr     w23, [x21, #12]         // the IStorage's session

        add     x24, x20, #0x40         // Read 0x50 at 0: the header
        mov     x0, #0
        mov     x1, #0x50
        mov     x2, x24
        bl      read
        str     w0, [x20, #20]
        str     w1, [x20, #24]

        add     x25, x20, #0x90         // Read 0x20 at the file table: the first file's entry
        ldr     x0, [x24, #0x38]
        mov     x1, #0x20
        mov     x2, x25
        bl      read
        str     w0, [x20, #28]
        str     w1, [x20, #32]

        ldr     x0, [x24, #0x48]        // Read its data: at the data's offset + the file's
        ldr     x3, [x25, #8]
        add     x0, x0, x3
        ldr     x1, [x25, #0x10]
        str     w1, [x20, #44]
        add     x2, x20, #0xb0
        bl      read
        str     w0, [x20, #36]
        str     w1, [x20, #40]

        mov     w0, w23                 // CloseHandle of the storage, fsp-srv and sm
        svc     #0x16
        str     w0, [x20, #48]
        mov     w0, w22
        svc     #0x16
        str     w0, [x20, #52]
        mov     w0, w19
        svc     #0x16
        str     w0, [x20, #56]
        svc     #0x7

// IStorage Read on w23 of X1 bytes at X0 into X2 -> w0 the SVC's result, w1 the reply's
read:   mov     x26, x30
        mov     x27, x0
        mov     x28, x1
        mov     x29, x2
        adr     x1, m_read
        mov     x2, #8
        bl      copy
        str     w28, [x21, #8]          // the B descriptor: the size, the address (below 4 GiB)
        str     w29, [x21, #12]
        str     x27, [x21, #48]         // the raw data: the offset, the size
        str     x28, [x21, #56]
        mov     w0, w23
        svc     #0x21
        ldr     w1, [x21, #24]
        ret     x26

// copy X2 doublewords from X1 to the message buffer
copy:   mov     x3, x21
1:      ldr     x4, [x1]
        str     x4, [x3]
        add     x1, x1, #8
        add     x3, x3, #8
        subs    x2, x2, #1
        b.ne    1b
        ret

        .p2align 3
sm_name: .asciz "sm:"
        .p2align 3
// type 4; 10 data words from 8, the CmifInHeader at 0x10: command 1, the name
m_get_fsp:
        .word   4, 10, 0, 0, 0x49434653, 0, 1, 0
        .ascii  "fsp-srv\0"
        .word   0, 0
// type 4; 8 data words from 8, the CmifInHeader at 0x10: command 200
m_open:
        .word   4, 8, 0, 0, 0x49434653, 0, 200, 0
// type 4 with one B descriptor; 12 data words from 0x14, the CmifInHeader
// at 0x20 (the next 16-byte boundary): command 0, then the raw offset and
// size; read patches the descriptor and the raw data
m_read:
        .word   0x01000004, 12, 0, 0, 0, 0, 0, 0
        .word   0x49434653, 0, 0, 0, 0, 0, 0, 0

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
res:    .space  0x100                   // the results at 0, the bytes read from 0x40
