;;;; cfenv.lisp - <cfenv>: the floating-point environment, a hole of its own.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950] [cfenv.syn]: the names, signatures, parameter names and macro list.

(in-package :libcxx)

(defcxx "cfenv" (:clause "[cfenv.syn]" :uses ("cfenv"))
  (:namespace "std"
    (:alias "fenv_t" (:clause "[cfenv.syn]" :refused "system: the floating-point environment"))
    (:alias "fexcept_t" (:clause "[cfenv.syn]" :refused "system: the floating-point flags"))
    (:function "feclearexcept" ((except :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fegetexceptflag" ((pflag (:ptr "fexcept_t")) (except :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "feraiseexcept" ((except :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fesetexceptflag" ((pflag (:ptr (:const "fexcept_t"))) (except :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fetestexcept" ((except :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fegetround" () :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fesetround" ((mode :int)) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fegetenv" ((penv (:ptr "fenv_t"))) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "feholdexcept" ((penv (:ptr "fenv_t"))) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "fesetenv" ((penv (:ptr (:const "fenv_t")))) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
    (:function "feupdateenv" ((penv (:ptr (:const "fenv_t")))) :int
      (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment")))
  (:macro "FE_ALL_EXCEPT" :constant (:clause "[cfenv.syn]" :refused
      "system: the processor's floating-point environment"))
  (:macro "FE_DIVBYZERO" :constant (:clause "[cfenv.syn]" :refused
      "system: the processor's floating-point environment"))
  (:macro "FE_INEXACT" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_INVALID" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_OVERFLOW" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_UNDERFLOW" :constant (:clause "[cfenv.syn]" :refused
      "system: the processor's floating-point environment"))
  (:macro "FE_DOWNWARD" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_TONEAREST" :constant (:clause "[cfenv.syn]" :refused
      "system: the processor's floating-point environment"))
  (:macro "FE_TOWARDZERO" :constant (:clause "[cfenv.syn]" :refused
      "system: the processor's floating-point environment"))
  (:macro "FE_UPWARD" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment"))
  (:macro "FE_DFL_ENV" :constant (:clause "[cfenv.syn]" :refused "system: the processor's floating-point environment")))
