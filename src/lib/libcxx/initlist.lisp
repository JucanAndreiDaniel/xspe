;;;; initlist.lisp - <initializer_list>. How a braced list makes one is the compiler's.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): the synopsis, the members
;;;; and the range access. The members' layout is the compiler's and was not checked.

(in-package :libcxx)

(defcxx "initializer_list" (:clause "[support.initlist]")
  (:namespace "std"
    (:class "initializer_list" (:clause "[support.initlist]" :template ((:type E)))
      (:alias "value_type" () E)
      (:alias "reference" () (:ref (:const E)))
      (:alias "const_reference" () (:ref (:const E)))
      (:alias "size_type" () :size)
      (:alias "iterator" () (:ptr (:const E)))
      (:alias "const_iterator" () (:ptr (:const E)))
      (:private
       (:field "first_" (:ptr (:const E)))
       (:field "size_" :size))
      (:public
       (:ctor () (:constexpr t :noexcept t) (:init ("first_" (null-ptr)) ("size_" 0)))
       (:method "size" () :size (:const t :constexpr t :noexcept t) (ret (@ "size_")))
       (:method "begin" () (:ptr (:const E)) (:const t :constexpr t :noexcept t) (ret (@ "first_")))
       (:method "end" () (:ptr (:const E)) (:const t :constexpr t :noexcept t)
         (ret (p+ (@ "first_") (@ "size_"))))))
    (:function "begin" ((il ("initializer_list" E))) (:ptr (:const E))
      (:clause "[support.initlist.range]" :template ((:type E)) :constexpr t :noexcept t)
      (ret (mcall il "begin")))
    (:function "end" ((il ("initializer_list" E))) (:ptr (:const E))
      (:clause "[support.initlist.range]" :template ((:type E)) :constexpr t :noexcept t)
      (ret (mcall il "end")))))
