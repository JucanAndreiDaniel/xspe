;;;; typetrt.lisp - <type_traits>: the part that the other headers here ask for.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A trait that the language can say is a specialisation; one that only the compiler can answer is an intrinsic.

(in-package :libcxx)

(defcxx "type_traits" (:clause "[meta]")
  (:namespace "std"
    (:class "integral_constant" (:clause "[meta.help]" :template ((:type T) (:value V T)))
      (:variable "value" (:const T) (:static t :constexpr t) V)
      (:alias "value_type" () T)
      (:alias "type" () ("integral_constant" T V))
      (:method "operator value_type" () "value_type" (:constexpr t :const t :noexcept t) (ret V))
      (:method "operator()" () "value_type" (:constexpr t :const t :noexcept t) (ret V)))
    (:alias "bool_constant" (:clause "[meta.help]" :template ((:value B :bool))) ("integral_constant" :bool B))
    (:alias "true_type" (:clause "[meta.help]") ("bool_constant" t))
    (:alias "false_type" (:clause "[meta.help]") ("bool_constant" nil))

    ;; a primary template and its partial specialisations
    (:class "remove_reference" (:clause "[meta.trans.ref]" :template ((:type T)))
      (:alias "type" () T))
    (:class "remove_reference" (:clause "[meta.trans.ref]" :template ((:type T)) :specializes ((:ref T)))
      (:alias "type" () T))
    (:class "remove_reference" (:clause "[meta.trans.ref]" :template ((:type T)) :specializes ((:rref T)))
      (:alias "type" () T))
    (:alias "remove_reference_t" (:clause "[meta.type.synop]" :template ((:type T)))
      (:dep ("remove_reference" T) "type"))

    (:class "remove_cv" (:clause "[meta.trans.cv]" :template ((:type T)))
      (:alias "type" () T))
    (:class "remove_cv" (:clause "[meta.trans.cv]" :template ((:type T)) :specializes ((:const T)))
      (:alias "type" () T))
    (:class "remove_cv" (:clause "[meta.trans.cv]" :template ((:type T)) :specializes ((:volatile T)))
      (:alias "type" () T))
    (:class "remove_cv" (:clause "[meta.trans.cv]" :template ((:type T)) :specializes ((:const (:volatile T))))
      (:alias "type" () T))
    (:alias "remove_cv_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("remove_cv" T) "type"))
    (:alias "remove_cvref_t" (:clause "[meta.trans.other]" :template ((:type T)))
      ("remove_cv_t" ("remove_reference_t" T)))

    (:class "type_identity" (:clause "[meta.trans.other]" :template ((:type T)))
      (:alias "type" () T))
    (:class "conditional" (:clause "[meta.trans.other]" :template ((:value B :bool) (:type T) (:type F)))
      (:alias "type" () T))
    (:class "conditional" (:clause "[meta.trans.other]" :template ((:type T) (:type F)) :specializes (nil T F))
      (:alias "type" () F))
    (:alias "conditional_t" (:clause "[meta.type.synop]" :template ((:value B :bool) (:type T) (:type F)))
      (:dep ("conditional" B T F) "type"))

    (:variable "is_same_v" :bool (:clause "[meta.rel]" :template ((:type T) (:type U)) :constexpr t :inline t) nil)
    (:variable "is_same_v" :bool
      (:clause "[meta.rel]" :template ((:type T)) :specializes (T T) :constexpr t :inline t) t)
    (:variable "is_lvalue_reference_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t) nil)
    (:variable "is_lvalue_reference_v" :bool
      (:clause "[meta.unary.cat]" :template ((:type T)) :specializes ((:ref T)) :constexpr t) t)

    ;; what only the compiler knows
    (:variable "is_class_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t)
      (intrinsic :is-class T))
    (:variable "is_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:pack Args)) :constexpr t)
      (intrinsic :is-constructible T (:pack Args)))
    (:variable "is_nothrow_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:pack Args)) :constexpr t)
      (intrinsic :is-nothrow-constructible T (:pack Args)))
    (:variable "is_assignable_v" :bool (:clause "[meta.unary.prop]" :template ((:type T) (:type U)) :constexpr t)
      (intrinsic :is-assignable T U))
    (:variable "is_trivially_destructible_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t)
      (intrinsic :is-trivially-destructible T))
    (:variable "is_convertible_v" :bool (:clause "[meta.rel]" :template ((:type From) (:type To)) :constexpr t)
      (intrinsic :is-convertible From To))

    ;; what follows from those
    (:variable "is_default_constructible_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t)
      ("is_constructible_v" T))
    (:variable "is_copy_constructible_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t)
      ("is_constructible_v" T (:ref (:const T))))
    (:variable "is_move_constructible_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t)
      ("is_constructible_v" T (:rref T)))
    (:variable "is_nothrow_move_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t)
      ("is_nothrow_constructible_v" T (:rref T)))
    (:variable "is_copy_assignable_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t)
      ("is_assignable_v" (:ref T) (:ref (:const T))))
    (:variable "is_move_assignable_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t)
      ("is_assignable_v" (:ref T) (:rref T)))
    (:variable "is_object_v" :bool (:clause "[meta.unary.comp]" :template ((:type T)) :constexpr t :refused
                                    "needs is_scalar, is_array and is_union first"))

    (:class "invoke_result" (:clause "[meta.trans.other]" :template ((:type F) (:pack Args))
                             :refused "needs INVOKE ([func.require])"))
    (:alias "invoke_result_t" (:clause "[meta.type.synop]" :template ((:type F) (:pack Args)))
      (:dep ("invoke_result" F (:pack Args)) "type"))
    (:class "unwrap_ref_decay" (:clause "[meta.trans.other]" :template ((:type T))
                                :refused "needs decay and reference_wrapper"))
    (:alias "unwrap_ref_decay_t" (:clause "[meta.type.synop]" :template ((:type T)))
      (:dep ("unwrap_ref_decay" T) "type"))))
