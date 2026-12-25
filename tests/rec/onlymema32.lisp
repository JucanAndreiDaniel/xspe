;;;; onlymema32.lisp - which of AArch32's instructions only load across its instruction sets
;;;; (REC-ONLY-MEMORY-P, as src/rec/a32.lisp's DEFINE-PURE-LOADS asks)
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :rec)

(dolist (entry (core::control-sets 'isa.a32::arm))
  (let ((isa (car entry)))
    (format t "~A loads:~{ ~A~}~%" isa
            (loop for i in (isa-insn-list isa)
                  when (rec-only-memory-p i 'isa.a32::arm '(isa.a32::arm-npc))
                  collect (insn-name i)))))
