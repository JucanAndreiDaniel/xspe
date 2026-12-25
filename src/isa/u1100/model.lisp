;;;; model.lisp - the UNIVAC 1100 models: the 1107 and the 1108, each its own ISA on one state.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [U1108-R1] calls the 1108 the "program compatible successor" of the
;;;; 1107. The two share the word, the instruction format and most codes
;;;; ([U1108-R1] Appendix E, [U1107] Appendix A). Their differences are
;;;; features:
;;;;
;;;;   u1108  :u1108   quarter words, the left and double shifts, the double
;;;;                   adds and loads (71-10 to 17), AND and MLU, JGD, TS
;;;;   u1107  :u1107   its own codes: WAIT (72-00), LMLR (72-11), SFSH
;;;;                   (73-06), and its selective clear and substitute (42,
;;;;                   43), each refused (sem.lisp)
;;;;
;;;; :addr-bits is the width of an address: 16 on the 1107 ([U1107] 3-1),
;;;; 18 on the 1108 (Rev. 1 3-1).

(in-package :isa.u1100)

(define-isa-model-accessors u1100 :with-model nil :prop t)

;; a model's ISA: its DEFMODEL and its DEFISA. The instruction word is the 36-bit word at P.
(defmacro defu1100 (name &rest props)
  `(progn
     (defmodel ,name :family u1100 ,@props)
     (defisa ,name :width 36 :endian :big :state u1100
       :doc ,(format nil "UNIVAC 1100, the model ~(~A~)" name))))
