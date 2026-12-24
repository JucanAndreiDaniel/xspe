;;;; climits.lisp - <climits>: the limits of the integer types.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950] and not checked against its text (unverified).
;;;;
;;;; The header defines macros only, which the form cannot declare: each is named and refused.

(in-package :libcxx)

(defcxx "climits" (:clause "[climits.syn]")
  (:variable "CHAR_BIT" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "SCHAR_MIN" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "SCHAR_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UCHAR_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "CHAR_MIN" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "CHAR_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "MB_LEN_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "SHRT_MIN" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "SHRT_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "USHRT_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_MIN" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LONG_MIN" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LONG_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "ULONG_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LLONG_MIN" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "LLONG_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "ULLONG_MAX" :int (:clause "[climits.syn]"
    :refused "a macro: the form has no macro declaration")))
