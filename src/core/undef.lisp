;;;; undef.lisp - undefined values, and what a model chooses where the architecture leaves it.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; docs/norm.md, topic 6. Two different things:
;;;;
;;;;   (undefined w)          the architecture leaves this W-bit value undefined
;;;;                          (any value is right); the reference gives 0
;;;;   (undefined-behavior)   nothing is guaranteed, not even a value; the
;;;;                          reference gives 0
;;;;   (model-choice x "src") implementation-defined (or undefined) and this
;;;;                          model gives X, as SRC (a citation) says: a real value
;;;;
;;;; isel: a guest's (undefined w) may be covered by any host value, a host's
;;;; never covers a defined guest value, (undefined-behavior) never matches,
;;;; and (model-choice x) is x. The prover reads (undefined w) as a free input.

(in-package :core)

(declaim (type (unsigned-byte 2) *undefined*))
(defvar *undefined* 0
  "Reference evaluation only: 1 once an undefined value was produced
   (UNDEFINED), 2 once behaviour was undefined (UNDEFINED-BEHAVIOR). Tests
   reset it.")

(defun undefined (w)
  "any (unsigned-byte W): the architecture leaves the value undefined; the
   reference gives 0"
  (declare (type (unsigned-byte 16) w) (ignorable w))
  (when (= *undefined* 0) (setq *undefined* 1))
  0)

(defun undefined-behavior ()
  "the architecture guarantees nothing, not even a value; the reference gives 0"
  (setq *undefined* 2)
  0)

(defmacro model-choice (x &optional source)
  "X: the value this model gives where the architecture leaves it to the
   implementation (SOURCE, a string, cites where that comes from)"
  (declare (ignore source))
  x)
