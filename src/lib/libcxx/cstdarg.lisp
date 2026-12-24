;;;; cstdarg.lisp - <cstdarg>: the variable arguments, which the ABI defines.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cstdarg" (:clause "[cstdarg.syn]" :uses ("cstdarg"))
  (:namespace "std"
    (:class "va_list" (:clause "[cstdarg.syn]" :refused "form: the ABI's variable arguments")))
  (:macro "va_start" (ap parmN) (:clause "[cstdarg.syn]")
    (intrinsic :va-start ap parmN))
  (:macro "va_end" (ap) (:clause "[cstdarg.syn]")
    (intrinsic :va-end ap))
  (:macro "va_arg" (ap type) (:clause "[cstdarg.syn]")
    (intrinsic :va-arg ap type))
  (:macro "va_copy" (dest src) (:clause "[cstdarg.syn]")
    (intrinsic :va-copy dest src)))
