// SPDX-License-Identifier: GPL-3.0-or-later
// The nn hooks from A64 code (nnrun.lisp): a program that exports
// functions the hook table declares, each with a body that answers wrong,
// so that a result shows whether the hook ran. Its read-only data has an
// SDK middleware label (version 9.3.0). The main thread calls each through
// the PLT, writes the results to `res` and ends with svc #0x7
// (ExitProcess):
//   * nn::os::GetCurrentCoreNumber: hooked, the thread's core (its own
//     code answers 77);
//   * ThreadManagerImplByHorizon::GetCurrentCoreNumber: hooked, though its
//     first instruction (ADR) reads the pc, so it has no original code to
//     run (its own code answers 78);
//   * putchar: declared, with no body here, so its own code runs (79).
        .section .text.crt0, "ax"
        .global _start
_start: b       start
        .word   __mod0 - _start         // MOD0's offset
        .space  0x78                    // room for the NRO header
start:  adrp    x20, res
        add     x20, x20, :lo12:res
        bl      _ZN2nn2os20GetCurrentCoreNumberEv
        str     w0, [x20, #0]
        mov     x0, #0x1234
        bl      _ZNK2nn2os6detail26ThreadManagerImplByHorizon20GetCurrentCoreNumberEv
        str     w0, [x20, #4]
        mov     w0, #0x41
        bl      putchar
        str     w0, [x20, #8]
        svc     #0x7
        b       .

        .text
        .global _ZN2nn2os20GetCurrentCoreNumberEv
        .type   _ZN2nn2os20GetCurrentCoreNumberEv, %function
_ZN2nn2os20GetCurrentCoreNumberEv:
        mov     w0, #77
        ret
        .global _ZNK2nn2os6detail26ThreadManagerImplByHorizon20GetCurrentCoreNumberEv
        .type   _ZNK2nn2os6detail26ThreadManagerImplByHorizon20GetCurrentCoreNumberEv, %function
_ZNK2nn2os6detail26ThreadManagerImplByHorizon20GetCurrentCoreNumberEv:
        adr     x9, .
        mov     w0, #78
        ret
        .global putchar
        .type   putchar, %function
putchar:
        mov     w0, #79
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
label:  .asciz  "SDK MW+Vendor+VendorSdk_nnSdk-9_3_0"

        .data
        .p2align 4
res:    .space  0x40                    // the results
