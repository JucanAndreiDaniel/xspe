;;;; ps1.lisp - the PS1's R3000A recompiled: its code and RAM in the map, the time that its instructions take.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;; BY HAND (#1283): what a fetch, a load and a busy unit take, functions here. Wanted: DEFINE-ACCESS-COSTS in src/core.
;;;;
;;;; The machine's part of the R3000A's recompiler (the MIPS glue is mips.lisp, loaded before this). A recompiled run is
;;;; the interpreter's run instruction for instruction, its time too (src/sys/ps1/sched.lisp): DEFINE-REC-MACHINE's
;;;; :costs, guest.lisp.
;;;;
;;;;  - Code. A block runs from RAM's first 2 MiB through KUSEG (00000000h), KSEG0 (80000000h) or KSEG1 (A0000000h). A
;;;;    write to a line that a block was made from (any RAM-WRITE: the CPU, DMA, the HLE BIOS) drops it before the next
;;;;    block runs, and a store that a block makes into one leaves it.
;;;;  - Loads. A load whose address is in RAM (any mirror and segment but KSEG2) or KUSEG/KSEG0 scratchpad reads it
;;;;    natively (REC-MEM-READ), with scratchpad loads recording zero waitstates for cycle-exact accounting. Before any
;;;;    other (a port, the ROM, the expansion regions, KSEG2) the block is left: the run loop brings time and the events
;;;;    up to it and steps it.
;;;;  - The stack. The PS1's programs keep their stack in RAM (its ABI's sp, machine.cmake's XSPE_MACHINE_STACK_RAM): a
;;;;    load or store at a static offset from sp is one host access (mips.lisp, "The direct guest stack").
;;;;  - Time. A fetch goes through the instruction cache (FETCH-CYCLES), 7 cycles at the most, an uncached word of RAM; a
;;;;    load of RAM waits 6. The multiplier and the GTE keep themselves busy 36 and 44 cycles at the most, a divide and
;;;;    NCDT (timing3k.lisp), which the instruction after waits for, and one more. --cpi N gives each instruction N.
;;;;  - What a block does not start in, nor go on in: the cache isolated (SR.IsC: loads and stores are then the cache's),
;;;;    a DMA burst (a CPU read would wait for it), an interrupt to take.

(in-package :rec)

;; A load or store through the machine's map (src/sys/ps1/bus.lisp): an address below C0000000h whose physical one
;; (AND 1FFFFFFFh) is below 800000h is RAM, mirrored every 2 MiB: guest memory's host address + (address AND 1FFFFFh),
;; its bytes in the guest's order, which is the host's (little-endian). Loads and stores to KUSEG/KSEG0 scratchpad
;; (1F800000h/9F800000h + 0..3FFh, excluding KSEG1 BF800000h) access directly with zero waitstates (loads record their
;; zero-wait count and last dynamic position so REC-ACCOUNT stays cycle-exact); stores to RAM check the code-line watch
;; table first and fall back to the interpreter when a line holds translated code.
(define-rec-ram-read :align (:window #x1F800000 #x400 #x7FFFFFFF :zero-wait t) (:below #xC0000000) (:clear #x1F800000) (:mask #x1FFFFF))
(define-rec-ram-write :align (:window #x1F800000 #x400 #x7FFFFFFF) (:below #xC0000000) (:clear #x1F800000) (:mask #x1FFFFF) (:code :sys.ps1))

(defun ps1-rec-step (cpu)
  "step one interpreted instruction from the recompiler; bill to :step (no-op when already in :step)"
  (declare (type isa.mips::mips cpu))
  (lib:with-time-bucket-void (:step)
    (sys.ps1::ps1-cpu-step cpu))
  nil)

(define-rec-machine :sys.ps1 isa.mips::r3000a
  :step isa.mips::r3000a-step :steps sys.ps1::ps1-cpu-run :insns sys.ps1::*insns* :takes isa.mips::r3000a-take-exception
  :costs (:one ps1-rec-step :now sys.ps1::*now* :next-event sys.ps1::*next-event* :each sys.ps1::*cpi*
          :fetch (sys.ps1::fetch-cycles sys.ps1::fetch-run-cycles 7 sys.ps1::fetch-line-cycles) :load 6
          :waits (45 isa.mips::r3k-reads-hilo isa.mips::r3k-waits-gte)
          :record (sys.ps1::*fetch-cycles* sys.ps1::*data-cycles* sys.ps1::*fetch-word*) :charge sys.ps1::ps1-cpu-charge)
  :inside (:below #xC0000000 :mask #x1FFFFFFF :ranges ((0 #x800000) (#x1F800000 #x400)))   ; RAM's mirrors, the scratchpad
  :pending ((logbitp 16 (aref (isa.mips::mips-cop0 cpu) 12)) (> sys.ps1::*dma-busy-until* sys.ps1::*now*)
            (isa.mips::r3000a-interrupt-pending-p cpu)))

(defun sys.ps1::ps1-run-bucket ()
  "the time bucket that PS1-RUN bills CPU execution to: :cpu when JIT is active, :step under --interp"
  (if (= *rec-enabled* 0) lib:+tb-step+ lib:+tb-cpu+))
