;;;; memfacts.lisp - an access of memory as a machine's emitter gets it (DEFINE-REC-ACCESS-EMITTER, src/rec/guest.lisp)
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; One word of every instruction that is one access, with another number in each field and the displacement below 0,
;;;; given to an emitter that only lists what it is bound to: a fact in another one's place is a wrong register or a
;;;; wrong address in native code. An instruction that is no longer here became the interpreter's, which is only slower.

(in-package :rec)

(define-rec-access-emitter (list-access at i insn step-addr) isa.ppc::ppu (:decode isa.ppc::ppu-decode :temps 0)
  (format t "~D bits~:[~; store~]~:[~; signed~]~:[~; swapped~], r~D at ~:[r~D~;(r~D or 0)~]~:[ + ~X~*~; +~* r~D~]~:[~; update~]~%"
          width (= store 1) (= signed 1) (= swap 1) value (= base-zero 1) base (= indexed 1) disp index (= update 1)))

(dolist (n (isa-insn-list 'isa.ppc::ppu))
  (when (rec-access-of n 'isa.ppc::ppu)
    (let ((word (apply #'isa-encode 'isa.ppc::ppu (insn-name n)
                       (loop for (f nil bits) in (insn-fields n) for k = (intern (symbol-name f) :keyword)
                             append (list k (case k ((:rt :rs) 3) (:ra 4) (:rb 5) ((:d :ds) (- (ash 1 bits) 7)) (t 0)))))))
      (format t "~A: " (insn-name n))
      (unless (list-access 0 0 word 0 t) (format t "not native~%")))))
