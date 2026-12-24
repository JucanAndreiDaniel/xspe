;;;; cfenv.lisp - <cfenv>: the floating-point environment, a hole of its own.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cfenv" (:clause "[cfenv.syn]" :uses ("cfenv"))
  (:namespace "std"
    (:class "fenv_t" (:clause "[cfenv.syn]" :refused "system: the floating-point environment"))
    (:class "fexcept_t" (:clause "[cfenv.syn]" :refused "system: the floating-point flags"))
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
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment")))
  (:macro "FE_ALL_EXCEPT" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_DIVBYZERO" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_INEXACT" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_INVALID" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_OVERFLOW" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_UNDERFLOW" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_DOWNWARD" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_TONEAREST" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_TOWARDZERO" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_UPWARD" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_DFL_ENV" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment")))
