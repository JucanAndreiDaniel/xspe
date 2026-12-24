// SPDX-License-Identifier: GPL-3.0-or-later
// am and hid from A64 code (amhid.lisp), as a program's boot calls them:
// the main thread opens sm through svcConnectToNamedPort, gets appletOE from
// it, opens the application proxy (OpenApplicationProxy, 0, with the pid
// and the process's pseudo-handle 0xFFFF8001), its common state getter (0),
// that getter's message event (GetEventHandle, 0), waits on the event with
// no timeout, takes the message that waits (ReceiveMessage, 1:
// FocusStateChanged) and asks again (NoMessages, 0x680: no
// PerformanceModeChanged at the launch), the focus state (9) and the
// operation mode (5). Then it gets hid, makes its
// applet resource (CreateAppletResource, 0), gets the shared memory
// (GetSharedMemoryHandle, 0), maps it read-only at 0x30000000
// (svcMapSharedMemory), says the styles and ids it supports
// (SetSupportedNpadStyleSet, 100; SetSupportedNpadIdType, 102, with an X
// buffer of three ids), and reads Npad No1's style, the full-key ring's
// tail and the latest state's sampling number, buttons and attributes.
// It unmaps the memory, closes every handle and ends with svc #0x7
// (ExitProcess). Each request is in the TLS (TPIDRRO_EL0) as libnx's
// cmifMakeRequest lays it out. The results go to `res`.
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

        mov     w0, w19                 // sm GetServiceHandle("appletOE")
        adr     x1, m_get_oe
        mov     x2, #5
        bl      send
        str     w0, [x20, #4]
        str     w1, [x20, #8]
        ldr     w22, [x21, #12]

        mov     w0, w22                 // appletOE OpenApplicationProxy
        adr     x1, m_open_proxy
        mov     x2, #7
        bl      send
        str     w0, [x20, #12]
        ldr     w1, [x21, #24]          // the special header moves one handle: the out header at 0x10
        str     w1, [x20, #16]
        ldr     w23, [x21, #12]

        mov     w0, w23                 // IApplicationProxy GetCommonStateGetter
        mov     w1, #0
        bl      plain
        str     w0, [x20, #20]
        str     w1, [x20, #24]
        ldr     w24, [x21, #12]

        mov     w0, w24                 // ICommonStateGetter GetEventHandle
        mov     w1, #0
        bl      plain
        str     w0, [x20, #28]
        str     w1, [x20, #32]
        ldr     w25, [x21, #12]

        add     x1, x20, #0xe0          // WaitSynchronization on the event, timeout 0
        str     w25, [x1]
        mov     w2, #1
        mov     x3, #0
        svc     #0x18
        str     w0, [x20, #36]

        mov     w0, w24                 // ReceiveMessage, two times
        mov     w1, #1
        bl      plain
        str     w1, [x20, #40]
        ldr     w1, [x21, #32]          // the message: the raw data after the out header
        str     w1, [x20, #44]
        mov     w0, w24
        mov     w1, #1
        bl      plain
        str     w1, [x20, #48]
        ldr     w1, [x21, #32]
        str     w1, [x20, #52]

        mov     w0, w24                 // GetCurrentFocusState
        mov     w1, #9
        bl      plain
        str     w1, [x20, #56]
        ldrb    w1, [x21, #32]
        str     w1, [x20, #60]
        mov     w0, w24                 // GetOperationMode
        mov     w1, #5
        bl      plain
        str     w1, [x20, #64]
        ldrb    w1, [x21, #32]
        str     w1, [x20, #68]

        mov     w0, w19                 // sm GetServiceHandle("hid")
        adr     x1, m_get_hid
        mov     x2, #5
        bl      send
        str     w0, [x20, #72]
        str     w1, [x20, #76]
        ldr     w26, [x21, #12]

        mov     w0, w26                 // hid CreateAppletResource
        adr     x1, m_create
        mov     x2, #7
        bl      send
        str     w0, [x20, #80]
        ldr     w1, [x21, #24]
        str     w1, [x20, #84]
        ldr     w27, [x21, #12]

        mov     w0, w27                 // IAppletResource GetSharedMemoryHandle
        mov     w1, #0
        bl      plain
        str     w0, [x20, #88]
        str     w1, [x20, #92]
        ldr     w28, [x21, #12]

        mov     w0, w28                 // MapSharedMemory 0x40000 bytes at 0x30000000, read only
        mov     x1, #0x30000000
        mov     x2, #0x40000
        mov     w3, #1
        svc     #0x13
        str     w0, [x20, #96]

        mov     w0, w26                 // SetSupportedNpadStyleSet FullKey|Handheld|JoyDual|JoyLeft|JoyRight
        adr     x1, m_styles
        mov     x2, #8
        bl      send
        str     w0, [x20, #100]
        ldr     w1, [x21, #24]
        str     w1, [x20, #104]

        add     x1, x20, #0xf0          // SetSupportedNpadIdType No1, No2, Handheld
        mov     w2, #0
        str     w2, [x1]
        mov     w2, #1
        str     w2, [x1, #4]
        mov     w2, #0x20
        str     w2, [x1, #8]
        mov     w0, w26
        adr     x1, m_ids
        mov     x2, #8
        bl      send_x
        str     w0, [x20, #108]
        ldr     w1, [x21, #24]
        str     w1, [x20, #112]

        mov     x9, #0x9a00             // Npad No1 at 0x9a00 of the memory
        movk    x9, #0x3000, lsl #16
        ldr     w1, [x9]                // its style
        str     w1, [x20, #116]
        add     x10, x9, #0x28          // the full-key ring: its tail at 0x10
        ldr     x11, [x10, #0x10]
        str     w11, [x20, #120]
        mov     x12, #0x30              // the latest entry's state: 0x20 + tail * 0x30 + 8
        madd    x12, x11, x12, x10
        add     x12, x12, #0x28
        ldr     x1, [x12]               // its sampling number, buttons, attributes
        str     w1, [x20, #124]
        ldr     x1, [x12, #8]
        str     w1, [x20, #128]
        ldr     w1, [x12, #0x20]
        str     w1, [x20, #132]

        mov     w0, w28                 // UnmapSharedMemory
        mov     x1, #0x30000000
        mov     x2, #0x40000
        svc     #0x14
        str     w0, [x20, #136]

        mov     w0, w28                 // CloseHandle of each handle, the last first
        svc     #0x16
        str     w0, [x20, #140]
        mov     w0, w27
        svc     #0x16
        str     w0, [x20, #144]
        mov     w0, w26
        svc     #0x16
        str     w0, [x20, #148]
        mov     w0, w25
        svc     #0x16
        str     w0, [x20, #152]
        mov     w0, w24
        svc     #0x16
        str     w0, [x20, #156]
        mov     w0, w23
        svc     #0x16
        str     w0, [x20, #160]
        mov     w0, w22
        svc     #0x16
        str     w0, [x20, #164]
        mov     w0, w19
        svc     #0x16
        str     w0, [x20, #168]
        svc     #0x7

// a request with no argument: command W1 on handle W0 -> w0 the SVC's
// result, w1 the reply's (a reply with a special header has its out header
// at 0x10 too, as one or two handles fit before it)
plain:  mov     x29, x30
        mov     w9, w0
        mov     w11, w1
        adr     x1, m_plain
        mov     x2, #4
        bl      copy
        str     w11, [x21, #24]         // the CmifInHeader's command
        mov     w0, w9
        svc     #0x21
        ldr     w1, [x21, #24]
        ret     x29
// copy X2 doublewords from X1 to the message buffer and send it on W0
send:   mov     x29, x30
        mov     w9, w0
        bl      copy
        mov     w0, w9
        svc     #0x21
        ldr     w1, [x21, #24]
        ret     x29
// as send, with the X descriptor of the 12 bytes of ids at res + 0xf0
send_x: mov     x29, x30
        mov     w9, w0
        bl      copy
        add     x3, x20, #0xf0
        str     w3, [x21, #24]          // the descriptor's address (below 4 GiB), its size 12, counter 0
        mov     w0, w9
        svc     #0x21
        ldr     w1, [x21, #24]
        ret     x29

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
m_get_oe:
        .word   4, 10, 0, 0, 0x49434653, 0, 1, 0
        .ascii  "appletOE"
        .word   0, 0
m_get_hid:
        .word   4, 10, 0, 0, 0x49434653, 0, 1, 0
        .ascii  "hid\0\0\0\0\0"
        .word   0, 0
// type 4; 8 data words; the CmifInHeader at 0x10, its command patched by plain
m_plain:
        .word   4, 8, 0, 0, 0x49434653, 0, 0, 0
// type 4, a special header (the pid, one copy handle): the pid at 0xc, the
// handle at 0x14; 10 data words; the CmifInHeader at 0x20: command 0, the
// reserved u64
m_open_proxy:
        .word   4, 0x8000000a, 3, 0, 0, 0xffff8001, 0, 0
        .word   0x49434653, 0, 0, 0, 0, 0
// the special header with the pid alone; the CmifInHeader at 0x20:
// command 0, the applet resource user id 0
m_create:
        .word   4, 0x8000000a, 1, 0, 0, 0, 0, 0
        .word   0x49434653, 0, 0, 0, 0, 0
// the pid; 12 data words; command 100, the style set 0x1f, padding, the id 0
m_styles:
        .word   4, 0x8000000c, 1, 0, 0, 0, 0, 0
        .word   0x49434653, 0, 100, 0, 0x1f, 0, 0, 0
// one X descriptor (index 0, 12 bytes; send_x patches its address) after
// the pid; 10 data words; command 102, the applet resource user id 0
m_ids:
        .word   0x00010004, 0x8000000a, 1, 0, 0, 0x000c0000, 0, 0
        .word   0x49434653, 0, 102, 0, 0, 0, 0, 0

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
res:    .space  0x100                   // the results; the handle to wait on at 0xe0, the ids at 0xf0
