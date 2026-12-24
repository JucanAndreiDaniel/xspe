;;;; cstddef.lisp - <cstddef>: the layout types and std::byte.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): the synopsis, the byte
;;;; operations' constraints and bodies and the clauses. offsetof and NULL follow C's <stddef.h>, which was not
;;;; read.

(in-package :libcxx)

(defcxx "cstddef" (:clause "[support.types]" :uses ("type_traits"))
  (:namespace "std"
    (:alias "size_t" (:clause "[support.types.layout]") :size)
    (:alias "ptrdiff_t" (:clause "[support.types.layout]") :ptrdiff)
    (:alias "nullptr_t" (:clause "[support.types.nullptr]") :nullptr)
    ;; an object type aligned as strictly as any scalar type
    (:class "__max_align" (:clause "[support.types.layout]" :key :struct)
      (:field "integer" :llong)
      (:field "floating" :ldouble))
    (:alias "max_align_t" (:clause "[support.types.layout]") "__max_align")
    (:enum "byte" (:clause "[cstddef.syn]" :scoped t :base :uchar))
    (:function "operator<<=" ((b (:ref "byte")) (shift I)) (:ref "byte")
      (:clause "[support.types.byteops]" :template ((:type I)) :constexpr t :noexcept t
       :requires ("is_integral_v" I))
      (op "=" b (cast "byte" (op "<<" (cast :uint b) shift)))
      (ret b))
    (:function "operator<<" ((b "byte") (shift I)) "byte"
      (:clause "[support.types.byteops]" :template ((:type I)) :constexpr t :noexcept t
       :requires ("is_integral_v" I))
      (ret (cast "byte" (op "<<" (cast :uint b) shift))))
    (:function "operator>>=" ((b (:ref "byte")) (shift I)) (:ref "byte")
      (:clause "[support.types.byteops]" :template ((:type I)) :constexpr t :noexcept t
       :requires ("is_integral_v" I))
      (op "=" b (cast "byte" (op ">>" (cast :uint b) shift)))
      (ret b))
    (:function "operator>>" ((b "byte") (shift I)) "byte"
      (:clause "[support.types.byteops]" :template ((:type I)) :constexpr t :noexcept t
       :requires ("is_integral_v" I))
      (ret (cast "byte" (op ">>" (cast :uint b) shift))))
    (:function "operator|=" ((l (:ref "byte")) (r "byte")) (:ref "byte")
      (:clause "[support.types.byteops]" :constexpr t :noexcept t)
      (op "=" l (cast "byte" (op "|" (cast :uint l) (cast :uint r))))
      (ret l))
    (:function "operator|" ((l "byte") (r "byte")) "byte"
      (:clause "[support.types.byteops]" :constexpr t :noexcept t)
      (ret (cast "byte" (op "|" (cast :uint l) (cast :uint r)))))
    (:function "operator&=" ((l (:ref "byte")) (r "byte")) (:ref "byte")
      (:clause "[support.types.byteops]" :constexpr t :noexcept t)
      (op "=" l (cast "byte" (op "&" (cast :uint l) (cast :uint r))))
      (ret l))
    (:function "operator&" ((l "byte") (r "byte")) "byte"
      (:clause "[support.types.byteops]" :constexpr t :noexcept t)
      (ret (cast "byte" (op "&" (cast :uint l) (cast :uint r)))))
    (:function "operator^=" ((l (:ref "byte")) (r "byte")) (:ref "byte")
      (:clause "[support.types.byteops]" :constexpr t :noexcept t)
      (op "=" l (cast "byte" (op "^" (cast :uint l) (cast :uint r))))
      (ret l))
    (:function "operator^" ((l "byte") (r "byte")) "byte"
      (:clause "[support.types.byteops]" :constexpr t :noexcept t)
      (ret (cast "byte" (op "^" (cast :uint l) (cast :uint r)))))
    (:function "operator~" ((b "byte")) "byte"
      (:clause "[support.types.byteops]" :constexpr t :noexcept t)
      (ret (cast "byte" (op "^" (cast :uint b) (max-of :uint)))))
    (:function "to_integer" ((b "byte")) I
      (:clause "[support.types.byteops]" :template ((:type I)) :constexpr t :noexcept t
       :requires ("is_integral_v" I))
      (ret (cast I b))))
  ;; offsetof is a function-like macro
  (:macro "NULL" :constant (:clause "[support.types.nullptr]")
    (null-ptr))
  (:macro "offsetof" (type member) (:clause "[support.types.layout]")
    (intrinsic :offsetof type member)))
