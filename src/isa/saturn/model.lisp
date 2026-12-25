;;;; model.lisp - Saturn models: the instruction levels of HP's three Saturn CPUs.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; [SASM] chapter 6: "The Saturn CPU has three variations used in several
;;;; products. The 1LF2 was used in the first versions of the HP-71B. The
;;;; 1LK7 is a variation of the 1LF2 used in later versions of the HP-71B,
;;;; the HP-18C, and the HP-28C. The 1LR2 is an integrated CPU/ROM/RAM/
;;;; Display Driver IC. Each new version of the Saturn CPU added new
;;;; instructions". Instructions of all three are "level 0", those of the
;;;; 1LK7 and 1LR2 but not the 1LF2 "level 1", those of the 1LR2 only
;;;; "level 2". Chapter 9 marks the level 2 ones as "found in the HP 28 and
;;;; HP 48 but not the HP 71": the HP 48's CPU is a level 2 Saturn. [SATG]
;;;; names the HP 48's chips Clarke (48S, 48SX) and Yorke (48G, 48GX), each
;;;; with a 1LT8 core, the HP 28S's Lewis with the same core *(unverified
;;;; that 1LT8 and SASM's 1LR2 are one instruction set: no source compares
;;;; the two names)*.
;;;;
;;;; Each model is its own ISA on the one state SATURN, as SUBLEQ's and
;;;; brainfuck's models are. Its features are the levels that it has:
;;;;
;;;;   lr2   :l1 :l2   the 1LR2 and the HP 48 (the default, first)
;;;;   lk7   :l1       the later HP-71B, the HP-18C, the HP-28C
;;;;   lf2             the first HP-71B
;;;;
;;;; An instruction of level 1 or 2 is (:feature :l1) or (:feature :l2)
;;;; (sem.lisp): a model without it decodes its code as illegal.

(in-package :isa.saturn)

(define-isa-model-accessors saturn)

;; (define-saturn-model name :features (...) :doc "..."): the model and its ISA, whose word is the first 8
;; nibbles at the pc, the nibble at the pc lowest (sem.lisp)
(defmacro define-saturn-model (name &rest props &key features doc)
  (declare (ignore doc))
  (unless (subsetp features '(:l1 :l2)) (error "saturn model ~S: :features ~S" name features))
  (when (and (member :l2 features) (not (member :l1 features)))
    (error "saturn model ~S: level 2 without level 1" name))
  `(progn
     (defmodel ,name :family saturn ,@props)
     (defisa ,name :width 32 :endian :little :state saturn
       :doc ,(format nil "HP Saturn, the model ~(~A~)" name))))
