;;;; cuchar.lisp - <cuchar>: libc declares none of <uchar.h>.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "cuchar" (:clause "[cuchar.syn]" :uses ("cwchar"))
  (:namespace "std"
    (:needs :alias "size_t" (:header "cstddef" :clause "[support.types.layout]"))
    (:needs :class "mbstate_t" (:header "cwchar" :clause "[cwchar.syn]"))
    (:function "mbrtoc8" ((a0 (:ptr :char8)) (a1 (:ptr (:const :char))) (a2 :size) (a3 (:ptr "mbstate_t"))) :size
      (:clause "[cuchar.syn]" :refused "libc declares no mbrtoc8"))
    (:function "c8rtomb" ((a0 (:ptr :char)) (a1 :char8) (a2 (:ptr "mbstate_t"))) :size
      (:clause "[cuchar.syn]" :refused "libc declares no c8rtomb"))
    (:function "mbrtoc16" ((a0 (:ptr :char16)) (a1 (:ptr (:const :char))) (a2 :size) (a3 (:ptr "mbstate_t"))) :size
      (:clause "[cuchar.syn]" :refused "libc declares no mbrtoc16"))
    (:function "c16rtomb" ((a0 (:ptr :char)) (a1 :char16) (a2 (:ptr "mbstate_t"))) :size
      (:clause "[cuchar.syn]" :refused "libc declares no c16rtomb"))
    (:function "mbrtoc32" ((a0 (:ptr :char32)) (a1 (:ptr (:const :char))) (a2 :size) (a3 (:ptr "mbstate_t"))) :size
      (:clause "[cuchar.syn]" :refused "libc declares no mbrtoc32"))
    (:function "c32rtomb" ((a0 (:ptr :char)) (a1 :char32) (a2 (:ptr "mbstate_t"))) :size
      (:clause "[cuchar.syn]" :refused "libc declares no c32rtomb"))
    ))
