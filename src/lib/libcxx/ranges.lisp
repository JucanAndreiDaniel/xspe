;;;; ranges.lisp - <ranges>: the access objects and concepts, view_interface, and one view: transform_view.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "ranges" (:clause "[ranges]" :uses ("type_traits" "concepts" "utility" "iterator" "optional" "memory"))
  (:namespace "std"
    (:namespace "ranges"
      ;; the draft also asks that the result be an iterator or a sentinel, and tries arrays first: not said yet
      (:object "begin" (:clause "[range.access.begin]")
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t :requires (requires ((x (:ref R))) (:expr (mcall x "begin"))))
          (ret (mcall r "begin")))
        ;; else the one of the value's namespaces, and no other
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t
           :requires (and (not (requires ((x (:ref R))) (:expr (mcall x "begin"))))
                          (or (intrinsic :is-class ("remove_cvref_t" R)) (intrinsic :is-union ("remove_cvref_t" R))
                              (intrinsic :is-enum ("remove_cvref_t" R)))
                          (requires ((x (:ref R))) (:expr (adl "begin" () x)))))
          (ret (adl "begin" () r))))
      (:object "end" (:clause "[range.access.end]")
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t :requires (requires ((x (:ref R))) (:expr (mcall x "end"))))
          (ret (mcall r "end")))
        ;; else the one of the value's namespaces, and no other
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t
           :requires (and (not (requires ((x (:ref R))) (:expr (mcall x "end"))))
                          (or (intrinsic :is-class ("remove_cvref_t" R)) (intrinsic :is-union ("remove_cvref_t" R))
                              (intrinsic :is-enum ("remove_cvref_t" R)))
                          (requires ((x (:ref R))) (:expr (adl "end" () x)))))
          (ret (adl "end" () r))))
      (:object "size" (:clause "[range.prim.size]")
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t :requires (requires ((x (:ref R))) (:expr (mcall x "size"))))
          (ret (mcall r "size"))))
      (:object "distance" (:clause "[range.iter.op.distance]")
        (:call ((first I) (last I)) ("iter_difference_t" I)
          (:template ((:type I :is "forward_iterator")) :constexpr t
           :refused "needs sized_sentinel_for and the counting loop")))

      (:alias "iterator_t" (:clause "[ranges.syn]" :template ((:type R)))
        (:decltype ("begin" (tcall "declval" ((:ref R))))))
      (:alias "sentinel_t" (:clause "[ranges.syn]" :template ((:type R)))
        (:decltype ("end" (tcall "declval" ((:ref R))))))
      (:alias "range_reference_t" (:clause "[ranges.syn]" :template ((:type R)))
        ("iter_reference_t" ("iterator_t" R)))
      (:alias "range_difference_t" (:clause "[ranges.syn]" :template ((:type R)))
        ("iter_difference_t" ("iterator_t" R)))

      (:concept "range" (:clause "[range.range]" :template ((:type R)))
        (requires ((r (:ref R))) (:expr ("begin" r)) (:expr ("end" r))))
      (:variable "enable_borrowed_range" :bool
        (:clause "[range.range]" :template ((:type R)) :inline t :constexpr t) nil)
      (:concept "borrowed_range" (:clause "[range.range]" :template ((:type R)))
        (and ("range" R)
             (or ("is_lvalue_reference_v" R) ("enable_borrowed_range" ("remove_cvref_t" R)))))
      (:class "view_base" (:clause "[range.view]" :key :struct))
      (:concept "view" (:clause "[range.view]" :template ((:type V)))
        (and ("range" V) ("movable" V) ("derived_from" V "view_base")))
      (:concept "input_range" (:clause "[range.refinements]" :template ((:type R)))
        (and ("range" R) ("input_iterator" ("iterator_t" R))))
      (:concept "forward_range" (:clause "[range.refinements]" :template ((:type R)))
        (and ("input_range" R) ("forward_iterator" ("iterator_t" R))))
      (:concept "bidirectional_range" (:clause "[range.refinements]" :template ((:type R)))
        (and ("forward_range" R) ("bidirectional_iterator" ("iterator_t" R))))
      (:concept "random_access_range" (:clause "[range.refinements]" :template ((:type R)))
        (and ("bidirectional_range" R) ("random_access_iterator" ("iterator_t" R))))
      (:concept "common_range" (:clause "[range.refinements]" :template ((:type R)))
        (and ("range" R) ("same_as" ("iterator_t" R) ("sentinel_t" R))))

      (:class "dangling" (:clause "[range.dangling]" :key :struct))
      (:alias "borrowed_iterator_t" (:clause "[range.dangling]" :template ((:type R :is "range")))
        ("conditional_t" ("borrowed_range" R) ("iterator_t" R) "dangling"))

      (:class "view_interface" (:clause "[view.interface]" :template ((:type D))
                                :bases ((:public "view_base")))
        (:private
         (:method "derived" () (:ref D) (:constexpr t :noexcept t) (ret (deref (cast (:ptr D) this)))))
        (:public
         (:method "empty" () :bool (:constexpr t :requires ("forward_range" D))
           (ret (op "==" ("begin" (mcall this "derived")) ("end" (mcall this "derived")))))
         (:method "operator bool" () :bool
           (:constexpr t :explicit t :requires (requires () (:expr (mcall this "empty"))))
           (ret (not (mcall this "empty"))))
         (:method "front" () :decltype-auto (:constexpr t :requires ("forward_range" D))
           (ret (deref ("begin" (mcall this "derived")))))))

      (:class "transform_view"
        (:clause "[range.transform.view]"
         :template ((:type V :is "input_range") (:type F :is "move_constructible"))
         :requires (and ("view" V) ("is_object_v" F) ("regular_invocable" (:ref F) ("range_reference_t" V)))
         :bases ((:public ("view_interface" ("transform_view" V F)))))
        (:private
         (:field "base_" V :default (make V))
         ;; the draft's movable-box<F>: optional<F> with assignment where F has none
         (:field "fun_" ("std::optional" F))
         (:class "iterator" (:clause "[range.transform.iterator]" :template ((:value Const :bool)))
           (:alias "Parent" () ("conditional_t" Const (:const "transform_view") "transform_view"))
           (:alias "Base" () ("conditional_t" Const (:const V) V))
           (:private
            (:field "current_" ("iterator_t" "Base") :default (make ("iterator_t" "Base")))
            (:field "parent_" (:ptr "Parent") :default (null-ptr)))
           (:public
            (:alias "iterator_concept" ()
              ("conditional_t" ("random_access_range" "Base") "random_access_iterator_tag"
                ("conditional_t" ("bidirectional_range" "Base") "bidirectional_iterator_tag"
                  ("conditional_t" ("forward_range" "Base") "forward_iterator_tag" "input_iterator_tag"))))
            (:alias "value_type" ()
              ("remove_cvref_t"
               ("invoke_result_t" (:ref ("conditional_t" Const (:const F) F)) ("range_reference_t" "Base"))))
            (:alias "difference_type" () ("range_difference_t" "Base"))
            (:ctor () (:requires ("default_initializable" ("iterator_t" "Base")) :defaulted t))
            (:ctor ((parent (:ref "Parent")) (current ("iterator_t" "Base"))) (:constexpr t)
              (:init ("current_" ("std::move" current)) ("parent_" ("std::addressof" parent))))
            (:method "base" () (:ref (:const ("iterator_t" "Base")))
              (:constexpr t :const t :ref :lvalue :noexcept t)
              (ret (@ "current_")))
            (:method "base" () ("iterator_t" "Base") (:constexpr t :ref :rvalue)
              (ret ("std::move" (@ "current_"))))
            (:method "operator*" () :decltype-auto
              (:constexpr t :const t
               :noexcept (noexcept-p (op "invoke" (deref (field (@ "parent_") "fun_")) (deref (@ "current_")))))
              (ret (op "invoke" (deref (field (@ "parent_") "fun_")) (deref (@ "current_")))))
            (:method "operator++" () (:ref "iterator") (:constexpr t)
              (op "++" (@ "current_"))
              (ret (deref this)))
            (:method "operator++" ((post :int)) :void (:constexpr t)
              (op "++" (@ "current_")))
            (:method "operator++" ((post :int)) "iterator" (:constexpr t :requires ("forward_range" "Base"))
              (let ((tmp (deref this)))
                (declare (type "iterator" tmp))
                (op "++" (deref this))
                (ret tmp)))
            (:method "operator--" () (:ref "iterator") (:constexpr t :requires ("bidirectional_range" "Base"))
              (op "--" (@ "current_"))
              (ret (deref this)))
            (:method "operator+=" ((n "difference_type")) (:ref "iterator")
              (:constexpr t :requires ("random_access_range" "Base"))
              (op "+=" (@ "current_") n)
              (ret (deref this)))
            (:method "operator[]" ((n "difference_type")) :decltype-auto
              (:constexpr t :const t :requires ("random_access_range" "Base"))
              (ret (op "invoke" (deref (field (@ "parent_") "fun_")) (op "[]" (@ "current_") n))))
            (:friend
             (:function "operator==" ((x (:ref (:const "iterator"))) (y (:ref (:const "iterator")))) :bool
               (:clause "[range.transform.iterator]" :constexpr t
                :requires ("equality_comparable" ("iterator_t" "Base")))
               (ret (op "==" (field x "current_") (field y "current_")))))))
         (:class "sentinel" (:clause "[range.transform.sentinel]" :template ((:value Const :bool)))
           (:alias "Base" () ("conditional_t" Const (:const V) V))
           (:private
            (:field "end_" ("sentinel_t" "Base") :default (make ("sentinel_t" "Base"))))
           (:public
            (:ctor () (:defaulted t))
            (:ctor ((end ("sentinel_t" "Base"))) (:constexpr t :explicit t)
              (:init ("end_" end)))
            (:method "base" () ("sentinel_t" "Base") (:constexpr t :const t) (ret (@ "end_")))
            (:friend
             (:function "operator==" ((x (:ref (:const ("iterator" Const)))) (y (:ref (:const "sentinel")))) :bool
               (:clause "[range.transform.sentinel]" :constexpr t)
               (ret (op "==" (field x "current_") (field y "end_"))))))))
        (:public
         (:ctor ()
           (:requires (and ("default_initializable" V) ("default_initializable" F)) :defaulted t))
         (:ctor ((base V) (fun F)) (:constexpr t :explicit t)
           (:init ("base_" ("std::move" base)) ("fun_" (make ("std::optional" F) ("std::move" fun)))))
         (:method "base" () V (:constexpr t :const t :ref :lvalue :requires ("copy_constructible" V))
           (ret (@ "base_")))
         (:method "base" () V (:constexpr t :ref :rvalue) (ret ("std::move" (@ "base_"))))
         (:method "begin" () ("iterator" nil) (:constexpr t)
           (ret (make ("iterator" nil) (deref this) ("ranges::begin" (@ "base_")))))
         (:method "begin" () ("iterator" t)
           (:constexpr t :const t
            :requires (and ("range" (:const V))
                           ("regular_invocable" (:ref (:const F)) ("range_reference_t" (:const V)))))
           (ret (make ("iterator" t) (deref this) ("ranges::begin" (@ "base_")))))
         (:method "end" () ("sentinel" nil) (:constexpr t :requires (not ("common_range" V)))
           (ret (make ("sentinel" nil) ("ranges::end" (@ "base_")))))
         (:method "end" () ("iterator" nil) (:constexpr t :requires ("common_range" V))
           (ret (make ("iterator" nil) (deref this) ("ranges::end" (@ "base_")))))
         (:method "size" () :auto (:constexpr t :requires (requires () (:expr ("ranges::size" (@ "base_")))))
           (ret ("ranges::size" (@ "base_"))))))
      (:guide "transform_view" ((r (:rref R)) (fun F)) ("transform_view" ("views::all_t" R) F)
        (:clause "[range.transform.view]" :template ((:type R) (:type F))))

      (:namespace "views"
        (:class "all_t" (:clause "[range.all]" :template ((:type R)) :refused "needs ref_view and owning_view"))
        (:object "transform" (:clause "[range.transform.overview]" :adaptor t)
          (:call ((e (:rref E)) (f (:rref F))) :auto
            (:template ((:type E) (:type F)) :constexpr t)
            (ret (make ("transform_view" ("all_t" E) ("remove_cvref_t" F))
                       (tcall "std::forward" (E) e) (tcall "std::forward" (F) f)))))))))
