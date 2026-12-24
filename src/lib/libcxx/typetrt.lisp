;;;; typetrt.lisp - <type_traits>: the categories, properties, relations and transformations of types.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;; Written from memory of [N4950], then checked against its LaTeX source (tag n4950): each name of the synopsis,
;;;; the parameters, the conditions of the tables that the language says, and Note A of common_type. Not checked:
;;;; the preconditions on complete types and what each intrinsic must answer. common_reference and
;;;; basic_common_reference are refused; is_implicit_lifetime has no intrinsic.
;;;;
;;;; A trait that the language can say is an expression or a specialisation; one that only the compiler can answer
;;;; is an intrinsic. An intrinsic that stands for a type answers a value of it, which decltype takes.
;;;; Not declared: the deprecated names of [depr.meta.types] and [depr.type.traits].

(in-package :libcxx)

(defcxx "type_traits" (:clause "[meta]" :uses ("utility"))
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
    ;; declval, which <utility> declares for programs, for the unevaluated operands here
    (:function "__declval" () (:rref T)
      (:clause "[declval]" :template ((:type T)) :noexcept t :unevaluated t))

    ;; [meta.unary.cat], the primary categories
    (:variable "__is_one_of_v" :bool (:clause "[meta.rel]" :template ((:type T) (:pack U)) :constexpr t :inline t)
      (fold "||" ("is_same_v" T U)))
    (:variable "is_void_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      ("is_same_v" ("remove_cv_t" T) :void))
    (:class "is_void" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_void_v" T))))))
    (:variable "is_null_pointer_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      ("is_same_v" ("remove_cv_t" T) :nullptr))
    (:class "is_null_pointer" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_null_pointer_v" T))))))
    (:variable "is_integral_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      ("__is_one_of_v" ("remove_cv_t" T)
       :bool :char :signed-char :uchar :wchar :char8 :char16 :char32
       :short :ushort :int :uint :long :ulong :llong :ullong))
    (:class "is_integral" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_integral_v" T))))))
    (:variable "is_floating_point_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      ("__is_one_of_v" ("remove_cv_t" T) :float :double :ldouble))
    (:class "is_floating_point" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_floating_point_v" T))))))
    (:variable "is_array_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:class "is_array" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_array_v" T))))))
    (:variable "is_array_v" :bool
      (:clause "[meta.unary.cat]" :template ((:type T)) :specializes ((:array T)) :constexpr t)
      t)
    (:variable "is_array_v" :bool
      (:clause "[meta.unary.cat]" :template ((:type T) (:value N :size)) :specializes ((:array T N)) :constexpr t)
      t)
    (:variable "__is_pointer_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:variable "__is_pointer_v" :bool
      (:clause "[meta.unary.cat]" :template ((:type T)) :specializes ((:ptr T)) :constexpr t)
      t)
    (:variable "is_pointer_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      ("__is_pointer_v" ("remove_cv_t" T)))
    (:class "is_pointer" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_pointer_v" T))))))
    (:variable "is_lvalue_reference_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:variable "is_lvalue_reference_v" :bool
      (:clause "[meta.unary.cat]" :template ((:type T)) :specializes ((:ref T)) :constexpr t)
      t)
    (:class "is_lvalue_reference" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_lvalue_reference_v" T))))))
    (:variable "is_rvalue_reference_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:class "is_rvalue_reference" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_rvalue_reference_v" T))))))
    (:variable "is_rvalue_reference_v" :bool
      (:clause "[meta.unary.cat]" :template ((:type T)) :specializes ((:rref T)) :constexpr t)
      t)
    (:variable "is_member_object_pointer_v" :bool
      (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-member-object-pointer T))
    (:class "is_member_object_pointer" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_member_object_pointer_v" T))))))
    (:variable "is_member_function_pointer_v" :bool
      (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-member-function-pointer T))
    (:class "is_member_function_pointer" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_member_function_pointer_v" T))))))
    (:variable "is_enum_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-enum T))
    (:class "is_enum" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_enum_v" T))))))
    (:variable "is_union_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-union T))
    (:class "is_union" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_union_v" T))))))
    (:variable "is_class_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-class T))
    (:class "is_class" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_class_v" T))))))
    (:variable "is_function_v" :bool (:clause "[meta.unary.cat]" :template ((:type T)) :constexpr t :inline t)
      (and (not ("is_const_v" (:const T))) (not ("is_reference_v" T))))
    (:class "is_function" (:clause "[meta.unary.cat]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_function_v" T))))))

    ;; [meta.unary.comp], the composite categories
    (:variable "is_reference_v" :bool (:clause "[meta.unary.comp]" :template ((:type T)) :constexpr t :inline t)
      (or ("is_lvalue_reference_v" T) ("is_rvalue_reference_v" T)))
    (:class "is_reference" (:clause "[meta.unary.comp]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_reference_v" T))))))
    (:variable "is_arithmetic_v" :bool (:clause "[meta.unary.comp]" :template ((:type T)) :constexpr t :inline t)
      (or ("is_integral_v" T) ("is_floating_point_v" T)))
    (:class "is_arithmetic" (:clause "[meta.unary.comp]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_arithmetic_v" T))))))
    (:variable "is_fundamental_v" :bool (:clause "[meta.unary.comp]" :template ((:type T)) :constexpr t :inline t)
      (or ("is_arithmetic_v" T) ("is_void_v" T) ("is_null_pointer_v" T)))
    (:class "is_fundamental" (:clause "[meta.unary.comp]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_fundamental_v" T))))))
    (:variable "is_object_v" :bool (:clause "[meta.unary.comp]" :template ((:type T)) :constexpr t :inline t)
      (not (or ("is_function_v" T) ("is_reference_v" T) ("is_void_v" T))))
    (:class "is_object" (:clause "[meta.unary.comp]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_object_v" T))))))
    (:variable "is_member_pointer_v" :bool (:clause "[meta.unary.comp]" :template ((:type T)) :constexpr t :inline t)
      (or ("is_member_object_pointer_v" T) ("is_member_function_pointer_v" T)))
    (:class "is_member_pointer" (:clause "[meta.unary.comp]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_member_pointer_v" T))))))
    (:variable "is_scalar_v" :bool (:clause "[meta.unary.comp]" :template ((:type T)) :constexpr t :inline t)
      (or ("is_arithmetic_v" T) ("is_enum_v" T) ("is_pointer_v" T) ("is_member_pointer_v" T)
          ("is_null_pointer_v" T)))
    (:class "is_scalar" (:clause "[meta.unary.comp]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_scalar_v" T))))))
    (:variable "is_compound_v" :bool (:clause "[meta.unary.comp]" :template ((:type T)) :constexpr t :inline t)
      (not ("is_fundamental_v" T)))
    (:class "is_compound" (:clause "[meta.unary.comp]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_compound_v" T))))))

    ;; [meta.unary.prop], properties
    (:variable "is_const_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:class "is_const" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_const_v" T))))))
    (:variable "is_const_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes ((:const T)) :constexpr t)
      t)
    (:variable "is_volatile_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:class "is_volatile" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_volatile_v" T))))))
    (:variable "is_volatile_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes ((:volatile T)) :constexpr t)
      t)
    (:variable "is_trivial_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-trivial T))
    (:class "is_trivial" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_trivial_v" T))))))
    (:variable "is_trivially_copyable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-trivially-copyable T))
    (:class "is_trivially_copyable" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_trivially_copyable_v" T))))))
    (:variable "is_standard_layout_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-standard-layout T))
    (:class "is_standard_layout" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_standard_layout_v" T))))))
    (:variable "is_empty_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-empty T))
    (:class "is_empty" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_empty_v" T))))))
    (:variable "is_polymorphic_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-polymorphic T))
    (:class "is_polymorphic" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_polymorphic_v" T))))))
    (:variable "is_abstract_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-abstract T))
    (:class "is_abstract" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_abstract_v" T))))))
    (:variable "is_final_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-final T))
    (:class "is_final" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_final_v" T))))))
    (:variable "is_aggregate_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-aggregate T))
    (:class "is_aggregate" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_aggregate_v" T))))))
    (:variable "is_signed_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:class "is_signed" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_signed_v" T))))))
    (:variable "is_signed_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes (T) :constexpr t :requires ("is_arithmetic_v" T))
      (< (cast T -1) (cast T 0)))
    (:variable "is_unsigned_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:class "is_unsigned" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_unsigned_v" T))))))
    (:variable "is_unsigned_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes (T) :constexpr t :requires ("is_arithmetic_v" T))
      (not ("is_signed_v" T)))
    (:variable "is_bounded_array_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:class "is_bounded_array" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_bounded_array_v" T))))))
    (:variable "is_bounded_array_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:value N :size)) :specializes ((:array T N)) :constexpr t)
      t)
    (:variable "is_unbounded_array_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:class "is_unbounded_array" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_unbounded_array_v" T))))))
    (:variable "is_unbounded_array_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes ((:array T)) :constexpr t)
      t)
    (:variable "is_scoped_enum_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-scoped-enum T))
    (:class "is_scoped_enum" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_scoped_enum_v" T))))))
    (:variable "is_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:pack Args)) :constexpr t :inline t)
      (intrinsic :is-constructible T (:pack Args)))
    (:class "is_constructible" (:clause "[meta.unary.prop]" :template ((:type T) (:pack Args))
      :bases ((:public ("bool_constant" ("is_constructible_v" T (:pack Args)))))))
    (:variable "is_trivially_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:pack Args)) :constexpr t :inline t)
      (intrinsic :is-trivially-constructible T (:pack Args)))
    (:class "is_trivially_constructible" (:clause "[meta.unary.prop]" :template ((:type T) (:pack Args))
      :bases ((:public ("bool_constant" ("is_trivially_constructible_v" T (:pack Args)))))))
    (:variable "is_nothrow_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:pack Args)) :constexpr t :inline t)
      (intrinsic :is-nothrow-constructible T (:pack Args)))
    (:class "is_nothrow_constructible" (:clause "[meta.unary.prop]" :template ((:type T) (:pack Args))
      :bases ((:public ("bool_constant" ("is_nothrow_constructible_v" T (:pack Args)))))))
    (:variable "is_default_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      ("is_constructible_v" T))
    (:class "is_default_constructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_default_constructible_v" T))))))
    (:variable "is_copy_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      ("is_constructible_v" T ("add_lvalue_reference_t" (:const T))))
    (:class "is_copy_constructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_copy_constructible_v" T))))))
    (:variable "is_move_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      ("is_constructible_v" T ("add_rvalue_reference_t" T)))
    (:class "is_move_constructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_move_constructible_v" T))))))
    (:variable "is_trivially_default_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      ("is_trivially_constructible_v" T))
    (:class "is_trivially_default_constructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_trivially_default_constructible_v" T))))))
    (:variable "is_trivially_copy_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      ("is_trivially_constructible_v" T ("add_lvalue_reference_t" (:const T))))
    (:class "is_trivially_copy_constructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_trivially_copy_constructible_v" T))))))
    (:variable "is_trivially_move_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      ("is_trivially_constructible_v" T ("add_rvalue_reference_t" T)))
    (:class "is_trivially_move_constructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_trivially_move_constructible_v" T))))))
    (:variable "is_nothrow_default_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      ("is_nothrow_constructible_v" T))
    (:class "is_nothrow_default_constructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_nothrow_default_constructible_v" T))))))
    (:variable "is_nothrow_copy_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      ("is_nothrow_constructible_v" T ("add_lvalue_reference_t" (:const T))))
    (:class "is_nothrow_copy_constructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_nothrow_copy_constructible_v" T))))))
    (:variable "is_nothrow_move_constructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      ("is_nothrow_constructible_v" T ("add_rvalue_reference_t" T)))
    (:class "is_nothrow_move_constructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_nothrow_move_constructible_v" T))))))
    (:variable "is_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:type U)) :constexpr t :inline t)
      (intrinsic :is-assignable T U))
    (:class "is_assignable" (:clause "[meta.unary.prop]" :template ((:type T) (:type U))
      :bases ((:public ("bool_constant" ("is_assignable_v" T U))))))
    (:variable "is_trivially_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:type U)) :constexpr t :inline t)
      (intrinsic :is-trivially-assignable T U))
    (:class "is_trivially_assignable" (:clause "[meta.unary.prop]" :template ((:type T) (:type U))
      :bases ((:public ("bool_constant" ("is_trivially_assignable_v" T U))))))
    (:variable "is_nothrow_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:type U)) :constexpr t :inline t)
      (intrinsic :is-nothrow-assignable T U))
    (:class "is_nothrow_assignable" (:clause "[meta.unary.prop]" :template ((:type T) (:type U))
      :bases ((:public ("bool_constant" ("is_nothrow_assignable_v" T U))))))
    ;; a type that cannot be referred to (void) has no such operand
    (:variable "is_copy_assignable_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:variable "is_copy_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes (T) :constexpr t :requires
        (requires () (:type (:ref T))))
      ("is_assignable_v" (:ref T) (:ref (:const T))))
    (:class "is_copy_assignable" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_copy_assignable_v" T))))))
    (:variable "is_move_assignable_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:variable "is_move_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes (T) :constexpr t :requires
        (requires () (:type (:ref T))))
      ("is_assignable_v" (:ref T) (:rref T)))
    (:class "is_move_assignable" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_move_assignable_v" T))))))
    (:variable "is_trivially_copy_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:variable "is_trivially_copy_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes (T) :constexpr t :requires
        (requires () (:type (:ref T))))
      ("is_trivially_assignable_v" (:ref T) (:ref (:const T))))
    (:class "is_trivially_copy_assignable" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_trivially_copy_assignable_v" T))))))
    (:variable "is_trivially_move_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:variable "is_trivially_move_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes (T) :constexpr t :requires
        (requires () (:type (:ref T))))
      ("is_trivially_assignable_v" (:ref T) (:rref T)))
    (:class "is_trivially_move_assignable" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_trivially_move_assignable_v" T))))))
    (:variable "is_nothrow_copy_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:variable "is_nothrow_copy_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes (T) :constexpr t :requires
        (requires () (:type (:ref T))))
      ("is_nothrow_assignable_v" (:ref T) (:ref (:const T))))
    (:class "is_nothrow_copy_assignable" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_nothrow_copy_assignable_v" T))))))
    (:variable "is_nothrow_move_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:variable "is_nothrow_move_assignable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes (T) :constexpr t :requires
        (requires () (:type (:ref T))))
      ("is_nothrow_assignable_v" (:ref T) (:rref T)))
    (:class "is_nothrow_move_assignable" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_nothrow_move_assignable_v" T))))))
    (:variable "is_destructible_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-destructible T))
    (:class "is_destructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_destructible_v" T))))))
    (:variable "is_trivially_destructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-trivially-destructible T))
    (:class "is_trivially_destructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_trivially_destructible_v" T))))))
    (:variable "is_nothrow_destructible_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :is-nothrow-destructible T))
    (:class "is_nothrow_destructible" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_nothrow_destructible_v" T))))))
    ;; swap is found as [swappable.requirements] says: by ADL, with std::swap also a candidate, both ways round
    (:variable "is_swappable_with_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:type U)) :constexpr t :inline t)
      (requires ((a (:rref T)) (b (:rref U)))
        (:expr (adl "swap" (:using "std::swap") (cast (:rref T) a) (cast (:rref U) b)))
        (:expr (adl "swap" (:using "std::swap") (cast (:rref U) b) (cast (:rref T) a)))))
    (:class "is_swappable_with" (:clause "[meta.unary.prop]" :template ((:type T) (:type U))
      :bases ((:public ("bool_constant" ("is_swappable_with_v" T U))))))
    (:variable "is_nothrow_swappable_with_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:type U)) :constexpr t :inline t)
      (requires ((a (:rref T)) (b (:rref U)))
        (:expr (adl "swap" (:using "std::swap") (cast (:rref T) a) (cast (:rref U) b)))
        (:expr (adl "swap" (:using "std::swap") (cast (:rref U) b) (cast (:rref T) a)))
        (:nested (noexcept-p (adl "swap" (:using "std::swap") (cast (:rref T) a) (cast (:rref U) b))))
        (:nested (noexcept-p (adl "swap" (:using "std::swap") (cast (:rref U) b) (cast (:rref T) a))))))
    (:class "is_nothrow_swappable_with" (:clause "[meta.unary.prop]" :template ((:type T) (:type U))
      :bases ((:public ("bool_constant" ("is_nothrow_swappable_with_v" T U))))))
    (:variable "is_swappable_v" :bool (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:variable "is_swappable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes (T) :constexpr t :requires
        (requires () (:type (:ref T))))
      ("is_swappable_with_v" (:ref T) (:ref T)))
    (:class "is_swappable" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_swappable_v" T))))))
    (:variable "is_nothrow_swappable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      nil)
    (:variable "is_nothrow_swappable_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :specializes (T) :constexpr t :requires
        (requires () (:type (:ref T))))
      ("is_nothrow_swappable_with_v" (:ref T) (:ref T)))
    (:class "is_nothrow_swappable" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("is_nothrow_swappable_v" T))))))
    (:variable "is_implicit_lifetime_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t
       :refused "no intrinsic answers it"))
    (:class "is_implicit_lifetime" (:clause "[meta.unary.prop]" :template ((:type T))
      :refused "no intrinsic answers it"))
    (:variable "has_virtual_destructor_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :has-virtual-destructor T))
    (:class "has_virtual_destructor" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("has_virtual_destructor_v" T))))))
    (:variable "has_unique_object_representations_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T)) :constexpr t :inline t)
      (intrinsic :has-unique-object-representations T))
    (:class "has_unique_object_representations" (:clause "[meta.unary.prop]" :template ((:type T))
      :bases ((:public ("bool_constant" ("has_unique_object_representations_v" T))))))
    (:variable "reference_constructs_from_temporary_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:type U)) :constexpr t :inline t)
      (intrinsic :reference-constructs-from-temporary T U))
    (:class "reference_constructs_from_temporary" (:clause "[meta.unary.prop]" :template ((:type T) (:type U))
      :bases ((:public ("bool_constant" ("reference_constructs_from_temporary_v" T U))))))
    (:variable "reference_converts_from_temporary_v" :bool
      (:clause "[meta.unary.prop]" :template ((:type T) (:type U)) :constexpr t :inline t)
      (intrinsic :reference-converts-from-temporary T U))
    (:class "reference_converts_from_temporary" (:clause "[meta.unary.prop]" :template ((:type T) (:type U))
      :bases ((:public ("bool_constant" ("reference_converts_from_temporary_v" T U))))))

    ;; [meta.unary.prop.query], queries
    (:variable "alignment_of_v" :size (:clause "[meta.unary.prop.query]" :template ((:type T)) :constexpr t :inline t)
      (alignof T))
    (:class "alignment_of" (:clause "[meta.unary.prop.query]" :template ((:type T))
      :bases ((:public ("integral_constant" :size ("alignment_of_v" T))))))
    (:variable "rank_v" :size (:clause "[meta.unary.prop.query]" :template ((:type T)) :constexpr t :inline t)
      0)
    (:class "rank" (:clause "[meta.unary.prop.query]" :template ((:type T))
      :bases ((:public ("integral_constant" :size ("rank_v" T))))))
    (:variable "rank_v" :size
      (:clause "[meta.unary.prop.query]" :template ((:type T)) :specializes ((:array T)) :constexpr t)
      (+ ("rank_v" T) 1))
    (:variable "rank_v" :size
      (:clause "[meta.unary.prop.query]" :template ((:type T) (:value N :size)) :specializes ((:array T N)) :constexpr
        t)
      (+ ("rank_v" T) 1))
    ;; the index of extent as a type, so that a specialisation can take it apart
    (:variable "__extent_v" :size
      (:clause "[meta.unary.prop.query]" :template ((:type T) (:type I)) :constexpr t :inline t)
      0)
    (:variable "__extent_v" :size
      (:clause "[meta.unary.prop.query]" :template ((:type T) (:value J :uint)) :specializes
        ((:array T) ("integral_constant" :uint J)) :constexpr t)
      (if (= J 0) 0 ("__extent_v" T ("integral_constant" :uint (- J 1)))))
    (:variable "__extent_v" :size
      (:clause "[meta.unary.prop.query]" :template ((:type T) (:value N :size) (:value J :uint)) :specializes
        ((:array T N) ("integral_constant" :uint J)) :constexpr t)
      (if (= J 0) N ("__extent_v" T ("integral_constant" :uint (- J 1)))))
    (:variable "extent_v" :size
      (:clause "[meta.unary.prop.query]" :template ((:type T) (:value I :uint :default 0)) :constexpr t :inline t)
      ("__extent_v" T ("integral_constant" :uint I)))
    (:class "extent" (:clause "[meta.unary.prop.query]" :template ((:type T) (:value I :uint :default 0))
      :bases ((:public ("integral_constant" :size ("extent_v" T I))))))

    ;; [meta.rel], relations between types
    (:variable "is_same_v" :bool (:clause "[meta.rel]" :template ((:type T) (:type U)) :constexpr t :inline t)
      nil)
    (:variable "is_same_v" :bool
      (:clause "[meta.rel]" :template ((:type T)) :specializes (T T) :constexpr t)
      t)
    (:class "is_same" (:clause "[meta.rel]" :template ((:type T) (:type U))
      :bases ((:public ("bool_constant" ("is_same_v" T U))))))
    (:variable "is_base_of_v" :bool (:clause "[meta.rel]" :template ((:type B) (:type D)) :constexpr t :inline t)
      (intrinsic :is-base-of B D))
    (:class "is_base_of" (:clause "[meta.rel]" :template ((:type B) (:type D))
      :bases ((:public ("bool_constant" ("is_base_of_v" B D))))))
    (:variable "is_convertible_v" :bool
      (:clause "[meta.rel]" :template ((:type From) (:type To)) :constexpr t :inline t)
      (intrinsic :is-convertible From To))
    (:class "is_convertible" (:clause "[meta.rel]" :template ((:type From) (:type To))
      :bases ((:public ("bool_constant" ("is_convertible_v" From To))))))
    (:variable "is_nothrow_convertible_v" :bool
      (:clause "[meta.rel]" :template ((:type From) (:type To)) :constexpr t :inline t)
      (intrinsic :is-nothrow-convertible From To))
    (:class "is_nothrow_convertible" (:clause "[meta.rel]" :template ((:type From) (:type To))
      :bases ((:public ("bool_constant" ("is_nothrow_convertible_v" From To))))))
    (:variable "is_layout_compatible_v" :bool
      (:clause "[meta.rel]" :template ((:type T) (:type U)) :constexpr t :inline t)
      (intrinsic :is-layout-compatible T U))
    (:class "is_layout_compatible" (:clause "[meta.rel]" :template ((:type T) (:type U))
      :bases ((:public ("bool_constant" ("is_layout_compatible_v" T U))))))
    (:variable "is_pointer_interconvertible_base_of_v" :bool
      (:clause "[meta.rel]" :template ((:type B) (:type D)) :constexpr t :inline t)
      (intrinsic :is-pointer-interconvertible-base-of B D))
    (:class "is_pointer_interconvertible_base_of" (:clause "[meta.rel]" :template ((:type B) (:type D))
      :bases ((:public ("bool_constant" ("is_pointer_interconvertible_base_of_v" B D))))))
    (:variable "is_invocable_v" :bool (:clause "[meta.rel]" :template ((:type F) (:pack Args)) :constexpr t :inline t)
      (requires ((f (:rref F)) (args (:pack (:rref Args))))
        (:expr (op "invoke" (cast (:rref F) f) (expand (cast (:rref Args) args))))))
    (:class "is_invocable" (:clause "[meta.rel]" :template ((:type F) (:pack Args))
      :bases ((:public ("bool_constant" ("is_invocable_v" F (:pack Args)))))))
    (:variable "is_nothrow_invocable_v" :bool
      (:clause "[meta.rel]" :template ((:type F) (:pack Args)) :constexpr t :inline t)
      (requires ((f (:rref F)) (args (:pack (:rref Args))))
        (:expr (op "invoke" (cast (:rref F) f) (expand (cast (:rref Args) args))))
        (:nested (noexcept-p (op "invoke" (cast (:rref F) f) (expand (cast (:rref Args) args)))))))
    (:class "is_nothrow_invocable" (:clause "[meta.rel]" :template ((:type F) (:pack Args))
      :bases ((:public ("bool_constant" ("is_nothrow_invocable_v" F (:pack Args)))))))
    ;; the implicit conversion that INVOKE<R> asks for
    (:function "__accept" ((x R)) :void (:clause "[func.require]" :template ((:type R)) :noexcept t :unevaluated t))
    (:variable "is_invocable_r_v" :bool
      (:clause "[meta.rel]" :template ((:type R) (:type F) (:pack Args)) :constexpr t :inline t)
      nil)
    (:variable "is_invocable_r_v" :bool
      (:clause "[meta.rel]" :template ((:type R) (:type F) (:pack Args)) :specializes (R F (:pack Args)) :constexpr t
       :requires (and ("is_void_v" R) ("is_invocable_v" F (:pack Args))))
      ("is_invocable_v" F (:pack Args)))
    (:variable "is_invocable_r_v" :bool
      (:clause "[meta.rel]" :template ((:type Q) (:type F) (:pack Args)) :specializes (Q F (:pack Args)) :constexpr t
       :requires (and (not ("is_void_v" Q)) ("is_invocable_v" F (:pack Args))))
      (requires ((f (:rref F)) (args (:pack (:rref Args))))
        (:expr (tcall "__accept" (Q) (op "invoke" (cast (:rref F) f) (expand (cast (:rref Args) args)))))
        (:nested (not ("reference_converts_from_temporary_v" Q ("invoke_result_t" F (:pack Args)))))))
    (:class "is_invocable_r" (:clause "[meta.rel]" :template ((:type R) (:type F) (:pack Args))
      :bases ((:public ("bool_constant" ("is_invocable_r_v" R F (:pack Args)))))))
    (:variable "is_nothrow_invocable_r_v" :bool
      (:clause "[meta.rel]" :template ((:type R) (:type F) (:pack Args)) :constexpr t :inline t)
      nil)
    (:variable "is_nothrow_invocable_r_v" :bool
      (:clause "[meta.rel]" :template ((:type R) (:type F) (:pack Args)) :specializes (R F (:pack Args)) :constexpr t
       :requires (and ("is_void_v" R) ("is_invocable_v" F (:pack Args))))
      ("is_nothrow_invocable_v" F (:pack Args)))
    (:variable "is_nothrow_invocable_r_v" :bool
      (:clause "[meta.rel]" :template ((:type Q) (:type F) (:pack Args)) :specializes (Q F (:pack Args)) :constexpr t
       :requires (and (not ("is_void_v" Q)) ("is_nothrow_invocable_v" F (:pack Args))))
      (requires ((f (:rref F)) (args (:pack (:rref Args))))
        (:expr (tcall "__accept" (Q) (op "invoke" (cast (:rref F) f) (expand (cast (:rref Args) args)))))
        (:nested (not ("reference_converts_from_temporary_v" Q ("invoke_result_t" F (:pack Args)))))
        (:nested (noexcept-p
          (tcall "__accept" (Q) (op "invoke" (cast (:rref F) f) (expand (cast (:rref Args) args))))))))
    (:class "is_nothrow_invocable_r" (:clause "[meta.rel]" :template ((:type R) (:type F) (:pack Args))
      :bases ((:public ("bool_constant" ("is_nothrow_invocable_r_v" R F (:pack Args)))))))

    ;; [meta.trans.cv]
    (:class "remove_const" (:clause "[meta.trans.cv]" :template ((:type T)))
      (:alias "type" () T))
    (:class "remove_const" (:clause "[meta.trans.cv]" :template ((:type T)) :specializes ((:const T)))
      (:alias "type" () T))
    (:alias "remove_const_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("remove_const" T) "type"))
    (:class "remove_volatile" (:clause "[meta.trans.cv]" :template ((:type T)))
      (:alias "type" () T))
    (:class "remove_volatile" (:clause "[meta.trans.cv]" :template ((:type T)) :specializes ((:volatile T)))
      (:alias "type" () T))
    (:alias "remove_volatile_t" (:clause "[meta.type.synop]" :template ((:type T)))
      (:dep ("remove_volatile" T) "type"))
    (:class "remove_cv" (:clause "[meta.trans.cv]" :template ((:type T)))
      (:alias "type" () T))
    (:class "remove_cv" (:clause "[meta.trans.cv]" :template ((:type T)) :specializes ((:const T)))
      (:alias "type" () T))
    (:class "remove_cv" (:clause "[meta.trans.cv]" :template ((:type T)) :specializes ((:volatile T)))
      (:alias "type" () T))
    (:class "remove_cv" (:clause "[meta.trans.cv]" :template ((:type T)) :specializes ((:const (:volatile T))))
      (:alias "type" () T))
    (:alias "remove_cv_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("remove_cv" T) "type"))
    (:class "add_const" (:clause "[meta.trans.cv]" :template ((:type T)))
      (:alias "type" () (:const T)))
    (:alias "add_const_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("add_const" T) "type"))
    (:class "add_volatile" (:clause "[meta.trans.cv]" :template ((:type T)))
      (:alias "type" () (:volatile T)))
    (:alias "add_volatile_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("add_volatile" T) "type"))
    (:class "add_cv" (:clause "[meta.trans.cv]" :template ((:type T)))
      (:alias "type" () (:const (:volatile T))))
    (:alias "add_cv_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("add_cv" T) "type"))

    ;; [meta.trans.ref]
    (:class "remove_reference" (:clause "[meta.trans.ref]" :template ((:type T)))
      (:alias "type" () T))
    (:class "remove_reference" (:clause "[meta.trans.ref]" :template ((:type T)) :specializes ((:ref T)))
      (:alias "type" () T))
    (:class "remove_reference" (:clause "[meta.trans.ref]" :template ((:type T)) :specializes ((:rref T)))
      (:alias "type" () T))
    (:alias "remove_reference_t" (:clause "[meta.type.synop]" :template ((:type T)))
      (:dep ("remove_reference" T) "type"))
    (:class "add_lvalue_reference" (:clause "[meta.trans.ref]" :template ((:type T)))
      (:alias "type" () T))
    (:class "add_lvalue_reference"
      (:clause "[meta.trans.ref]" :template ((:type T)) :specializes (T) :requires (requires () (:type (:ref T))))
      (:alias "type" () (:ref T)))
    (:alias "add_lvalue_reference_t" (:clause "[meta.type.synop]" :template ((:type T)))
      (:dep ("add_lvalue_reference" T) "type"))
    (:class "add_rvalue_reference" (:clause "[meta.trans.ref]" :template ((:type T)))
      (:alias "type" () T))
    (:class "add_rvalue_reference"
      (:clause "[meta.trans.ref]" :template ((:type T)) :specializes (T) :requires (requires () (:type (:rref T))))
      (:alias "type" () (:rref T)))
    (:alias "add_rvalue_reference_t" (:clause "[meta.type.synop]" :template ((:type T)))
      (:dep ("add_rvalue_reference" T) "type"))

    ;; [meta.trans.sign]: the other type of the pair, with the same cv-qualifiers
    (:class "make_signed" (:clause "[meta.trans.sign]" :template ((:type T)))
      (:alias "type" () (:decltype (intrinsic :signed-counterpart T))))
    (:class "make_signed" (:clause "[meta.trans.sign]" :template ((:type T)) :specializes ((:const T)))
      (:alias "type" () ("add_const_t" ("make_signed_t" T))))
    (:class "make_signed" (:clause "[meta.trans.sign]" :template ((:type T)) :specializes ((:volatile T)))
      (:alias "type" () ("add_volatile_t" ("make_signed_t" T))))
    (:class "make_signed" (:clause "[meta.trans.sign]" :template ((:type T)) :specializes ((:const (:volatile T))))
      (:alias "type" () ("add_cv_t" ("make_signed_t" T))))
    (:alias "make_signed_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("make_signed" T) "type"))
    (:class "make_unsigned" (:clause "[meta.trans.sign]" :template ((:type T)))
      (:alias "type" () (:decltype (intrinsic :unsigned-counterpart T))))
    (:class "make_unsigned" (:clause "[meta.trans.sign]" :template ((:type T)) :specializes ((:const T)))
      (:alias "type" () ("add_const_t" ("make_unsigned_t" T))))
    (:class "make_unsigned" (:clause "[meta.trans.sign]" :template ((:type T)) :specializes ((:volatile T)))
      (:alias "type" () ("add_volatile_t" ("make_unsigned_t" T))))
    (:class "make_unsigned" (:clause "[meta.trans.sign]" :template ((:type T)) :specializes ((:const (:volatile T))))
      (:alias "type" () ("add_cv_t" ("make_unsigned_t" T))))
    (:alias "make_unsigned_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("make_unsigned" T) "type"))

    ;; [meta.trans.arr]
    (:class "remove_extent" (:clause "[meta.trans.arr]" :template ((:type T)))
      (:alias "type" () T))
    (:class "remove_extent" (:clause "[meta.trans.arr]" :template ((:type T)) :specializes ((:array T)))
      (:alias "type" () T))
    (:class "remove_extent"
      (:clause "[meta.trans.arr]" :template ((:type T) (:value N :size)) :specializes ((:array T N)))
      (:alias "type" () T))
    (:alias "remove_extent_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("remove_extent" T) "type"))
    (:class "remove_all_extents" (:clause "[meta.trans.arr]" :template ((:type T)))
      (:alias "type" () T))
    (:class "remove_all_extents" (:clause "[meta.trans.arr]" :template ((:type T)) :specializes ((:array T)))
      (:alias "type" () (:dep ("remove_all_extents" T) "type")))
    (:class "remove_all_extents"
      (:clause "[meta.trans.arr]" :template ((:type T) (:value N :size)) :specializes ((:array T N)))
      (:alias "type" () (:dep ("remove_all_extents" T) "type")))
    (:alias "remove_all_extents_t" (:clause "[meta.type.synop]" :template ((:type T)))
      (:dep ("remove_all_extents" T) "type"))

    ;; [meta.trans.ptr]
    (:class "remove_pointer" (:clause "[meta.trans.ptr]" :template ((:type T)))
      (:alias "type" () T))
    (:class "remove_pointer" (:clause "[meta.trans.ptr]" :template ((:type T)) :specializes ((:ptr T)))
      (:alias "type" () T))
    (:class "remove_pointer" (:clause "[meta.trans.ptr]" :template ((:type T)) :specializes ((:const (:ptr T))))
      (:alias "type" () T))
    (:class "remove_pointer" (:clause "[meta.trans.ptr]" :template ((:type T)) :specializes ((:volatile (:ptr T))))
      (:alias "type" () T))
    (:class "remove_pointer"
      (:clause "[meta.trans.ptr]" :template ((:type T)) :specializes ((:const (:volatile (:ptr T)))))
      (:alias "type" () T))
    (:alias "remove_pointer_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("remove_pointer" T) "type"))
    (:class "add_pointer" (:clause "[meta.trans.ptr]" :template ((:type T)))
      (:alias "type" () T))
    (:class "add_pointer"
      (:clause "[meta.trans.ptr]" :template ((:type T)) :specializes (T) :requires
      (requires () (:type (:ptr ("remove_reference_t" T)))))
      (:alias "type" () (:ptr ("remove_reference_t" T))))
    (:alias "add_pointer_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("add_pointer" T) "type"))

    ;; [meta.trans.other]
    (:class "type_identity" (:clause "[meta.trans.other]" :template ((:type T)))
      (:alias "type" () T))
    (:alias "type_identity_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("type_identity" T) "type"))
    (:class "remove_cvref" (:clause "[meta.trans.other]" :template ((:type T)))
      (:alias "type" () ("remove_cv_t" ("remove_reference_t" T))))
    (:alias "remove_cvref_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("remove_cvref" T) "type"))
    (:class "decay" (:clause "[meta.trans.other]" :template ((:type T)))
      (:alias "__u" () ("remove_reference_t" T))
      (:alias "type" ()
        ("conditional_t" ("is_array_v" "__u")
          ("add_pointer_t" ("remove_extent_t" "__u"))
          ("conditional_t" ("is_function_v" "__u") ("add_pointer_t" "__u") ("remove_cv_t" "__u")))))
    (:alias "decay_t" (:clause "[meta.type.synop]" :template ((:type T))) (:dep ("decay" T) "type"))
    (:class "enable_if" (:clause "[meta.trans.other]" :template ((:value B :bool) (:type T :default :void))))
    (:class "enable_if" (:clause "[meta.trans.other]" :template ((:type T)) :specializes (t T))
      (:alias "type" () T))
    (:alias "enable_if_t" (:clause "[meta.type.synop]" :template ((:value B :bool) (:type T :default :void)))
      (:dep ("enable_if" B T) "type"))
    (:class "conditional" (:clause "[meta.trans.other]" :template ((:value B :bool) (:type T) (:type F)))
      (:alias "type" () T))
    (:class "conditional" (:clause "[meta.trans.other]" :template ((:type T) (:type F)) :specializes (nil T F))
      (:alias "type" () F))
    (:alias "conditional_t" (:clause "[meta.type.synop]" :template ((:value B :bool) (:type T) (:type F)))
      (:dep ("conditional" B T F) "type"))

    ;; common_type: none, one, two undecayed, two decayed (the conditional operator, then the same of const
    ;; lvalues), more. A program may specialise it, which the constraints here do not exclude.
    (:class "common_type" (:clause "[meta.trans.other]" :template ((:pack T))))
    (:class "common_type" (:clause "[meta.trans.other]" :template ((:type T1)) :specializes (T1)
                           :bases ((:public ("common_type" T1 T1)))))
    (:class "common_type" (:clause "[meta.trans.other]" :template ((:type T1) (:type T2)) :specializes (T1 T2)
                           :requires (not (and ("is_same_v" T1 ("decay_t" T1)) ("is_same_v" T2 ("decay_t" T2))))
                           :bases ((:public ("common_type" ("decay_t" T1) ("decay_t" T2))))))
    (:class "common_type" (:clause "[meta.trans.other]" :template ((:type U1) (:type U2)) :specializes (U1 U2)
                           :requires (and (and ("is_same_v" U1 ("decay_t" U1)) ("is_same_v" U2 ("decay_t" U2)))
                                          (requires ()
                                            (:expr (if (cast :bool 0) (tcall "__declval" (U1))
                                            (tcall "__declval" (U2)))))))
      (:alias "type" () ("decay_t" (:decltype (if (cast :bool 0) (tcall "__declval" (U1)) (tcall "__declval" (U2)))))))
    (:class "common_type" (:clause "[meta.trans.other]" :template ((:type V1) (:type V2)) :specializes (V1 V2)
                           :requires (and (and ("is_same_v" V1 ("decay_t" V1)) ("is_same_v" V2 ("decay_t" V2)))
                                          (not (requires ()
                                            (:expr (if (cast :bool 0) (tcall "__declval" (V1))
                                            (tcall "__declval" (V2))))))
                                          (requires ()
                                            (:expr (if (cast :bool 0) (tcall "__declval" ((:ref (:const V1))))
                                            (tcall "__declval" ((:ref (:const V2)))))))))
      (:alias "type" ()
        ("decay_t"
        (:decltype
        (if (cast :bool 0) (tcall "__declval" ((:ref (:const V1)))) (tcall "__declval" ((:ref (:const V2)))))))))
    (:class "common_type" (:clause "[meta.trans.other]" :template ((:type T1) (:type T2) (:type T3) (:pack R))
                           :specializes (T1 T2 T3 (:pack R))
                           :requires (requires () (:type (:dep ("common_type" T1 T2) "type")))
                           :bases ((:public ("common_type" (:dep ("common_type" T1 T2) "type") T3 (:pack R))))))
    (:alias "common_type_t" (:clause "[meta.type.synop]" :template ((:pack T)))
      (:dep ("common_type" (:pack T)) "type"))

    (:class "basic_common_reference" (:clause "[meta.trans.other]" :template ((:type T) (:type U))
      :refused "its two template template parameters have no word"))
    (:class "common_reference" (:clause "[meta.trans.other]" :template ((:pack T))
      :refused "XREF needs a template template parameter"))
    (:alias "common_reference_t" (:clause "[meta.type.synop]" :template ((:pack T)))
      (:dep ("common_reference" (:pack T)) "type"))
    (:class "underlying_type" (:clause "[meta.trans.other]" :template ((:type T))))
    (:class "underlying_type"
      (:clause "[meta.trans.other]" :template ((:type T)) :specializes (T) :requires ("is_enum_v" T))
      (:alias "type" () (:decltype (intrinsic :underlying-type T))))
    (:alias "underlying_type_t" (:clause "[meta.type.synop]" :template ((:type T)))
      (:dep ("underlying_type" T) "type"))
    (:class "invoke_result" (:clause "[meta.trans.other]" :template ((:type F) (:pack Args))))
    (:class "invoke_result"
      (:clause "[meta.trans.other]" :template ((:type F) (:pack Args)) :specializes (F (:pack Args))
                             :requires ("is_invocable_v" F (:pack Args)))
      (:alias "type" ()
        (:decltype (op "invoke" (tcall "__declval" (F)) (expand (tcall "__declval" (Args)))))))
    (:alias "invoke_result_t" (:clause "[meta.type.synop]" :template ((:type F) (:pack Args)))
      (:dep ("invoke_result" F (:pack Args)) "type"))
    (:needs :class "reference_wrapper" (:header "functional" :clause "[refwrap]" :arity 1))
    (:class "unwrap_reference" (:clause "[meta.trans.other]" :template ((:type T)))
      (:alias "type" () T))
    (:class "unwrap_reference"
      (:clause "[meta.trans.other]" :template ((:type U)) :specializes (("reference_wrapper" U)))
      (:alias "type" () (:ref U)))
    (:alias "unwrap_reference_t" (:clause "[meta.type.synop]" :template ((:type T)))
      (:dep ("unwrap_reference" T) "type"))
    (:class "unwrap_ref_decay" (:clause "[meta.trans.other]" :template ((:type T)))
      (:alias "type" () ("unwrap_reference_t" ("decay_t" T))))
    (:alias "unwrap_ref_decay_t" (:clause "[meta.type.synop]" :template ((:type T)))
      (:dep ("unwrap_ref_decay" T) "type"))

    (:alias "void_t" (:clause "[meta.type.synop]" :template ((:pack Ts))) :void)

    (:class "conjunction" (:clause "[meta.logical]" :template ((:pack B)) :key :struct :bases ((:public "true_type"))))
    (:class "conjunction" (:clause "[meta.logical]" :template ((:type H)) :specializes (H) :key :struct :bases ((:public H))))
    (:class "conjunction"
      (:clause "[meta.logical]" :template ((:type H) (:pack Rest)) :specializes (H (:pack Rest)) :key :struct
       :requires (> (sizeof-pack Rest) 0)
       :bases ((:public ("conditional_t" (cast :bool (static H "value")) ("conjunction" (:pack Rest)) H)))))
    (:variable "conjunction_v" :bool (:clause "[meta.logical]" :template ((:pack B)) :constexpr t :inline t)
      (static ("conjunction" (:pack B)) "value"))
    (:class "disjunction" (:clause "[meta.logical]" :template ((:pack B)) :key :struct :bases ((:public "false_type"))))
    (:class "disjunction" (:clause "[meta.logical]" :template ((:type H)) :specializes (H) :key :struct :bases ((:public H))))
    (:class "disjunction"
      (:clause "[meta.logical]" :template ((:type H) (:pack Rest)) :specializes (H (:pack Rest)) :key :struct
       :requires (> (sizeof-pack Rest) 0)
       :bases ((:public ("conditional_t" (cast :bool (static H "value")) H ("disjunction" (:pack Rest)))))))
    (:variable "disjunction_v" :bool (:clause "[meta.logical]" :template ((:pack B)) :constexpr t :inline t)
      (static ("disjunction" (:pack B)) "value"))
    (:class "negation" (:clause "[meta.logical]" :template ((:type B)) :key :struct
                        :bases ((:public ("bool_constant" (not (static B "value")))))))
    (:variable "negation_v" :bool (:clause "[meta.logical]" :template ((:type B)) :constexpr t :inline t)
      (static ("negation" B) "value"))

    ;; [meta.member]
    (:function "is_pointer_interconvertible_with_class" ((mp (:member-ptr S M))) :bool
      (:clause "[meta.member]" :template ((:type S) (:type M)) :constexpr t :noexcept t
       :refused "no intrinsic answers it"))
    (:function "is_corresponding_member" ((mp1 (:member-ptr S1 M1)) (mp2 (:member-ptr S2 M2))) :bool
      (:clause "[meta.member]" :template ((:type S1) (:type S2) (:type M1) (:type M2)) :constexpr t :noexcept t
       :refused "no intrinsic answers it"))
    ;; [meta.const.eval]
    (:function "is_constant_evaluated" () :bool (:clause "[meta.const.eval]" :constexpr t :noexcept t)
      (ret (constant-evaluated-p)))))
