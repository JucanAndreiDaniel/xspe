;;;; cstdlib.lisp - <cstdlib>: the three result structs; libc declares none of the functions of <stdlib.h>.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cstdlib" (:clause "[cstdlib.syn]" :uses ())
  (:namespace "std"
    (:needs :alias "size_t" (:header "cstddef" :clause "[support.types.layout]"))
    (:class "div_t" (:clause "[cstdlib.syn]" :key :struct)
      (:field "quot" :int)
      (:field "rem" :int))
    (:class "ldiv_t" (:clause "[cstdlib.syn]" :key :struct)
      (:field "quot" :long)
      (:field "rem" :long))
    (:class "lldiv_t" (:clause "[cstdlib.syn]" :key :struct)
      (:field "quot" :llong)
      (:field "rem" :llong))
    (:function "abort" () :void
      (:clause "[cstdlib.syn]" :refused "libc declares no abort"))
    (:function "atexit" ((a0 (:ptr (:fn :void)))) :int
      (:clause "[cstdlib.syn]" :refused "libc declares no atexit"))
    (:function "at_quick_exit" ((a0 (:ptr (:fn :void)))) :int
      (:clause "[cstdlib.syn]" :refused "libc declares no at_quick_exit"))
    (:function "exit" ((a0 :int)) :void
      (:clause "[cstdlib.syn]" :refused "libc declares no exit"))
    (:function "_Exit" ((a0 :int)) :void
      (:clause "[cstdlib.syn]" :refused "libc declares no _Exit"))
    (:function "quick_exit" ((a0 :int)) :void
      (:clause "[cstdlib.syn]" :refused "libc declares no quick_exit"))
    (:function "getenv" ((a0 (:ptr (:const :char)))) (:ptr :char)
      (:clause "[cstdlib.syn]" :refused "libc declares no getenv"))
    (:function "system" ((a0 (:ptr (:const :char)))) :int
      (:clause "[cstdlib.syn]" :refused "libc declares no system"))
    (:function "aligned_alloc" ((a0 :size) (a1 :size)) (:ptr :void)
      (:clause "[cstdlib.syn]" :refused "libc declares no aligned_alloc"))
    (:function "calloc" ((a0 :size) (a1 :size)) (:ptr :void)
      (:clause "[cstdlib.syn]" :refused "libc declares no calloc"))
    (:function "free" ((a0 (:ptr :void))) :void
      (:clause "[cstdlib.syn]" :refused "libc declares no free"))
    (:function "malloc" ((a0 :size)) (:ptr :void)
      (:clause "[cstdlib.syn]" :refused "libc declares no malloc"))
    (:function "realloc" ((a0 (:ptr :void)) (a1 :size)) (:ptr :void)
      (:clause "[cstdlib.syn]" :refused "libc declares no realloc"))
    (:function "atof" ((a0 (:ptr (:const :char)))) :double
      (:clause "[cstdlib.syn]" :refused "libc declares no atof"))
    (:function "atoi" ((a0 (:ptr (:const :char)))) :int
      (:clause "[cstdlib.syn]" :refused "libc declares no atoi"))
    (:function "atol" ((a0 (:ptr (:const :char)))) :long
      (:clause "[cstdlib.syn]" :refused "libc declares no atol"))
    (:function "atoll" ((a0 (:ptr (:const :char)))) :llong
      (:clause "[cstdlib.syn]" :refused "libc declares no atoll"))
    (:function "strtod" ((a0 (:ptr (:const :char))) (a1 (:ptr (:ptr :char)))) :double
      (:clause "[cstdlib.syn]" :refused "libc declares no strtod"))
    (:function "strtof" ((a0 (:ptr (:const :char))) (a1 (:ptr (:ptr :char)))) :float
      (:clause "[cstdlib.syn]" :refused "libc declares no strtof"))
    (:function "strtold" ((a0 (:ptr (:const :char))) (a1 (:ptr (:ptr :char)))) :ldouble
      (:clause "[cstdlib.syn]" :refused "libc declares no strtold"))
    (:function "strtol" ((a0 (:ptr (:const :char))) (a1 (:ptr (:ptr :char))) (a2 :int)) :long
      (:clause "[cstdlib.syn]" :refused "libc declares no strtol"))
    (:function "strtoll" ((a0 (:ptr (:const :char))) (a1 (:ptr (:ptr :char))) (a2 :int)) :llong
      (:clause "[cstdlib.syn]" :refused "libc declares no strtoll"))
    (:function "strtoul" ((a0 (:ptr (:const :char))) (a1 (:ptr (:ptr :char))) (a2 :int)) :ulong
      (:clause "[cstdlib.syn]" :refused "libc declares no strtoul"))
    (:function "strtoull" ((a0 (:ptr (:const :char))) (a1 (:ptr (:ptr :char))) (a2 :int)) :ullong
      (:clause "[cstdlib.syn]" :refused "libc declares no strtoull"))
    (:function "mblen" ((a0 (:ptr (:const :char))) (a1 :size)) :int
      (:clause "[cstdlib.syn]" :refused "libc declares no mblen"))
    (:function "mbtowc" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :char))) (a2 :size)) :int
      (:clause "[cstdlib.syn]" :refused "libc declares no mbtowc"))
    (:function "wctomb" ((a0 (:ptr :char)) (a1 :wchar)) :int
      (:clause "[cstdlib.syn]" :refused "libc declares no wctomb"))
    (:function "mbstowcs" ((a0 (:ptr :wchar)) (a1 (:ptr (:const :char))) (a2 :size)) :size
      (:clause "[cstdlib.syn]" :refused "libc declares no mbstowcs"))
    (:function "wcstombs" ((a0 (:ptr :char)) (a1 (:ptr (:const :wchar))) (a2 :size)) :size
      (:clause "[cstdlib.syn]" :refused "libc declares no wcstombs"))
    (:function "bsearch" ((a0 (:ptr (:const :void))) (a1 (:ptr (:const :void))) (a2 :size) (a3 :size)
                          (a4 (:ptr (:fn :int (:ptr (:const :void)) (:ptr (:const :void)))))) (:ptr :void)
      (:clause "[cstdlib.syn]" :refused "libc declares no bsearch"))
    (:function "qsort" ((a0 (:ptr :void)) (a1 :size) (a2 :size)
                        (a3 (:ptr (:fn :int (:ptr (:const :void)) (:ptr (:const :void)))))) :void
      (:clause "[cstdlib.syn]" :refused "libc declares no qsort"))
    (:function "rand" () :int
      (:clause "[cstdlib.syn]" :refused "libc declares no rand"))
    (:function "srand" ((a0 :uint)) :void
      (:clause "[cstdlib.syn]" :refused "libc declares no srand"))
    (:function "abs" ((a0 :int)) :int
      (:clause "[cstdlib.syn]" :refused "libc declares no abs"))
    (:function "abs" ((a0 :long)) :long
      (:clause "[cstdlib.syn]" :refused "libc declares no abs"))
    (:function "abs" ((a0 :llong)) :llong
      (:clause "[cstdlib.syn]" :refused "libc declares no abs"))
    (:function "labs" ((a0 :long)) :long
      (:clause "[cstdlib.syn]" :refused "libc declares no labs"))
    (:function "llabs" ((a0 :llong)) :llong
      (:clause "[cstdlib.syn]" :refused "libc declares no llabs"))
    (:function "div" ((a0 :int) (a1 :int)) "div_t"
      (:clause "[cstdlib.syn]" :refused "libc declares no div"))
    (:function "div" ((a0 :long) (a1 :long)) "ldiv_t"
      (:clause "[cstdlib.syn]" :refused "libc declares no div"))
    (:function "div" ((a0 :llong) (a1 :llong)) "lldiv_t"
      (:clause "[cstdlib.syn]" :refused "libc declares no div"))
    (:function "ldiv" ((a0 :long) (a1 :long)) "ldiv_t"
      (:clause "[cstdlib.syn]" :refused "libc declares no ldiv"))
    (:function "lldiv" ((a0 :llong) (a1 :llong)) "lldiv_t"
      (:clause "[cstdlib.syn]" :refused "libc declares no lldiv"))
    ))
