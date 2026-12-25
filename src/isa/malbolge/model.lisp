;;;; model.lisp - Malbolge models: classic Malbolge and Malbolge Unshackled, chosen at build time.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Malbolge ([MBSPEC], [MBREF], [ESO-MB]) is a ternary machine: words of
;;;; trits, the registers A, C and D, one memory for code and data. Malbolge
;;;; Unshackled ([ESO-MU], [UNSHK]) keeps the instructions and removes the
;;;; limits: a value has any number of trits, the memory has no end, and the
;;;; rotation width grows with the values that a j puts in D. Each is a model
;;;; (core's DEFMODEL, docs/norm.md topic 9), and its own ISA on the one
;;;; state MALBOLGE, as SUBLEQ's models are. Where their rules differ, a body
;;;; says it with MODEL-CASE on the model's name: nothing tests a model at
;;;; run time (docs/design.md, "Zero cost").
;;;;
;;;; The properties:
;;;;
;;;;   :trits       the trits of a word in the state. classic: 10, the words of
;;;;                [MBSPEC] ("Machine words are ten trits wide"), arithmetic
;;;;                modulo 3^10. unshack: 40, a bound of the build (trit.lisp):
;;;;                the top trit is the trit that repeats to the left
;;;;                ([ESO-MU], "Values"), and a result that needs more trits
;;;;                stops the run with +exc-limit+.
;;;;   :rot-init    the rotation width at the start. classic: 10, fixed.
;;;;                unshack: 10, *our choice*: [ESO-MU] says "at least 10",
;;;;                and [UNSHK] takes a random width from 10 to 15.
;;;;   :max-code    the greatest character code that the loader takes: classic
;;;;                255 (the reference reads bytes, [MBREF]); unshack #x10FFFF
;;;;                (a Unicode code point, [UNSHK] reads characters).
;;;;   :whitespace  the codes that the loader skips. classic: C's isspace in the
;;;;                "C" locale, 9 to 13 and 32 ([MBREF] calls isspace; the set
;;;;                is C99 7.4.1.10 *(unverified: the standard is not at
;;;;                hand)*). unshack: Haskell's isSpace ([UNSHK] filters with
;;;;                it): "any Unicode space character, and the control
;;;;                characters \t, \n, \r, \f, \v" ([HSBASE]), the space
;;;;                characters being the category Zs of [UCD16].

(in-package :isa.malbolge)

;; the build's models of the family (src/core/model.lisp, cmake/models.cmake); each names its own ISA
(define-isa-model-accessors malbolge :model-value t)

;; (define-malbolge-model name :trits n :rot-init w :max-code k :whitespace (codes) :doc "..."): the model and
;; its ISA. The ISA's word is the operation's code, (value + class of C) mod 94, in 8 bits (sem.lisp)
(defmacro define-malbolge-model (name &rest props &key trits rot-init max-code whitespace doc)
  (declare (ignore doc))
  (unless (and (integerp trits) (<= 10 trits 40))
    (error "malbolge model ~S: :trits ~S is not 10 to 40 (a word is a u64)" name trits))
  (unless (and (integerp rot-init) (<= 10 rot-init trits))
    (error "malbolge model ~S: :rot-init ~S is not 10 to :trits" name rot-init))
  (unless (and (integerp max-code) (< 126 max-code (expt 3 (- trits 1))))
    (error "malbolge model ~S: :max-code ~S" name max-code))
  (unless (every #'integerp whitespace)
    (error "malbolge model ~S: :whitespace ~S is not a list of codes" name whitespace))
  `(progn
     (defmodel ,name :family malbolge ,@props)
     (defisa ,name :width 8 :endian :little :state malbolge
       :doc ,(format nil "Malbolge, the model ~(~A~)" name))))
