// SPDX-License-Identifier: GPL-3.0-or-later
// The kernel's tests (kernel.lisp in the deterministic mode, kernhost.lisp
// lowered in the host mode): a program of four parts, the main thread's X0
// says which, X1 is its handle. Each part writes its results to `res`, the
// first bytes of .data, and ends with svc #0x7 (ExitProcess).
//   1  threads: CreateThread, StartThread, ExitThread, priorities, core
//      masks, WaitSynchronization, CloseHandle, SleepThread, the errors
//   2  a mutex and two condition variables as the SDK makes them (ldaxr,
//      stxr, ArbitrateLock, ArbitrateUnlock, WaitProcessWideKeyAtomic,
//      SignalProcessWideKey): a producer and a consumer of 10 values
//   3  WaitForAddress and SignalToAddress, their errors and timeouts
//   4  four threads on cores 0-2, each adding 1 to a word and 1 and 2 to a
//      pair of doublewords ITERS times with exclusives
        .section .text.crt0, "ax"
        .global _start
_start: b       start
        .word   __mod0 - _start         // MOD0's offset
        .space  0x78                    // room for the NRO header
start:  mov     w19, w1                 // the main thread's handle
        adrp    x20, res
        add     x20, x20, :lo12:res
        cmp     x0, #1
        b.eq    t_threads
        cmp     x0, #2
        b.eq    t_condvar
        cmp     x0, #3
        b.eq    t_arbiter
        cmp     x0, #4
        b.eq    t_atomic
        svc     #0x7

