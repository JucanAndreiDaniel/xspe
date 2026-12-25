;;;; ppcwalk.lisp - check src/rec/ppc.lisp's syntactic predicates against isel:ppu-writes across all non-FP instructions.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; src/rec/ppc.lisp's ppu-hook-p, ppu-writes-msr-p and ppu-ends-block-p walk each instruction's canonical body
;;;; (isel::insn-canon) rather than symbolically executing every instruction through ppu-writes (which is slow on
;;;; LLE floating-point bodies with fp-flags). This test verifies on every non-FP instruction of the loaded PowerPC
;;;; model (Broadway, Cell, CellHV, Espresso, Xenon) that the syntactic predicates agree bit-for-bit with ppu-writes,
;;;; so an instruction that writes ppu-msr / ppu-npc or calls a hook through a helper cannot drift silently.

(in-package :rec)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun ppcwalk-fp-body-p (form)
    "true when canonical FORM uses floating-point NaN/flag primitives (fpu.lisp / ps.lisp fp-flags)"
    (cond ((or (atom form) (eq (car form) 'quote)) nil)
          ((and (symbolp (car form))
                (member (symbol-name (car form)) '("FNAN-P" "FSNAN-P" "FFLAGS") :test #'string=))
           t)
          (t (or (ppcwalk-fp-body-p (car form)) (ppcwalk-fp-body-p (cdr form))))))

  (let* ((hooks (remove nil (list (find-symbol "LV2-SYSCALL" :isa.ppc)
                                  (find-symbol "HLE-TRAP" :isa.ppc))))
         (checked 0) (skipped 0) (mismatches 0) (msr-hits 0) (npc-hits 0) (hook-hits 0))
    (dolist (insn (isa-insn-list 'isa.ppc::ppu))
      (if (ppcwalk-fp-body-p (isel::insn-canon insn))
          (incf skipped)
          (let* ((ws (isel:ppu-writes insn))
                 (old-hook (and (some (lambda (w)
                                        (let ((k (car w)))
                                          (and (consp k) (eq (car k) :effect) (member (second k) hooks))))
                                      ws)
                                t))
                 (old-msr (and (some (lambda (w)
                                       (let ((k (car w)))
                                         (and (consp k) (eq (car k) :place) (consp (second k))
                                              (eq (car (second k)) 'isa.ppc::ppu-msr))))
                                     ws)
                               t))
                 (old-npc (and (some (lambda (w)
                                       (let ((k (car w)))
                                         (and (consp k) (eq (car k) :place) (consp (second k))
                                              (eq (car (second k)) 'isa.ppc::ppu-npc))))
                                     ws)
                               t))
                 (old-end (and (or old-hook
                                   (and (or (rec-gc "CPU-BLOCK") (rec-hw "HW-CPU-BLOCK")) old-msr)
                                   old-npc)
                               t))
                 (new-hook (not (null (ppu-hook-p insn))))
                 (new-msr (not (null (ppu-writes-msr-p insn))))
                 (new-end (not (null (ppu-ends-block-p insn)))))
            (incf checked)
            (when new-msr (incf msr-hits))
            (when old-npc (incf npc-hits))
            (when new-hook (incf hook-hits))
            (unless (and (eq old-hook new-hook) (eq old-msr new-msr) (eq old-end new-end))
              (incf mismatches)
              (format t "FAIL ~A: hook ~S/~S msr ~S/~S end ~S/~S~%"
                      (insn-name insn) old-hook new-hook old-msr new-msr old-end new-end)))))
    (when (< checked 100)
      (error "ppcwalk: expected >= 100 non-FP instructions, got ~D" checked))
    (when (and (or (isa.ppc::ppu-model-has :oea) (isa.ppc::ppu-model-has :oea64))
               (= msr-hits 0))
      (error "ppcwalk: expected MSR-writing instructions on ~A, got 0" (isa-model 'isa.ppc::ppu)))
    (when (> mismatches 0)
      (error "ppcwalk: ~D predicate mismatch(es) against ppu-writes" mismatches))
    (format t "PASS: ppcwalk (~A): 0 mismatches~%" (isa-model 'isa.ppc::ppu))))
