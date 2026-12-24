;;;; ranges.lisp - <ranges>: the access objects and concepts, subrange, and the views.
;;;; SPDX-License-Identifier: GPL-3.0-or-later

(in-package :libcxx)

(defcxx "ranges" (:clause "[ranges]" :uses ("type_traits" "concepts" "utility" "iterator" "optional" "memory"))
  (:namespace "std"
    (:needs :concept "copyable" (:header "concepts" :arity 1 :clause "[concepts.object]"))
    (:needs :concept "totally_ordered" (:header "concepts" :arity 1 :clause "[concept.totallyordered]"))
    (:needs :alias "decay_t" (:header "type_traits" :arity 1 :clause "[meta.trans.other]"))
    (:needs :alias "make_signed_t" (:header "type_traits" :arity 1 :clause "[meta.trans.sign]"))
    (:needs :alias "make_unsigned_t" (:header "type_traits" :arity 1 :clause "[meta.trans.sign]"))
    (:needs :alias "add_pointer_t" (:header "type_traits" :arity 1 :clause "[meta.trans.ptr]"))
    (:needs :alias "common_type_t" (:header "type_traits" :clause "[meta.trans.other]"))
    (:needs :function "ref" (:header "functional" :clause "[refwrap.helpers]"))
    (:needs :function "cref" (:header "functional" :clause "[refwrap.helpers]"))
    (:needs :function "to_address" (:header "memory" :clause "[pointer.conversion]"))
    ;; the tag of the constructors that take a range
    (:class "from_range_t" (:clause "[range.utility.conv.general]" :key :struct)
      (:ctor () (:explicit t :defaulted t)))
    (:variable "from_range" "from_range_t" (:clause "[range.utility.conv.general]" :constexpr t :inline t)
      (make "from_range_t"))
    ;; the decayed copy of the draft's auto(e)
    (:function "__decay_copy" ((x (:rref T))) ("decay_t" T)
      (:clause "[expos.only.entity]" :template ((:type T)) :constexpr t)
      (ret (tcall "std::forward" (T) x)))
    (:namespace "ranges"
      (:needs :object "find_if" (:header "algorithm" :clause "[alg.find]"))
      (:needs :object "find_if_not" (:header "algorithm" :clause "[alg.find]"))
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
      ;; [range.prim.size]: arrays, the member, the one of the value's namespaces, then the difference of the ends
      (:object "size" (:clause "[range.prim.size]")
        (:call ((a (:ref (:array T N)))) :size (:template ((:type T) (:value N :size)) :constexpr t :noexcept t)
          (ret N))
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t
           :requires (and (not ("disable_sized_range" ("remove_cvref_t" R)))
                          (requires ((x (:ref R))) (:expr (mcall x "size")))))
          (ret (mcall r "size")))
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t
           :requires (and (not ("disable_sized_range" ("remove_cvref_t" R)))
                          (not (requires ((x (:ref R))) (:expr (mcall x "size"))))
                          (or (intrinsic :is-class ("remove_cvref_t" R)) (intrinsic :is-union ("remove_cvref_t" R))
                              (intrinsic :is-enum ("remove_cvref_t" R)))
                          (requires ((x (:ref R)))
                            (:expr (adl "size" (:template ((:type X)) :deleted ((:ref X))) x)))))
          (ret (adl "size" (:template ((:type X)) :deleted ((:ref X))) r)))
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t
           :requires (and (not (requires ((x (:ref R))) (:expr (mcall x "size"))))
                          (not (requires ((x (:ref R))) (:expr
                                  (adl "size" (:template ((:type X)) :deleted ((:ref X))) x))))
                          (requires ((x (:ref R))) (:expr (op "-" ("ranges::end" x) ("ranges::begin" x))))))
          (ret (cast ("make_unsigned_t" (:decltype (op "-" ("ranges::end" r) ("ranges::begin" r))))
                     (op "-" ("ranges::end" r) ("ranges::begin" r))))))
      (:variable "disable_sized_range" :bool
        (:clause "[range.sized]" :template ((:type R)) :inline t :constexpr t) nil)
      (:object "ssize" (:clause "[range.prim.ssize]")
        (:call ((r (:rref R))) :auto (:template ((:type R)) :constexpr t)
          (ret (cast ("common_type_t" :ptrdiff ("make_signed_t" (:decltype ("ranges::size" r))))
                 ("ranges::size" r)))))
      (:object "empty" (:clause "[range.prim.empty]")
        (:call ((r (:rref R))) :bool
          (:template ((:type R)) :constexpr t :requires (requires ((x (:ref R))) (:expr (mcall x "empty"))))
          (ret (mcall r "empty")))
        (:call ((r (:rref R))) :bool
          (:template ((:type R)) :constexpr t
           :requires (and (not (requires ((x (:ref R))) (:expr (mcall x "empty"))))
                          (requires ((x (:ref R))) (:expr ("ranges::size" x)))))
          (ret (op "==" ("ranges::size" r) 0)))
        (:call ((r (:rref R))) :bool
          (:template ((:type R)) :constexpr t
           :requires (and (not (requires ((x (:ref R))) (:expr (mcall x "empty"))))
                          (not (requires ((x (:ref R))) (:expr ("ranges::size" x))))
                          ("forward_iterator" ("iterator_t" R))))
          (ret (op "==" ("ranges::begin" r) ("ranges::end" r)))))
      (:object "data" (:clause "[range.prim.data]")
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t :requires (requires ((x (:ref R))) (:expr (mcall x "data"))))
          (ret (mcall r "data")))
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t
           :requires (and (not (requires ((x (:ref R))) (:expr (mcall x "data"))))
                          ("contiguous_iterator" ("iterator_t" R))))
          (ret ("std::to_address" ("ranges::begin" r)))))
      (:object "cdata" (:clause "[range.prim.cdata]")
        (:call ((r (:rref R))) :auto (:template ((:type R)) :constexpr t :refused "needs as-const-pointer")))
      (:object "rbegin" (:clause "[range.access.rbegin]")
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t :requires (requires ((x (:ref R))) (:expr (mcall x "rbegin"))))
          (ret (mcall r "rbegin")))
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t
           :requires (and (not (requires ((x (:ref R))) (:expr (mcall x "rbegin"))))
                          (or (intrinsic :is-class ("remove_cvref_t" R)) (intrinsic :is-union ("remove_cvref_t" R))
                              (intrinsic :is-enum ("remove_cvref_t" R)))
                          (requires ((x (:ref R))) (:expr (adl "rbegin" (:template ((:type X)) :deleted (X)) x)))))
          (ret (adl "rbegin" (:template ((:type X)) :deleted (X)) r)))
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t
           :requires (and (not (requires ((x (:ref R))) (:expr (mcall x "rbegin"))))
                          (not (requires ((x (:ref R))) (:expr
                                  (adl "rbegin" (:template ((:type X)) :deleted (X)) x))))
                          ("common_range" R) ("bidirectional_range" R)))
          (ret ("std::make_reverse_iterator" ("ranges::end" r)))))
      (:object "rend" (:clause "[range.access.rend]")
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t :requires (requires ((x (:ref R))) (:expr (mcall x "rend"))))
          (ret (mcall r "rend")))
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t
           :requires (and (not (requires ((x (:ref R))) (:expr (mcall x "rend"))))
                          (or (intrinsic :is-class ("remove_cvref_t" R)) (intrinsic :is-union ("remove_cvref_t" R))
                              (intrinsic :is-enum ("remove_cvref_t" R)))
                          (requires ((x (:ref R))) (:expr (adl "rend" (:template ((:type X)) :deleted (X)) x)))))
          (ret (adl "rend" (:template ((:type X)) :deleted (X)) r)))
        (:call ((r (:rref R))) :auto
          (:template ((:type R)) :constexpr t
           :requires (and (not (requires ((x (:ref R))) (:expr (mcall x "rend"))))
                          (not (requires ((x (:ref R))) (:expr (adl "rend" (:template ((:type X)) :deleted (X)) x))))
                          ("common_range" R) ("bidirectional_range" R)))
          (ret ("std::make_reverse_iterator" ("ranges::begin" r)))))
      (:object "cbegin" (:clause "[range.access.cbegin]")
        (:call ((r (:rref R))) :auto (:template ((:type R)) :constexpr t)
          (ret ("std::make_const_iterator" ("ranges::begin" r)))))
      (:object "cend" (:clause "[range.access.cend]")
        (:call ((r (:rref R))) :auto (:template ((:type R)) :constexpr t)
          (ret ("std::make_const_sentinel" ("ranges::end" r)))))
      (:object "crbegin" (:clause "[range.access.crbegin]")
        (:call ((r (:rref R))) :auto (:template ((:type R)) :constexpr t)
          (ret ("std::make_const_iterator" ("ranges::rbegin" r)))))
      (:object "crend" (:clause "[range.access.crend]")
        (:call ((r (:rref R))) :auto (:template ((:type R)) :constexpr t)
          (ret ("std::make_const_sentinel" ("ranges::rend" r)))))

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
      ;; is-derived-from-view-interface: deduction finds the one view_interface<U> base, and fails for two
      (:function "__view_interface_of" ((v (:ptr (:const (:volatile ("view_interface" U)))))) :void
        (:clause "[range.view]" :template ((:type U)) :unevaluated t))
      (:variable "enable_view" :bool (:clause "[range.view]" :template ((:type T)) :inline t :constexpr t)
        (or ("derived_from" T "view_base")
            (requires ((p (:ptr T))) (:expr ("__view_interface_of" p)))))
      (:concept "view" (:clause "[range.view]" :template ((:type V)))
        (and ("range" V) ("movable" V) ("enable_view" V)))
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

      ;; [range.sized], [range.refinements]
      (:concept "sized_range" (:clause "[range.sized]" :template ((:type R)))
        (and ("range" R) (requires ((r (:ref R))) (:expr ("ranges::size" r)))))
      (:concept "output_range" (:clause "[range.refinements]" :template ((:type R) (:type T)))
        (and ("range" R) ("output_iterator" ("iterator_t" R) T)))
      (:concept "contiguous_range" (:clause "[range.refinements]" :template ((:type R)))
        (and ("random_access_range" R) ("contiguous_iterator" ("iterator_t" R))
             (requires ((r (:ref R)))
               (:expr ("ranges::data" r) :returns ("same_as" ("add_pointer_t" ("range_reference_t" R)))))))
      (:concept "constant_range" (:clause "[range.refinements]" :template ((:type R)))
        (and ("input_range" R) ("same_as" ("iter_const_reference_t" ("iterator_t" R)) ("range_reference_t" R))))
      (:concept "viewable_range" (:clause "[range.refinements]" :template ((:type R)))
        (and ("range" R)
             (or (and ("view" ("remove_cvref_t" R))
                      ("constructible_from" ("remove_cvref_t" R) R))
                 (and (not ("view" ("remove_cvref_t" R)))
                      (or ("is_lvalue_reference_v" R) ("movable" ("remove_reference_t" R)))))))
      (:alias "range_size_t" (:clause "[ranges.syn]" :template ((:type R)))
        (:decltype ("ranges::size" (tcall "declval" ((:ref R))))))
      (:alias "range_value_t" (:clause "[ranges.syn]" :template ((:type R)))
        ("iter_value_t" ("iterator_t" R)))
      (:alias "range_rvalue_reference_t" (:clause "[ranges.syn]" :template ((:type R)))
        ("iter_rvalue_reference_t" ("iterator_t" R)))
      (:alias "range_common_reference_t" (:clause "[ranges.syn]" :template ((:type R)))
        ("iter_common_reference_t" ("iterator_t" R)))

      (:class "dangling" (:clause "[range.dangling]" :key :struct))
      (:alias "borrowed_iterator_t" (:clause "[range.dangling]" :template ((:type R :is "range")))
        ("conditional_t" ("borrowed_range" R) ("iterator_t" R) "dangling"))
      (:alias "borrowed_subrange_t" (:clause "[range.dangling]" :template ((:type R :is "range")))
        ("conditional_t" ("borrowed_range" R) ("subrange" ("iterator_t" R)) "dangling"))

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

      ;; [range.subrange]: the form keeps no size; where the sentinel is not sized, size() is not there
      (:enum "subrange_kind" (:clause "[range.subrange]" :scoped t) "unsized" "sized")
      (:class "subrange"
        (:clause "[range.subrange]"
         :template ((:type I :is "input_or_output_iterator") (:type S :is ("sentinel_for" I) :default I))
         :bases ((:public ("view_interface" ("subrange" I S)))))
        (:private
         (:field "begin_" I :default (make I))
         (:field "end_" S :default (make S)))
        (:public
         (:ctor () (:requires ("default_initializable" I) :defaulted t))
         (:ctor ((i I) (s S)) (:constexpr t) (:init ("begin_" ("std::move" i)) ("end_" s)))
         (:ctor ((r (:rref R))) (:template ((:type R :is "borrowed_range")) :constexpr t)
           (:init ("begin_" ("ranges::begin" r)) ("end_" ("ranges::end" r))))
         (:method "begin" () I (:constexpr t :const t :requires ("copyable" I)) (ret (@ "begin_")))
         (:method "begin" () I (:constexpr t :nodiscard t :requires (not ("copyable" I)))
           (ret ("std::move" (@ "begin_"))))
         (:method "end" () S (:constexpr t :const t) (ret (@ "end_")))
         (:method "empty" () :bool (:constexpr t :const t) (ret (op "==" (@ "begin_") (@ "end_"))))
         (:method "size" () ("make_unsigned_t" ("iter_difference_t" I))
           (:constexpr t :const t :requires ("sized_sentinel_for" S I))
           (ret (cast ("make_unsigned_t" ("iter_difference_t" I)) (op "-" (@ "end_") (@ "begin_")))))
         (:method "advance" ((n ("iter_difference_t" I))) (:ref "subrange") (:constexpr t)
           ("ranges::advance" (@ "begin_") n (@ "end_"))
           (ret (deref this)))
         (:method "next" ((n ("iter_difference_t" I) :default 1)) "subrange"
           (:constexpr t :requires ("forward_iterator" I))
           (let ((tmp (deref this)))
             (declare (type "subrange" tmp))
             (mcall tmp "advance" n)
             (ret tmp)))
         (:method "prev" ((n ("iter_difference_t" I) :default 1)) "subrange"
           (:constexpr t :requires ("bidirectional_iterator" I))
           (let ((tmp (deref this)))
             (declare (type "subrange" tmp))
             (mcall tmp "advance" (op "-" n))
             (ret tmp)))))
      (:guide "subrange" ((i I) (s S)) ("subrange" I S)
        (:clause "[range.subrange]" :template ((:type I :is "input_or_output_iterator")
                (:type S :is ("sentinel_for" I)))))

      ;; [range.empty], [range.single]
      (:class "empty_view" (:clause "[range.empty.view]" :template ((:type T)) :bases
              ((:public ("view_interface" ("empty_view" T)))))
        (:public
         (:method "begin" () (:ptr T) (:static t :constexpr t :noexcept t) (ret (null-ptr)))
         (:method "end" () (:ptr T) (:static t :constexpr t :noexcept t) (ret (null-ptr)))
         (:method "data" () (:ptr T) (:static t :constexpr t :noexcept t) (ret (null-ptr)))
         (:method "size" () :size (:static t :constexpr t :noexcept t) (ret 0))
         (:method "empty" () :bool (:static t :constexpr t :noexcept t) (ret t))))
      (:class "single_view" (:clause "[range.single.view]" :template ((:type T)) :bases
              ((:public ("view_interface" ("single_view" T)))))
        (:private
         (:field "value_" ("std::optional" T)))
        (:public
         (:ctor () (:requires ("default_initializable" T) :defaulted t))
         (:ctor ((v (:ref (:const T)))) (:constexpr t :explicit t) (:init ("value_" v)))
         (:ctor ((v (:rref T))) (:constexpr t :explicit t) (:init ("value_" ("std::move" v))))
         (:method "begin" () (:ptr T) (:constexpr t :noexcept t) (ret (mcall this "data")))
         (:method "end" () (:ptr T) (:constexpr t :noexcept t) (ret (p+ (mcall this "data") 1)))
         (:method "size" () :size (:static t :constexpr t :noexcept t) (ret 1))
         (:method "data" () (:ptr T) (:constexpr t :noexcept t) (ret ("std::addressof" (deref (@ "value_")))))))

      ;; [range.iota]: the draft's iterator over a weakly incrementable value
      (:class "iota_view"
        (:clause "[range.iota.view]"
         :template ((:type W :is "weakly_incrementable") (:type Bound :default "unreachable_sentinel_t"))
         :bases ((:public ("view_interface" ("iota_view" W Bound)))))
        (:private
         (:class "iterator" (:clause "[range.iota.iterator]")
           (:alias "value_type" () W)
           (:alias "difference_type" () ("iter_difference_t" W))
           (:private
            (:field "value_" W :default (make W)))
           (:public
            (:ctor () (:requires ("default_initializable" W) :defaulted t))
            (:ctor ((value W)) (:constexpr t :explicit t) (:init ("value_" value)))
            (:method "operator*" () W (:constexpr t :const t) (ret (@ "value_")))
            (:method "operator++" () (:ref "iterator") (:constexpr t)
              (op "++" (@ "value_"))
              (ret (deref this)))
            (:method "operator++" ((post :int)) :auto (:constexpr t)
              (if-constexpr ("incrementable" W)
                (let ((tmp (deref this)))
                  (declare (type "iterator" tmp))
                  (op "++" (@ "value_"))
                  (ret tmp))
                (op "++" (@ "value_"))))
            (:method "operator--" () (:ref "iterator") (:constexpr t :requires (requires ((w W)) (:expr (op "--" w))))
              (op "--" (@ "value_"))
              (ret (deref this)))
            (:method "operator+=" ((n "difference_type")) (:ref "iterator")
              (:constexpr t :requires ("totally_ordered" W))
              (op "+=" (@ "value_") n)
              (ret (deref this)))
            (:method "operator[]" ((n "difference_type")) W (:constexpr t :const t :requires ("totally_ordered" W))
              (ret (cast W (op "+" (@ "value_") n))))
            (:friend
             (:function "operator==" ((x (:ref (:const "iterator"))) (y (:ref (:const "iterator")))) :bool
               (:clause "[range.iota.iterator]" :constexpr t)
               (ret (op "==" (field x "value_") (field y "value_"))))))))
        (:private
         (:field "value_" W :default (make W))
         (:field "bound_" Bound :default (make Bound)))
        (:public
         (:ctor () (:requires ("default_initializable" W) :defaulted t))
         (:ctor ((value W)) (:constexpr t :explicit t) (:init ("value_" value)))
         (:ctor ((value W) (bound Bound)) (:constexpr t) (:init ("value_" value) ("bound_" bound)))
         (:method "begin" () "iterator" (:constexpr t :const t) (ret (make "iterator" (@ "value_"))))
         (:method "end" () :auto (:constexpr t :const t)
           (if-constexpr ("same_as" W Bound)
             (ret (make "iterator" (@ "bound_")))
             (if-constexpr ("same_as" Bound "unreachable_sentinel_t")
               (ret "unreachable_sentinel")
               (ret (@ "bound_")))))
         (:method "size" () :auto (:constexpr t :const t :refused "the signed and unsigned cases are not drafted"))))
      (:class "repeat_view" (:clause "[range.repeat.view]" :template
              ((:type W) (:type Bound :default "unreachable_sentinel_t"))
                             :refused "the iterator is not drafted"))
      (:class "basic_istream_view"
        (:clause "[range.istream.view]" :template ((:type Val) (:type CharT) (:type Traits))
         :refused "needs the stream members"))

      ;; [range.ref.view], [range.owning.view]
      (:class "ref_view" (:clause "[range.ref.view]" :template ((:type R :is "range")) :bases
              ((:public ("view_interface" ("ref_view" R)))))
        (:private
         (:field "r_" (:ptr R)))
        (:public
         (:ctor ((t_ (:rref T)))
           (:template ((:type T)) :constexpr t :requires ("convertible_to" T (:ref R)))
           (:init ("r_" ("std::addressof" (cast (:ref R) (tcall "std::forward" (T) t_))))))
         (:method "base" () (:ref R) (:constexpr t :const t) (ret (deref (@ "r_"))))
         (:method "begin" () ("iterator_t" R) (:constexpr t :const t) (ret ("ranges::begin" (deref (@ "r_")))))
         (:method "end" () ("sentinel_t" R) (:constexpr t :const t) (ret ("ranges::end" (deref (@ "r_")))))
         (:method "empty" () :bool (:constexpr t :const t :requires
                 (requires () (:expr ("ranges::empty" (deref (@ "r_"))))))
           (ret ("ranges::empty" (deref (@ "r_")))))
         (:method "size" () :auto (:constexpr t :const t :requires ("sized_range" R))
           (ret ("ranges::size" (deref (@ "r_")))))
         (:method "data" () :auto (:constexpr t :const t :requires ("contiguous_range" R))
           (ret ("ranges::data" (deref (@ "r_")))))))
      (:guide "ref_view" ((r (:ref R))) ("ref_view" R) (:clause "[range.ref.view]" :template ((:type R))))
      (:class "owning_view" (:clause "[range.owning.view]" :template ((:type R :is "range")) :bases
              ((:public ("view_interface" ("owning_view" R)))))
        (:private
         (:field "r_" R :default (make R)))
        (:public
         (:ctor () (:requires ("default_initializable" R) :defaulted t))
         (:ctor ((other (:rref "owning_view"))) (:defaulted t))
         (:ctor ((t_ (:rref R))) (:constexpr t) (:init ("r_" ("std::move" t_))))
         (:method "base" () (:ref R) (:constexpr t :ref :lvalue :noexcept t) (ret (@ "r_")))
         (:method "base" () (:rref R) (:constexpr t :ref :rvalue :noexcept t) (ret ("std::move" (@ "r_"))))
         (:method "begin" () ("iterator_t" R) (:constexpr t) (ret ("ranges::begin" (@ "r_"))))
         (:method "end" () ("sentinel_t" R) (:constexpr t) (ret ("ranges::end" (@ "r_"))))
         (:method "empty" () :bool (:constexpr t :requires (requires () (:expr ("ranges::empty" (@ "r_")))))
           (ret ("ranges::empty" (@ "r_"))))
         (:method "size" () :auto (:constexpr t :requires ("sized_range" R)) (ret ("ranges::size" (@ "r_"))))
         (:method "data" () :auto (:constexpr t :requires ("contiguous_range" R)) (ret ("ranges::data" (@ "r_"))))))

      ;; [range.filter]: begin() finds the first element each time; the draft asks that a forward view cache it
      (:class "filter_view" (:clause "[range.filter.view]" :template ((:type V :is "view") (:type Pred))
                                :bases ((:public ("view_interface" ("filter_view" V Pred)))))
        (:private
         (:field "base_" V :default (make V))
         (:field "pred_" ("std::optional" Pred)))
        (:public
         (:ctor () (:requires ("default_initializable" V) :defaulted t))
         (:ctor ((base V) (pred Pred)) (:constexpr t :explicit t)
           (:init ("base_" ("std::move" base)) ("pred_" ("std::move" pred))))
         (:method "base" () V (:constexpr t :const t :ref :lvalue :requires ("copy_constructible" V))
           (ret (@ "base_")))
         (:method "base" () V (:constexpr t :ref :rvalue) (ret ("std::move" (@ "base_"))))
         (:method "begin" () :auto (:constexpr t)
           (ret (make "iterator" (deref this)
                       ("ranges::find_if" (@ "base_") ("std::ref" (deref (@ "pred_")))))))
         (:method "end" () :auto (:constexpr t)
           (if-constexpr ("common_range" V)
             (ret (make "iterator" (deref this) ("ranges::end" (@ "base_"))))
             (ret (make "sentinel" (deref this)))))
         (:method "pred" () (:ref (:const Pred)) (:constexpr t :const t) (ret (deref (@ "pred_"))))
         (:class "iterator" (:clause "[range.filter.iterator]")
           (:alias "value_type" () ("range_value_t" V))
           (:alias "difference_type" () ("range_difference_t" V))
           (:private
            (:field "current_" ("iterator_t" V) :default (make ("iterator_t" V)))
            (:field "parent_" (:ptr "filter_view") :default (null-ptr)))
           (:public
            (:ctor () (:requires ("default_initializable" ("iterator_t" V)) :defaulted t))
            (:ctor ((parent (:ref "filter_view")) (current ("iterator_t" V))) (:constexpr t)
              (:init ("current_" ("std::move" current)) ("parent_" ("std::addressof" parent))))
            (:method "base" () (:ref (:const ("iterator_t" V))) (:constexpr t :const t :ref :lvalue :noexcept t)
              (ret (@ "current_")))
            (:method "base" () ("iterator_t" V) (:constexpr t :ref :rvalue) (ret ("std::move" (@ "current_"))))
            (:method "operator*" () ("range_reference_t" V) (:constexpr t :const t) (ret (deref (@ "current_"))))
            (:method "operator++" () (:ref "iterator") (:constexpr t)
              (op "=" (@ "current_")
                  ("ranges::find_if" ("std::move" (op "++" (@ "current_")))
                    ("ranges::end" (field (@ "parent_") "base_"))
                                     ("std::ref" (deref (field (@ "parent_") "pred_")))))
              (ret (deref this)))
            (:method "operator++" ((post :int)) :void (:constexpr t) (op "++" (deref this)))
            (:method "operator--" () (:ref "iterator") (:constexpr t :requires ("bidirectional_range" V))
              (op "--" (@ "current_"))
              (loop while (not (op "invoke" (deref (field (@ "parent_") "pred_")) (deref (@ "current_")))) do
                (op "--" (@ "current_")))
              (ret (deref this)))
            (:friend
             (:function "operator==" ((x (:ref (:const "iterator"))) (y (:ref (:const "iterator")))) :bool
               (:clause "[range.filter.iterator]" :constexpr t :requires ("equality_comparable" ("iterator_t" V)))
               (ret (op "==" (field x "current_") (field y "current_")))))))
         (:class "sentinel" (:clause "[range.filter.sentinel]")
           (:private
            (:field "end_" ("sentinel_t" V) :default (make ("sentinel_t" V))))
           (:public
            (:ctor () (:defaulted t))
            (:ctor ((parent (:ref "filter_view"))) (:constexpr t :explicit t)
              (:init ("end_" ("ranges::end" (field parent "base_")))))
            (:friend
             (:function "operator==" ((x (:ref (:const "iterator"))) (y (:ref (:const "sentinel")))) :bool
               (:clause "[range.filter.sentinel]" :constexpr t)
               (ret (op "==" (field x "current_") (field y "end_")))))))))

      ;; [range.take]: a counted iterator, which the sentinel also stops at the base's end
      (:class "take_view" (:clause "[range.take.view]" :template ((:type V :is "view")) :bases
              ((:public ("view_interface" ("take_view" V)))))
        (:private
         (:field "base_" V :default (make V))
         (:field "count_" ("range_difference_t" V) :default 0)
         (:class "sentinel" (:clause "[range.take.sentinel]")
           (:private
            (:field "end_" ("sentinel_t" V) :default (make ("sentinel_t" V))))
           (:public
            (:ctor () (:defaulted t))
            (:ctor ((end ("sentinel_t" V))) (:constexpr t :explicit t) (:init ("end_" end)))
            (:method "base" () ("sentinel_t" V) (:constexpr t :const t) (ret (@ "end_")))
            (:friend
             (:function "operator==" ((y (:ref (:const ("counted_iterator" ("iterator_t" V)))))
                     (x (:ref (:const "sentinel")))) :bool
               (:clause "[range.take.sentinel]" :constexpr t)
               (ret (or (op "==" (mcall y "count") 0) (op "==" (mcall y "base") (field x "end_")))))))))
        (:public
         (:ctor () (:requires ("default_initializable" V) :defaulted t))
         (:ctor ((base V) (count ("range_difference_t" V))) (:constexpr t)
           (:init ("base_" ("std::move" base)) ("count_" count)))
         (:method "base" () V (:constexpr t :const t :ref :lvalue :requires ("copy_constructible" V))
           (ret (@ "base_")))
         (:method "base" () V (:constexpr t :ref :rvalue) (ret ("std::move" (@ "base_"))))
         (:method "begin" () :auto (:constexpr t)
           (if-constexpr ("sized_range" V)
             (if-constexpr ("random_access_range" V)
               (ret ("ranges::begin" (@ "base_")))
               (ret (make ("counted_iterator" ("iterator_t" V)) ("ranges::begin" (@ "base_"))
                          (cast ("range_difference_t" V) (mcall this "size")))))
             (ret (make ("counted_iterator" ("iterator_t" V)) ("ranges::begin" (@ "base_")) (@ "count_")))))
         (:method "end" () :auto (:constexpr t)
           (if-constexpr ("sized_range" V)
             (if-constexpr ("random_access_range" V)
               (ret (op "+" ("ranges::begin" (@ "base_")) (cast ("range_difference_t" V) (mcall this "size"))))
               (ret "default_sentinel"))
             (ret (make "sentinel" ("ranges::end" (@ "base_"))))))
         (:method "size" () :auto (:constexpr t :requires ("sized_range" V))
           (let ((n ("ranges::size" (@ "base_"))) (c (cast ("range_size_t" V) (@ "count_"))))
             (declare (type :auto n c))
             (ret (if (op "<" n c) n c))))))
      (:class "drop_view" (:clause "[range.drop.view]" :template ((:type V :is "view"))
                                :bases ((:public ("view_interface" ("drop_view" V)))))
        (:private
         (:field "base_" V :default (make V))
         (:field "count_" ("range_difference_t" V) :default 0))
        (:public
         (:ctor () (:requires ("default_initializable" V) :defaulted t))
         (:ctor ((base V) (count ("range_difference_t" V))) (:constexpr t :explicit t)
           (:init ("base_" ("std::move" base)) ("count_" count)))
         (:method "base" () V (:constexpr t :const t :ref :lvalue :requires ("copy_constructible" V))
           (ret (@ "base_")))
         (:method "base" () V (:constexpr t :ref :rvalue) (ret ("std::move" (@ "base_"))))
         (:method "begin" () :auto (:constexpr t)
           (ret ("ranges::next" ("ranges::begin" (@ "base_")) (@ "count_") ("ranges::end" (@ "base_")))))
         (:method "end" () :auto (:constexpr t)
           (ret ("ranges::end" (@ "base_"))))
         (:method "size" () :auto (:constexpr t :requires ("sized_range" V))
           (let ((n ("ranges::size" (@ "base_"))) (c (cast ("range_size_t" V) (@ "count_"))))
             (declare (type :auto n c))
             (ret (if (op "<" n c) (cast ("range_size_t" V) 0) (op "-" n c)))))))
      (:class "drop_while_view" (:clause "[range.drop.while.view]" :template ((:type V :is "view") (:type Pred))
                                :bases ((:public ("view_interface" ("drop_while_view" V Pred)))))
        (:private
         (:field "base_" V :default (make V))
         (:field "pred_" ("std::optional" Pred)))
        (:public
         (:ctor () (:requires ("default_initializable" V) :defaulted t))
         (:ctor ((base V) (pred Pred)) (:constexpr t :explicit t)
           (:init ("base_" ("std::move" base)) ("pred_" ("std::move" pred))))
         (:method "base" () V (:constexpr t :const t :ref :lvalue :requires ("copy_constructible" V))
           (ret (@ "base_")))
         (:method "base" () V (:constexpr t :ref :rvalue) (ret ("std::move" (@ "base_"))))
         (:method "begin" () :auto (:constexpr t)
           (ret ("ranges::find_if_not" (@ "base_") ("std::cref" (deref (@ "pred_"))))))
         (:method "end" () :auto (:constexpr t)
           (ret ("ranges::end" (@ "base_"))))))
      (:class "take_while_view" (:clause "[range.take.while.view]" :template ((:type V :is "view") (:type Pred))
                                :bases ((:public ("view_interface" ("take_while_view" V Pred)))))
        (:private
         (:field "base_" V :default (make V))
         (:field "pred_" ("std::optional" Pred))
         (:class "sentinel" (:clause "[range.take.while.sentinel]")
           (:private
            (:field "end_" ("sentinel_t" V) :default (make ("sentinel_t" V)))
            (:field "pred_" (:ptr (:const Pred)) :default (null-ptr)))
           (:public
            (:ctor () (:defaulted t))
            (:ctor ((end ("sentinel_t" V)) (pred (:ptr (:const Pred)))) (:constexpr t :explicit t)
              (:init ("end_" end) ("pred_" pred)))
            (:friend
             (:function "operator==" ((x (:ref (:const ("iterator_t" V)))) (y (:ref (:const "sentinel")))) :bool
               (:clause "[range.take.while.sentinel]" :constexpr t)
               (ret (or (op "==" x (field y "end_")) (not (op "invoke" (deref (field y "pred_")) (deref x))))))))))
        (:public
         (:ctor () (:requires ("default_initializable" V) :defaulted t))
         (:ctor ((base V) (pred Pred)) (:constexpr t)
           (:init ("base_" ("std::move" base)) ("pred_" ("std::move" pred))))
         (:method "begin" () :auto (:constexpr t) (ret ("ranges::begin" (@ "base_"))))
         (:method "end" () :auto (:constexpr t)
           (ret (make "sentinel" ("ranges::end" (@ "base_")) ("std::addressof" (deref (@ "pred_"))))))))
      (:class "reverse_view" (:clause "[range.reverse.view]" :template ((:type V :is "view"))
                                :bases ((:public ("view_interface" ("reverse_view" V)))))
        (:private
         (:field "base_" V :default (make V)))
        (:public
         (:ctor () (:requires ("default_initializable" V) :defaulted t))
         (:ctor ((base V)) (:constexpr t :explicit t) (:init ("base_" ("std::move" base))))
         (:method "base" () V (:constexpr t :const t :ref :lvalue :requires ("copy_constructible" V))
           (ret (@ "base_")))
         (:method "base" () V (:constexpr t :ref :rvalue) (ret ("std::move" (@ "base_"))))
         (:method "begin" () :auto (:constexpr t)
           (ret ("std::make_reverse_iterator" ("ranges::next" ("ranges::begin" (@ "base_"))
                   ("ranges::end" (@ "base_"))))))
         (:method "end" () :auto (:constexpr t)
           (ret ("std::make_reverse_iterator" ("ranges::begin" (@ "base_")))))
         (:method "size" () :auto (:constexpr t :requires ("sized_range" V)) (ret ("ranges::size" (@ "base_"))))))
      (:class "common_view" (:clause "[range.common.view]" :template ((:type V :is "view"))
                                :bases ((:public ("view_interface" ("common_view" V)))))
        (:private
         (:field "base_" V :default (make V)))
        (:public
         (:ctor () (:requires ("default_initializable" V) :defaulted t))
         (:ctor ((base V)) (:constexpr t :explicit t) (:init ("base_" ("std::move" base))))
         (:method "base" () V (:constexpr t :const t :ref :lvalue :requires ("copy_constructible" V))
           (ret (@ "base_")))
         (:method "base" () V (:constexpr t :ref :rvalue) (ret ("std::move" (@ "base_"))))
         (:method "begin" () :auto (:constexpr t)
           (ret (make ("std::common_iterator" ("iterator_t" V) ("sentinel_t" V)) ("ranges::begin" (@ "base_")))))
         (:method "end" () :auto (:constexpr t)
           (ret (make ("std::common_iterator" ("iterator_t" V) ("sentinel_t" V)) ("ranges::end" (@ "base_")))))))
      (:class "as_rvalue_view" (:clause "[range.as.rvalue.view]" :template ((:type V :is "view"))
                                :bases ((:public ("view_interface" ("as_rvalue_view" V)))))
        (:private
         (:field "base_" V :default (make V)))
        (:public
         (:ctor () (:requires ("default_initializable" V) :defaulted t))
         (:ctor ((base V)) (:constexpr t :explicit t) (:init ("base_" ("std::move" base))))
         (:method "base" () V (:constexpr t :const t :ref :lvalue :requires ("copy_constructible" V))
           (ret (@ "base_")))
         (:method "base" () V (:constexpr t :ref :rvalue) (ret ("std::move" (@ "base_"))))
         (:method "begin" () :auto (:constexpr t)
           (ret (make ("std::move_iterator" ("iterator_t" V)) ("ranges::begin" (@ "base_")))))
         (:method "end" () :auto (:constexpr t)
           (if-constexpr ("common_range" V)
             (ret (make ("std::move_iterator" ("iterator_t" V)) ("ranges::end" (@ "base_"))))
             (ret (make ("std::move_sentinel" ("sentinel_t" V)) ("ranges::end" (@ "base_"))))))))
      (:class "as_const_view" (:clause "[range.as.const.view]" :refused "the iterators are not drafted"))
      (:class "join_view" (:clause "[range.join.view]" :refused "the iterators are not drafted"))
      (:class "join_with_view" (:clause "[range.join.with.view]" :refused "the iterators are not drafted"))
      (:class "lazy_split_view" (:clause "[range.lazy.split.view]" :refused "the iterators are not drafted"))
      (:class "split_view" (:clause "[range.split.view]" :refused "the iterators are not drafted"))
      (:class "elements_view" (:clause "[range.elements.view]" :refused "the iterators are not drafted"))
      (:class "enumerate_view" (:clause "[range.enumerate.view]" :refused "the iterators are not drafted"))
      (:class "zip_view" (:clause "[range.zip.view]" :refused "the iterators are not drafted"))
      (:class "zip_transform_view" (:clause "[range.zip.transform.view]" :refused "the iterators are not drafted"))
      (:class "adjacent_view" (:clause "[range.adjacent.view]" :refused "the iterators are not drafted"))
      (:class "adjacent_transform_view" (:clause "[range.adjacent.transform.view]" :refused
              "the iterators are not drafted"))
      (:class "chunk_view" (:clause "[range.chunk.view.input]" :refused "the iterators are not drafted"))
      (:class "slide_view" (:clause "[range.slide.view]" :refused "the iterators are not drafted"))
      (:class "chunk_by_view" (:clause "[range.chunk.by.view]" :refused "the iterators are not drafted"))
      (:class "stride_view" (:clause "[range.stride.view]" :refused "the iterators are not drafted"))
      (:class "cartesian_product_view" (:clause "[range.cartesian.view]" :refused "the iterators are not drafted"))
      (:function "to" ((r (:rref R)) (args (:pack (:rref Args)))) C
        (:clause "[range.utility.conv.to]" :template ((:type C) (:type R :is "input_range") (:pack Args)) :constexpr t
         :refused "needs the container concepts of the insertion cases"))

      (:namespace "views"
        ;; [range.all]: a view as it is, else a reference to an lvalue, else the range itself owned
        (:object "all" (:clause "[range.all]" :adaptor t)
          (:call ((r (:rref R))) :auto
            (:template ((:type R)) :constexpr t :requires ("view" ("decay_t" R)))
            (ret ("std::__decay_copy" (tcall "std::forward" (R) r))))
          (:call ((r (:ref R))) :auto
            (:template ((:type R)) :constexpr t :requires (not ("view" ("decay_t" R))))
            (ret (make ("ref_view" R) r)))
          (:call ((r (:rref R))) :auto
            (:template ((:type R)) :constexpr t
             :requires (and (not ("view" ("decay_t" R))) (not ("is_lvalue_reference_v" R))))
            (ret (make ("owning_view" R) ("std::move" r)))))
        (:alias "all_t" (:clause "[range.all]" :template ((:type R :is "viewable_range")))
          (:decltype ("views::all" (tcall "declval" (R)))))
        (:variable "empty" ("empty_view" T) (:clause "[range.empty]" :template ((:type T)) :inline t :constexpr t)
          (make ("empty_view" T)))
        (:object "single" (:clause "[range.single.overview]")
          (:call ((e (:rref E))) :auto (:template ((:type E)) :constexpr t)
            (ret (make ("single_view" ("decay_t" E)) (tcall "std::forward" (E) e)))))
        (:object "iota" (:clause "[range.iota.overview]")
          (:call ((e (:rref E))) :auto (:template ((:type E)) :constexpr t)
            (ret (make ("iota_view" ("decay_t" E)) (tcall "std::forward" (E) e))))
          (:call ((e (:rref E)) (f (:rref F))) :auto (:template ((:type E) (:type F)) :constexpr t)
            (ret (make ("iota_view" ("decay_t" E) ("decay_t" F))
                       (tcall "std::forward" (E) e) (tcall "std::forward" (F) f)))))
        (:object "filter" (:clause "[range.filter.overview]" :adaptor t)
          (:call ((e (:rref E)) (p (:rref P))) :auto (:template ((:type E) (:type P)) :constexpr t)
            (ret (make ("filter_view" ("all_t" E) ("decay_t" P)) ("views::all" (tcall "std::forward" (E) e))
                       (tcall "std::forward" (P) p)))))
        (:object "take_while" (:clause "[range.take.while.overview]" :adaptor t)
          (:call ((e (:rref E)) (p (:rref P))) :auto (:template ((:type E) (:type P)) :constexpr t)
            (ret (make ("take_while_view" ("all_t" E) ("decay_t" P)) ("views::all" (tcall "std::forward" (E) e))
                       (tcall "std::forward" (P) p)))))
        (:object "drop_while" (:clause "[range.drop.while.overview]" :adaptor t)
          (:call ((e (:rref E)) (p (:rref P))) :auto (:template ((:type E) (:type P)) :constexpr t)
            (ret (make ("drop_while_view" ("all_t" E) ("decay_t" P)) ("views::all" (tcall "std::forward" (E) e))
                       (tcall "std::forward" (P) p)))))
        (:object "take" (:clause "[range.take.overview]" :adaptor t)
          (:call ((e (:rref E)) (n ("range_difference_t" E))) :auto (:template ((:type E)) :constexpr t)
            (ret (make ("take_view" ("all_t" E)) ("views::all" (tcall "std::forward" (E) e)) n))))
        (:object "drop" (:clause "[range.drop.overview]" :adaptor t)
          (:call ((e (:rref E)) (n ("range_difference_t" E))) :auto (:template ((:type E)) :constexpr t)
            (ret (make ("drop_view" ("all_t" E)) ("views::all" (tcall "std::forward" (E) e)) n))))
        (:object "reverse" (:clause "[range.reverse.overview]" :adaptor t)
          (:call ((e (:rref E))) :auto (:template ((:type E)) :constexpr t)
            (ret (make ("reverse_view" ("all_t" E)) ("views::all" (tcall "std::forward" (E) e))))))
        (:object "common" (:clause "[range.common.overview]" :adaptor t)
          (:call ((e (:rref E))) :auto (:template ((:type E)) :constexpr t)
            (ret (make ("common_view" ("all_t" E)) ("views::all" (tcall "std::forward" (E) e))))))
        (:object "as_rvalue" (:clause "[range.as.rvalue.overview]" :adaptor t)
          (:call ((e (:rref E))) :auto (:template ((:type E)) :constexpr t)
            (ret (make ("as_rvalue_view" ("all_t" E)) ("views::all" (tcall "std::forward" (E) e))))))
        (:object "counted" (:clause "[range.counted]")
          (:call ((i I) (n ("iter_difference_t" I))) :auto
            (:template ((:type I :is "input_or_output_iterator")) :constexpr t
             :requires (not ("contiguous_iterator" I)))
            (if-constexpr ("random_access_iterator" I)
              (ret (make ("subrange" I) i (op "+" i n)))
              (ret (make ("subrange" ("counted_iterator" I) "default_sentinel_t")
                         (make ("counted_iterator" I) ("std::move" i) n) "default_sentinel"))))
          (:call ((i I) (n ("iter_difference_t" I))) :auto
            (:template ((:type I :is "contiguous_iterator")) :constexpr t :refused "needs std::span")))
        (:object "as_const" (:clause "[range.as.const.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "join" (:clause "[range.join.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "join_with" (:clause "[range.join.with.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "lazy_split" (:clause "[range.lazy.split.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "split" (:clause "[range.split.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "elements" (:clause "[range.elements.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "keys" (:clause "[range.elements.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "values" (:clause "[range.elements.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "enumerate" (:clause "[range.enumerate.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "zip" (:clause "[range.zip.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "zip_transform" (:clause "[range.zip.transform.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "adjacent" (:clause "[range.adjacent.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "adjacent_transform" (:clause "[range.adjacent.transform.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "chunk" (:clause "[range.chunk.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "slide" (:clause "[range.slide.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "chunk_by" (:clause "[range.chunk.by.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "stride" (:clause "[range.stride.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "cartesian_product" (:clause "[range.cartesian.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "repeat" (:clause "[range.repeat.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "istream" (:clause "[range.istream.overview]")
          (:call ((args (:pack (:rref Args)))) :auto (:template ((:pack Args)) :constexpr t
                                                    :refused "its view is not drafted")))
        (:object "transform" (:clause "[range.transform.overview]" :adaptor t)
          (:call ((e (:rref E)) (f (:rref F))) :auto
            (:template ((:type E) (:type F)) :constexpr t)
            (ret (make ("transform_view" ("all_t" E) ("remove_cvref_t" F))
                       (tcall "std::forward" (E) e) (tcall "std::forward" (F) f)))))))))
