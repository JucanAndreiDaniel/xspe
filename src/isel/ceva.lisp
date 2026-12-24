;;;; src/isel/ceva.lisp - CEVA XpertTeak as an isel host: automatic tiles from DEFCEVA semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/ceva (docs/isa.md, "As a host"), made by host-acc.lisp: A0 is the fixed
;;;; register, read in its low 16 bits (A0L) unless a call asks for another width (40: all of it), and ST0's
;;;; codes fall away beside a result (DEFREGS :codes). The host's code runs with MOD0.SATA 1, as at reset: a
;;;; write of an accumulator does not saturate.

(in-package :isel)

(define-fixed-host ceva
  :isa 'isa.ceva::ceva
  :registers ((:a0 isa.ceva::a0))
  :width 16
  :holds (((:flag isa.ceva::mod0 isa.ceva::sata) . 1))
  :cost (lambda (model op) (declare (ignore model)) (isa.ceva:ceva-insn-cost-units op)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (loop with host = (ceva-host) for (k) on host by #'cddr do (define-isel-host-entry :ceva k (getf host k)))
  (define-isel-host :ceva)

  (defrewrite wrap-neg-is-zero-sub (w x)
    (wrap w (- x))
    (wrap w (- 0 x))))
