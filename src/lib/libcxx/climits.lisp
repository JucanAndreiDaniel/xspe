;;;; climits.lisp - <climits>: the limits of the integer types.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): the macros' names and the
;;;; note on their types. What each is comes from C's <limits.h>, which was not read.
;;;;
;;;; The header defines macros only: the limits of the ABI's integer types. A limit of a type below int has the
;;;; promoted type, which the unary + gives.

(in-package :libcxx)

(defcxx "climits" (:clause "[climits.syn]")
  (:macro "CHAR_BIT" :constant (:clause "[climits.syn]")
    (intrinsic :char-bits))
  (:macro "SCHAR_MIN" :constant (:clause "[climits.syn]")
    (op "+" (min-of :signed-char)))
  (:macro "SCHAR_MAX" :constant (:clause "[climits.syn]")
    (op "+" (max-of :signed-char)))
  (:macro "UCHAR_MAX" :constant (:clause "[climits.syn]")
    (op "+" (max-of :uchar)))
  (:macro "CHAR_MIN" :constant (:clause "[climits.syn]")
    (op "+" (min-of :char)))
  (:macro "CHAR_MAX" :constant (:clause "[climits.syn]")
    (op "+" (max-of :char)))
  (:macro "MB_LEN_MAX" :constant (:clause "[climits.syn]" :refused "system: the locales' longest multibyte character"))
  (:macro "SHRT_MIN" :constant (:clause "[climits.syn]")
    (op "+" (min-of :short)))
  (:macro "SHRT_MAX" :constant (:clause "[climits.syn]")
    (op "+" (max-of :short)))
  (:macro "USHRT_MAX" :constant (:clause "[climits.syn]")
    (op "+" (max-of :ushort)))
  (:macro "INT_MIN" :constant (:clause "[climits.syn]")
    (min-of :int))
  (:macro "INT_MAX" :constant (:clause "[climits.syn]")
    (max-of :int))
  (:macro "UINT_MAX" :constant (:clause "[climits.syn]")
    (max-of :uint))
  (:macro "LONG_MIN" :constant (:clause "[climits.syn]")
    (min-of :long))
  (:macro "LONG_MAX" :constant (:clause "[climits.syn]")
    (max-of :long))
  (:macro "ULONG_MAX" :constant (:clause "[climits.syn]")
    (max-of :ulong))
  (:macro "LLONG_MIN" :constant (:clause "[climits.syn]")
    (min-of :llong))
  (:macro "LLONG_MAX" :constant (:clause "[climits.syn]")
    (max-of :llong))
  (:macro "ULLONG_MAX" :constant (:clause "[climits.syn]")
    (max-of :ullong)))
