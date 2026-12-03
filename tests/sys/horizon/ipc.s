// SPDX-License-Identifier: GPL-3.0-or-later
// IPC from A64 code (ipcrun.lisp): the main thread opens sm through
// svcConnectToNamedPort, writes CMIF requests into its TLS (TPIDRRO_EL0) as
// libnx's cmifMakeRequest lays them out, and sends them with
// svcSendSyncRequest: sm's RegisterClient (with a pid) and
// GetServiceHandle("set"), then set's GetLanguageCode. It closes both
// sessions with svcCloseHandle, and ends with svc #0x7 (ExitProcess). Each
// result goes to `res`, the first bytes of .data.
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
        str     w1, [x20, #4]
        mov     w19, w1

        adr     x1, m_register          // sm RegisterClient: the pid in the special header
        mov     x2, #8
        bl      copy
        mov     w0, w19
        svc     #0x21
        str     w0, [x20, #8]
        ldr     w1, [x21, #24]          // the CmifOutHeader's result
        str     w1, [x20, #12]

        adr     x1, m_get_set           // sm GetServiceHandle("set")
        mov     x2, #5
        bl      copy
        mov     w0, w19
        svc     #0x21
        str     w0, [x20, #16]
        ldr     w1, [x21, #8]           // the special header: one move handle
        str     w1, [x20, #20]
        ldr     w22, [x21, #12]         // the handle
        str     w22, [x20, #24]
        ldr     w1, [x21, #24]
        str     w1, [x20, #28]

        adr     x1, m_lang              // set GetLanguageCode
        mov     x2, #4
        bl      copy
        mov     w0, w22
        svc     #0x21
        str     w0, [x20, #32]
        ldr     w1, [x21, #24]
        str     w1, [x20, #36]
        ldr     x1, [x21, #32]          // the LanguageCode
        str     x1, [x20, #40]

        mov     w0, w22                 // CloseHandle(set), then a request on it: InvalidHandle
        svc     #0x16
        str     w0, [x20, #48]
        adr     x1, m_lang
        mov     x2, #4
        bl      copy
        mov     w0, w22
        svc     #0x21
        str     w0, [x20, #52]
        mov     w0, w19                 // CloseHandle(sm)
        svc     #0x16
        str     w0, [x20, #56]
        svc     #0x7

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
// type 4; 10 data words; a special header with the pid flag; the pid's 8
// bytes (the kernel writes them); the data words from 0x14, the
// CmifInHeader at 0x20 (the next 16-byte boundary): "SFCI", version 0,
// command 0, token 0, then the raw pid slot
m_register:
        .word   4, 0x8000000a, 1, 0, 0, 0, 0, 0
        .word   0x49434653, 0, 0, 0, 0, 0, 0, 0
// type 4; 10 data words from 8, the CmifInHeader at 0x10: command 1, the
// name "set", zero-padded to 8 bytes
m_get_set:
        .word   4, 10, 0, 0, 0x49434653, 0, 1, 0
        .ascii  "set\0\0\0\0\0"
        .word   0, 0
// type 4; 8 data words from 8, the CmifInHeader at 0x10: command 0
m_lang:
        .word   4, 8, 0, 0, 0x49434653, 0, 0, 0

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
res:    .space  0x40                    // the results, first in .data
