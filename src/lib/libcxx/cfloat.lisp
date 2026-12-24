;;;; cfloat.lisp - <cfloat>: the characteristics of the floating types.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950] and not checked against its text (unverified).
;;;;
;;;; The header defines macros only, which the form cannot declare: each is named and refused.

(in-package :libcxx)

(defcxx "cfloat" (:clause "[cfloat.syn]")
  (:variable "FLT_ROUNDS" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_EVAL_METHOD" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_RADIX" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DECIMAL_DIG" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_HAS_SUBNORM" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_MANT_DIG" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_DECIMAL_DIG" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_DIG" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_MIN_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_MIN_10_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_MAX_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_MAX_10_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_MAX" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_EPSILON" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_MIN" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "FLT_TRUE_MIN" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_HAS_SUBNORM" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_MANT_DIG" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_DECIMAL_DIG" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_DIG" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_MIN_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_MIN_10_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_MAX_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_MAX_10_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_MAX" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_EPSILON" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_MIN" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "DBL_TRUE_MIN" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_HAS_SUBNORM" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_MANT_DIG" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_DECIMAL_DIG" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_DIG" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_MIN_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_MIN_10_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_MAX_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_MAX_10_EXP" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_MAX" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_EPSILON" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_MIN" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LDBL_TRUE_MIN" :int (:clause "[cfloat.syn]"
    :refused "a macro: the form has no macro declaration")))
