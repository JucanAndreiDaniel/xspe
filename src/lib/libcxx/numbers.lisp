;;;; numbers.lisp - <numbers>: the mathematical constants.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; Checked against [N4950]: [numbers.syn], [math.constants]. Each literal was compared with an independent
;;;; computation to 30 places. Not said: that a program can specialise a constant for its own types.

(in-package :libcxx)

(defcxx "numbers" (:clause "[numbers]" :uses ("concepts"))
  (:namespace "std"
    (:needs :concept "floating_point" (:header "concepts" :arity 1 :clause "[concepts.arithmetic]"))
    (:namespace "numbers"
      (:variable "e_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "e_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "2.718281828459045235360287471352662498" T))
      (:variable "e" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("e_v" :double))
      (:variable "log2e_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "log2e_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "1.442695040888963407359924681001892137" T))
      (:variable "log2e" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("log2e_v" :double))
      (:variable "log10e_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "log10e_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "0.434294481903251827651128918916605082" T))
      (:variable "log10e" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("log10e_v" :double))
      (:variable "pi_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "pi_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "3.141592653589793238462643383279502884" T))
      (:variable "pi" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("pi_v" :double))
      (:variable "inv_pi_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "inv_pi_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "0.318309886183790671537767526745028724" T))
      (:variable "inv_pi" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("inv_pi_v" :double))
      (:variable "inv_sqrtpi_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "inv_sqrtpi_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "0.564189583547756286948079451560772586" T))
      (:variable "inv_sqrtpi" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("inv_sqrtpi_v" :double))
      (:variable "ln2_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "ln2_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "0.693147180559945309417232121458176568" T))
      (:variable "ln2" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("ln2_v" :double))
      (:variable "ln10_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "ln10_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "2.302585092994045684017991454684364208" T))
      (:variable "ln10" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("ln10_v" :double))
      (:variable "sqrt2_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "sqrt2_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "1.414213562373095048801688724209698079" T))
      (:variable "sqrt2" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("sqrt2_v" :double))
      (:variable "sqrt3_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "sqrt3_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "1.732050807568877293527446341505872367" T))
      (:variable "sqrt3" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("sqrt3_v" :double))
      (:variable "inv_sqrt3_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "inv_sqrt3_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "0.577350269189625764509148780501957456" T))
      (:variable "inv_sqrt3" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("inv_sqrt3_v" :double))
      (:variable "egamma_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "egamma_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "0.577215664901532860606512090082402431" T))
      (:variable "egamma" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("egamma_v" :double))
      (:variable "phi_v" T (:clause "[numbers.syn]" :template ((:type T)) :constexpr t :refused
        "to instantiate the primary template is ill-formed"))
      (:variable "phi_v" T (:clause "[math.constants]" :template ((:type T :is "floating_point"))
          :specializes (T)
          :constexpr t)
        (decimal "1.618033988749894848204586834365638118" T))
      (:variable "phi" :double (:clause "[numbers.syn]" :inline t :constexpr t) ("phi_v" :double)))))
