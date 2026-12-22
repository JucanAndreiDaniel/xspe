;;;; r3khost.lisp - the R3000A on a DEFINSN host through the generic pair, no pair file: what is covered, each plan proved.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; The host table is INSN-HOST's alone (src/isel/host.lisp): its width facts (the bind target and the operand
;;;; view) come from the host's DEFREGS, as nothing else declares them. r3kc60.lisp and r3krv64.lisp call it on
;;;; the CDC 6600 (60-bit ones'-complement X registers) and on RV64 (64-bit two's complement): the second
;;;; separates the width facts from the ones' complement. The pair holds each R3000A GPR as its 32-bit value,
;;;; zero-extended (*GUEST-VALUE-WIDTHS*), as src/rec's pairs onto x86-64 do; the host's own registers are then as
;;;; wide as its DEFREGS says (the 6600's X registers 60 bits, not their 64-bit storage).
(in-package :isel)

(eval-when (:compile-toplevel :load-toplevel :execute)
  (defun print-r3k-on (title host)
    "the R3000A's one-result instructions on HOST (a host table): each one's cost and plan, or not covered; the
     count; each plan proved by SAT"
    (let* ((*guest-value-widths* t)
           (rows (insn-pair-tilings 'isa.mips::r3000a host :uwidth t))
           (cov (remove-if-not #'third rows))
           (*print-pretty* nil))
      (format t "~A: ~D one-result instructions, ~D covered~%" title (length rows) (length cov))
      (dolist (r rows)
        (if (third r)
            (format t "  ~(~A~) cost ~D ~S~%" (first r) (second r) (third r))
            (format t "  ~(~A~) not covered~%" (first r))))
      (let ((proofs (prove-insn-pair 'isa.mips::r3000a host rows)))
        (dolist (p proofs)
          (format t "  ~(~A~) ~(~A~)~%" (first p) (car (second p))))
        (format t "~A: ~D of ~D plans proved~%" title (count :proved proofs :key (lambda (p) (car (second p))))
                (length proofs))
        (print-no-trap-report title proofs)))))
