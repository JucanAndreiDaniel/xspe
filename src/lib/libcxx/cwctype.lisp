;;;; cwctype.lisp - <cwctype>: libc declares none of <wctype.h>.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cwctype" (:clause "[cwctype.syn]" :uses ())
  (:macro "WEOF" :constant (:clause "[cwctype.syn]" :refused "libc: libc declares no wint_t"))
  (:namespace "std"
    (:class "wint_t" (:clause "[cwctype.syn]" :refused "an integer type of the ABI"))
    (:class "wctrans_t" (:clause "[cwctype.syn]" :refused "an ABI type"))
    (:class "wctype_t" (:clause "[cwctype.syn]" :refused "an ABI type"))
    (:function "iswalnum" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswalnum"))
    (:function "iswalpha" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswalpha"))
    (:function "iswblank" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswblank"))
    (:function "iswcntrl" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswcntrl"))
    (:function "iswdigit" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswdigit"))
    (:function "iswgraph" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswgraph"))
    (:function "iswlower" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswlower"))
    (:function "iswprint" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswprint"))
    (:function "iswpunct" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswpunct"))
    (:function "iswspace" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswspace"))
    (:function "iswupper" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswupper"))
    (:function "iswxdigit" ((a0 "wint_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswxdigit"))
    (:function "iswctype" ((a0 "wint_t") (a1 "wctype_t")) :int
      (:clause "[cwctype.syn]" :refused "libc declares no iswctype"))
    (:function "wctype" ((a0 (:ptr (:const :char)))) "wctype_t"
      (:clause "[cwctype.syn]" :refused "libc declares no wctype"))
    (:function "towlower" ((a0 "wint_t")) "wint_t"
      (:clause "[cwctype.syn]" :refused "libc declares no towlower"))
    (:function "towupper" ((a0 "wint_t")) "wint_t"
      (:clause "[cwctype.syn]" :refused "libc declares no towupper"))
    (:function "towctrans" ((a0 "wint_t") (a1 "wctrans_t")) "wint_t"
      (:clause "[cwctype.syn]" :refused "libc declares no towctrans"))
    (:function "wctrans" ((a0 (:ptr (:const :char)))) "wctrans_t"
      (:clause "[cwctype.syn]" :refused "libc declares no wctrans"))
    ))
