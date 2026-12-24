;;;; cstdlib.lisp - <cstdlib>: the three result structs; the integer abs and div; libc declares none of <stdlib.h>.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cstdlib" (:clause "[cstdlib.syn]" :uses ())
  (:macro "EXIT_FAILURE" :constant (:clause "[cstdlib.syn]" :refused "libc declares no EXIT_FAILURE"))
  (:macro "EXIT_SUCCESS" :constant (:clause "[cstdlib.syn]" :refused "libc declares no EXIT_SUCCESS"))
  (:macro "RAND_MAX" :constant (:clause "[cstdlib.syn]" :refused "libc declares no RAND_MAX"))
  (:macro "MB_CUR_MAX" :constant (:clause "[cstdlib.syn]" :refused "libc declares no MB_CUR_MAX"))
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
      (:clause "[cstdlib.syn]" :noreturn t :noexcept t :refused "libc declares no abort"))
    (:function "atexit" ((a0 (:ptr (:fn :void)))) :int
      (:clause "[cstdlib.syn]" :noexcept t :refused "libc declares no atexit"))
    (:function "at_quick_exit" ((a0 (:ptr (:fn :void)))) :int
      (:clause "[cstdlib.syn]" :noexcept t :refused "libc declares no at_quick_exit"))
    (:function "exit" ((a0 :int)) :void
      (:clause "[cstdlib.syn]" :noreturn t :refused "libc declares no exit"))
    (:function "_Exit" ((a0 :int)) :void
      (:clause "[cstdlib.syn]" :noreturn t :noexcept t :refused "libc declares no _Exit"))
    (:function "quick_exit" ((a0 :int)) :void
      (:clause "[cstdlib.syn]" :noreturn t :noexcept t :refused "libc declares no quick_exit"))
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
    (:function "abs" ((j :int)) :int (:clause "[c.math.abs]" :constexpr t)
      (if (< j 0) (ret (- j)) (ret j)))
    (:function "div" ((numer :int) (denom :int)) "div_t" (:clause "[c.math.abs]" :constexpr t)
      (let ((r (make "div_t")))
        (declare (type "div_t" r))
        (op "=" (field r "quot") (truncate numer denom))
        (op "=" (field r "rem") (rem numer denom))
        (ret r)))
    (:function "abs" ((j :long)) :long (:clause "[c.math.abs]" :constexpr t)
      (if (< j 0) (ret (- j)) (ret j)))
    (:function "labs" ((j :long)) :long (:clause "[c.math.abs]" :constexpr t)
      (if (< j 0) (ret (- j)) (ret j)))
    (:function "div" ((numer :long) (denom :long)) "ldiv_t" (:clause "[c.math.abs]" :constexpr t)
      (let ((r (make "ldiv_t")))
        (declare (type "ldiv_t" r))
        (op "=" (field r "quot") (truncate numer denom))
        (op "=" (field r "rem") (rem numer denom))
        (ret r)))
    (:function "ldiv" ((numer :long) (denom :long)) "ldiv_t" (:clause "[c.math.abs]" :constexpr t)
      (let ((r (make "ldiv_t")))
        (declare (type "ldiv_t" r))
        (op "=" (field r "quot") (truncate numer denom))
        (op "=" (field r "rem") (rem numer denom))
        (ret r)))
    (:function "abs" ((j :llong)) :llong (:clause "[c.math.abs]" :constexpr t)
      (if (< j 0) (ret (- j)) (ret j)))
    (:function "llabs" ((j :llong)) :llong (:clause "[c.math.abs]" :constexpr t)
      (if (< j 0) (ret (- j)) (ret j)))
    (:function "div" ((numer :llong) (denom :llong)) "lldiv_t" (:clause "[c.math.abs]" :constexpr t)
      (let ((r (make "lldiv_t")))
        (declare (type "lldiv_t" r))
        (op "=" (field r "quot") (truncate numer denom))
        (op "=" (field r "rem") (rem numer denom))
        (ret r)))
    (:function "lldiv" ((numer :llong) (denom :llong)) "lldiv_t" (:clause "[c.math.abs]" :constexpr t)
      (let ((r (make "lldiv_t")))
        (declare (type "lldiv_t" r))
        (op "=" (field r "quot") (truncate numer denom))
        (op "=" (field r "rem") (rem numer denom))
        (ret r)))
    ))
