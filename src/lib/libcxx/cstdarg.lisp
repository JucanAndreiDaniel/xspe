;;;; cstdarg.lisp - <cstdarg>: the variable arguments, which the ABI defines.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [cstdarg.syn]: the names, parameters and macro list. va_list stays an opaque class
;;;; because <cwchar> promises it as a class.

(in-package :libcxx)

(defcxx "cstdarg" (:clause "[cstdarg.syn]" :uses ("cstdarg"))
  (:namespace "std"
    (:class "va_list" (:clause "[cstdarg.syn]" :refused "form: the ABI's variable arguments")))
  (:macro "va_start" (v p) (:clause "[cstdarg.syn]")
    (intrinsic :va-start v p))
  (:macro "va_end" (v) (:clause "[cstdarg.syn]")
    (intrinsic :va-end v))
  (:macro "va_arg" (v p) (:clause "[cstdarg.syn]")
    (intrinsic :va-arg v p))
  (:macro "va_copy" (vdst vsrc) (:clause "[cstdarg.syn]")
    (intrinsic :va-copy vdst vsrc)))
