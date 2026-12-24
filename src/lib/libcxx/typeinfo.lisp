;;;; typeinfo.lisp - <typeinfo>: type_info, bad_cast and bad_typeid.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): each member, its noexcept
;;;; and constexpr, and the deleted copies.

(in-package :libcxx)

(defcxx "typeinfo" (:clause "[support.rtti]" :uses ("exception"))
  (:namespace "std"
    (:class "type_info" (:clause "[type.info]")
      (:dtor (:virtual t :defaulted t))
      (:ctor ((other (:ref (:const "type_info")))) (:deleted t))
      (:method "operator=" ((other (:ref (:const "type_info")))) (:ref "type_info") (:deleted t))
      (:method "operator==" ((other (:ref (:const "type_info")))) :bool (:const t :constexpr t :noexcept t)
        (ret (intrinsic :type-info-equal this (addr other))))
      (:method "before" ((other (:ref (:const "type_info")))) :bool (:const t :noexcept t)
        (ret (intrinsic :type-info-before this (addr other))))
      (:method "hash_code" () :size (:const t :noexcept t) (ret (intrinsic :type-info-hash this)))
      (:method "name" () (:ptr (:const :char)) (:const t :noexcept t) (ret (intrinsic :type-info-name this))))
    (:class "bad_cast" (:clause "[bad.cast]" :bases ((:public "exception")))
      (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t)
        (ret (text "std::bad_cast"))))
    (:class "bad_typeid" (:clause "[bad.typeid]" :bases ((:public "exception")))
      (:method "what" () (:ptr (:const :char)) (:const t :virtual t :override t :noexcept t)
        (ret (text "std::bad_typeid"))))))
