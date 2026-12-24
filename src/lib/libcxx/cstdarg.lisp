;;;; cstdarg.lisp - <cstdarg>: the variable arguments, which the form cannot say.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cstdarg" (:clause "[cstdarg.syn]" :uses ("cstdarg"))
  (:namespace "std"
    (:class "va_list" (:clause "[cstdarg.syn]" :refused "form: the ABI's variable arguments"))
    (:function "va_start" ((ap (:ref "va_list")) (parmN :int)) :void
      (:clause "[cstdarg.syn]" :refused "form: a macro over the ellipsis, which the ABI defines"))
    (:function "va_end" ((ap (:ref "va_list"))) :void
      (:clause "[cstdarg.syn]" :refused "form: a macro over the ellipsis, which the ABI defines"))
    (:function "va_arg" ((ap (:ref "va_list"))) T
      (:clause "[cstdarg.syn]" :template ((:type T))
               :refused "form: a macro over the ellipsis, which the ABI defines"))
    (:function "va_copy" ((dest (:ref "va_list")) (src "va_list")) :void
      (:clause "[cstdarg.syn]" :refused "form: a macro over the ellipsis, which the ABI defines"))))
