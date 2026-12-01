;;;; verify.lisp - what every pair checks its plans with: one prover glue.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A pair gives, for a guest instruction, plans ((target . plan) ...): for
;;;; each place the instruction writes, a tree of host tiles meant to compute
;;;; it. A target names the place in the guest's state, read from the guest
;;;; ISA's declarations (docs/norm.md), never per pair:
;;;;
;;;;   (:gpr f) (:reg f)   the register of the GPR file (DEFREGS :role :gpr)
;;;;                       whose number is field f's value
;;;;   (:rf F n) (:rf F)   register n of file F, or the one register F
;;;;   (:slot s w)         the register s (a DEFREGS file of one register, or
;;;;                       DEFCONTROL's PC or NPC), w bits
;;;;   (:fpr n)            the PowerPC pair's name for (:rf fpr n)
;;;;   (:store)            memory
;;;;
;;;; PROVE-WRITES proves each plan equal to what the guest writes there
;;;; (prove.lisp), the plan read through the host's operand view (PLAN-EXPR's
;;;; OPERAND: x86-operand-value, insn-operand-value), each value compared at
;;;; the width its place declares.


(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (export '(state-width target-width prove-write prove-writes))

  (defun gpr-file (isa)
    "ISA's GPR file (DEFREGS :role :gpr)"
    (or (find :gpr (core::find-regs isa) :key #'core::rf-role)
        (error "~S declares no file with :role :gpr (DEFREGS)" isa)))

  (defun state-width (isa name)
    "the width of ISA's register NAME (any package): its DEFREGS file's, for
     ISA's model, or DEFCONTROL's address width for PC and NPC"
    (let ((f (core::regs-file isa name nil)) (c (find-control isa nil)))
      (cond (f (let ((core::*isa-context* isa)) (core::static-value (core::rf-width f) nil)))
            ((and c (member (symbol-name name) '("PC" "NPC") :test #'string=)) (getf c :addr-width))
            (t (error "~S declares no register ~S: no DEFREGS file, and not PC or NPC of its DEFCONTROL"
                      isa name)))))

  (defun target-width (isa target)
    "the width of the place TARGET (header) names in ISA's state"
    (ecase (car target)
      ((:gpr :reg) (state-width isa (core::rf-name (gpr-file isa))))
      (:rf (state-width isa (second target)))
      (:fpr (state-width isa :fpr))
      (:slot (third target))))

  (defun prove-write (target guest plan &key tiles operand fields slots assume isa)
    "-> the status of one write: GUEST, what ISA's instruction writes to
     TARGET, against PLAN made of TILES, seen through OPERAND; for every value
     of FIELDS ((name . width) ...), of ISA's registers ((:slot s) leaves:
     SLOTS, ((name . width) ...)) and of memory, where ASSUME holds"
    (let ((host (catch 'unprovable (plan-expr plan tiles operand))))
      (cond ((and (consp host) (eq (car host) :unsupported)) host)
            ((eq (car target) :store)
             (prove-store-same guest host :fields fields :slots slots :assume assume :isa isa
                                          :reg-width (target-width isa '(:gpr nil))))
            (t
             (let ((w (target-width isa target)))
               (prove-same `(wrap ,w ,guest) `(wrap ,w ,(funcall operand :i64 host))
                           :fields fields :slots slots :assume assume :isa isa
                           :reg-width (target-width isa '(:gpr nil))))))))

  (defun prove-writes (writes plans &rest keys &key tiles operand fields slots assume isa)
    "-> (:proved), or the status of the first of PLANS ((target . plan) ...)
     not proved equal to its write in WRITES ((target . expr) ..., the same
     targets in the same order); KEYS as PROVE-WRITE's"
    (declare (ignore tiles operand fields slots assume isa))
    (or (loop for (target . plan) in plans
              for w in writes
              for r = (apply #'prove-write target (cdr w) plan keys)
              unless (eq (car r) :proved) return r)
        (list :proved)))))
