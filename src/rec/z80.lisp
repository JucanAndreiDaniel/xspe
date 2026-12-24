;;;; z80.lisp - shared Z80 recompiler glue: single-byte 4 T-state blocks, R/cycle accounting, run entry.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Shared by every machine whose machine.cmake sets XSPE_MACHINE_REC z80.
;;;; Uses the zero-file automatic pair (XSPE_AUTO_PAIR_z80x86 / z80a64 in
;;;; cmake/pairplans.cmake) and DEFINE-REC-BLOCK-GUEST (src/rec/guest.lisp)
;;;; without redefining any shared offset function of emit.lisp (#2987).
;;;;
;;;;  - Code. Eligibility comes from the machine's Z80-REC-CODE-P and reads
;;;;    come from its side-effect-free Z80-REC-PEEK8 (src/isa/z80/bus.lisp).
;;;;    Any bank switch or tracked RAM write calls Z80-REC-INVALIDATE, which
;;;;    drops the block cache before the next block lookup.
;;;;  - Time & R. Every native instruction in the block is a single-byte,
;;;;    4 T-state, side-effect-free register/ALU/flag/exchange instruction
;;;;    (src/isa/z80/ops.lisp). Each increments the 7-bit refresh counter R
;;;;    (preserving bit 7) and consumes exactly 4 T-states: the :charge of
;;;;    DEFINE-REC-PREFIX-RUN (guest.lisp), whose blocks stop strictly within
;;;;    the board's scanline/event budget.
;;;;  - Interrupts & HALT. A block runs only when no NMI edge, maskable IRQ,
;;;;    EI delay, HALT, or exception is pending. Fallback-only addresses
;;;;    step directly through Z80-STEP-DT without entering the block table.

(in-package :rec)

(define-rec-block-guest :z80)

(defun rec-fetch (addr)
  "side-effect-free opcode byte at 16-bit Z80 address ADDR; returns RST 38h
   (non-native) past eligible code so a block always ends cleanly"
  (declare (type u64 addr))
  (let ((a (logand addr #xFFFF)))
    (declare (type u32 a))
    (if (isa.z80::z80-rec-code-p a)
        (isa.z80::z80-rec-peek8 a)
        #xFF)))

;;; ---- R / T-state accounting, invalidation, and interpreter entry -----------------------------------

(declaim (type u8 *rec-z80-dirty*) (type u64 *rec-z80-resets*))
(defparameter *rec-z80-dirty* 0 "1: drop the block cache before the next lookup")
(defparameter *rec-z80-resets* 0 "block cache drops requested by Z80-REC-INVALIDATE")

;; a native instruction: 4 T-states, and one more in the 7 bits of R that count
(define-rec-prefix-run isa.z80::z80 :step isa.z80::z80-step :cost 4 :stops ((isa.z80::z80-halt cpu))
  :charge (let ((r (isa.z80::z80-r cpu)))
            (declare (type u8 r))
            (setf (isa.z80::z80-r cpu) (logior (logand r #x80) (logand (+ r n) #x7F))
                  (isa.z80::z80-cycles cpu) (wrap 64 (+ (isa.z80::z80-cycles cpu) (* 4 n))))))

(defun isa.z80::z80-rec-invalidate ()
  "mark the Z80 block cache dirty (dropped safely before the next lookup)"
  (setq *rec-z80-dirty* 1)
  nil)

(defun rec-z80-check-dirty ()
  (when (/= *rec-z80-dirty* 0)
    (rec-reset)
    (setq *rec-z80-dirty* 0
          *rec-z80-resets* (+ *rec-z80-resets* 1)))
  nil)

(defun rec-z80-pending-event-p (cpu)
  "true when NMI rising edge, maskable IRQ, EI delay, HALT, or exception prevents entering a block"
  (declare (type isa.z80::z80 cpu))
  (or (/= (isa.z80::z80-halt cpu) 0)
      (/= (isa.z80::z80-eidelay cpu) 0)
      (/= (isa.z80::z80-exc cpu) 0)
      (and (= (isa.z80::z80-nmi cpu) 1) (= (isa.z80::z80-nmilast cpu) 0))
      (and (= (isa.z80::z80-irq cpu) 1) (= (isa.z80::z80-iff1 cpu) 1))))

(defun isa.z80::z80-step-block-dt (cpu budget room &optional (min-cycles 0))
  "run a recompiled Z80 block at CPU's PC when eligible, else one interpreted step;
   sets ISA.Z80:*Z80-LAST-RAN* and returns elapsed T-states (clamped below at MIN-CYCLES)"
  (declare (type isa.z80::z80 cpu) (type u32 budget room min-cycles))
  (let* ((pc (isa.z80::z80-pc cpu))
         (a (logand pc #xFFFF)))
    (declare (type u32 pc a))
    (if (or (= *rec-enabled* 0)
            (rec-z80-pending-event-p cpu)
            (not (isa.z80::z80-rec-code-p a))
            (not (rec-native-p (isa.z80::z80-rec-peek8 a))))
        (progn
          (setq isa.z80::*z80-last-ran* 1)
          (isa.z80::z80-step-dt cpu min-cycles))
        (progn
          (rec-z80-check-dirty)
          (let* ((before (isa.z80::z80-cycles cpu)) (ran (rec-run-prefix cpu (rec-lookup pc) budget room)))
            (declare (type u64 before) (type u32 ran))
            (setq isa.z80::*z80-last-ran* (max ran 1))
            (if (= ran 0)
                (isa.z80::z80-step-dt cpu min-cycles)
                (max min-cycles (wrap 32 (- (isa.z80::z80-cycles cpu) before)))))))))

(defun rec-summary ()
  "print the Z80 recompiler's block and native-instruction counts"
  (rec-say-blocks)
  (host-write-string " (invalidations ") (host-write-udec *rec-z80-resets*) (host-write-string ")")
  (rec-say-runs))