// ---- 1: threads ----------------------------------------------------------------------
t_threads:
        adr     x1, child               // priority 70: InvalidPriority
        mov     x2, #0
        adrp    x3, stack_a_top
        add     x3, x3, :lo12:stack_a_top
        mov     w4, #70
        mov     w5, #-2
        svc     #0x8
        str     w0, [x20, #0]
        adr     x1, child               // core 7: InvalidCoreId
        mov     w4, #44
        mov     w5, #7
        svc     #0x8
        str     w0, [x20, #4]
        adr     x1, child               // A: priority 40, the default core, argument 0x11
        mov     x2, #0x11
        mov     w4, #40
        mov     w5, #-2
        svc     #0x8
        str     w0, [x20, #8]
        mov     w21, w1
        adr     x1, child               // B: priority 50, core 1, argument 0x22
        mov     x2, #0x22
        adrp    x3, stack_b_top
        add     x3, x3, :lo12:stack_b_top
        mov     w4, #50
        mov     w5, #1
        svc     #0x8
        str     w0, [x20, #12]
        mov     w22, w1
        mov     w0, w21                 // start A, then again: InvalidState
        svc     #0x9
        str     w0, [x20, #16]
        mov     w0, w21
        svc     #0x9
        str     w0, [x20, #20]
        mov     w0, #0x1234             // no such handle: InvalidHandle
        svc     #0x9
        str     w0, [x20, #24]
        mov     w0, w22                 // B's priority 30, read back
        mov     w1, #30
        svc     #0xd
        str     w0, [x20, #28]
        mov     w1, w22
        svc     #0xc
        str     w0, [x20, #32]
        str     w1, [x20, #36]
        mov     w0, w22                 // priority 2, not the process's: InvalidPriority
        mov     w1, #2
        svc     #0xd
        str     w0, [x20, #40]
        mov     w0, w22                 // B on cores 0-1, ideal core 1, read back
        mov     w1, #1
        mov     x2, #3
        svc     #0xf
        str     w0, [x20, #44]
        mov     w2, w22
        svc     #0xe
        str     w0, [x20, #48]
        str     w1, [x20, #52]
        str     x2, [x20, #56]
        mov     w0, w22                 // an empty mask: InvalidCombination
        mov     w1, #-3
        mov     x2, #0
        svc     #0xf
        str     w0, [x20, #64]
        mov     w0, w22                 // ideal core 2 outside the mask: InvalidCombination
        mov     w1, #2
        mov     x2, #3
        svc     #0xf
        str     w0, [x20, #68]
        mov     w0, w22                 // core 4, not the process's: InvalidCoreId
        mov     w1, #-1
        mov     x2, #0x10
        svc     #0xf
        str     w0, [x20, #72]
        adrp    x23, hs
        add     x23, x23, :lo12:hs
        str     w21, [x23]
        str     w22, [x23, #4]
        mov     x1, x23                 // wait for A or B (not started): A
        mov     w2, #2
        mov     x3, #-1
        svc     #0x18
        str     w0, [x20, #80]
        str     w1, [x20, #84]
        mov     w0, w22                 // start B
        svc     #0x9
        str     w0, [x20, #76]
        add     x1, x23, #4             // wait for B
        mov     w2, #1
        mov     x3, #-1
        svc     #0x18
        str     w0, [x20, #88]
        str     w1, [x20, #92]
        mov     x1, x23                 // no handles, no time: TimedOut
        mov     w2, #0
        mov     x3, #0
        svc     #0x18
        str     w0, [x20, #96]
        mov     w4, #-32768             // the pseudo-handle 0xFFFF8000: InvalidHandle
        str     w4, [x23, #8]
        add     x1, x23, #8
        mov     w2, #1
        mov     x3, #0
        svc     #0x18
        str     w0, [x20, #100]
        mov     x1, x23                 // 65 handles: OutOfRange
        mov     w2, #65
        mov     x3, #0
        svc     #0x18
        str     w0, [x20, #104]
        mov     w0, w21                 // close A's handle, then again: InvalidHandle
        svc     #0x16
        str     w0, [x20, #108]
        mov     w0, w21
        svc     #0x16
        str     w0, [x20, #112]
        movz    x0, #0x4240             // sleep 1 ms, then the yields
        movk    x0, #0xf, lsl #16
        svc     #0xb
        mov     x0, #0
        svc     #0xb
        mov     x0, #-1
        svc     #0xb
        mov     w0, #1
        str     w0, [x20, #116]
        svc     #0x7

// a child: its argument at res + 0x80 + (argument >> 4) * 4, then it exits
child:  adrp    x9, res
        add     x9, x9, :lo12:res
        add     x9, x9, #0x80
        lsr     x10, x0, #4
        str     w0, [x9, x10, lsl #2]
        svc     #0xa

// ---- 2: a mutex and condition variables ------------------------------------------------
// sync: +0 the mutex, +4 "not empty", +8 "not full", +12 full, +16 the value,
// +24 the consumer's handle, +28 the consumer's sum
t_condvar:
        adrp    x21, sync
        add     x21, x21, :lo12:sync
        adr     x1, consumer
        mov     x2, #0
        adrp    x3, stack_a_top
        add     x3, x3, :lo12:stack_a_top
        mov     w4, #44
        mov     w5, #-2
        svc     #0x8
        str     w1, [x21, #24]
        mov     w0, w1
        svc     #0x9
        mov     w23, #1
p_loop: mov     x0, x21
        mov     w1, w19
        bl      lock
p_full: ldr     w2, [x21, #12]
        cbz     w2, p_put
        add     x0, x21, #8
        mov     x1, x21
        mov     w2, w19
        bl      cvwait
        b       p_full
p_put:  str     w23, [x21, #16]
        mov     w2, #1
        str     w2, [x21, #12]
        add     x0, x21, #4
        bl      cvsignal
        mov     x0, x21
        mov     w1, w19
        bl      unlock
        add     w23, w23, #1
        cmp     w23, #11
        b.ne    p_loop
        add     x1, x21, #24            // join the consumer
        mov     w2, #1
        mov     x3, #-1
        svc     #0x18
        str     w0, [x20, #0]
        ldr     w0, [x21, #28]
        str     w0, [x20, #4]
        ldr     w0, [x21, #0]           // the mutex is free at the end
        str     w0, [x20, #8]
        svc     #0x7

consumer:
        adrp    x21, sync
        add     x21, x21, :lo12:sync
        ldr     w19, [x21, #24]         // its own handle: its tag
        mov     w23, #10
        mov     w24, #0
c_loop: mov     x0, x21
        mov     w1, w19
        bl      lock
c_empty:
        ldr     w2, [x21, #12]
        cbnz    w2, c_take
        add     x0, x21, #4
        mov     x1, x21
        mov     w2, w19
        bl      cvwait
        b       c_empty
c_take: ldr     w2, [x21, #16]
        add     w24, w24, w2
        str     wzr, [x21, #12]
        add     x0, x21, #8
        bl      cvsignal
        mov     x0, x21
        mov     w1, w19
        bl      unlock
        subs    w23, w23, #1
        b.ne    c_loop
        str     w24, [x21, #28]
        svc     #0xa

// lock the mutex at x0 with tag w1, as the SDK does: take it when it is 0,
// else set the waiters bit and ArbitrateLock until it is handed over
lock:   mov     x5, x0
        mov     w6, w1
l_try:  ldaxr   w2, [x5]
        cbnz    w2, l_held
        stxr    w3, w6, [x5]
        cbnz    w3, l_try
        ret
l_held: tbnz    w2, #30, l_wait
        orr     w4, w2, #0x40000000
        stxr    w3, w4, [x5]
        cbnz    w3, l_try
        mov     w2, w4
l_wait: clrex
        and     w0, w2, #0xbfffffff
        mov     x1, x5
        mov     w2, w6
        svc     #0x1a
        ldr     w2, [x5]
        and     w2, w2, #0xbfffffff
        cmp     w2, w6
        b.ne    l_try
        ret

// unlock the mutex at x0 held with tag w1: 0 when nobody waits, else ArbitrateUnlock
unlock: mov     x5, x0
u_try:  ldxr    w2, [x5]
        cmp     w2, w1
        b.ne    u_slow
        stlxr   w3, wzr, [x5]
        cbnz    w3, u_try
        ret
u_slow: clrex
        mov     x0, x5
        svc     #0x1b
        ret

// wait on the condition variable at x0 with the mutex at x1 and tag w2
cvwait: mov     x4, x0
        mov     x0, x1
        mov     x1, x4
        mov     x3, #-1
        svc     #0x1c
        ret

// wake one waiter of the condition variable at x0
cvsignal:
        mov     w1, #1
        svc     #0x1d
        ret

// ---- 3: address arbitration ------------------------------------------------------------
// arb: +0 W, +4 W2, +16 1 once waiter 1 saw W not 0, +20 waiter 2's result, +24 handles
t_arbiter:
        adrp    x21, arb
        add     x21, x21, :lo12:arb
        add     x0, x21, #2             // a misaligned word: InvalidAddress
        mov     w1, #0
        mov     w2, #0
        mov     x3, #0
        svc     #0x34
        str     w0, [x20, #0]
        mov     x0, x21                 // type 7: InvalidEnumValue
        mov     w1, #7
        svc     #0x34
        str     w0, [x20, #4]
        mov     x0, x21                 // wait if W (0) equals 5: InvalidState
        mov     w1, #2
        mov     w2, #5
        mov     x3, #-1
        svc     #0x34
        str     w0, [x20, #8]
        mov     x0, x21                 // wait if W is less than 1, no time: TimedOut
        mov     w1, #0
        mov     w2, #1
        mov     x3, #0
        svc     #0x34
        str     w0, [x20, #12]
        mov     x0, x21                 // wait if W equals 0 for 2 ms: TimedOut
        mov     w1, #2
        mov     w2, #0
        movz    x3, #0x8480
        movk    x3, #0x1e, lsl #16
        svc     #0x34
        str     w0, [x20, #16]
        mov     x0, x21                 // increment W if it equals 7: InvalidState
        mov     w1, #1
        mov     w2, #7
        mov     w3, #1
        svc     #0x35
        str     w0, [x20, #20]
        mov     x0, x21                 // signal type 9: InvalidEnumValue
        mov     w1, #9
        svc     #0x35
        str     w0, [x20, #24]
        adr     x1, waiter1             // waiter 1 and waiter 2, started
        mov     x2, x21
        adrp    x3, stack_a_top
        add     x3, x3, :lo12:stack_a_top
        mov     w4, #44
        mov     w5, #-2
        svc     #0x8
        str     w1, [x21, #24]
        mov     w0, w1
        svc     #0x9
        adr     x1, waiter2
        mov     x2, x21
        adrp    x3, stack_b_top
        add     x3, x3, :lo12:stack_b_top
        mov     w4, #44
        mov     w5, #-2
        svc     #0x8
        str     w1, [x21, #28]
        mov     w0, w1
        svc     #0x9
        movz    x0, #0x4240             // sleep 1 ms: waiter 1 waits on W
        movk    x0, #0xf, lsl #16
        svc     #0xb
        mov     w0, #1                  // W = 1, then wake all of W's waiters
        str     w0, [x21]
        mov     x0, x21
        mov     w1, #0
        mov     w2, #0
        mov     w3, #-1
        svc     #0x35
        str     w0, [x20, #28]
a_spin: ldr     w0, [x21, #4]           // waiter 2 decremented W2 and waits
        cmn     w0, #1
        b.eq    a_wake
        mov     x0, #0
        svc     #0xb
        b       a_spin
a_wake: add     x0, x21, #4             // wake one waiter of W2
        mov     w1, #0
        mov     w2, #0
        mov     w3, #1
        svc     #0x35
        str     w0, [x20, #32]
        mov     x0, x21                 // W equals 1: it becomes 2
        mov     w1, #1
        mov     w2, #1
        mov     w3, #1
        svc     #0x35
        str     w0, [x20, #36]
        mov     x0, x21                 // W equals 2, nobody waits: it becomes 3
        mov     w1, #2
        mov     w2, #2
        mov     w3, #1
        svc     #0x35
        str     w0, [x20, #40]
        add     x1, x21, #24            // join both
        mov     w2, #1
        mov     x3, #-1
        svc     #0x18
        add     x1, x21, #28
        mov     w2, #1
        mov     x3, #-1
        svc     #0x18
        ldr     w0, [x21]
        str     w0, [x20, #44]
        ldr     w0, [x21, #4]
        str     w0, [x20, #48]
        ldr     w0, [x21, #16]
        str     w0, [x20, #52]
        ldr     w0, [x21, #20]
        str     w0, [x20, #56]
        svc     #0x7

// waiter 1: while W is 0, WaitForAddress(W, WaitIfEqual 0); then 1 (W is
// 1, 2 or 3 by then, as the threads ran)
waiter1:
        mov     x21, x0
w1_loop:
        ldr     w2, [x21]
        cbnz    w2, w1_done
        mov     x0, x21
        mov     w1, #2
        mov     w2, #0
        mov     x3, #-1
        svc     #0x34
        b       w1_loop
w1_done:
        mov     w2, #1
        str     w2, [x21, #16]
        svc     #0xa

// waiter 2: DecrementAndWaitIfLessThan(W2, 1): W2 becomes -1, it waits
waiter2:
        mov     x21, x0
        add     x0, x21, #4
        mov     w1, #1
        mov     w2, #1
        mov     x3, #-1
        svc     #0x34
        str     w0, [x21, #20]
        svc     #0xa

// ---- 4: exclusives on four threads ------------------------------------------------------
// cnt: +0 the word, +16 the pair (16-aligned); hs: the workers' handles
t_atomic:
        mov     w24, #0                 // three workers on cores 0, 1, 2
        adrp    x23, hs
        add     x23, x23, :lo12:hs
        adrp    x25, stacks
        add     x25, x25, :lo12:stacks
w_make: adr     x1, adder
        mov     x2, #0
        add     x25, x25, #0x4000
        mov     x3, x25
        mov     w4, #44
        mov     w5, w24
        svc     #0x8
        str     w0, [x20, w24, uxtw #2]
        str     w1, [x23, w24, uxtw #2]
        mov     w0, w1
        svc     #0x9
        add     w24, w24, #1
        cmp     w24, #3
        b.ne    w_make
        bl      add_loop
        mov     w24, #0                 // join them
w_join: add     x1, x23, w24, uxtw #2
        mov     w2, #1
        mov     x3, #-1
        svc     #0x18
        add     w24, w24, #1
        cmp     w24, #3
        b.ne    w_join
        adrp    x21, cnt
        add     x21, x21, :lo12:cnt
        ldr     w0, [x21]
        str     w0, [x20, #16]
        ldr     x0, [x21, #16]
        str     x0, [x20, #24]
        ldr     x0, [x21, #24]
        str     x0, [x20, #32]
        svc     #0x7

adder:  bl      add_loop
        svc     #0xa

// ITERS times: the word + 1 (ldaxr, stlxr), the pair + (1, 2) (ldaxp, stlxp)
add_loop:
        adrp    x21, cnt
        add     x21, x21, :lo12:cnt
        add     x22, x21, #16
        adrp    x9, res
        add     x9, x9, :lo12:res
        ldr     w9, [x9, #0xf8]
1:      ldaxr   w2, [x21]
        add     w2, w2, #1
        stlxr   w3, w2, [x21]
        cbnz    w3, 1b
2:      ldaxp   x4, x5, [x22]
        add     x4, x4, #1
        add     x5, x5, #2
        stlxp   w3, x4, x5, [x22]
        cbnz    w3, 2b
        subs    w9, w9, #1
        b.ne    1b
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
res:    .space  0xf8                    // the results, first in .data
iters:  .quad   0                       // res + 0xf8: ITERS of part 4, the test writes it
hs:     .space  16
sync:   .space  32
arb:    .space  32

        .bss
        .p2align 4
cnt:    .space  32
        .p2align 4
stack_a: .space 0x4000
stack_a_top:
stack_b: .space 0x4000
stack_b_top:
stacks: .space  0xc000
