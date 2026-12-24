;;;; psp.lisp - the PSP's Allegrex recompiled: its RAM in the map, and the machine's facts.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The PSP's time is its instructions (sys.psp's cpu.lisp: the clock is them at +cpu-hz+, the vblank comes between
;;;; two runs of the CPU), so a recompiled run is the interpreted one instruction for instruction (guest.lisp,
;;;; DEFINE-REC-MACHINE). Code runs from RAM through the cached segments (sys.psp's DEFINE-CODE-WATCH); an HLE call's
;;;; stores count as the CPU's (bus.lisp, HLE-WRITE), and the loader writes its code before the CPU runs. VRAM, the
;;;; scratchpad and an address with nothing (a bus error) are the interpreter's, inside the block: the map has no
;;;; device. The branch at a block's end and its slot leave bd, slotk and slota as the steps do (mips.lisp).

(in-package :rec)

;;; A load from RAM. The machine's map (src/sys/psp/bus.lisp): an address
;;; whose physical one (AND 1FFFFFFFh: its kernel, uncached and mirror bits
;;; dropped) is in RAM is at guest memory's host address + that physical
;;; address (REC-X86-MEM's operand), its bytes in the guest's order, which is
;;; the host's (little-endian). The read is zero-extended, as the value's
;;; plans take it (:reg +LOADED-REG+).
(define-rec-ram-read :align (:mask #x1FFFFFFF) (:in #x08000000 #x0A000000)) ; sys.psp:+ram-base+, +ram-end+
;; a store through the map: none (mips.lisp, DEFINE-REC-RAM-WRITE: RAM holds code)
(define-rec-ram-write)

(define-rec-machine :sys.psp isa.mips::allegrex
  :step isa.mips::allegrex-step :run isa.mips::allegrex-run
  :steps sys.psp::cpu-steps :insns sys.psp:*cpu-insns*
  ;; an FPU compare's hazard, which the step counts down and a native instruction does not
  :pending (isa.mips::mips-fcch))
