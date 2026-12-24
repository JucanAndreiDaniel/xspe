;;;; stdfloat.lisp - <stdfloat>: the aliases of the extended floating-point types.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): the synopsis.
;;;;
;;;; Each of float16_t, float32_t, float64_t, float128_t and bfloat16_t is declared only by an implementation that
;;;; supports the type ([basic.extended.fp]). The form has no extended floating-point type, so there is none.

(in-package :libcxx)

(defcxx "stdfloat" (:clause "[stdfloat.syn]"))
