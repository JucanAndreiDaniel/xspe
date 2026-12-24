;;;; src/isel/ip2k.lisp - Scenix / Ubicom IP2K as an isel host: automatic tiles from DEFIP2K semantics.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host layer of src/isa/ip2k (docs/isa.md, "As a host"), made by host-acc.lisp: the working register W
;;;; is a fixed register, and STATUS's C, DC and Z fall away beside a result (DEFREGS :codes).

(in-package :isel)

(define-fixed-host ip2k
  :isa 'isa.ip2k::ip2k
  :registers ((:w isa.ip2k::w))
  :cost (lambda (model op) (declare (ignore model)) (isa.ip2k:ip2k-insn-cost-units op)))

(eval-when (:compile-toplevel :load-toplevel :execute)
  (loop with host = (ip2k-host) for (k) on host by #'cddr do (define-isel-host-entry :ip2k k (getf host k)))
  (define-isel-host :ip2k)

  (defrewrite wrap-neg-is-zero-sub (w x)
    (wrap w (- x))
    (wrap w (- 0 x))))
