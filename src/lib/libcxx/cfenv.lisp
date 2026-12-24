;;;; cfenv.lisp - <cfenv>: the floating-point environment, a hole of its own.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cfenv" (:clause "[cfenv.syn]" :uses ("cfenv"))
  (:namespace "std"
    (:class "fenv_t" (:clause "[cfenv.syn]" :refused "system: the floating-point environment"))
    (:class "fexcept_t" (:clause "[cfenv.syn]" :refused "system: the floating-point flags"))
    (:variable "FE_ALL_EXCEPT" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:variable "FE_DIVBYZERO" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:variable "FE_INEXACT" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:variable "FE_INVALID" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:variable "FE_OVERFLOW" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:variable "FE_UNDERFLOW" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:variable "FE_DOWNWARD" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:variable "FE_TONEAREST" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:variable "FE_TOWARDZERO" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:variable "FE_UPWARD" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:variable "FE_DFL_ENV" :int (:clause "[cfenv.syn]" :refused "form: a macro"))
    (:function "feclearexcept" ((excepts :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fegetexceptflag" ((flagp (:ptr "fexcept_t")) (excepts :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "feraiseexcept" ((excepts :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fesetexceptflag" ((flagp (:ptr (:const "fexcept_t"))) (excepts :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fetestexcept" ((excepts :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fegetround" () :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fesetround" ((mode :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fegetenv" ((envp (:ptr "fenv_t"))) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "feholdexcept" ((envp (:ptr "fenv_t"))) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fesetenv" ((envp (:ptr (:const "fenv_t")))) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "feupdateenv" ((envp (:ptr (:const "fenv_t")))) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))))
