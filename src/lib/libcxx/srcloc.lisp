;;;; srcloc.lisp - <source_location>: source_location.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): each member and its
;;;; consteval, constexpr and noexcept. The private members' names are exposition only.

(in-package :libcxx)

(defcxx "source_location" (:clause "[support.srcloc]" :uses ("cstdint"))
  (:namespace "std"
    (:class "source_location" (:clause "[support.srcloc]" :key :struct)
      (:private
       (:field "file_" (:ptr (:const :char)))
       (:field "function_" (:ptr (:const :char)))
       (:field "line_" "uint_least32_t")
       (:field "column_" "uint_least32_t"))
      (:public
       ;; the place of the call, which only the compiler knows
       (:method "current" () "source_location" (:static t :consteval t :noexcept t :intrinsic :source-location))
       (:ctor () (:constexpr t :noexcept t)
         (:init ("file_" (text "")) ("function_" (text "")) ("line_" 0) ("column_" 0)))
       (:method "line" () "uint_least32_t" (:const t :constexpr t :noexcept t) (ret (@ "line_")))
       (:method "column" () "uint_least32_t" (:const t :constexpr t :noexcept t) (ret (@ "column_")))
       (:method "file_name" () (:ptr (:const :char)) (:const t :constexpr t :noexcept t) (ret (@ "file_")))
       (:method "function_name" () (:ptr (:const :char)) (:const t :constexpr t :noexcept t)
         (ret (@ "function_")))))))
