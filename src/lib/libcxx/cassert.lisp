;;;; cassert.lisp - <cassert>: assert is a macro, which the form cannot say.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cassert" (:clause "[cassert.syn]" :uses ("cassert"))
  (:namespace "std"
    (:function "assert" ((expression :bool)) :void
      (:clause "[assertions.assert]" :refused "form: a macro, which needs the source text and position"))))
