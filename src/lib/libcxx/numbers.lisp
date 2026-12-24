;;;; numbers.lisp - <numbers>: the mathematical constants; their values need a floating literal.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "numbers" (:clause "[numbers]" :uses ("concepts"))
  (:namespace "std"
    (:needs :concept "floating_point" (:header "concepts" :arity 1 :clause "[concepts.arithmetic]"))
    (:namespace "numbers"
      (:variable "e_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t :constexpr t
                                :refused "the form has no floating literal"))
      (:variable "e" :double (:clause "[math.constants]" :inline t :constexpr t) ("e_v" :double))
      (:variable "log2e_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t
              :constexpr t
                                :refused "the form has no floating literal"))
      (:variable "log2e" :double (:clause "[math.constants]" :inline t :constexpr t) ("log2e_v" :double))
      (:variable "log10e_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t
              :constexpr t
                                :refused "the form has no floating literal"))
      (:variable "log10e" :double (:clause "[math.constants]" :inline t :constexpr t) ("log10e_v" :double))
      (:variable "pi_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t :constexpr
              t
                                :refused "the form has no floating literal"))
      (:variable "pi" :double (:clause "[math.constants]" :inline t :constexpr t) ("pi_v" :double))
      (:variable "inv_pi_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t
              :constexpr t
                                :refused "the form has no floating literal"))
      (:variable "inv_pi" :double (:clause "[math.constants]" :inline t :constexpr t) ("inv_pi_v" :double))
      (:variable "inv_sqrtpi_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t
              :constexpr t
                                :refused "the form has no floating literal"))
      (:variable "inv_sqrtpi" :double (:clause "[math.constants]" :inline t :constexpr t) ("inv_sqrtpi_v" :double))
      (:variable "ln2_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t :constexpr
              t
                                :refused "the form has no floating literal"))
      (:variable "ln2" :double (:clause "[math.constants]" :inline t :constexpr t) ("ln2_v" :double))
      (:variable "ln10_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t
              :constexpr t
                                :refused "the form has no floating literal"))
      (:variable "ln10" :double (:clause "[math.constants]" :inline t :constexpr t) ("ln10_v" :double))
      (:variable "sqrt2_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t
              :constexpr t
                                :refused "the form has no floating literal"))
      (:variable "sqrt2" :double (:clause "[math.constants]" :inline t :constexpr t) ("sqrt2_v" :double))
      (:variable "sqrt3_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t
              :constexpr t
                                :refused "the form has no floating literal"))
      (:variable "sqrt3" :double (:clause "[math.constants]" :inline t :constexpr t) ("sqrt3_v" :double))
      (:variable "inv_sqrt3_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t
              :constexpr t
                                :refused "the form has no floating literal"))
      (:variable "inv_sqrt3" :double (:clause "[math.constants]" :inline t :constexpr t) ("inv_sqrt3_v" :double))
      (:variable "egamma_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t
              :constexpr t
                                :refused "the form has no floating literal"))
      (:variable "egamma" :double (:clause "[math.constants]" :inline t :constexpr t) ("egamma_v" :double))
      (:variable "phi_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point")) :inline t :constexpr
              t
                                :refused "the form has no floating literal"))
      (:variable "phi" :double (:clause "[math.constants]" :inline t :constexpr t) ("phi_v" :double)))))
