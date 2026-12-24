;;;; cassert.lisp - <cassert>: assert is a macro that needs the text of its expression, which the form cannot say.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cassert" (:clause "[cassert.syn]" :uses ("cassert"))
  (:namespace "std")
  (:macro "assert" (expression) (:clause "[assertions.assert]" :refused "needs the expression's text and the call's place")))
