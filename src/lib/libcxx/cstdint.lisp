;;;; cstdint.lisp - <cstdint>: the integer types by width.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950] and not checked against its text (unverified).
;;;;
;;;; Which type has a width is the ABI's choice, so each is an intrinsic that answers a value of it.

(in-package :libcxx)

(defcxx "cstdint" (:clause "[cstdint.syn]" :uses ("type_traits"))
  (:namespace "std"
    (:alias "int8_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-of-width 8)))
    (:alias "uint8_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int8_t"))
    (:alias "int16_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-of-width 16)))
    (:alias "uint16_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int16_t"))
    (:alias "int32_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-of-width 32)))
    (:alias "uint32_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int32_t"))
    (:alias "int64_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-of-width 64)))
    (:alias "uint64_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int64_t"))
    (:alias "int_least8_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-least 8)))
    (:alias "uint_least8_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int_least8_t"))
    (:alias "int_least16_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-least 16)))
    (:alias "uint_least16_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int_least16_t"))
    (:alias "int_least32_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-least 32)))
    (:alias "uint_least32_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int_least32_t"))
    (:alias "int_least64_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-least 64)))
    (:alias "uint_least64_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int_least64_t"))
    (:alias "int_fast8_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-fast 8)))
    (:alias "uint_fast8_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int_fast8_t"))
    (:alias "int_fast16_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-fast 16)))
    (:alias "uint_fast16_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int_fast16_t"))
    (:alias "int_fast32_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-fast 32)))
    (:alias "uint_fast32_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int_fast32_t"))
    (:alias "int_fast64_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-fast 64)))
    (:alias "uint_fast64_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "int_fast64_t"))
    (:alias "intmax_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-widest)))
    (:alias "uintmax_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "intmax_t"))
    (:alias "intptr_t" (:clause "[cstdint.syn]") (:decltype (intrinsic :signed-of-pointer)))
    (:alias "uintptr_t" (:clause "[cstdint.syn]") ("make_unsigned_t" "intptr_t")))
  (:variable "INT8_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT8_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT8_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT16_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT16_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT16_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT32_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT32_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT32_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT64_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT64_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT64_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_LEAST8_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_LEAST8_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT_LEAST8_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_LEAST16_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_LEAST16_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT_LEAST16_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_LEAST32_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_LEAST32_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT_LEAST32_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_LEAST64_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_LEAST64_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT_LEAST64_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_FAST8_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_FAST8_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT_FAST8_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_FAST16_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_FAST16_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT_FAST16_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_FAST32_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_FAST32_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT_FAST32_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_FAST64_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT_FAST64_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT_FAST64_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INTPTR_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INTPTR_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINTPTR_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INTMAX_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INTMAX_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINTMAX_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "PTRDIFF_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "PTRDIFF_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "SIZE_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "SIG_ATOMIC_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "SIG_ATOMIC_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "WCHAR_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "WCHAR_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "WINT_MIN" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "WINT_MAX" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT8_C" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT16_C" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT32_C" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INT64_C" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "INTMAX_C" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT8_C" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT16_C" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT32_C" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINT64_C" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration"))
  (:variable "UINTMAX_C" :int (:clause "[cstdint.syn]"
    :refused "a macro: the form has no macro declaration")))
