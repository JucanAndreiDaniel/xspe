;;;; ppcx86p.lisp - PowerPC -> x86-64: every plan proved equal to the PPU semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; PPU-X86-TILINGS (ppcx86.lisp) gives, for each PPU instruction, variants
;;;; (cost guards writes assume): plans for each place the instruction writes
;;;; (a GPR, a state slot, memory), meant to hold whenever the GUARDS (tests
;;;; on the instruction's fields) do. For each variant and each write,
;;;; PROVE-SAME or PROVE-STORE-SAME (prove.lisp) compare, for every value of
;;;; the fields satisfying the guards, of the registers, the state slots and
;;;; memory:
;;;;
;;;;  - the guest side: what the PPU instruction writes there, as symexec
;;;;    finds it (PPU-EFFECTS), with the guest's own memory accesses
;;;;    (MEM-READ / MEM-WRITE: big-endian bytes at addresses modulo 2^32) and
;;;;    its state reads as (:slot s) leaves. The register fields are left
;;;;    free: (RA|0) stays (if (= ra 0) 0 (:reg ra)), and two register fields
;;;;    with equal values name one register (Ackermann's constraints,
;;;;    prove.lisp). Only the flag fields (rc, oe, lk, aa) and the register
;;;;    fields a variant assumes 0 are set. When symexec gives other writes
;;;;    with the register fields free, the variant's own register numbers are
;;;;    assumed too, and the report counts it as "pinned";
;;;;  - the host side: the plan's x86 forms composed (PLAN-EXPR), each operand
;;;;    as the machine holds it: a register (wrap 64 x), an immediate of w
;;;;    bits its low w bits, sign-extended for a :sext operand; memory through
;;;;    X86-MEM / X86-STORE (little-endian bytes at the same addresses); a
;;;;    static choice as an IF on fields.
;;;;
;;;; So the memory model (GUEST-MEMORY-MODEL), the normalisations of SIMP and
;;;; the guards (PPU-GUARDS, found by comparing symbolic runs) are checked
;;;; too, not assumed. The search's samples (VERIFY-PPU) stay as a secondary
;;;; check.

(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(prove-ppu-x86 print-ppu-x86-proofs))

  (defun x86-operand-value (kind x)
    "operand X as an x86 form sees it, for an operand of KIND"
    (cond ((eq kind :i64) `(wrap 64 ,x))
          ((and (consp kind) (eq (car kind) :imm))
           (if (eq (third kind) :sext)
               `(sext ,(second kind) (wrap ,(second kind) ,x))
               `(wrap ,(second kind) ,x)))
          (t x)))

  (defun ppu-proof-effects (insn guards writes assume)
    "-> the guest's writes for the proof (target . expr), and an extra
     assumption (nil, or the variant's field values when the writes need
     them: pinned)"
    (let* ((loose (remove-if-not (lambda (a) (or (guest-flag-field-p insn (car a)) (= (cdr a) 0))) assume))
           (targets (mapcar #'car writes)))
      (multiple-value-bind (e static) (ppu-effects insn loose #'identity)
        (if (and (not (eq e :fail)) (equal (mapcar #'car e) targets)
                 (every (lambda (g) (member g guards :test #'equal)) static))
            (values e nil)
            (values (ppu-effects insn assume #'identity)
                    `(and ,@(mapcar (lambda (a) `(= ,(car a) ,(cdr a))) assume)))))))

  (defun prove-ppu-write (target guest plan fields assume)
    "-> the status of one write: TARGET as PPU-EFFECTS names it"
    (let ((host (catch 'unprovable (plan-expr plan (x86-all-tiles) #'x86-operand-value))))
      (cond ((and (consp host) (eq (car host) :unsupported)) host)
            ((eq (car target) :store)
             (prove-store-same guest host :fields fields :slots *ppu-slots* :assume assume))
            (t
             (let ((w (if (eq (car target) :slot) (third target) 64)))
               (prove-same `(wrap ,w ,guest) `(wrap ,w ,(x86-operand-value :i64 host))
                           :fields fields :slots *ppu-slots* :assume assume))))))

  (defun prove-ppu-variant (name variant)
    "-> the status of VARIANT of PPU instruction NAME (the first write's
     that is not proved, else (:proved)), and whether it was pinned"
    (destructuring-bind (cost guards writes assume) variant
      (declare (ignore cost))
      (let* ((insn (find-insn 'isa.ppc::ppu name)) (*field-widths* (ppu-field-widths insn)))
        (multiple-value-bind (effects pin) (ppu-proof-effects insn guards writes assume)
          (if (or (eq effects :fail) (not (equal (mapcar #'car effects) (mapcar #'car writes))))
              (list :unsupported "symexec gives other writes")
              (let ((pre `(and ,@guards ,@(and pin (list pin))))
                    (fields (ppu-field-widths insn)))
                (values (or (loop for w in writes
                                  for e in effects
                                  for r = (prove-ppu-write (car w) (cdr e) (cdr w) fields pre)
                                  unless (eq (car r) :proved) return r)
                            (list :proved))
                        pin)))))))

  (defvar *ppu-pinned* 0 "variants proved only under their own register numbers")

  (defun prove-ppu-x86 ()
    "((name status microseconds) ...) for every variant of every PPU
     instruction: NAME, or NAME/k for its k-th variant (k > 1)"
    (setq *ppu-pinned* 0)
    (x86-tiles)                         ; built once, outside the times
    (loop for (name . variants) in (ppu-x86-tilings)
          append (loop for v in variants
                       for k from 1
                       collect (multiple-value-bind (r us)
                                   (timed (multiple-value-bind (r pin) (prove-ppu-variant name v)
                                            (when (and pin (eq (car r) :proved)) (incf *ppu-pinned*))
                                            r))
                                 (list (if (= k 1) name (format nil "~(~A~)/~D" name k)) r us)))))

  (defun print-ppu-x86-proofs ()
    (prove-report "ppu -> x86-64" (prove-ppu-x86))
    (format t "ppu -> x86-64: ~D proved only under the variant's register numbers~%" *ppu-pinned*)))
