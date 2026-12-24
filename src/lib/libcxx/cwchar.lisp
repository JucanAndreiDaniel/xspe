;;;; cwchar.lisp - <cwchar>: libc declares none of <wchar.h>.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cwchar" (:clause "[cwchar.syn]" :uses ("cwctype"))
  (:namespace "std"
    (:needs :alias "size_t" (:header "cstddef" :clause "[support.types.layout]"))
    (:needs :class "FILE" (:header "cstdio" :clause "[cstdio.syn]"))
    (:needs :class "tm" (:header "ctime" :clause "[ctime.syn]"))
    (:needs :class "va_list" (:header "cstdarg" :clause "[cstdarg.syn]"))
    (:needs :class "wint_t" (:header "cwctype" :clause "[cwctype.syn]"))
    (:class "mbstate_t" (:clause "[cwchar.syn]" :refused "an object type of the implementation"))
    (:function "fwprintf" ((a0 (:ptr "FILE")) (a1 (:ptr (:const :wchar)))) :int
      (:clause "[cwchar.syn]" :refused
       "a C variadic function: the form has no ellipsis, and libc declares no fwprintf"))
    (:function "fwscanf" ((a0 (:ptr "FILE")) (a1 (:ptr (:const :wchar)))) :int
      (:clause "[cwchar.syn]" :refused "a C variadic function: the form has no ellipsis, and libc declares no fwscanf"))
    (:function "swprintf" ((a0 (:ptr :wchar)) (a1 :size) (a2 (:ptr (:const :wchar)))) :int
      (:clause "[cwchar.syn]" :refused
       "a C variadic function: the form has no ellipsis, and libc declares no swprintf"))
    (:function "swscanf" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:const :wchar)))) :int
      (:clause "[cwchar.syn]" :refused "a C variadic function: the form has no ellipsis, and libc declares no swscanf"))
    (:function "wprintf" ((a0 (:ptr (:const :wchar)))) :int
      (:clause "[cwchar.syn]" :refused "a C variadic function: the form has no ellipsis, and libc declares no wprintf"))
    (:function "wscanf" ((a0 (:ptr (:const :wchar)))) :int
      (:clause "[cwchar.syn]" :refused "a C variadic function: the form has no ellipsis, and libc declares no wscanf"))
    (:function "vfwprintf" ((a0 (:ptr "FILE")) (a1 (:ptr (:const :wchar))) (a2 "va_list")) :int
      (:clause "[cwchar.syn]" :refused "libc declares no vfwprintf"))
    (:function "vfwscanf" ((a0 (:ptr "FILE")) (a1 (:ptr (:const :wchar))) (a2 "va_list")) :int
      (:clause "[cwchar.syn]" :refused "libc declares no vfwscanf"))
    (:function "vswprintf" ((a0 (:ptr :wchar)) (a1 :size) (a2 (:ptr (:const :wchar))) (a3 "va_list")) :int
      (:clause "[cwchar.syn]" :refused "libc declares no vswprintf"))
    (:function "vswscanf" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:const :wchar))) (a2 "va_list")) :int
      (:clause "[cwchar.syn]" :refused "libc declares no vswscanf"))
    (:function "vwprintf" ((a0 (:ptr (:const :wchar))) (a1 "va_list")) :int
      (:clause "[cwchar.syn]" :refused "libc declares no vwprintf"))
    (:function "vwscanf" ((a0 (:ptr (:const :wchar))) (a1 "va_list")) :int
      (:clause "[cwchar.syn]" :refused "libc declares no vwscanf"))
    (:function "fgetwc" ((a0 (:ptr "FILE"))) "wint_t"
      (:clause "[cwchar.syn]" :refused "libc declares no fgetwc"))
    (:function "fgetws" ((a0 (:ptr :wchar)) (a1 :int) (a2 (:ptr "FILE"))) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no fgetws"))
    (:function "fputwc" ((a0 :wchar) (a1 (:ptr "FILE"))) "wint_t"
      (:clause "[cwchar.syn]" :refused "libc declares no fputwc"))
    (:function "fputws" ((a0 (:ptr (:const :wchar))) (a1 (:ptr "FILE"))) :int
      (:clause "[cwchar.syn]" :refused "libc declares no fputws"))
    (:function "fwide" ((a0 (:ptr "FILE")) (a1 :int)) :int
      (:clause "[cwchar.syn]" :refused "libc declares no fwide"))
    (:function "getwc" ((a0 (:ptr "FILE"))) "wint_t"
      (:clause "[cwchar.syn]" :refused "libc declares no getwc"))
    (:function "getwchar" () "wint_t"
      (:clause "[cwchar.syn]" :refused "libc declares no getwchar"))
    (:function "putwc" ((a0 :wchar) (a1 (:ptr "FILE"))) "wint_t"
      (:clause "[cwchar.syn]" :refused "libc declares no putwc"))
    (:function "putwchar" ((a0 :wchar)) "wint_t"
      (:clause "[cwchar.syn]" :refused "libc declares no putwchar"))
    (:function "ungetwc" ((a0 "wint_t") (a1 (:ptr "FILE"))) "wint_t"
      (:clause "[cwchar.syn]" :refused "libc declares no ungetwc"))
    (:function "wcstod" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:ptr :wchar)))) :double
      (:clause "[cwchar.syn]" :refused "libc declares no wcstod"))
    (:function "wcstof" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:ptr :wchar)))) :float
      (:clause "[cwchar.syn]" :refused "libc declares no wcstof"))
    (:function "wcstold" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:ptr :wchar)))) :ldouble
      (:clause "[cwchar.syn]" :refused "libc declares no wcstold"))
    (:function "wcstol" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:ptr :wchar))) (a2 :int)) :long
      (:clause "[cwchar.syn]" :refused "libc declares no wcstol"))
    (:function "wcstoll" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:ptr :wchar))) (a2 :int)) :llong
      (:clause "[cwchar.syn]" :refused "libc declares no wcstoll"))
    (:function "wcstoul" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:ptr :wchar))) (a2 :int)) :ulong
      (:clause "[cwchar.syn]" :refused "libc declares no wcstoul"))
    (:function "wcstoull" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:ptr :wchar))) (a2 :int)) :ullong
      (:clause "[cwchar.syn]" :refused "libc declares no wcstoull"))
    (:function "wcscpy" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :wchar)))) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wcscpy"))
    (:function "wcsncpy" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :wchar))) (a2 :size)) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wcsncpy"))
    (:function "wmemcpy" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :wchar))) (a2 :size)) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wmemcpy"))
    (:function "wmemmove" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :wchar))) (a2 :size)) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wmemmove"))
    (:function "wcscat" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :wchar)))) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wcscat"))
    (:function "wcsncat" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :wchar))) (a2 :size)) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wcsncat"))
    (:function "wcscmp" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:const :wchar)))) :int
      (:clause "[cwchar.syn]" :refused "libc declares no wcscmp"))
    (:function "wcscoll" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:const :wchar)))) :int
      (:clause "[cwchar.syn]" :refused "libc declares no wcscoll"))
    (:function "wcsncmp" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:const :wchar))) (a2 :size)) :int
      (:clause "[cwchar.syn]" :refused "libc declares no wcsncmp"))
    (:function "wcsxfrm" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :wchar))) (a2 :size)) :size
      (:clause "[cwchar.syn]" :refused "libc declares no wcsxfrm"))
    (:function "wmemcmp" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:const :wchar))) (a2 :size)) :int
      (:clause "[cwchar.syn]" :refused "libc declares no wmemcmp"))
    (:function "wcschr" ((a0 (:ptr (:const :wchar))) (a1 :wchar)) (:ptr (:const :wchar))
      (:clause "[cwchar.syn]" :refused "libc declares no wcschr"))
    (:function "wcschr" ((a0 (:ptr :wchar)) (a1 :wchar)) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wcschr"))
    (:function "wcscspn" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:const :wchar)))) :size
      (:clause "[cwchar.syn]" :refused "libc declares no wcscspn"))
    (:function "wcspbrk" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:const :wchar)))) (:ptr (:const :wchar))
      (:clause "[cwchar.syn]" :refused "libc declares no wcspbrk"))
    (:function "wcspbrk" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :wchar)))) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wcspbrk"))
    (:function "wcsrchr" ((a0 (:ptr (:const :wchar))) (a1 :wchar)) (:ptr (:const :wchar))
      (:clause "[cwchar.syn]" :refused "libc declares no wcsrchr"))
    (:function "wcsrchr" ((a0 (:ptr :wchar)) (a1 :wchar)) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wcsrchr"))
    (:function "wcsspn" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:const :wchar)))) :size
      (:clause "[cwchar.syn]" :refused "libc declares no wcsspn"))
    (:function "wcsstr" ((a0 (:ptr (:const :wchar))) (a1 (:ptr (:const :wchar)))) (:ptr (:const :wchar))
      (:clause "[cwchar.syn]" :refused "libc declares no wcsstr"))
    (:function "wcsstr" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :wchar)))) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wcsstr"))
    (:function "wcstok" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :wchar))) (a2 (:ptr (:ptr :wchar)))) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wcstok"))
    (:function "wmemchr" ((a0 (:ptr (:const :wchar))) (a1 :wchar) (a2 :size)) (:ptr (:const :wchar))
      (:clause "[cwchar.syn]" :refused "libc declares no wmemchr"))
    (:function "wmemchr" ((a0 (:ptr :wchar)) (a1 :wchar) (a2 :size)) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wmemchr"))
    (:function "wcslen" ((a0 (:ptr (:const :wchar)))) :size
      (:clause "[cwchar.syn]" :refused "libc declares no wcslen"))
    (:function "wmemset" ((a0 (:ptr :wchar)) (a1 :wchar) (a2 :size)) (:ptr :wchar)
      (:clause "[cwchar.syn]" :refused "libc declares no wmemset"))
    (:function "wcsftime" ((a0 (:ptr :wchar)) (a1 :size) (a2 (:ptr (:const :wchar))) (a3 (:ptr (:const "tm")))) :size
      (:clause "[cwchar.syn]" :refused "libc declares no wcsftime"))
    (:function "btowc" ((a0 :int)) "wint_t"
      (:clause "[cwchar.syn]" :refused "libc declares no btowc"))
    (:function "wctob" ((a0 "wint_t")) :int
      (:clause "[cwchar.syn]" :refused "libc declares no wctob"))
    (:function "mbsinit" ((a0 (:ptr (:const "mbstate_t")))) :int
      (:clause "[cwchar.syn]" :refused "libc declares no mbsinit"))
    (:function "mbrlen" ((a0 (:ptr (:const :char))) (a1 :size) (a2 (:ptr "mbstate_t"))) :size
      (:clause "[cwchar.syn]" :refused "libc declares no mbrlen"))
    (:function "mbrtowc" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :char))) (a2 :size) (a3 (:ptr "mbstate_t"))) :size
      (:clause "[cwchar.syn]" :refused "libc declares no mbrtowc"))
    (:function "wcrtomb" ((a0 (:ptr :char)) (a1 :wchar) (a2 (:ptr "mbstate_t"))) :size
      (:clause "[cwchar.syn]" :refused "libc declares no wcrtomb"))
    (:function "mbsrtowcs" ((a0 (:ptr :wchar)) (a1 (:ptr (:ptr (:const :char)))) (a2 :size)
                            (a3 (:ptr "mbstate_t"))) :size
      (:clause "[cwchar.syn]" :refused "libc declares no mbsrtowcs"))
    (:function "wcsrtombs" ((a0 (:ptr :char)) (a1 (:ptr (:ptr (:const :wchar)))) (a2 :size)
                            (a3 (:ptr "mbstate_t"))) :size
      (:clause "[cwchar.syn]" :refused "libc declares no wcsrtombs"))
    ))
