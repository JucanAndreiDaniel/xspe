;;;; tuple.lisp - <tuple>: the element chain, construction, access, comparison, apply.
;;;; SPDX-License-Identifier: GPL-3.0-or-later
;;;;
;;;; A tuple is a chain: one element, then the tuple of the rest. The layout is this library's own choice.

(in-package :libcxx)

(defcxx "tuple" (:clause "[tuple]" :uses ("utility" "type_traits" "concepts" "compare" "memory"))
  (:namespace "std"
    ;; the elements
    (:class "__chain" (:clause "[tuple.tuple]" :template ((:pack Ts)) :key :struct))
    (:class "__chain" (:clause "[tuple.tuple]" :template ((:type H) (:pack Rest)) :specializes (H (:pack Rest))
                       :key :struct)
      (:field "head" H)
      (:field "tail" ("__chain" (:pack Rest)))
      (:ctor () (:constexpr t) (:init ("head") ("tail")))
      (:ctor ((h (:rref U)) (rest (:pack (:rref Us))))
        (:template ((:type U) (:pack Us)) :constexpr t)
        (:init ("head" (tcall "forward" (U) h)) ("tail" (expand (tcall "forward" (Us) rest)))))
      (:ctor ((c (:ref (:const "__chain")))) (:defaulted t))
      (:ctor ((c (:rref "__chain"))) (:defaulted t)))

    (:function "__chain_get" ((c (:ref C))) :decltype-auto
      (:clause "[tuple.elem]" :template ((:value I :size) (:type C :default :void)) :constexpr t :noexcept t)
      (if-constexpr (= I 0)
        (ret (field c "head"))
        (ret (tcall "__chain_get" ((- I 1)) (field c "tail")))))
    (:function "__chain_assign" ((to (:ref A)) (from (:rref B))) :void
      (:clause "[tuple.assign]" :template ((:type A) (:type B)) :constexpr t)
      (if-constexpr (requires () (:expr (field to "head")))
        (progn
          (op "=" (field to "head") (tcall "forward" ((:decltype (field from "head"))) (field from "head")))
          ("__chain_assign" (field to "tail") ("move" (field from "tail"))))))

    (:function "__chain_swap" ((a (:ref C)) (b (:ref C))) :void
      (:clause "[tuple.swap]" :template ((:type C)) :constexpr t)
      (if-constexpr (requires () (:expr (field a "head")))
        (progn
          (adl "swap" (:using "std::swap") (field a "head") (field b "head"))
          ("__chain_swap" (field a "tail") (field b "tail")))))

    (:class "__from_tuple_t" (:clause "[tuple.cnstr]" :key :struct))
    (:class "tuple" (:clause "[tuple.tuple]" :template ((:pack Types)))
      (:private
       (:field "store_" ("__chain" (:pack Types))))
      (:public
       (:ctor () (:constexpr t :explicit (not (fold "&&" (intrinsic :is-trivially-constructible (:pack Types))))
                  :requires (fold "&&" ("is_default_constructible_v" (:pack Types))))
         (:init ("store_")))
       (:ctor ((args (:pack (:ref (:const Types)))))
         (:constexpr t :explicit (not (fold "&&" ("is_convertible_v" (:ref (:const (:pack Types))) (:pack Types))))
          :requires (and (>= ("__count_v" (:pack Types)) 1) (fold "&&" ("is_copy_constructible_v" (:pack Types)))))
         (:init ("store_" (expand args))))
       (:ctor ((args (:pack (:rref UTypes))))
         (:template ((:pack UTypes)) :constexpr t
          :explicit (not (fold "&&" ("is_convertible_v" (:pack UTypes) (:pack Types))))
          :requires (and (= ("__count_v" (:pack UTypes)) ("__count_v" (:pack Types))) (>= ("__count_v" (:pack Types)) 1)
                         (fold "&&" ("is_constructible_v" (:pack Types) (:pack UTypes)))))
         (:init ("store_" (expand (tcall "forward" (UTypes) args)))))
       (:ctor ((tu (:ref (:const "tuple")))) (:defaulted t))
       (:ctor ((tu (:rref "tuple"))) (:defaulted t))
       (:ctor ((other (:rref ("tuple" (:pack UTypes)))))
         (:template ((:pack UTypes)) :constexpr t
          :requires (and (= ("__count_v" (:pack UTypes)) ("__count_v" (:pack Types)))
                         (fold "&&" ("is_constructible_v" (:pack Types) (:pack UTypes)))))
         (:init ("(delegate)" (make "__from_tuple_t") ("move" other) (make ("index_sequence_for" (:pack Types))))))
       (:ctor ((other (:ref (:const ("tuple" (:pack UTypes))))))
         (:template ((:pack UTypes)) :constexpr t
          :requires (and (= ("__count_v" (:pack UTypes)) ("__count_v" (:pack Types)))
                         (fold "&&" ("is_constructible_v" (:pack Types) (:ref (:const (:pack UTypes)))))))
         (:init ("(delegate)" (make "__from_tuple_t") other (make ("index_sequence_for" (:pack Types))))))
       (:ctor ((tag "__from_tuple_t") (other (:rref Tu)) (seq ("index_sequence" (expand I))))
         (:template ((:type Tu) (:value-pack I :size)) :constexpr t)
         (:init ("store_" (expand (tcall "__get_element" (I) (tcall "forward" (Tu) other))))))
       (:ctor ((p (:rref ("pair" U1 U2))))
         (:template ((:type U1) (:type U2)) :constexpr t
          :explicit (or (not ("is_convertible_v" U1 (:dep ("tuple_element" 0 "tuple") "type")))
                        (not ("is_convertible_v" U2 (:dep ("tuple_element" 1 "tuple") "type"))))
          :requires (= ("__count_v" (:pack Types)) 2))
         (:init ("store_" (tcall "forward" (U1) (field p "first")) (tcall "forward" (U2) (field p "second")))))
       (:ctor ((tag "allocator_arg_t") (a (:ref (:const Alloc))) (args (:pack (:rref UTypes))))
         (:template ((:type Alloc) (:pack UTypes)) :constexpr t
         :requires (= ("__count_v" (:pack UTypes)) ("__count_v" (:pack Types))))
         (:init ("store_" (expand (tcall "make_obj_using_allocator" (Types) a (tcall "forward" (UTypes) args))))))

       (:method "operator=" ((tu (:ref (:const "tuple")))) (:ref "tuple")
         (:constexpr t :requires (fold "&&" ("is_copy_assignable_v" (:pack Types))))
         ("__chain_assign" (@ "store_") (field tu "store_"))
         (ret (deref this)))
       (:method "operator=" ((tu (:rref "tuple"))) (:ref "tuple")
         (:constexpr t :noexcept (fold "&&" ("is_nothrow_move_assignable_v" (:pack Types)))
          :requires (fold "&&" ("is_move_assignable_v" (:pack Types))))
         ("__chain_assign" (@ "store_") ("move" (field tu "store_")))
         (ret (deref this)))
       (:method "operator=" ((other (:rref ("tuple" (:pack UTypes))))) (:ref "tuple")
         (:template ((:pack UTypes)) :constexpr t :requires (= ("__count_v" (:pack UTypes)) ("__count_v" (:pack Types))))
         ("__chain_assign" (@ "store_") ("move" (mcall other "__store")))
         (ret (deref this)))
       (:method "operator=" ((p (:rref ("pair" U1 U2)))) (:ref "tuple")
         (:template ((:type U1) (:type U2)) :constexpr t :requires (= ("__count_v" (:pack Types)) 2))
         (op "=" (tcall "__chain_get" (0) (@ "store_")) (tcall "forward" (U1) (field p "first")))
         (op "=" (tcall "__chain_get" (1) (@ "store_")) (tcall "forward" (U2) (field p "second")))
         (ret (deref this)))
       (:method "swap" ((tu (:ref "tuple"))) :void
         (:constexpr t :noexcept (fold "&&" ("is_nothrow_swappable_v" (:pack Types))))
         ("__chain_swap" (@ "store_") (field tu "store_")))
       (:method "__store" () (:ref ("__chain" (:pack Types))) (:constexpr t :noexcept t) (ret (@ "store_")))
       (:method "__store" () (:ref (:const ("__chain" (:pack Types)))) (:constexpr t :const t :noexcept t)
         (ret (@ "store_")))))
    ;; [tuple.cnstr] deduction guides
    (:guide "tuple" ((args (:pack Types))) ("tuple" (:pack Types))
      (:clause "[tuple.cnstr]" :template ((:pack Types))))
    (:guide "tuple" ((p ("pair" T1 T2))) ("tuple" T1 T2)
      (:clause "[tuple.cnstr]" :template ((:type T1) (:type T2))))

    (:variable "ignore" "__ignore_t" (:clause "[tuple.creation]" :inline t :constexpr t) (make "__ignore_t"))
    (:class "__ignore_t" (:clause "[tuple.creation]" :key :struct)
      (:method "operator=" ((x (:rref T))) (:ref (:const "__ignore_t"))
        (:template ((:type T)) :constexpr t :const t :noexcept t)
        (ret (deref this))))

    (:function "make_tuple" ((args (:pack (:rref TTypes))))
        ("tuple" (:pack ("unwrap_ref_decay_t" TTypes)))
      (:clause "[tuple.creation]" :template ((:pack TTypes)) :constexpr t)
      (ret (make ("tuple" (:pack ("unwrap_ref_decay_t" TTypes))) (expand (tcall "forward" (TTypes) args)))))
    (:function "forward_as_tuple" ((args (:pack (:rref TTypes)))) ("tuple" (:pack (:rref TTypes)))
      (:clause "[tuple.creation]" :template ((:pack TTypes)) :constexpr t :noexcept t)
      (ret (make ("tuple" (:pack (:rref TTypes))) (expand (tcall "forward" (TTypes) args)))))
    (:function "tie" ((args (:pack (:ref TTypes)))) ("tuple" (:pack (:ref TTypes)))
      (:clause "[tuple.creation]" :template ((:pack TTypes)) :constexpr t :noexcept t)
      (ret (make ("tuple" (:pack (:ref TTypes))) (expand args))))
    (:function "tuple_cat" ((tpls (:pack (:rref Tuples)))) :auto
      (:clause "[tuple.creation]" :template ((:pack Tuples)) :constexpr t
       :refused "needs a pack of the indices of every element of every tuple"))

    ;; [tuple.helper]
    (:class "tuple_size" (:clause "[tuple.helper]" :template ((:type T)) :key :struct))
    (:class "tuple_size" (:clause "[tuple.helper]" :template ((:pack Types)) :specializes (("tuple" (:pack Types)))
                          :key :struct :bases ((:public ("integral_constant" :size ("__count_v" (:pack Types)))))))
    (:class "tuple_size" (:clause "[tuple.helper]" :template ((:type T)) :specializes ((:const T)) :key :struct
                          :bases ((:public ("integral_constant" :size ("tuple_size_v" T))))))
    ;; a program's own tuple_size is not seen: the form has no word for a dependent static member, X::value
    (:variable "tuple_size_v" :size (:clause "[tuple.helper]" :template ((:type T)) :inline t :constexpr t
                                     :refused "tuple_size<T>::value: no word for a dependent static member"))
    (:variable "tuple_size_v" :size
      (:clause "[tuple.helper]" :template ((:pack Types)) :specializes (("tuple" (:pack Types))) :inline t
       :constexpr t)
      ("__count_v" (:pack Types)))
    (:variable "tuple_size_v" :size
      (:clause "[pair.astuple]" :template ((:type T1) (:type T2)) :specializes (("pair" T1 T2)) :inline t :constexpr t)
      2)
    (:variable "tuple_size_v" :size
      (:clause "[tuple.helper]" :template ((:type T)) :specializes ((:const T)) :inline t :constexpr t)
      ("tuple_size_v" T))
    (:class "tuple_element" (:clause "[tuple.helper]" :template ((:value I :size) (:type T)) :key :struct))
    (:class "tuple_element" (:clause "[tuple.helper]" :template ((:value I :size) (:type H) (:pack Rest))
                             :specializes (I ("tuple" H (:pack Rest))) :key :struct)
      (:alias "type" () (:dep ("tuple_element" (- I 1) ("tuple" (:pack Rest))) "type")))
    (:class "tuple_element" (:clause "[tuple.helper]" :template ((:type H) (:pack Rest))
                             :specializes (0 ("tuple" H (:pack Rest))) :key :struct)
      (:alias "type" () H))
    (:class "tuple_element" (:clause "[tuple.helper]" :template ((:value I :size) (:type T))
                             :specializes (I (:const T)) :key :struct)
      (:alias "type" () ("add_const_t" (:dep ("tuple_element" I T) "type"))))
    (:alias "tuple_element_t" (:clause "[tuple.helper]" :template ((:value I :size) (:type T)))
      (:dep ("tuple_element" I T) "type"))

    ;; [tuple.elem] by index
    (:function "get" ((tu (:ref ("tuple" (:pack Types))))) (:ref ("tuple_element_t" I ("tuple" (:pack Types))))
      (:clause "[tuple.elem]" :template ((:value I :size) (:pack Types)) :constexpr t :noexcept t)
      (ret (tcall "__chain_get" (I) (mcall tu "__store"))))
    (:function "get" ((tu (:ref (:const ("tuple" (:pack Types))))))
        (:ref (:const ("tuple_element_t" I ("tuple" (:pack Types)))))
      (:clause "[tuple.elem]" :template ((:value I :size) (:pack Types)) :constexpr t :noexcept t)
      (ret (tcall "__chain_get" (I) (mcall tu "__store"))))
    (:function "get" ((tu (:rref ("tuple" (:pack Types))))) (:rref ("tuple_element_t" I ("tuple" (:pack Types))))
      (:clause "[tuple.elem]" :template ((:value I :size) (:pack Types)) :constexpr t :noexcept t)
      (ret (tcall "forward" (("tuple_element_t" I ("tuple" (:pack Types))))
                  (tcall "__chain_get" (I) (mcall tu "__store")))))
    (:function "get" ((tu (:rref (:const ("tuple" (:pack Types))))))
        (:rref (:const ("tuple_element_t" I ("tuple" (:pack Types)))))
      (:clause "[tuple.elem]" :template ((:value I :size) (:pack Types)) :constexpr t :noexcept t)
      (ret (tcall "forward" ((:const ("tuple_element_t" I ("tuple" (:pack Types)))))
                  (tcall "__chain_get" (I) (mcall tu "__store")))))
    (:function "__get_element" ((tu (:ref ("tuple" (:pack Types))))) :decltype-auto
      (:clause "[tuple.elem]" :template ((:value I :size) (:pack Types)) :constexpr t :noexcept t)
      (ret (tcall "__chain_get" (I) (mcall tu "__store"))))
    ;; by type: the one element of type T
    (:function "__index_of" () :size
      (:clause "[tuple.elem]" :template ((:type T) (:type H) (:pack Rest)) :consteval t)
      (if-constexpr ("is_same_v" T H)
        (ret 0)
        (ret (+ 1 (tcall "__index_of" (T (:pack Rest)))))))
    (:function "get" ((tu (:ref ("tuple" (:pack Types))))) (:ref T)
      (:clause "[tuple.elem]" :template ((:type T) (:pack Types)) :constexpr t :noexcept t)
      (ret (tcall "__chain_get" ((tcall "__index_of" (T (:pack Types)))) (mcall tu "__store"))))
    (:function "get" ((tu (:ref (:const ("tuple" (:pack Types)))))) (:ref (:const T))
      (:clause "[tuple.elem]" :template ((:type T) (:pack Types)) :constexpr t :noexcept t)
      (ret (tcall "__chain_get" ((tcall "__index_of" (T (:pack Types)))) (mcall tu "__store"))))
    (:function "get" ((tu (:rref ("tuple" (:pack Types))))) (:rref T)
      (:clause "[tuple.elem]" :template ((:type T) (:pack Types)) :constexpr t :noexcept t)
      (ret (tcall "forward" (T)
                  (tcall "__chain_get" ((tcall "__index_of" (T (:pack Types)))) (mcall tu "__store")))))

    ;; [tuple.rel]: element by element, in order
    (:function "__chain_equal" ((a (:ref (:const A))) (b (:ref (:const B)))) :bool
      (:clause "[tuple.rel]" :template ((:type A) (:type B)) :constexpr t)
      (if-constexpr (requires () (:expr (field a "head")))
        (ret (and (op "==" (field a "head") (field b "head")) ("__chain_equal" (field a "tail") (field b "tail"))))
        (ret t)))
    (:function "operator==" ((x (:ref (:const ("tuple" (:pack TTypes))))) (y (:ref (:const ("tuple" (:pack UTypes))))))
        :bool
      (:clause "[tuple.rel]" :template ((:pack TTypes) (:pack UTypes)) :constexpr t
       :requires (= ("__count_v" (:pack TTypes)) ("__count_v" (:pack UTypes))))
      (ret ("__chain_equal" (mcall x "__store") (mcall y "__store"))))
    (:function "__chain_order" ((a (:ref (:const A))) (b (:ref (:const B)))) R
      (:clause "[tuple.rel]" :template ((:type R) (:type A :default :void) (:type B :default :void)) :constexpr t)
      (if-constexpr (requires () (:expr (field a "head")))
        (progn
          (let ((c ("__synth_three_way" (field a "head") (field b "head"))))
            (declare (type :auto c))
            (when (op "!=" c 0) (ret c)))
          (ret (tcall "__chain_order" (R) (field a "tail") (field b "tail"))))
        (ret "strong_ordering::equal")))
    (:function "operator<=>" ((x (:ref (:const ("tuple" (:pack TTypes))))) (y (:ref (:const ("tuple" (:pack UTypes))))))
        ("common_comparison_category_t" (:pack ("__synth_three_way_result" TTypes UTypes)))
      (:clause "[tuple.rel]" :template ((:pack TTypes) (:pack UTypes)) :constexpr t
       :requires (= ("__count_v" (:pack TTypes)) ("__count_v" (:pack UTypes))))
      (ret (tcall "__chain_order" (("common_comparison_category_t" (:pack ("__synth_three_way_result" TTypes UTypes))))
                  (mcall x "__store") (mcall y "__store"))))

    ;; [tuple.apply]
    (:function "__apply" ((f (:rref F)) (tu (:rref Tuple)) (seq ("index_sequence" (expand I)))) :decltype-auto
      (:clause "[tuple.apply]" :template ((:type F) (:type Tuple) (:value-pack I :size)) :constexpr t)
      (ret (op "invoke" (tcall "forward" (F) f)
               (expand (tcall "__get_element" (I) (tcall "forward" (Tuple) tu))))))
    (:function "apply" ((f (:rref F)) (tu (:rref Tuple))) :decltype-auto
      (:clause "[tuple.apply]" :template ((:type F) (:type Tuple)) :constexpr t)
      (ret ("__apply" (tcall "forward" (F) f) (tcall "forward" (Tuple) tu)
                      (make ("make_index_sequence" ("tuple_size_v" ("remove_reference_t" Tuple)))))))
    (:function "__make_from" ((tu (:rref Tuple)) (seq ("index_sequence" (expand I)))) T
      (:clause "[tuple.apply]" :template ((:type T) (:type Tuple :default :void) (:value-pack I :size)) :constexpr t)
      (ret (make T (expand (tcall "__get_element" (I) (tcall "forward" (Tuple) tu))))))
    (:function "make_from_tuple" ((tu (:rref Tuple))) T
      (:clause "[tuple.apply]" :template ((:type T) (:type Tuple :default :void)) :constexpr t)
      (ret (tcall "__make_from" (T) (tcall "forward" (Tuple) tu)
                  (make ("make_index_sequence" ("tuple_size_v" ("remove_reference_t" Tuple)))))))

    ;; [tuple.traits]
    (:class "uses_allocator" (:clause "[tuple.traits]" :template ((:pack Types) (:type Alloc))
                              :specializes (("tuple" (:pack Types)) Alloc) :key :struct
                              :bases ((:public "true_type"))))

    (:function "swap" ((x (:ref ("tuple" (:pack Types)))) (y (:ref ("tuple" (:pack Types))))) :void
      (:clause "[tuple.special]" :template ((:pack Types)) :constexpr t :noexcept (noexcept-p (mcall x "swap" y)))
      (mcall x "swap" y))))
